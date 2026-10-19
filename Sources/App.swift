import SwiftUI
import AppKit

@main
struct StorageSweepApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = Model()
    @StateObject private var game = Game()
    @StateObject private var magic = Magic()
    @StateObject private var updater = Updater.shared

    init() {
        Migration.run()   // before any state object reads its saved settings
    }

    var body: some Scene {
        // A single window that always opens at launch; closing it quits (see AppDelegate).
        Window("Storage Sweep", id: "main") {
            ContentView()
                .environmentObject(model)
                .environmentObject(game)
                .environmentObject(magic)
                .environmentObject(updater)
                .frame(minWidth: 980, minHeight: 620)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Task { await updater.check(userInitiated: true) } }
            }
            CommandMenu("World") {
                Button("Up One Level") { model.up() }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                Button("Rescan") { model.scan(game: game) }
                    .keyboardShortcut("r", modifiers: .command)
                Divider()
                Button("Zoom In") { model.zoom(by: 1) }
                    .keyboardShortcut("=", modifiers: .command)
                Button("Zoom Out") { model.zoom(by: -1) }
                    .keyboardShortcut("-", modifiers: .command)
                Button("Fit Whole Realm") { model.zoomLevel = 0 }
                    .keyboardShortcut("0", modifiers: .command)
                Divider()
                Picker("Theme", selection: Binding(get: { game.theme }, set: { game.setTheme($0) })) {
                    ForEach(Theme.allCases) { Text("\($0.emblem) \($0.name)").tag($0) }
                }
            }
        }
    }
}

/// Carries saved progress over from the old bundle ID (local.storagesweep) the first time
/// the app runs as com.mcdavid95.storagesweep.
enum Migration {
    static func run() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "migratedFromLocal") else { return }
        if let old = d.persistentDomain(forName: "local.storagesweep") {
            for (key, value) in old where !key.hasPrefix("NS") && d.object(forKey: key) == nil {
                d.set(value, forKey: key)
            }
        }
        d.set(true, forKey: "migratedFromLocal")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        MainActor.assumeIsolated { Updater.shared.start() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { Updater.shared.installOnQuit() }   // a downloaded update installs as you quit
    }
}

enum Metric: String, CaseIterable, Identifiable {
    case size = "Size", files = "Files"
    var id: Self { self }

    func value(_ n: Node) -> Double { self == .size ? Double(n.size) : Double(n.files) }
    func format(_ v: Double) -> String { self == .size ? Fmt.bytes(UInt64(v)) : "\(Fmt.count(Int(v))) files" }
}

enum Mode: String, CaseIterable, Identifiable {
    case map = "Map", ranking = "Ranking", bounties = "Bounties"
    var id: Self { self }
}

/// One rectangle / row on screen: a folder, the loose files in the current folder, or the folded tail.
struct Tile: Identifiable {
    enum Kind { case folder(Node), loose, other(Int) }
    let id: String
    let kind: Kind
    let name: String
    let value: Double

    var node: Node? { if case .folder(let n) = kind { return n } else { return nil } }
}

@MainActor
final class Model: ObservableObject {
    enum Pending { case folder(Node), file(BigFile), bulk([Advice]) }

    @Published var scanPath = NSHomeDirectory()
    @Published var root: Node?
    @Published var current: Node?
    @Published var scanning = false
    @Published var progress: (files: Int, bytes: UInt64) = (0, 0)
    @Published var metric: Metric = .size
    @Published var mode: Mode = .map
    @Published var hovered: Tile?
    @Published var advice: [Advice] = [] { didSet { bountyPaths = Set(advice.map(\.path)) } }
    private(set) var bountyPaths: Set<String> = []
    @Published var pending: Pending?
    @Published var dying: (path: String, xp: Int)?   // item playing its death animation
    @Published var error: String?
    @Published var partial: [Node] = []          // top-level folders finished so far (scan screen)
    @Published var zoomLevel = 0                  // index into zoomSteps

    static let zoomSteps: [CGFloat] = [1, 1.5, 2, 3, 4]
    var zoomScale: CGFloat { Self.zoomSteps[zoomLevel] }

