import SwiftUI

/// A cleanup recommendation ("bounty") for a folder or a single file.
struct Advice: Identifiable {
    enum Safety: Int, CaseIterable, Comparable {
        case safe, rebuild, review

        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

        var icon: String { ["checkmark.seal.fill", "arrow.triangle.2.circlepath", "eye.fill"][rawValue] }
        var title: String { ["Safe to delete", "Rebuilt when needed", "Review first"][rawValue] }
        var explainer: String {
            [
                "Caches, logs and build leftovers. Apps and tools recreate these automatically.",
                "Dependencies and downloads. Deleting is safe; the next install or build fetches them again (takes time and bandwidth).",
                "Probably yours to judge: installers, old big files, backups, models and disk images. Have a look before slaying.",
            ][rawValue]
        }
        // Status palette (fixed, never reused for series) — always shown with icon + label.
        var tint: Color { [Color.dyn(0x0ca30c, 0x0ca30c), .dyn(0xfab219, 0xfab219), .dyn(0xec835a, 0xec835a)][rawValue] }
    }

    enum Target { case folder(Node), file(BigFile) }

    let target: Target
    let path: String
    let size: UInt64
    let safety: Safety
    let reason: String
    var actionable = true

    var id: String { path }
    var name: String {
        if case .folder(let n) = target, n.name.hasPrefix(".") || n.name == "Caches" || n.name == "Cache" {
            // ".npm" or "Cache" alone says little; show the owning folder too
            let parent = (path as NSString).deletingLastPathComponent
            let owner = parent == NSHomeDirectory() ? "~" : (parent as NSString).lastPathComponent
            return "\(owner)/\(n.name)"
        }
        return (path as NSString).lastPathComponent
    }
    var isFile: Bool { if case .file = target { return true } else { return false } }
}

enum Advisor {
    static let minSize: UInt64 = 25_000_000

    /// Walks the tree once (skipping anything under `minSize`) and matches known-safe locations.
    static func advise(root: Node, files: [BigFile]) -> [Advice] {
        let home = NSHomeDirectory()
        var out: [Advice] = []

        func visit(_ n: Node, _ path: String, _ parentPath: String) {
            guard n.size >= minSize else { return }
            if n.parent != nil, let (safety, reason, actionable) = folderRule(n.name, path, parentPath, home) {
                out.append(Advice(target: .folder(n), path: path, size: n.size, safety: safety,
                                  reason: reason, actionable: actionable))
                return   // don't recommend things inside something already recommended
            }
            for c in n.children {
                visit(c, path == "/" ? "/" + c.name : path + "/" + c.name, path)
            }
        }
        visit(root, root.basePath ?? "/", "")

        let covered = out.map { $0.path + "/" }
        for f in files where f.size >= minSize && !covered.contains(where: { f.path.hasPrefix($0) }) {
            if let (safety, reason) = fileRule(f, home) {
                out.append(Advice(target: .file(f), path: f.path, size: f.size, safety: safety, reason: reason))
            }
        }
        return out.sorted { $0.size > $1.size }
    }

    // MARK: Folder rules

    private static let appCacheNames: Set<String> = [
        "Cache", "Caches", "CachedData", "Code Cache", "GPUCache", "ShaderCache", "DawnCache",
        "GrShaderCache", "CacheStorage", "Crashpad", "logs", "Logs",
    ]
    private static let buildCacheNames: Set<String> = [
        ".next", ".nuxt", ".turbo", ".parcel-cache", ".svelte-kit", ".angular", ".expo", ".gradle", "DerivedData",
    ]

