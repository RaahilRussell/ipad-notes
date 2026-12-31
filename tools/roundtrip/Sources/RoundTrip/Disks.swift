import Foundation
import NotesCore

struct PowerCut: Error {}

/// Storage in memory, so that thousands of sessions take seconds.
final class MemoryDrive: Disk, @unchecked Sendable {
    private let lock = NSLock()
    private var files: [String: Data] = [:]
    /// Paths by folder, or every look into a folder would go through all files.
    private var inside: [String: Set<String>] = [:]

    private static func split(_ p: String) -> (String, String) {
        guard let i = p.lastIndex(of: "/") else { return ("", p) }
        return (String(p[..<i]), String(p[p.index(after: i)...]))
    }
    private func add(_ p: String) {
        var p = p
        while true {
            let (f, n) = Self.split(p)
            if !inside[f, default: []].insert(n).inserted || f.isEmpty { return }
            p = f
        }
    }
    private func drop(_ p: String) {
        let (f, n) = Self.split(p)
        inside[f]?.remove(n)
        if inside[f]?.isEmpty == true { inside[f] = nil; if !f.isEmpty { drop(f) } }
    }
    private func all(_ p: String) -> [String] { files[p] != nil ? [p] : (inside[p] ?? []).flatMap { all(p + "/" + $0) } }

    func copy() -> MemoryDrive {
        let d = MemoryDrive()
        lock.withLock { d.files = files; d.inside = inside }
        return d
    }
    func read(_ path: String) throws -> Data {
        try lock.withLock { guard let d = files[path] else { throw DiskError.missing(path) }; return d }
    }
    func write(_ data: Data, to path: String) throws { lock.withLock { files[path] = data; add(path) } }
    func replace(_ path: String, with temporary: String) throws {
        try lock.withLock {
            guard let d = files.removeValue(forKey: temporary) else { throw DiskError.missing(temporary) }
            files[path] = d
            add(path)
            drop(temporary)
        }
    }
    func list(_ folder: String) throws -> [String] {
        try lock.withLock {
            guard let n = inside[folder] else { if folder.isEmpty { return [] }; throw DiskError.missing(folder) }
            return n.sorted()
        }
    }
    func remove(_ path: String) throws { lock.withLock { for f in all(path) { files[f] = nil; drop(f) } } }
    func move(_ folder: String, to new: String) throws {
        try lock.withLock {
            guard inside[new] == nil, files[new] == nil else { throw DiskError.failed("in the way") }
            for f in all(folder) {
                let d = files.removeValue(forKey: f)!
                drop(f)
                let to = new + f.dropFirst(folder.count)
                files[to] = d
                add(to)
            }
        }
    }
}

/// The storage as one start of the app sees it. When that app ends, its disk ends too, so nothing it still wanted to write arrives.
final class Plug: Disk, @unchecked Sendable {
    let drive: any Disk, isShared: Bool
    private let lock = NSLock()
    private var left: Int?, isDead = false
    init(_ d: any Disk, isShared s: Bool = false) { drive = d; isShared = s }

    /// The power goes during the n-th change from now.
    func cut(after n: Int) { lock.withLock { left = n } }
    func pull() { lock.withLock { isDead = true } }
    /// Does something while the app cannot write, such as copying all files as they are at one moment.
    func still<T>(_ body: () throws -> T) rethrows -> T { try lock.withLock(body) }
    var isOut: Bool { lock.withLock { isDead } }

    /// True if this very change is the one that is cut off.
    private func change() throws -> Bool {
        if isDead { throw PowerCut() }
        guard let n = left else { return false }
        left = n - 1
        if n == 0 { isDead = true }
        return n == 0
    }
    func read(_ path: String) throws -> Data { try lock.withLock { if isDead { throw PowerCut() }; return try drive.read(path) } }
    func list(_ folder: String) throws -> [String] { try lock.withLock { if isDead { throw PowerCut() }; return try drive.list(folder) } }
    func write(_ data: Data, to path: String) throws {
        try lock.withLock {
            if try change() { try drive.write(Data(data.prefix(data.count / 2)), to: path); throw PowerCut() }
            try drive.write(data, to: path)
        }
    }
    func replace(_ path: String, with temporary: String) throws { try lock.withLock { if try change() { throw PowerCut() }; try drive.replace(path, with: temporary) } }
    func remove(_ path: String) throws { try lock.withLock { if try change() { throw PowerCut() }; try drive.remove(path) } }
    func move(_ folder: String, to new: String) throws { try lock.withLock { if try change() { throw PowerCut() }; try drive.move(folder, to: new) } }
}
