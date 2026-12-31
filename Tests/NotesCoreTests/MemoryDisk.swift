import Foundation
@testable import NotesCore

struct PowerCut: Error {}

/// A disk in memory that can lose power, or refuse to read, when told to.
final class MemoryDisk: Disk, @unchecked Sendable {
    private let lock = NSRecursiveLock()
    private var stored: [String: Data] = [:]
    var files: [String: Data] {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
    var unreadable: Set<String> = []
    /// Power goes off during this many-th change from now.
    var cutAfter: Int?
    var failWrites = false
    /// Like a folder that other apps can change.
    var isShared = false
    private(set) var changes = 0

    init(_ files: [String: Data] = [:]) { self.files = files }

    private func change() throws -> Bool {
        changes += 1
        if failWrites { throw DiskError.failed("full") }
        guard let n = cutAfter else { return false }
        if n < 0 { throw PowerCut() }
        cutAfter = n - 1
        return n == 0
    }
    func read(_ path: String) throws -> Data {
        lock.lock(); defer { lock.unlock() }
        if let n = cutAfter, n < 0 { throw PowerCut() }
        if unreadable.contains(path) { throw DiskError.unreadable(path) }
        guard let d = files[path] else { throw DiskError.missing(path) }
        return d
    }
    /// Holds the next write to a path containing this text until `letGo` is called.
    private var holdText: String?
    private var holding = false
    private let gate = DispatchSemaphore(value: 0)
    var isHolding: Bool { lock.withLock { holding } }
    func hold(writesTo text: String) { lock.withLock { holdText = text } }
    func letGo() { gate.signal() }
    private func waitIfHeld(_ path: String) {
        let stop = lock.withLock {
            guard let t = holdText, path.contains(t) else { return false }
            holdText = nil
            holding = true
            return true
        }
        if stop { gate.wait(); lock.withLock { holding = false } }
    }
    func write(_ data: Data, to path: String) throws {
        waitIfHeld(path)
        lock.lock(); defer { lock.unlock() }
        if try change() {
            files[path] = data.prefix(data.count / 2)      // a half-written file
            throw PowerCut()
        }
        files[path] = data
    }
    func replace(_ path: String, with temporary: String) throws {
        lock.lock(); defer { lock.unlock() }
        if try change() { throw PowerCut() }
        guard let d = files.removeValue(forKey: temporary) else { throw DiskError.missing(temporary) }
        files[path] = d
    }
    func list(_ folder: String) throws -> [String] {
        lock.lock(); defer { lock.unlock() }
        if unreadable.contains(folder) { throw DiskError.unreadable(folder) }
        let start = folder.isEmpty ? "" : folder + "/"
        let names = Set(files.keys.filter { $0.hasPrefix(start) }.map { String($0.dropFirst(start.count).split(separator: "/")[0]) })
        if names.isEmpty, !folder.isEmpty { throw DiskError.missing(folder) }
        return names.sorted()
    }
    func remove(_ path: String) throws {
        lock.lock(); defer { lock.unlock() }
        if try change() { throw PowerCut() }
        files = files.filter { $0.key != path && !$0.key.hasPrefix(path + "/") }
    }
    func move(_ folder: String, to new: String) throws {
        lock.lock(); defer { lock.unlock() }
        if try change() { throw PowerCut() }
        guard !files.keys.contains(where: { $0.hasPrefix(new + "/") }) else { throw DiskError.failed("in the way") }
        for (k, v) in files where k.hasPrefix(folder + "/") {
            files[k] = nil
            files[new + k.dropFirst(folder.count)] = v
        }
    }
}
