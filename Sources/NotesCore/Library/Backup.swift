import Foundation

public enum BackupError: Error, Hashable, Sendable {
    /// Something could not be read. The backup stopped, and older backups were not touched.
    case unreadable(String)
    case failed(String)
}

/// One finished backup: which files, and the checksum of each. Contents are shared between backups.
public struct Snapshot: Hashable, Codable, Sendable {
    public struct File: Hashable, Codable, Sendable { public var hash: String, size: Int }
    public var format = 1
    public var date: Date
    public var files: [String: File] = [:]
    public var titles: [DocumentID: String] = [:]
    /// Files that were already lost or damaged in the library.
    public var problems: [String] = []
}

/// Copies the library to another folder.
///
///     objects/<checksum>      file contents, stored once
///     snapshots/<seconds>.json   written last: without it, there is no backup
public struct BackupEngine: Sendable {
    let source: any Disk, target: any Disk
    public init(library: any Disk, backup: any Disk) { source = library; target = backup }

    private func object(_ hash: String) -> String { "objects/\(hash.prefix(2))/\(hash)" }
    private func path(_ s: Int) -> String { "snapshots/\(s).json" }

    /// `full` also checks contents saved by earlier backups. Do that about once a week.
    public func run(now: Date, full: Bool = false) throws -> Snapshot {
        do {
            let old = try snapshots()
            let known = full ? [:] : (old.good.last?.files ?? [:])
            var here: Set<String> = []
            for a in try target.listIfPresent("objects") { here.formUnion(try target.listIfPresent("objects/\(a)")) }

            var new = Snapshot(date: now), lists: [(String, Data)] = []
            for name in [LibraryStore.main] { if let d = try source.readIfPresent(name) { lists.append((name, d)) } }
            for name in try source.listIfPresent("Documents") {
                guard let id = DocumentID(name) else { continue }
                let store = DocumentStore(disk: source, id: id)
                let opened: OpenedDocument
                do { opened = try store.open() } catch StoreError.notFound { new.problems.append("Documents/\(name)"); continue }
                new.titles[id] = opened.manifest.title
                if opened.source != .current { new.problems.append(store.manifestPath) }
                // The list is taken once. Page files never change after that, so writing can go on.
                lists.append((store.manifestPath, try Coding.file(opened.manifest)))
                var needed = Set(store.files(of: opened.manifest))
                for v in try store.versions() {
                    guard let m = try store.version(v) else { new.problems.append("\(store.folder)/history/\(v).json"); continue }
                    lists.append(("\(store.folder)/history/\(v).json", try Coding.file(m)))
                    needed.formUnion(store.files(of: m))
                }
                for f in needed.sorted() {
                    if let k = known[f], here.contains(k.hash) { new.files[f] = k; continue }
                    guard let data = try source.readIfPresent(f) else { new.problems.append(f); continue }
                    new.files[f] = try keep(data, &here, check: full)
                }
            }
            for (name, data) in lists { new.files[name] = try keep(data, &here, check: full) }

            // Always after the last one, even if the clock was moved back. Otherwise the newest backup would count as an old one.
            let stamp = max(Int(now.timeIntervalSince1970), (old.all.last ?? 0) + 1)
            try target.swapIn(try Coding.file(new), at: path(stamp))
            // Old backups go only after a new one that has everything.
            if new.problems.isEmpty { try prune() }
            return new
        } catch let e as DiskError {
            if case .failed(let why) = e { throw BackupError.failed(why) }
            throw BackupError.unreadable("\(e)")
        } catch let e as StoreError { throw BackupError.unreadable("\(e)") }
    }

    private func keep(_ data: Data, _ here: inout Set<String>, check: Bool) throws -> Snapshot.File {
        let hash = SHA256.text(data)
        if !here.contains(hash) || (check && (try? target.read(object(hash))) != data) {
            try target.swapIn(data, at: object(hash))
            here.insert(hash)
        }
        return Snapshot.File(hash: hash, size: data.count)
    }

    /// Finished backups, oldest first. `all` also counts any that cannot be understood.
    func snapshots() throws -> (good: [Snapshot], all: [Int]) {
        let all = try target.listIfPresent("snapshots").filter { $0.hasSuffix(".json") }.compactMap { Int($0.dropLast(5)) }.sorted()
        let good = try all.compactMap { n in
            let data = try target.read(path(n))
            return try? Coding.decode(Snapshot.self, data)
        }
        return (good, all)
    }
    public func list() throws -> [Snapshot] {
        do { return try snapshots().good } catch { throw BackupError.unreadable("\(error)") }
    }

