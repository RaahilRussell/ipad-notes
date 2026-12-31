import Foundation

public enum DiskError: Error, Hashable, Sendable {
    /// Certainly not there.
    case missing(String)
    /// It may be there, but cannot be read now. Never treat this as empty.
    case unreadable(String)
    case failed(String)
}

/// Paths use "/" and start at the disk's root.
public protocol Disk: Sendable {
    func read(_ path: String) throws -> Data
    /// Writes a file and flushes it to storage, making folders as needed.
    func write(_ data: Data, to path: String) throws
    /// Puts `temporary` in the place of `path` in one step.
    func replace(_ path: String, with temporary: String) throws
    /// Names directly inside a folder. A folder that is not there throws `.missing`.
    func list(_ folder: String) throws -> [String]
    /// Removes a file, or a folder with everything in it. Missing is fine.
    func remove(_ path: String) throws
    /// Moves a folder to a place where nothing is yet.
    func move(_ folder: String, to new: String) throws
    /// Other apps can change its files too, so look before saving over anything.
    var isShared: Bool { get }
}

extension Disk {
    public var isShared: Bool { false }
    /// Nil only if the file is certainly not there.
    func readIfPresent(_ path: String) throws -> Data? {
        do { return try read(path) } catch DiskError.missing { return nil }
    }
    func listIfPresent(_ folder: String) throws -> [String] {
        do { return try list(folder) } catch DiskError.missing { return [] }
    }
    /// Writes, then reads back to be sure.
    func writeChecked(_ data: Data, to path: String) throws {
        try write(data, to: path)
        guard try read(path) == data else { throw DiskError.failed("\(path) did not save correctly") }
    }
    /// Keeps a copy of a damaged file beside it, because the next save takes its place.
    func setAside(_ data: Data, from path: String) throws {
        guard !data.isEmpty else { return }
        let copy = path.replacingOccurrences(of: ".json", with: ".damaged-\(SHA256.text(data).prefix(8)).json")
        if try readIfPresent(copy) != data { try swapIn(data, at: copy) }
    }
    /// Swaps in new contents. A stop at any moment leaves the old file or the new one.
    func swapIn(_ data: Data, at path: String) throws {
        let temporary = path + ".new"
        try writeChecked(data, to: temporary)
        try replace(path, with: temporary)
    }
}

/// A real folder.
public struct FolderDisk: Disk {
    public let root: URL
    public init(root: URL) { self.root = root }
    public func url(_ path: String) -> URL { path.isEmpty ? root : root.appendingPathComponent(path) }

    public func read(_ path: String) throws -> Data {
        do { return try Data(contentsOf: url(path)) } catch {
            guard !path.isEmpty, FileManager.default.fileExists(atPath: Self.waiting(url(path)).path) else { throw reason(error, path) }
            #if canImport(Darwin)
            try? FileManager.default.startDownloadingUbiquitousItem(at: url(path))
            #endif
            throw DiskError.unreadable("\(path) is still downloading from iCloud")
        }
    }
    /// Where iCloud keeps the name of a file that is not on this device now.
    static func waiting(_ u: URL) -> URL { u.deletingLastPathComponent().appendingPathComponent(".\(u.lastPathComponent).icloud") }
    private static func plain(_ n: String) -> String { n.hasPrefix(".") && n.hasSuffix(".icloud") ? String(n.dropFirst().dropLast(7)) : n }

    public func write(_ data: Data, to path: String) throws {
        let u = url(path)
        do {
            try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: u)
            let h = try FileHandle(forUpdating: u)
            defer { try? h.close() }
            try h.synchronize()
        } catch { throw DiskError.failed("\(path): \(error.localizedDescription)") }
    }

    public func replace(_ path: String, with temporary: String) throws {
        #if os(Windows)
        // Only used by tests on Windows, where Foundation has no safe replace.
        try write(try read(temporary), to: path)
        try remove(temporary)
        #else
        guard rename(url(temporary).path, url(path).path) == 0 else { throw DiskError.failed("Could not replace \(path)") }
        // The folder too, or a power cut could still bring the old name back.
        let folder = open(url(path).deletingLastPathComponent().path, O_RDONLY)
        if folder >= 0 { fsync(folder); close(folder) }
        #endif
    }

    public func list(_ folder: String) throws -> [String] {
        do { return try FileManager.default.contentsOfDirectory(atPath: url(folder).path).map(Self.plain).sorted() } catch { throw reason(error, folder) }
    }

    public func remove(_ path: String) throws {
        if !path.isEmpty { try? FileManager.default.removeItem(at: Self.waiting(url(path))) }
        do { try FileManager.default.removeItem(at: url(path)) } catch {
            if case .missing = reason(error, path) { return }
            throw DiskError.failed("\(path): \(error.localizedDescription)")
        }
    }

    public func move(_ folder: String, to new: String) throws {
        do {
            try FileManager.default.createDirectory(at: url(new).deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: url(folder), to: url(new))
        } catch { throw DiskError.failed("\(folder): \(error.localizedDescription)") }
    }

    /// "Missing" needs proof: the system must say so, and the root must be reachable.
    private func reason(_ error: Error, _ path: String) -> DiskError {
        let e = error as NSError
        let under = e.userInfo[NSUnderlyingErrorKey] as? NSError
        let gone = (e.domain == NSCocoaErrorDomain && (e.code == CocoaError.fileReadNoSuchFile.rawValue || e.code == CocoaError.fileNoSuchFile.rawValue))
            || (under?.domain == NSPOSIXErrorDomain && under?.code == 2)
        if gone, path.isEmpty || FileManager.default.fileExists(atPath: root.path) { return .missing(path) }
        return .unreadable("\(path): \(error.localizedDescription)")
    }
}
