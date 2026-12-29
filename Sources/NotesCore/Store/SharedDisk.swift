#if canImport(Darwin)
import Foundation

/// A folder in Files that other apps, or iCloud, can change at any time. It only writes while the folder is really ours:
/// if it was moved, deleted or is out of reach, nothing is made in its place.
public final class SharedDisk: Disk, @unchecked Sendable {
    private let lock = NSLock()
    private var folder: FolderDisk?
    public init(root: URL? = nil) { folder = root.map(FolderDisk.init) }
    public var isShared: Bool { true }

    /// Nil while the folder cannot be reached.
    public var root: URL? {
        get { lock.withLock { folder?.root } }
        set { lock.withLock { folder = newValue.map(FolderDisk.init) } }
    }
    private func here(_ path: String) throws -> FolderDisk {
        guard let f = lock.withLock({ folder }) else { throw DiskError.unreadable("\(path): the notes folder cannot be reached") }
        return f
    }
    /// The mark is a file that every notes folder has. Without it, this may be another folder, or an empty one with the same name.
    private func ours(_ path: String) throws -> FolderDisk {
        let f = try here(path), mark = f.url(FolderMark.path)
        guard FileManager.default.fileExists(atPath: mark.path) || FileManager.default.fileExists(atPath: Self.waiting(mark).path) else {
            throw DiskError.unreadable("The notes folder is not where it was")
        }
        return f
    }

    /// Where iCloud keeps the name of a file that is not on this device now.
    private static func waiting(_ u: URL) -> URL { u.deletingLastPathComponent().appendingPathComponent(".\(u.lastPathComponent).icloud") }

    public func read(_ path: String) throws -> Data {
        let f = try ours(path), u = f.url(path)
        // Page files never change, so only the lists need to wait for another app to finish writing.
        if Self.changes(path), let d = try? coordinate(reading: u, { try Data(contentsOf: $0) }) { return d }
        do { return try f.read(path) } catch DiskError.missing {
            guard FileManager.default.fileExists(atPath: Self.waiting(u).path) else { throw DiskError.missing(path) }
            // It is in iCloud. Asking for it starts the download.
            try? FileManager.default.startDownloadingUbiquitousItem(at: u)
            if let d = try? coordinate(reading: u, { try Data(contentsOf: $0) }) { return d }
            throw DiskError.unreadable("\(path) is still downloading from iCloud")
        }
    }
    private static func changes(_ path: String) -> Bool { path.hasSuffix("manifest.json") || path == LibraryStore.main }

    public func write(_ data: Data, to path: String) throws { try ours(path).write(data, to: path) }
    public func replace(_ path: String, with temporary: String) throws {
        let f = try ours(path)
        try coordinate(writing: f.url(path), .forReplacing) { _ in try f.replace(path, with: temporary) }
    }
    public func list(_ folder: String) throws -> [String] {
        let names = try ours(folder).list(folder).map { $0.hasPrefix(".") && $0.hasSuffix(".icloud") ? String($0.dropFirst().dropLast(7)) : $0 }
        return Set(names).sorted()
    }
    public func remove(_ path: String) throws {
        let f = try ours(path)
        // Whole notes only. Clearing away old page files is nobody else's business.
        guard path.split(separator: "/").count == 2 else { return try f.remove(path) }
        try coordinate(writing: f.url(path), .forDeleting) { _ in try f.remove(path) }
    }
    public func move(_ folder: String, to new: String) throws {
        let f = try ours(folder)
        try coordinate(writing: f.url(folder), .forMoving) { _ in try f.move(folder, to: new) }
    }

    // MARK: Taking turns with other apps

    /// Another app that hangs must not stop saving for good. After this, it counts as a failure and is tried again.
    private static let patience = 10.0
    private func patiently(_ body: (NSFileCoordinator) -> Void) {
        let c = NSFileCoordinator(), stop = DispatchWorkItem { c.cancel() }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + Self.patience, execute: stop)
        body(c)
        stop.cancel()
    }
    private func coordinate<T>(reading u: URL, _ work: (URL) throws -> T) throws -> T {
        var out: Result<T, Error>?, error: NSError?
        patiently { $0.coordinate(readingItemAt: u, options: .withoutChanges, error: &error) { u in out = Result { try work(u) } } }
        guard let out else { throw DiskError.unreadable("\(u.lastPathComponent): \(error?.localizedDescription ?? "in use by another app")") }
        return try out.get()
    }
    private func coordinate(writing u: URL, _ options: NSFileCoordinator.WritingOptions, _ work: (URL) throws -> Void) throws {
        var out: Result<Void, Error>?, error: NSError?
        patiently { $0.coordinate(writingItemAt: u, options: options, error: &error) { u in out = Result { try work(u) } } }
        guard let out else { throw DiskError.failed("\(u.lastPathComponent): \(error?.localizedDescription ?? "in use by another app")") }
        try out.get()
    }
}
#endif
