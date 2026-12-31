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
    /// Which copy of the app made it. Two can share a folder, and after a restore they give different pages the same name.
    public var writer: String?
}

/// Copies the library to another folder.
///
///     objects/<checksum>      file contents, stored once
///     snapshots/<seconds>.json   written last: without it, there is no backup
public struct BackupEngine: Sendable {
    let source: any Disk, target: any Disk, writer: String?
    public init(library: any Disk, backup: any Disk, writer: String? = nil) { source = library; target = backup; self.writer = writer }

    private func object(_ hash: String) -> String { "objects/\(hash.prefix(2))/\(hash)" }
    private func path(_ s: Int) -> String { "snapshots/\(s).json" }

    /// `full` also checks contents saved by earlier backups. Do that about once a week.
    public func run(now: Date, full: Bool = false) throws -> Snapshot {
        do {
            let old = try snapshots()
            // Page files never change, so what this copy's earlier backup holds under the same name is right.
            var known: [String: Snapshot.File] = [:], others: [String: Snapshot.File] = [:]
            for s in old.good where s.writer == writer { known.merge(s.files) { _, new in new } }
            for s in old.good where s.writer != writer {
                // Pictures, PDFs and recordings have names that no other copy gives to something else.
                known.merge(s.files.filter { $0.key.contains("/files/") }) { old, _ in old }
                // Made before copies had names, so most likely by this one.
                if s.writer == nil { others.merge(s.files) { _, new in new } }
            }
            var here: Set<String> = []
            for a in try target.listIfPresent("objects") { here.formUnion(try target.listIfPresent("objects/\(a)")) }

            var new = Snapshot(date: now), lists: [(String, Data)] = [], mayPrune = true
            new.writer = writer
            var gone: Set<DocumentID> = []
            for name in [LibraryStore.main] {
                guard let d = try source.readIfPresent(name) else { continue }
                lists.append((name, d))
                if let l = try? Coding.decode(Library.self, d) { gone = Set(l.deleted.keys) }
            }
            for name in try source.listIfPresent("Documents") {
                guard let id = DocumentID(name) else { continue }
                let store = DocumentStore(disk: source, id: id)
                for f in try store.recordingFiles() { if let d = try source.readIfPresent(f) { new.files[f] = try keep(d, &here, check: full) } }
                let opened: OpenedDocument
                do { opened = try store.open() } catch StoreError.notFound { new.problems.append("Documents/\(name)"); continue }
                new.titles[id] = opened.manifest.title
                if opened.source != .current { new.problems.append(store.manifestPath); mayPrune = false }
                // The list is taken once. Page files never change after that, so writing can go on.
                lists.append((store.manifestPath, try Coding.file(opened.manifest)))
                var needed = Set(store.files(of: opened.manifest))
                for v in try store.versions() {
                    guard let m = try store.version(v) else {
                        // One that was only just removed, to make room for a newer one, is not a problem.
                        guard try store.versions().contains(v) else { continue }
                        new.problems.append("\(store.folder)/history/\(v).json")
                        continue
                    }
                    lists.append(("\(store.folder)/history/\(v).json", try Coding.file(m)))
                    needed.formUnion(store.files(of: m))
                }
                for f in needed.sorted() {
                    let had = full ? nil : known[f].flatMap { here.contains($0.hash) ? $0 : nil }
                    if let had, f.contains("/files/") { new.files[f] = had; continue }
                    let data: Data?
                    do { data = try source.readIfPresent(f) } catch DiskError.unreadable where had != nil { new.files[f] = had; continue }
                    // A page with its own seal intact is good, even if an iPad set up from another gave it a name used before.
                    if let k = known[f], data.map({ SHA256.text($0) != k.hash && Sealed.open($0) == nil }) ?? true, try contents(k) != nil {
                        // Lost or damaged here, but an earlier backup has the good one. Carry that on.
                        new.problems.append(f)
                        new.files[f] = k
                        continue
                    }
                    let isBad = data.map { Sealed.isSealed($0) ? Sealed.open($0) == nil : f.hasSuffix(".ink") || (f.hasSuffix(".json") && (try? Coding.decode(Page.self, $0)) == nil) } ?? true
                    if isBad, known[f] == nil, let k = others[f], try contents(k) != nil {
                        // Only an older backup, without a name, has a good one.
                        new.problems.append(f)
                        new.files[f] = k
                        continue
                    }
                    // A backup that is not on this iPad now may have the good one. The next one must not take its place.
                    if isBad, old.isAway { throw DiskError.unreadable("An earlier backup is not on this iPad now") }
                    // Damaged before any backup was made. Better than nothing, but say so.
                    if isBad { new.problems.append(f) }
                    guard let data else { continue }
                    new.files[f] = try keep(data, &here, check: full)
                }
            }
            for (name, data) in lists { new.files[name] = try keep(data, &here, check: full) }

            // Always after the last one, even if the clock was moved back. Otherwise the newest backup would count as an old one.
            let stamp = max(Int(now.timeIntervalSince1970), (old.all.last ?? 0) + 1)
            try target.swapIn(try Coding.file(new), at: path(stamp))
            var there: Set<String> = []
            for a in try target.listIfPresent("objects") { there.formUnion(try target.listIfPresent("objects/\(a)")) }
            let lost = new.files.filter { !there.contains($0.value.hash) }
            if !lost.isEmpty {
                let inHand = Dictionary(lists, uniquingKeysWith: { a, _ in a })
                for (f, k) in lost {
                    if let d = try inHand[f] ?? source.readIfPresent(f), SHA256.text(d) == k.hash { try target.swapIn(d, at: object(k.hash)) } else { new.problems.append(f); mayPrune = false }
                }
                try target.swapIn(try Coding.file(new), at: path(stamp))
            }
            // Old backups go only after a new one that has everything they have.
            if mayPrune { try prune(deleted: gone) }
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
    func snapshots() throws -> (good: [Snapshot], all: [Int], isAway: Bool) {
        var isAway = false
        let all = try target.listIfPresent("snapshots").filter { $0.hasSuffix(".json") }.compactMap { Int($0.dropLast(5)) }.sorted()
        let good = try all.compactMap { n -> Snapshot? in
            // One that iCloud took off this iPad counts as one that cannot be understood, so nothing is removed.
            let data: Data
            do { data = try target.read(path(n)) } catch DiskError.unreadable { isAway = true; return nil }
            return try? Coding.decode(Snapshot.self, data)
        }
        return (good, all, isAway)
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

    private func prune(deleted: Set<DocumentID>) throws {
        let (good, all, _) = try snapshots()
        // If one cannot be understood, what it needs is unknown. Remove nothing.
        guard good.count == all.count else { return }
        var keep: Set<Int> = []
        // Each copy of the app keeps its own.
        for own in Dictionary(grouping: zip(all, good), by: { $0.1.writer }).values {
            // By number and by date, because after the clock was wrong the two differ.
            let dates = own.map { Int($0.1.date.timeIntervalSince1970) }, wanted = Self.kept(dates)
            var newest: [Int: Int] = [:]
            for (stamp, date) in zip(own.map(\.0), dates) where wanted.contains(date) { newest[date] = stamp }
            keep.formUnion(Self.kept(own.map(\.0)))
            keep.formUnion(newest.values)
        }
        // The last backup that holds a note stays, or a new, empty library using the same folder would push out all the old notes.
        // Notes deleted on purpose go with their old backups.
        var held: [String?: Set<DocumentID>] = [writer: deleted]
        for (stamp, s) in zip(all, good).reversed() {
            let ids = Set(s.titles.keys)
            if keep.contains(stamp) || !ids.isSubset(of: held[s.writer, default: []]) { keep.insert(stamp); held[s.writer, default: []].formUnion(ids) }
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
        /// Notes that wait, because part of them is not on this device now.
        public var away: Set<DocumentID> = []
        /// Folders and stars, to add with `Library.addMissing`.
        public var library = Library()
    }

    /// Adds documents that are not in the library. It never replaces one that is.
    /// Each document is put together and checked in a waiting folder, then moved in at once.
    public func restore(_ s: Snapshot, only: Set<DocumentID>? = nil) throws -> Restored {
        do {
            var out = Restored()
            // The highest page file number any backup holds, for each document.
            var used: [String: Int] = [:]
            for name in try snapshots().good.flatMap(\.files.keys) where name.contains("/pages/") {
                let parts = name.split(separator: "/")
                if let n = parts.last?.split(separator: ".").first.flatMap({ Int($0) }) { used[String(parts[1]), default: 0] = max(used[String(parts[1])] ?? 0, n) }
            }
            if let f = s.files[LibraryStore.main], let d = try contents(f), let l = try? Coding.decode(Library.self, d) { out.library = l }
            let here = Set(try source.listIfPresent("Documents").compactMap { DocumentID($0) })
            for id in s.titles.keys.sorted(by: { $0.description < $1.description }) where only?.contains(id) ?? true {
                // Files that hold nothing readable at all do not count as having the note. They are moved aside, not removed.
                let isLost = here.contains(id) && { do { _ = try DocumentStore(disk: source, id: id).open(); return false } catch StoreError.notFound { return true } catch { return false } }()
                if here.contains(id), !isLost { out.alreadyHere.insert(id); continue }
                let folder = DocumentStore(disk: source, id: id).folder + "/", waiting = "Restoring/\(id)"
                let files = s.files.filter { $0.key.hasPrefix(folder) }
                try source.remove(waiting)
                var bad: [String] = [], isAway = false
                for (name, f) in files {
                    let found: Data?
                    // It may be there later, such as after a download. Until then the note waits, and the others go on.
                    do { found = try contents(f) } catch DiskError.unreadable { found = nil; isAway = true }
                    guard let d = found else { bad.append(name); continue }
                    try source.writeChecked(d, to: "\(waiting)/\(name.dropFirst(folder.count))")
                }
                let part = DocumentStore.waiting(disk: source, id: id, in: "Restoring")
                func isUseful() throws -> Bool {
                    guard !bad.contains(folder + "manifest.json"), let m = try? part.open().manifest,
                          m.pages.contains(where: { if case .ready = part.load($0) { true } else { false } }) else { return false }
                    // An earlier backup that has the whole note is better, and a note that is here is never replaced.
                    let all = try snapshots()
                    return try !all.isAway && !all.good.contains { o in try o != s && o.titles[id] != nil && o.files.allSatisfy {
                        guard $0.key.hasPrefix(folder) else { return true }
                        do { return try contents($0.value) != nil } catch DiskError.unreadable { return true }
                    } }
                }
                if isAway { out.away.insert(id) } else { out.damaged += bad.sorted() }
                guard try bad.isEmpty || !isAway && isUseful() else {
                    try source.remove(waiting)
                    continue
                }
                // New saves must not reuse a file name that any backup already holds with other contents.
                let list = "\(waiting)/manifest.json"
                if var m = try source.readIfPresent(list).flatMap({ try? Coding.decode(Manifest.self, $0) }) {
                    if let n = used[id.description], n > m.revision { m.revision = n; try source.writeChecked(try Coding.file(m), to: list) }
                }
                if isLost { try source.move(String(folder.dropLast()), to: "Damaged/\(id)-\(UUID().uuidString.prefix(8))") }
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
