import Foundation

/// A small file at the top of every notes folder. It tells one folder from another, wherever it is moved to.
public struct FolderMark: Hashable, Codable, Sendable {
    public static let path = "notes-folder.json"
    public var format = 1, id: UUID
    public init(id: UUID = UUID()) { self.id = id }

    public static func read(_ disk: any Disk) -> FolderMark? { (try? disk.read(path)).flatMap { try? Coding.decode(FolderMark.self, $0) } }
    /// Plain JSON, without a checksum, so that anyone can read it.
    public func write(to disk: any Disk) throws { try disk.swapIn(try Coding.encode(self), at: Self.path) }
}

/// What is in a folder that the person picked.
public enum FolderContents: Hashable, Sendable {
    case empty
    /// A notes library, perhaps from before the app was deleted. Open it. Never copy over it.
    case ours(FolderMark?)
    /// Made by a newer version of the app.
    case newer
    /// A backup, or the inside of a notes folder. Not a place for notes.
    case backup, inside
    case other

    /// Throws if it cannot be read now, because that must not count as empty.
    public static func look(_ disk: any Disk) throws -> FolderContents {
        let names = try disk.list("").filter { ![".DS_Store", ".Trash", ".localized"].contains($0) }
        if names.isEmpty { return .empty }
        if names.contains("objects"), names.contains("snapshots") { return .backup }
        if names.contains(where: { DocumentID($0) != nil }) { return .inside }
        let mark = names.contains(FolderMark.path) ? FolderMark.read(disk) : nil
        for name in [LibraryStore.main, LibraryStore.spare] where names.contains(name) {
            let data = try disk.read(name)
            if let l = try? Coding.decode(Library.self, data) { return l.format > Library.currentFormat ? .newer : .ours(mark) }
            struct Format: Decodable { var format: Int, entries: [JSONValue]? }
            if let f = try? Coding.decode(Format.self, data), f.entries != nil, f.format > Library.currentFormat { return .newer }
        }
        if mark != nil { return .ours(mark) }
        // Both lists are gone, but the notes are there.
        if names.contains("Documents"), let notes = try? disk.list("Documents") {
            for id in notes.compactMap({ DocumentID($0) }) {
                do { _ = try DocumentStore(disk: disk, id: id).open(); return .ours(nil) } catch StoreError.notFound { continue }
            }
        }
        return .other
    }

    /// The list is gone, or names notes of which not one is there. Showing that would look as if they were all deleted.
    public static func isMissingItsNotes(_ disk: any Disk) throws -> Bool {
        let notes = Set(try disk.listIfPresent("Documents").compactMap { DocumentID($0) })
        for name in [LibraryStore.main, LibraryStore.spare] {
            guard let l = try disk.readIfPresent(name).flatMap({ try? Coding.decode(Library.self, $0) }) else { continue }
            return l.entries.values.contains { $0.trashed == nil } && notes.isDisjoint(with: l.entries.keys)
        }
        // Every notes folder has a list from the start, so one without a list has lost it.
        return notes.isEmpty
    }
}

/// Puts the notes of one library into another. Neither side ever loses a note: what only one side changed is brought up to date,
/// and what both changed is kept twice. The library that notes come from is not touched. It can stop at any moment and be run again.
public struct LibraryMerge: Sendable {
    /// What the app's own library and a folder last agreed on. With it, a note that only one side changed is not taken for two.
    public struct Base: Hashable, Codable, Sendable {
        struct Note: Hashable, Codable, Sendable { var mark: String, revision: Int }
        /// The folder's mark.
        public var folder: UUID
        var notes: [DocumentID: Note] = [:]
        /// Checksums of `library.json` on both sides.
        var lists: Set<String> = []
        public init(folder: UUID) { self.folder = folder }
        /// For another folder that got its notes from this one.
        public func passed(to folder: UUID) -> Base { var b = self; b.folder = folder; return b }
    }
    public struct Outcome: Hashable, Sendable {
        /// Notes that were not there before, that were brought up to date, and that both sides had changed.
        public var added = 0, updated = 0, keptBoth = 0
        /// How many the other side already had.
        public var already = 0
        public var base: Base
    }

    let from: any Disk, to: any Disk
    public init(from: any Disk, to: any Disk) { self.from = from; self.to = to }
    static let moving = "Moving", replaced = "Replaced"

    private struct Side { var manifest: Manifest, mark: String, isWhole: Bool }
    /// Nil if the note is not there. The mark covers the list and every file it uses.
    private func side(_ disk: any Disk, _ id: DocumentID) throws -> Side? {
        let s = DocumentStore(disk: disk, id: id)
        let m: Manifest
        do { m = try s.open().manifest } catch StoreError.notFound { return nil }
        var text = SHA256.text(try Coding.encode(m)), whole = true
        for f in s.files(of: m) {
            guard let d = try disk.readIfPresent(f) else { text += "-"; whole = false; continue }
            text += SHA256.text(d)
        }
        for r in m.pages + m.trashed.map(\.page) { if case .ready = s.load(r) {} else { whole = false } }
        return Side(manifest: m, mark: SHA256.text(Data(text.utf8)), isWhole: whole)
    }

