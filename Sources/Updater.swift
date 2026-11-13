import SwiftUI
import AppKit
import CryptoKit

/// The signed manifest served at downloads.unclejabs.com/storage-sweep/latest.json.
struct Release: Decodable, Equatable {
    let app: String
    let version: String
    let size: Int
    let sha256: String
    let signature: String
    let minimumSystemVersion: String
    let notes: String
    let url: URL
}

/// Checks for, downloads, verifies and installs new versions. No dependencies:
/// URLSession for the network, CryptoKit for the Ed25519 signature, hdiutil/ditto/codesign to install.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum State: Equatable {
        case idle, checking, upToDate
        case available(Release)
        case downloading(Double)
        case ready(Release)                // verified and staged next to the app; installs on restart or quit
        case manual(Release, URL)          // can't replace the app where it runs: the DMG is opened instead
        case failed(String)
    }

    @Published var state: State = .idle
    @Published var showSheet = false
    @Published var autoCheck: Bool { didSet { d.set(autoCheck, forKey: "update.autoCheck") } }
    @Published var autoInstall: Bool { didSet { d.set(autoInstall, forKey: "update.autoInstall") } }
    @Published private(set) var lastCheck: Date?

    /// Only releases signed by this key are installed (private key lives outside the repo).
    nonisolated static let publicKey = "422tTsmWY0nyl+RhGg9z55hoOIbzEM7MchTm/0dSegM="
    nonisolated static let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

    private let d = UserDefaults.standard
    private let feed: URL
    private var staged: URL?
    private var timer: Timer?

    private init() {
        autoCheck = d.object(forKey: "update.autoCheck") as? Bool ?? true
        autoInstall = d.object(forKey: "update.autoInstall") as? Bool ?? false
        lastCheck = d.object(forKey: "update.lastCheck") as? Date
        // `--update-feed=<url>` points a build at a test feed (e.g. wrangler dev)
        let override = CommandLine.arguments.first { $0.hasPrefix("--update-feed=") }?.dropFirst("--update-feed=".count)
        feed = override.flatMap { URL(string: String($0)) }
            ?? URL(string: "https://downloads.unclejabs.com/storage-sweep/latest.json")!
    }

    /// Automatic checks: shortly after launch, then hourly, at most once a day.
    func start() {
        guard timer == nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { self.checkIfDue() }
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
    }

    private func checkIfDue() {
        guard autoCheck, Date().timeIntervalSince(lastCheck ?? .distantPast) > 86_400 else { return }
        Task { await check(userInitiated: false) }
    }

    // MARK: Check

    func check(userInitiated: Bool) async {
        if case .downloading = state { showSheet = userInitiated; return }
        if case .ready = state { showSheet = userInitiated; return }
        if userInitiated { showSheet = true }
        state = .checking
        do {
            var req = URLRequest(url: feed, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            req.setValue("StorageSweep/\(Self.current) (macOS)", forHTTPHeaderField: "User-Agent")
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw Failure("The update server didn't answer.") }
            let release = try JSONDecoder().decode(Release.self, from: data)
            lastCheck = Date()
            d.set(lastCheck, forKey: "update.lastCheck")

            let os = ProcessInfo.processInfo.operatingSystemVersion
            guard release.app == "storage-sweep", Self.isNewer(release.version, than: Self.current),
                  !Self.isNewer(release.minimumSystemVersion, than: "\(os.majorVersion).\(os.minorVersion)") else {
                state = .upToDate
                return
            }
            if !userInitiated && d.string(forKey: "update.skip") == release.version { state = .idle; return }
            state = .available(release)
            if !userInitiated && autoInstall { await download(release) }
        } catch {
            state = userInitiated ? .failed(Self.describe(error)) : .idle
        }
    }

    func skip(_ release: Release) {
        d.set(release.version, forKey: "update.skip")
        state = .idle
        showSheet = false
    }

    // MARK: Download, verify, stage

    func download(_ release: Release) async {
        state = .downloading(0)
        do {
            let data = try await Self.fetch(release) { p in Task { @MainActor in self.state = .downloading(p) } }
            try Self.verify(data, against: release)
            let dmg = try Self.cacheFolder().appendingPathComponent("StorageSweep-\(release.version).dmg")
            try data.write(to: dmg, options: .atomic)

            let app = Bundle.main.bundleURL
            guard Self.canReplace(app) else {
                state = .manual(release, dmg)
                return
            }
            staged = try await Task.detached { try Self.stage(dmg: dmg, next: app, version: release.version) }.value
            state = .ready(release)
        } catch {
            state = .failed(Self.describe(error))
            showSheet = true
        }
    }

    nonisolated private static func fetch(_ r: Release, progress: @escaping @Sendable (Double) -> Void) async throws -> Data {
        var req = URLRequest(url: r.url, timeoutInterval: 60)
        req.setValue("StorageSweep/\(current) (macOS)", forHTTPHeaderField: "User-Agent")
        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw Failure("The download failed.") }
        var data = Data()
        data.reserveCapacity(r.size)
        var reported = 0
        for try await b in bytes {
            data.append(b)
            if data.count - reported > 65_536 { reported = data.count; progress(Double(data.count) / Double(max(r.size, 1))) }
        }
        progress(1)
        return data
    }

    /// The file must match the manifest's size and SHA-256, and the manifest must be signed by our key.
    nonisolated static func verify(_ data: Data, against r: Release) throws {
        let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard data.count == r.size, sha == r.sha256.lowercased() else { throw Failure("The download is damaged. Try again.") }
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: publicKey)!),
              let sig = Data(base64Encoded: r.signature),
              key.isValidSignature(sig, for: Data("storage-sweep|\(r.version)|\(sha)".utf8)) else {
            throw Failure("This update isn't signed by Storage Sweep's publisher, so it wasn't installed.")
        }
    }

    /// Copies the new app out of the DMG to a hidden folder beside the running app (same volume, so
    /// the final swap is a rename) and checks it is the right app, version and intact.
    nonisolated private static func stage(dmg: URL, next app: URL, version: String) throws -> URL {
        let fm = FileManager.default
        let mount = fm.temporaryDirectory.appendingPathComponent("storage-sweep-update-\(UUID().uuidString)")
        try fm.createDirectory(at: mount, withIntermediateDirectories: true)
        try run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-quiet", "-mountpoint", mount.path, dmg.path])
        defer {
            _ = try? run("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mount.path])
            try? fm.removeItem(at: mount)
        }
        let source = mount.appendingPathComponent("Storage Sweep.app")
        let staged = app.deletingLastPathComponent().appendingPathComponent(".Storage Sweep \(version).app")
        try? fm.removeItem(at: staged)
        try run("/usr/bin/ditto", [source.path, staged.path])

        let info = NSDictionary(contentsOf: staged.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              info?["CFBundleShortVersionString"] as? String == version else {
            try? fm.removeItem(at: staged)
            throw Failure("The downloaded app isn't Storage Sweep \(version).")
        }
        do { try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", staged.path]) } catch {
            try? fm.removeItem(at: staged)
            throw Failure("The downloaded app's code signature is broken.")
        }
        return staged
    }

    /// Running from the DMG, from App Translocation (not yet moved to Applications) or from a folder
    /// we can't write to: the app can't replace itself there.
    nonisolated static func canReplace(_ app: URL) -> Bool {
        let p = app.path
        let fm = FileManager.default
        return !p.contains("/AppTranslocation/") && !p.hasPrefix("/Volumes/")
            && fm.isWritableFile(atPath: app.deletingLastPathComponent().path) && fm.isWritableFile(atPath: p)
    }

    // MARK: Install

    /// Hands the swap to a tiny shell helper that waits for this process to exit, moves the old app
    /// aside, moves the new one in (restoring the old one if anything fails) and optionally relaunches.
    func install(relaunch: Bool) {
        guard case .ready = state, let staged else { return }
        let app = Bundle.main.bundleURL
        let script = """
        while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done
        old="$3.previous-$$"
        /bin/mv "$3" "$old" || exit 1
        if /bin/mv "$2" "$3"; then /bin/rm -rf "$old"; else /bin/mv "$old" "$3"; fi
        /usr/bin/xattr -dr com.apple.quarantine "$3" 2>/dev/null
        [ "$4" = 1 ] && /usr/bin/open "$3"
        exit 0
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script, "storage-sweep-updater", String(getpid()), staged.path, app.path, relaunch ? "1" : "0"]
        do { try p.run() } catch {
            state = .failed("Couldn't start the installer: \(error.localizedDescription)")
            return
        }
        self.staged = nil
        if relaunch {
            // macOS won't quit while a sheet is open, so close it first
            showSheet = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NSApp.terminate(nil) }
        }
    }

    /// Called as the app quits: a verified update installs now instead of on the next restart.
    func installOnQuit() {
        if case .ready = state { install(relaunch: false) }
    }

    func openDownloadedDisk(_ dmg: URL) {
        NSWorkspace.shared.open(dmg)
    }

    // MARK: Helpers

    /// "1.10" > "1.9"; missing parts count as 0.
    nonisolated static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    nonisolated private static func cacheFolder() throws -> URL {
        let dir = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "storage-sweep").appendingPathComponent("Updates")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @discardableResult
    nonisolated private static func run(_ tool: String, _ args: [String]) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Failure("\((tool as NSString).lastPathComponent) failed (\(p.terminationStatus)).") }
        return p.terminationStatus
    }

    nonisolated private static func describe(_ error: Error) -> String {
        if let f = error as? Failure { return f.message }
        if (error as? URLError)?.code == .notConnectedToInternet { return "You're offline. Try again when you're connected." }
        return error.localizedDescription
    }

    struct Failure: Error { let message: String; init(_ m: String) { message = m } }
}
