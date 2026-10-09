import Foundation
import Darwin

/// One directory in the scanned tree. Files are not kept as nodes — only their totals.
final class Node: Identifiable {
    let name: String
    weak var parent: Node?
    var children: [Node] = []
    var basePath: String?          // set on the root only
    var size: UInt64 = 0           // allocated bytes, recursive
    var files: Int = 0             // file count, recursive
    var looseSize: UInt64 = 0      // files directly inside this folder
    var looseFiles: Int = 0

    init(name: String, parent: Node?) {
        self.name = name
        self.parent = parent
    }

    var path: String {
        if let basePath { return basePath }
        let p = parent!.path
        return p == "/" ? "/" + name : p + "/" + name
    }

    var depth: Int { parent.map { $0.depth + 1 } ?? 0 }

    var ancestors: [Node] {
        var chain: [Node] = []
        var n: Node? = self
        while let cur = n { chain.insert(cur, at: 0); n = cur.parent }
        return chain
    }

    func finalize() {
        size = looseSize + children.reduce(0) { $0 + $1.size }
        files = looseFiles + children.reduce(0) { $0 + $1.files }
        children.sort { $0.size > $1.size }
    }

    /// Detach from the tree and subtract totals from every ancestor.
    func remove() {
        guard let parent else { return }
        parent.children.removeAll { $0 === self }
        var a: Node? = parent
        while let cur = a {
            cur.size -= size
            cur.files -= files
            a = cur.parent
        }
        self.parent = nil
    }

    /// A single file left this folder (e.g. it was trashed): subtract it everywhere up the chain.
    func removeFile(bytes: UInt64) {
        looseSize -= min(looseSize, bytes)
        looseFiles = max(0, looseFiles - 1)
        var a: Node? = self
        while let cur = a {
            cur.size -= min(cur.size, bytes)
            cur.files = max(0, cur.files - 1)
            a = cur.parent
        }
    }

    func child(named name: Substring) -> Node? { children.first { $0.name == name } }

    func walk(_ visit: (Node) -> Void) {
        visit(self)
        for c in children { c.walk(visit) }
    }
}

/// A large individual file noticed during the scan (folders are the tree; only big files are remembered).
struct BigFile: Identifiable, Hashable {
    let path: String
    let size: UInt64
    let modified: Date
    var id: String { path }
    var name: String { (path as NSString).lastPathComponent }
}

/// fts(3)-based scanner. Each top-level subfolder is walked on its own thread.
final class Scanner: @unchecked Sendable {
    private let lock = NSLock()
    private var _files = 0
    private var _bytes: UInt64 = 0
    private var _cancelled = false
    private var _bigFiles: [BigFile] = []
    private var _completed: [Node] = []

    /// Top-level folders whose walk has finished (safe to read while the rest still scans).
    var completed: [Node] {
        lock.lock(); defer { lock.unlock() }
        return _completed
    }

    static let bigFileMin: UInt64 = 25_000_000

    var bigFiles: [BigFile] {
        lock.lock(); defer { lock.unlock() }
        return _bigFiles
    }

    var progress: (files: Int, bytes: UInt64) {
        lock.lock(); defer { lock.unlock() }
        return (_files, _bytes)
    }

    var cancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return _cancelled
    }

    func cancel() {
        lock.lock(); _cancelled = true; lock.unlock()
    }

    private func report(_ files: Int, _ bytes: UInt64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        _files += files
        _bytes += bytes
        return _cancelled
    }

    func scan(path: String) -> Node? {
        let root = Node(name: path == "/" ? "Macintosh HD" : (path as NSString).lastPathComponent, parent: nil)
        root.basePath = path

        let entries = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
        var dirs: [Node] = []
        for e in entries {
            let full = path == "/" ? "/" + e : path + "/" + e
            var st = stat()
            guard lstat(full, &st) == 0 else { continue }
            if (st.st_mode & S_IFMT) == S_IFDIR {
                dirs.append(Node(name: e, parent: root))
            } else {
                let bytes = UInt64(st.st_blocks) * 512
                root.looseSize += bytes
                root.looseFiles += 1
                if bytes >= Self.bigFileMin {
                    _bigFiles.append(BigFile(path: full, size: bytes,
                                             modified: Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec))))
                }
            }
        }
        _ = report(root.looseFiles, root.looseSize)

        DispatchQueue.concurrentPerform(iterations: dirs.count) { i in
            walk(dirs[i], path: dirs[i].path)
            lock.lock(); _completed.append(dirs[i]); lock.unlock()
        }
        if cancelled { return nil }
        root.children = dirs
        root.finalize()
        return root
    }

    private func walk(_ top: Node, path: String) {
        guard let cpath = strdup(path) else { return }
        defer { free(cpath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [cpath, nil]
        guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return }
        defer { fts_close(fts) }

        var stack: [Node] = []
        var pendingFiles = 0
        var pendingBytes: UInt64 = 0
        var big: [BigFile] = []
        defer {
            lock.lock(); _bigFiles += big; lock.unlock()
        }

        func pop(_ ent: UnsafeMutablePointer<FTSENT>) {
            guard let top = stack.last,
                  ent.pointee.fts_pointer == Unmanaged.passUnretained(top).toOpaque() else { return }
            stack.removeLast()
            top.finalize()
        }

        while let ent = fts_read(fts) {
            switch Int32(ent.pointee.fts_info) {
            case FTS_D:
                let node: Node
                if ent.pointee.fts_level == 0 {
                    node = top
                } else {
                    let nameStart = ent.pointee.fts_path + Int(ent.pointee.fts_pathlen - ent.pointee.fts_namelen)
                    node = Node(name: String(cString: nameStart), parent: stack.last)
                    stack.last?.children.append(node)
                }
                ent.pointee.fts_pointer = Unmanaged.passUnretained(node).toOpaque()
                stack.append(node)
            case FTS_DP, FTS_DNR, FTS_ERR:
                pop(ent)
            case FTS_F, FTS_SL, FTS_SLNONE, FTS_DEFAULT:
                if let st = ent.pointee.fts_statp, let cur = stack.last {
                    let bytes = UInt64(max(0, st.pointee.st_blocks)) * 512
                    cur.looseSize += bytes
                    cur.looseFiles += 1
                    if bytes >= Self.bigFileMin && Int32(ent.pointee.fts_info) == FTS_F {
                        big.append(BigFile(path: String(cString: ent.pointee.fts_path), size: bytes,
                                           modified: Date(timeIntervalSince1970: TimeInterval(st.pointee.st_mtimespec.tv_sec))))
                    }
                    pendingFiles += 1
                    pendingBytes += bytes
                    if pendingFiles >= 2000 {
                        if report(pendingFiles, pendingBytes) { return }
                        pendingFiles = 0; pendingBytes = 0
                    }
                }
            default:
                break
            }
        }
        _ = report(pendingFiles, pendingBytes)
    }
}