    func zoom(by step: Int) {
        let next = min(Self.zoomSteps.count - 1, max(0, zoomLevel + step))
        guard next != zoomLevel else { return }
        withAnimation(.easeInOut(duration: 0.25)) { zoomLevel = next }
        Sound.shared.play(.click)
    }

    private var scanner: Scanner?
    private var timer: Timer?

    func choose(game: Game) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = URL(fileURLWithPath: scanPath)
        panel.prompt = "Scan"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        scanPath = url.path
        scan(game: game)
    }

    func scan(game: Game) {
        cancel()
        let s = Scanner()
        let path = scanPath
        scanner = s
        scanning = true
        root = nil
        current = nil
        hovered = nil
        advice = []
        partial = []
        progress = (0, 0)
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.progress = s.progress
                let done = s.completed
                if done.count != self.partial.count {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { self.partial = done }
                }
            }
        }
        Task.detached(priority: .userInitiated) {
            let result = s.scan(path: path)
            let advice = result.map { Advisor.advise(root: $0, files: s.bigFiles) } ?? []
            await MainActor.run { [weak self] in
                guard let self, self.scanner === s else { return }
                self.timer?.invalidate()
                self.scanning = false
                guard let result else { return }
                self.root = result
                self.current = result
                self.advice = advice
                self.partial = []
                self.zoomLevel = 0
                Sound.shared.play(.scanDone)
                game.scanned(result)
                if !advice.isEmpty {
                    self.mode = .bounties
                    let total = advice.filter(\.actionable).reduce(0) { $0 + $1.size }
                    game.notify(Toast(emoji: "💰", title: "\(advice.count) bounties posted",
                                      subtitle: "Up to \(Fmt.bytes(total)) you could reclaim"))
                }
            }
        }
    }

    func cancel() {
        scanner?.cancel()
        scanner = nil
        timer?.invalidate()
        scanning = false
    }

    func open(_ node: Node, game: Game) {
        guard node !== current else { return }
        hovered = nil
        Sound.shared.play(node.depth > (current?.depth ?? 0) ? .dive : .up)
        current = node
        game.visit(node)
    }

    func up() {
        guard let parent = current?.parent else { return }
        hovered = nil
        Sound.shared.play(.up)
        current = parent
    }

    /// Show a folder on the map (used by the bounty board).
    func locate(_ node: Node, game: Game) {
        mode = .map
        open(node.parent ?? node, game: game)
    }

    func tiles(limit: Int) -> [Tile] {
        guard let current else { return [] }
        let sorted = current.children.sorted { metric.value($0) > metric.value($1) }
        var out = sorted.prefix(limit).map {
            Tile(id: $0.name, kind: .folder($0), name: $0.name, value: metric.value($0))
        }
        let rest = sorted.dropFirst(limit)
        let restValue = rest.reduce(0) { $0 + metric.value($1) }
        if restValue > 0 {
            out.append(Tile(id: "\u{0}other", kind: .other(rest.count),
                            name: "\(rest.count) smaller folders", value: restValue))
        }
        let loose = metric == .size ? Double(current.looseSize) : Double(current.looseFiles)
        if loose > 0 {
            out.append(Tile(id: "\u{0}loose", kind: .loose, name: "Loose files", value: loose))
        }
        return out.filter { $0.value > 0 }.sorted { $0.value > $1.value }
    }

    func node(at path: String) -> Node? {
        guard let root, let base = root.basePath else { return nil }
        if path == base { return root }
        guard path.hasPrefix(base == "/" ? "/" : base + "/") else { return nil }
        var n = root
        for part in path.dropFirst(base.count).split(separator: "/") {
            guard let next = n.child(named: part) else { return nil }
            n = next
        }
        return n
    }

    func isDying(_ path: String?) -> Bool { dying != nil && dying?.path == path }

    /// Bounties at or below a folder (for map markers and the Treasure Sense spell).
    func bounties(under path: String) -> [Advice] {
        advice.filter { $0.path == path || $0.path.hasPrefix(path + "/") }
    }

    // MARK: Slaying (= Move to Trash, always recoverable)

    func canSlay(_ node: Node) -> Bool { node.parent != nil && canSlay(path: node.path) }

    func canSlay(path p: String) -> Bool {
        let home = NSHomeDirectory()
        if p == root?.basePath { return false }
        if p.split(separator: "/").count < 2 { return false }   // top-level like /Applications
        if p == home || home.hasPrefix(p + "/") { return false }
        let systemRoots = ["/System", "/usr", "/bin", "/sbin", "/private", "/Library", "/opt", "/cores", "/dev"]
        if systemRoots.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) { return false }
        let homeKeep = ["Desktop", "Documents", "Downloads", "Library", "Movies", "Music",
                        "Pictures", "Public", "Applications", ".Trash"].map { home + "/" + $0 }
        return !homeKeep.contains(p)
    }

    func slay(_ node: Node, game: Game) {
        let path = node.path
        guard canSlay(node), dying == nil, trash(path, bytes: node.size, game: game) else { Sound.shared.play(.denied); return }
        let bounty = advice.contains { $0.path == path }
        animateDeath(path: path, bytes: node.size) {
            game.slain([node.size], bounty: bounty)
            node.remove()
        }
    }

    func slay(_ file: BigFile, game: Game) {
        guard canSlay(path: file.path), dying == nil, trash(file.path, bytes: file.size, game: game) else {
            Sound.shared.play(.denied); return
        }
        animateDeath(path: file.path, bytes: file.size) {
            game.slain([file.size], bounty: true)
            self.node(at: (file.path as NSString).deletingLastPathComponent)?.removeFile(bytes: file.size)
        }
    }

    /// Trash every actionable item at once — one sound, one toast.
    func slayAll(_ items: [Advice], game: Game) {
        var sizes: [UInt64] = [], failed = 0
        for item in items where item.actionable && canSlay(path: item.path) {
            guard trash(item.path, bytes: item.size, game: game, quiet: true) else { failed += 1; continue }
            sizes.append(item.size)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                switch item.target {
                case .folder(let n): n.remove()
                case .file(let f): node(at: (f.path as NSString).deletingLastPathComponent)?.removeFile(bytes: f.size)
                }
                forget(item.path)
            }
        }
        if let biggest = sizes.max() { Sound.shared.play(.slay(Tier(bytes: biggest))) }
        game.slain(sizes, bounty: true)
        if failed > 0 {
            Sound.shared.play(.denied)
            error = "\(failed) item\(failed == 1 ? "" : "s") couldn't be moved to the Trash (macOS or another app protects them)."
        }
        objectWillChange.send()
    }

    private func trash(_ path: String, bytes: UInt64, game: Game, quiet: Bool = false) -> Bool {
        do {
            var landed: NSURL?
            try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: &landed)
            game.noteTrashed(landed as URL?, bytes: bytes)
            return true
        } catch {
            if !quiet { self.error = error.localizedDescription }
            return false
        }
    }

    private func forget(_ path: String) {
        advice.removeAll { $0.path == path || $0.path.hasPrefix(path + "/") }
    }

    private func animateDeath(path: String, bytes: UInt64, then finish: @escaping () -> Void) {
        hovered = nil
        Sound.shared.play(.slay(Tier(bytes: bytes)))
        withAnimation(.easeIn(duration: 0.5)) { dying = (path, Game.xp(forBytes: bytes)) }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(550))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                finish()
                forget(path)
                dying = nil
                objectWillChange.send()
            }
        }
    }

    func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func openTrash() {
        NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/.Trash"))
    }
}

enum Fmt {
    static func bytes(_ b: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: b), countStyle: .file)
    }
    static func count(_ n: Int) -> String { n.formatted() }
}

extension Color {
    /// A color that follows the system light/dark appearance.
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { ap in
            let hex = ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
                           green: CGFloat((hex >> 8) & 0xff) / 255,
                           blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        })
    }

    static let inkPrimary = dyn(0x0b0b0b, 0xffffff)
    static let inkSecondary = dyn(0x52514e, 0xc3c2b7)
    static let neutralFill = dyn(0xe1e0d9, 0x383835)
    static let track = dyn(0xe1e0d9, 0x2c2c2a)
}