    private static func folderRule(_ name: String, _ path: String, _ parent: String, _ h: String)
        -> (Advice.Safety, String, Bool)? {
        let lib = h + "/Library"
        let dev = lib + "/Developer"
        let exists = { (sibling: String) in FileManager.default.fileExists(atPath: parent + "/" + sibling) }

        switch path {
        case h + "/.Trash":
            return (.review, "Already in the Trash. Empty the Trash in Finder to actually free this space.", false)
        case dev + "/Xcode/DerivedData":
            return (.safe, "Xcode build products. Rebuilt on your next build.", true)
        case dev + "/Xcode/Archives":
            return (.review, "Old app archives. Keep the ones you still need for crash symbolication.", true)
        case dev + "/CoreSimulator/Caches":
            return (.safe, "Simulator caches. Recreated automatically.", true)
        case dev + "/CoreSimulator/Devices":
            return (.review, "iOS simulators and their data. Prefer `xcrun simctl delete unavailable` to prune old ones.", true)
        case lib + "/Logs":
            return (.safe, "Log files. Apps write new ones as needed.", true)
        case h + "/.npm":
            return (.rebuild, "npm download cache. Packages are re-downloaded when needed.", true)
        case h + "/.cache":
            return (.rebuild, "Tool caches (pip, Hugging Face, etc.). Re-downloaded when needed.", true)
        case h + "/.gradle/caches", h + "/.m2/repository", h + "/go/pkg/mod", h + "/.cargo/registry",
             h + "/.pub-cache", h + "/.yarn/berry/cache", h + "/Library/pnpm/store", h + "/.pnpm-store",
             h + "/.bun/install/cache", h + "/.nuget/packages", h + "/.conda/pkgs", h + "/.cocoapods/repos",
             h + "/miniconda3/pkgs", h + "/anaconda3/pkgs", h + "/opt/anaconda3/pkgs":
            return (.rebuild, "Package download cache. Re-downloaded on the next install.", true)
        case h + "/.ollama/models":
            return (.review, "Local AI models. Re-download with `ollama pull` if you still use them.", true)
        case lib + "/Containers/com.docker.docker":
            return (.review, "Docker's disk image. Prefer `docker system prune` inside Docker instead of trashing it.", false)
        case lib + "/Application Support/MobileSync/Backup":
            return (.review, "iPhone/iPad backups. Delete old ones from Finder › your device › Manage Backups.", true)
        default:
            break
        }

        if parent == lib + "/Caches" {
            return (.safe, "App cache. The app rebuilds it automatically.", true)
        }
        if parent.hasPrefix(dev + "/Xcode") && name.hasSuffix("DeviceSupport") {
            return (.rebuild, "Device debug symbols. Re-copied the next time you connect that device.", true)
        }
        if (path.hasPrefix(lib + "/Application Support/") || path.hasPrefix(lib + "/Containers/"))
            && appCacheNames.contains(name) {
            return (.safe, "App cache (browser, editor or chat app). Rebuilt on next launch.", true)
        }
        // Only a project's own node_modules (next to package.json). Global installs like
        // ~/.nvm/…/lib/node_modules hold CLI tools nothing reinstalls automatically.
        if name == "node_modules" && exists("package.json") && !parent.hasSuffix("/lib") {
            return (.rebuild, "npm packages for this project. `npm install` restores them.", true)
        }
        if (name == ".venv" || name == "venv") && FileManager.default.fileExists(atPath: path + "/pyvenv.cfg") {
            return (.rebuild, "Python virtual environment. Recreate it from the project's requirements.", true)
        }
        if name == "__pycache__" {
            return (.safe, "Compiled Python files. Regenerated automatically.", true)
        }
        if name == "target" && exists("Cargo.toml") {
            return (.rebuild, "Rust build output. `cargo build` recreates it.", true)
        }
        if buildCacheNames.contains(name) && !path.hasPrefix(h + "/.gradle") {
            return (.safe, "Framework build cache. Recreated on the next build.", true)
        }
        if (name == "build" || name == "dist" || name == ".build")
            && ["package.json", "build.gradle", "build.gradle.kts", "CMakeLists.txt", "Package.swift", "pyproject.toml"].contains(where: exists) {
            return (.rebuild, "Build output. Rebuilt from the project's sources.", true)
        }
        return nil
    }

    // MARK: File rules

    private static let installerExts: Set<String> = ["dmg", "pkg", "iso", "xip", "msi", "exe", "zip", "tar", "gz", "tgz", "rar", "7z"]
    private static let mediaPackages = [".photoslibrary/", ".musiclibrary/", ".imovielibrary/", ".fcpbundle/", ".tvlibrary/", ".band/", ".logicx/"]

    private static func fileRule(_ f: BigFile, _ h: String) -> (Advice.Safety, String)? {
        let ext = (f.path as NSString).pathExtension.lowercased()
        if ext == "ipsw" {
            return (.rebuild, "iOS/macOS firmware. Downloaded again when it's needed.")
        }
        let userDirs = ["Downloads", "Desktop", "Documents", "Movies"].map { h + "/" + $0 + "/" }
        guard userDirs.contains(where: { f.path.hasPrefix($0) }) || (f.path as NSString).deletingLastPathComponent == h,
              !mediaPackages.contains(where: { f.path.contains($0) }) else { return nil }

        let days = Int(Date().timeIntervalSince(f.modified) / 86_400)
        if f.path.hasPrefix(h + "/Downloads/") && installerExts.contains(ext) {
            return (.review, "Installer or archive in Downloads\(days > 7 ? ", \(age(days)) old" : ""). Usually not needed once installed or unpacked.")
        }
        if f.size >= 200_000_000 && days >= 180 {
            return (.review, "Big file not modified in \(age(days)).")
        }
        return nil
    }

    private static func age(_ days: Int) -> String {
        days >= 730 ? "\(days / 365) years" : days >= 60 ? "\(days / 30) months" : "\(days) days"
    }
}