    private enum Step { case nothing, add, replace(isOlder: Bool), both }
    private func step(_ s: Side, _ t: Side?, _ base: Base.Note?, wasDeleted: Bool) -> Step {
        guard let t else { return wasDeleted && s.mark == base?.mark ? .nothing : .add }
        if s.mark == t.mark { return .nothing }
        func wins(_ a: Side, over b: Side) -> Bool {
            // The other is as both once were, and this one went on from there, or had a page changed in place.
            b.mark == base?.mark && a.isWhole && a.manifest.revision >= base!.revision
        }
        if wins(t, over: s) { return .nothing }
        if wins(s, over: t) { return .replace(isOlder: true) }
        // The same list, but files are missing or damaged on one side.
        if s.manifest == t.manifest, s.isWhole != t.isWhole { return s.isWhole ? .replace(isOlder: false) : .nothing }
        return .both
    }

    /// `progress` hears how many notes are done, and of how many.
    public func run(base: Base, progress: @Sendable (Int, Int) -> Void = { _, _ in }) throws -> Outcome {
        try putBackReplaced()
        for d in [from, to] where try d.readIfPresent(LibraryStore.main) != nil {
            if try FolderContents.isMissingItsNotes(d) { throw StoreError.unreadable("The notes are not in their folder just now") }
        }
        let source = try LibraryStore(disk: from).open(), target = try LibraryStore(disk: to).open()
        for p in source.problems + target.problems { throw StoreError.unreadable("A note could not be read: \(p.reason)") }
        try to.remove(Self.moving)
        var out = Outcome(base: base), added: Set<DocumentID> = [], copies: [(Manifest, DocumentID)] = [], current: [Manifest] = [], notes = base.notes
        out.already = target.library.entries.count
        // A move that was cut off left notes there before the list knew of them. What is found without a list has no star, folder or trash.
        let listed = try [LibraryStore.main, LibraryStore.spare].compactMap { try to.readIfPresent($0).flatMap { try? Coding.decode(Library.self, $0) } }.first.map { Set($0.entries.keys) } ?? []
        // Whether nothing was changed on this side since the last move. If something was, a note that is here is here on purpose, unless it is in the trash.
        let isOldList = try from.readIfPresent(LibraryStore.main).map { base.lists.contains(SHA256.text($0)) } ?? false
        func mayGo(_ id: DocumentID) -> Bool { target.library.deleted[id] != nil && (isOldList || source.library.entries[id]?.trashed != nil) }
        let ids = source.library.entries.keys.sorted { $0.description < $1.description }
        for (i, id) in ids.enumerated() {
            progress(i, ids.count)
            guard let s = try side(from, id) else { continue }
            let t = try side(to, id), old = base.notes[id]
            // Where both had something else, what they last agreed on stays the same.
            notes[id] = old
            switch step(s, t, old, wasDeleted: mayGo(id) && target.library.entries[id] == nil) {
            case .nothing: if s.mark == t?.mark {
                if !listed.contains(id) { added.insert(id) }
                try keepSound(id, from: from, in: DocumentStore(disk: to, id: id).folder)
                notes[id] = .init(mark: s.mark, revision: s.manifest.revision) }
            case .add:
                try put(id, replacing: nil)
                added.insert(id)
                out.added += 1
                notes[id] = .init(mark: s.mark, revision: s.manifest.revision)
            case .replace(let isOlder):
                try put(id, replacing: isOlder)
                current.append(s.manifest)
                out.updated += 1
                notes[id] = .init(mark: s.mark, revision: s.manifest.revision)
            case .both:
                // Always the same new name for the same contents, so that running again adds nothing.
                let new = Self.name(for: id, s.mark)
                out.keptBoth += 1
                if target.library.entries[new] == nil, target.library.deleted[new] == nil { copies.append((try put(id, as: new, s.manifest), id)) }
            }
        }
        progress(ids.count, ids.count)

        // Folders, stars and the trash. If only one side changed those, that side is right.
        let before = try to.readIfPresent(LibraryStore.main).map(SHA256.text)
        var l = target.library
        if let before, base.lists.contains(before) {
            l = source.library
            let only = Set(target.library.entries.keys).subtracting(l.entries.keys)
            // Folders that were removed on the other side stay away, unless a note that is only here is in one.
            var rest = target.library, used: Set<FolderID> = []
            for id in only {
                var f = rest.entries[id]?.folder
                while let g = f, used.insert(g).inserted { f = rest.folder(g)?.parent }
            }
            for f in rest.folders where !used.contains(f.id) && l.folder(f.id) == nil { rest.removeFolder(f.id, date: Date()) }
            l.addMissing(from: rest, documents: only)
            for id in only where source.library.deleted[id] != nil {
                // Deleted for good on the other side since. The trash is far enough.
                if let t = try side(to, id), t.mark == base.notes[id]?.mark { l.trash(id, date: Date()) }
            }
            for id in source.library.entries.keys where target.library.entries[id] == nil && !added.contains(id) {
                if mayGo(id) { l.forget(id) } else { l.drop(id) }
            }
            // Where the target's own version was kept, its title and dates are the right ones.
            for id in source.library.entries.keys where l.entries[id] != nil && !added.contains(id) {
                if let m = try? DocumentStore(disk: to, id: id).open().manifest { l.update(m) }
            }
        } else {
            for id in added { l.drop(id) }
            l.addMissing(from: source.library, documents: added)
        }
        for m in current { l.update(m) }
        for (m, from) in copies { l.update(m); l.move(m.id, to: source.library.entries[from]?.folder) }
        let store = LibraryStore(disk: to)
        if try to.readIfPresent(LibraryStore.main) == nil || store.open().library != l { try store.save(l) }

        out.base.notes = notes
        out.base.lists = Set([try from.readIfPresent(LibraryStore.main), try to.readIfPresent(LibraryStore.main)].compactMap { $0.map(SHA256.text) })
        return out
    }