    /// The dates to keep: the newest of each of the last 7 days and 4 weeks that have backups.
    static func kept(_ stamps: [Int]) -> Set<Int> {
        var days: [Int: Int] = [:], weeks: [Int: Int] = [:]
        for s in stamps.sorted() { days[s / 86_400] = s; weeks[s / 604_800] = s }
        func newest(_ d: [Int: Int], _ n: Int) -> [Int] { d.keys.sorted().suffix(n).map { d[$0]! } }
        return Set(newest(days, 7) + newest(weeks, 4))
    }

    private func prune() throws {
        let (good, all) = try snapshots()
        // If one cannot be understood, what it needs is unknown. Remove nothing.
        guard good.count == all.count else { return }
        // By number and by date, because after the clock was wrong the two differ.
        let dates = good.map { Int($0.date.timeIntervalSince1970) }, wanted = Self.kept(dates)
        var newest: [Int: Int] = [:]
        for (stamp, date) in zip(all, dates) where wanted.contains(date) { newest[date] = stamp }
        var keep = Self.kept(all).union(newest.values)
        // The last backup that holds a note stays, or a new, empty library using the same folder would push out all the old notes.
        var held: Set<DocumentID> = []
        for (stamp, s) in zip(all, good).reversed() {
            let ids = Set(s.titles.keys)
            if keep.contains(stamp) || !ids.isSubset(of: held) { keep.insert(stamp); held.formUnion(ids) }
        }
        var needed: Set<String> = []
        for (stamp, s) in zip(all, good) {
            if keep.contains(stamp) { needed.formUnion(s.files.values.map(\.hash)) } else { try target.remove(path(stamp)) }
        }
        for a in try target.listIfPresent("objects") {
            for h in try target.listIfPresent("objects/\(a)") where !needed.contains(String(h.prefix(64))) { try target.remove("objects/\(a)/\(h)") }
        }
    }

    private func contents(_ f: Snapshot.File) throws -> Data? {
        guard let d = try target.readIfPresent(object(f.hash)), d.count == f.size, SHA256.text(d) == f.hash else { return nil }
        return d
    }
    /// Files in a backup that are missing or damaged. Empty means it is whole.
    public func check(_ s: Snapshot) throws -> [String] {
        do { return try s.files.filter { try contents($0.value) == nil }.map(\.key).sorted() } catch { throw BackupError.unreadable("\(error)") }
    }

    public struct Restored: Hashable, Sendable {
        public var added: Set<DocumentID> = [], alreadyHere: Set<DocumentID> = []
        /// Damaged files. Their documents were not added.
        public var damaged: [String] = []
        /// Folders and stars, to add with `Library.addMissing`.
        public var library = Library()
    }

    /// Adds documents that are not in the library. It never replaces one that is.
    /// Each document is put together and checked in a waiting folder, then moved in at once.
    public func restore(_ s: Snapshot, only: Set<DocumentID>? = nil) throws -> Restored {
        do {
            var out = Restored()
            let every = try snapshots().good
            if let f = s.files[LibraryStore.main], let d = try contents(f), let l = try? Coding.decode(Library.self, d) { out.library = l }
            let here = Set(try source.listIfPresent("Documents").compactMap { DocumentID($0) })
            for id in s.titles.keys.sorted(by: { $0.description < $1.description }) where only?.contains(id) ?? true {
                if here.contains(id) { out.alreadyHere.insert(id); continue }
                let folder = DocumentStore(disk: source, id: id).folder + "/", waiting = "Restoring/\(id)"
                let files = s.files.filter { $0.key.hasPrefix(folder) }
                try source.remove(waiting)
                var bad: [String] = []
                for (name, f) in files {
                    guard let d = try contents(f) else { bad.append(name); continue }
                    try source.writeChecked(d, to: "\(waiting)/\(name.dropFirst(folder.count))")
                }
                guard bad.isEmpty else {
                    try source.remove(waiting)
                    out.damaged += bad.sorted()
                    continue
                }
                // New saves must not reuse a file name that any backup already holds with other contents.
                let list = "\(waiting)/manifest.json"
                if var m = try source.readIfPresent(list).flatMap({ try? Coding.decode(Manifest.self, $0) }) {
                    let used = every.flatMap(\.files.keys).filter { $0.hasPrefix(folder + "pages/") }
                        .compactMap { $0.split(separator: "/").last?.split(separator: ".").first.flatMap { Int($0) } }.max() ?? 0
                    if used > m.revision { m.revision = used; try source.writeChecked(try Coding.file(m), to: list) }
                }
                try source.move(waiting, to: String(folder.dropLast()))
                out.added.insert(id)
            }
            return out
        } catch let e as DiskError {
            if case .failed(let why) = e { throw BackupError.failed(why) }
            throw BackupError.unreadable("\(e)")
        }
    }
}