    static func name(for id: DocumentID, _ mark: String) -> DocumentID {
        let h = [UInt8](SHA256.hash(Data("\(id) \(mark)".utf8)))
        return DocumentID(UUID(uuid: (h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8], h[9], h[10], h[11], h[12], h[13], h[14], h[15])))
    }

    /// Copies a whole note, versions and all, to a waiting folder, checks every file by its checksum, and only then moves it in.
    /// `replacing` says that there is one in its place: true if it is an older state of the same note, which then goes.
    private func put(_ id: DocumentID, replacing: Bool?) throws {
        let folder = DocumentStore(disk: to, id: id).folder, waiting = "\(Self.moving)/\(id)"
        try copyFiles(id, to: waiting) { _, d in d }
        guard let isOlder = replacing else { return try to.move(waiting, to: folder) }
        try keepSound(id, from: to, in: waiting)
        let aside = "\(Self.replaced)/\(id)-\(UUID().uuidString.prefix(8))"
        try to.move(folder, to: aside)
        try to.move(waiting, to: folder)
        if isOlder { try to.remove(aside) }
    }
    /// Cut off between moving a note aside and moving the newer one in: the older one goes back first.
    /// Otherwise a library with one note would look as if its notes were missing, and could never be moved again.
    private func putBackReplaced() throws {
        guard let l = try to.readIfPresent(LibraryStore.main).flatMap({ try? Coding.decode(Library.self, $0) }) else { return }
        let here = Set(try to.listIfPresent("Documents"))
        for name in try to.listIfPresent(Self.replaced) {
            guard let id = DocumentID(String(name.dropLast(9))), l.entries[id] != nil, !here.contains("\(id)") else { continue }
            try to.move("\(Self.replaced)/\(name)", to: DocumentStore(disk: to, id: id).folder)
            return try putBackReplaced()
        }
    }
    /// Copies sound that is not in the note's list yet. It is taken in when the note is opened.
    private func keepSound(_ id: DocumentID, from disk: any Disk, in folder: String) throws {
        let s = DocumentStore(disk: disk, id: id)
        for f in try s.recordingFiles() {
            let new = folder + f.dropFirst(s.folder.count)
            if try to.readIfPresent(new) == nil { try to.swapIn(try disk.read(f), at: new) }
        }
    }
    /// The same, as a note of its own.
    private func put(_ id: DocumentID, as new: DocumentID, _ m: Manifest) throws -> Manifest {
        let waiting = "\(Self.moving)/\(new)"
        var mine = m
        mine.id = new
        mine.title += " (other version)"
        let main = try Coding.file(mine)
        try copyFiles(id, to: waiting) { name, d in
            guard name == "manifest.json" || name == "manifest.previous.json" || name.hasPrefix("history/") else { return d }
            if name == "manifest.json" { return main }
            guard var old = try? Coding.decode(Manifest.self, d) else { return d }
            old.id = new
            return try Coding.file(old)
        }
        try to.move(waiting, to: DocumentStore(disk: to, id: new).folder)
        return mine
    }
    private func copyFiles(_ id: DocumentID, to waiting: String, _ change: (String, Data) throws -> Data) throws {
        let folder = DocumentStore(disk: from, id: id).folder
        try to.remove(waiting)
        var sums: [(String, String)] = []
        for f in try Self.files(in: folder, on: from) {
            let name = String(f.dropFirst(folder.count + 1)), d = try change(name, try from.read(f))
            try to.write(d, to: "\(waiting)/\(name)")
            sums.append((name, SHA256.text(d)))
        }
        for (name, sum) in sums where SHA256.text(try to.read("\(waiting)/\(name)")) != sum { throw DiskError.failed("\(name) was not copied correctly") }
    }
    /// Every file in a folder and the folders in it.
    static func files(in folder: String, on disk: any Disk) throws -> [String] {
        try disk.list(folder).flatMap { name -> [String] in
            let path = "\(folder)/\(name)"
            if name == ".DS_Store" || name.hasSuffix(".new") { return [] }
            // Only folders have names without a dot, apart from one small mark. Something that is neither will fail when it is read.
            if !name.contains("."), (try? disk.list(path)) != nil { return try files(in: path, on: disk) }
            return [path]
        }
    }
}
