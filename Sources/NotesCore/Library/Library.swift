import Foundation

public struct Folder: Hashable, Codable, Sendable, Identifiable {
    public var id = FolderID(), name: String, color: RGBA, parent: FolderID?
    public init(name: String, color: RGBA, parent: FolderID? = nil) { self.name = name; self.color = color; self.parent = parent }
}

/// What the library shows for a document. It can always be made again from the documents.
public struct Entry: Hashable, Codable, Sendable, Identifiable {
    public var id: DocumentID, title: String, cover: Cover, pages: Int, created: Date, modified: Date
    public var folder: FolderID?, isFavorite = false, trashed: Date?
    /// The page that was showing when it was last left.
    public var place: PageID?
    public init(_ m: Manifest, folder: FolderID? = nil) {
        id = m.id; title = m.title; cover = m.cover; pages = m.pages.count; created = m.created; modified = m.modified
        self.folder = folder
    }
}

public enum Shelf: Hashable, Sendable { case all, favorites, unfiled, trash, folder(FolderID) }
public enum SortOrder: String, Codable, Sendable, CaseIterable { case edited, created, name }

public struct Library: Hashable, Codable, Sendable {
    public static let currentFormat = 1
    public var format = Library.currentFormat
    public private(set) var folders: [Folder] = []
    public private(set) var entries: [DocumentID: Entry] = [:]
    /// Notes deleted for good, on purpose. Backups may let go of these, but not of notes that are merely not here.
    public private(set) var deleted: [DocumentID: Date] = [:]
    /// Notes in the list whose files are not here, perhaps not yet. What was known of them comes back with them.
    private(set) var away: [DocumentID: Entry] = [:]
    public init() {}

    private enum Key: String, CodingKey { case format, folders, entries, deleted, away }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        format = try c.decode(Int.self, forKey: .format)
        folders = try c.decode([Folder].self, forKey: .folders)
        entries = Dictionary(try c.decode([Entry].self, forKey: .entries).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        deleted = Dictionary((try c.decodeIfPresent([Gone].self, forKey: .deleted) ?? []).map { ($0.id, $0.date) }, uniquingKeysWith: { a, _ in a })
        away = Dictionary((try c.decodeIfPresent([Entry].self, forKey: .away) ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }
    private struct Gone: Codable { var id: DocumentID, date: Date }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        if !deleted.isEmpty { try c.encode(deleted.map { Gone(id: $0.key, date: $0.value) }.sorted { $0.id.description < $1.id.description }, forKey: .deleted) }
        if !away.isEmpty { try c.encode(away.values.sorted { $0.id.description < $1.id.description }, forKey: .away) }
        try c.encode(format, forKey: .format)
        try c.encode(folders, forKey: .folders)
        try c.encode(entries.values.sorted { $0.id.description < $1.id.description }, forKey: .entries)
    }

    public func documents(on shelf: Shelf, by order: SortOrder = .edited) -> [Entry] {
        entries.values.filter { e in
            switch shelf {
            case .all: e.trashed == nil
            case .favorites: e.trashed == nil && e.isFavorite
            case .unfiled: e.trashed == nil && e.folder == nil
            case .trash: e.trashed != nil
            case .folder(let f): e.trashed == nil && e.folder == f
            }
        }.sorted { a, b in
            switch order {
            case .edited where a.modified != b.modified: a.modified > b.modified
            case .created where a.created != b.created: a.created > b.created
            case .name where a.title != b.title: a.title.localizedStandardCompare(b.title) == .orderedAscending
            default: a.id.description < b.id.description
            }
        }
    }
    public func folder(_ id: FolderID) -> Folder? { folders.first { $0.id == id } }
    public func folders(in parent: FolderID?) -> [Folder] {
        folders.filter { $0.parent == parent }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Adds or refreshes a document, keeping its folder and star.
    public mutating func update(_ m: Manifest) {
        let old = entries[m.id] ?? away[m.id]
        var e = Entry(m, folder: old?.folder.flatMap { folder($0) == nil ? nil : $0 })
        e.isFavorite = old?.isFavorite ?? false
        e.trashed = old?.trashed
        e.place = old?.place
        away[m.id] = nil
        entries[m.id] = e
    }
    public mutating func setPlace(_ d: DocumentID, _ p: PageID) { entries[d]?.place = p }
    public mutating func setFavorite(_ d: DocumentID, _ on: Bool) { entries[d]?.isFavorite = on }
    public mutating func move(_ d: DocumentID, to f: FolderID?) {
        guard f == nil || folder(f!) != nil else { return }
        entries[d]?.folder = f
    }
    public mutating func trash(_ d: DocumentID, date: Date) { entries[d]?.trashed = date }
    /// Goes back to its folder, or to Unfiled if the folder is gone.
    public mutating func putBack(_ d: DocumentID) {
        guard var e = entries[d] else { return }
        e.trashed = nil
        if let f = e.folder, folder(f) == nil { e.folder = nil }
        entries[d] = e
    }
    /// Only forgets the document. The caller removes its files.
    public mutating func forget(_ d: DocumentID) { entries[d] = nil; away[d] = nil; deleted[d] = Date() }
    /// Its files are not there, and nobody asked for that.
    mutating func drop(_ d: DocumentID) { if let e = entries.removeValue(forKey: d) { away[d] = e } }

    public mutating func add(_ f: Folder) {
        guard folder(f.id) == nil else { return }
        var f = f
        if let p = f.parent, folder(p) == nil { f.parent = nil }
        folders.append(f)
    }
    public mutating func renameFolder(_ id: FolderID, _ name: String) { if let i = folders.firstIndex(where: { $0.id == id }) { folders[i].name = name } }
    /// False if it would put a folder inside itself.
    @discardableResult public mutating func moveFolder(_ id: FolderID, into parent: FolderID?) -> Bool {
        guard let i = folders.firstIndex(where: { $0.id == id }), parent == nil || folder(parent!) != nil, !inside(id).contains(where: { $0 == parent }) else { return false }
        folders[i].parent = parent
        return true
    }
    /// Removes a folder and those inside it. Their documents go to the trash.
    public mutating func removeFolder(_ id: FolderID, date: Date) {
        let gone = inside(id)
        for (k, e) in entries where e.trashed == nil && e.folder.map(gone.contains) == true { entries[k]!.trashed = date }
        folders.removeAll { gone.contains($0.id) }
    }
    /// A folder and every folder below it.
    private func inside(_ id: FolderID) -> Set<FolderID> {
        var out: Set<FolderID> = [id], grew = true
        while grew {
            let more = folders.filter { f in f.parent.map(out.contains) == true && !out.contains(f.id) }.map(\.id)
            out.formUnion(more)
            grew = !more.isEmpty
        }
        return out
    }
    /// Adds what a backup's library has and this one does not. Changes nothing already here.
    public mutating func addMissing(from other: Library, documents: Set<DocumentID>) {
        let wanted = other.entries.values.filter { documents.contains($0.id) && entries[$0.id] == nil }
        // Parents first, or a folder would lose its place.
        var parents: Set<FolderID?> = [nil], waiting = other.folders
        while true {
            let ready = waiting.filter { parents.contains($0.parent) }
            if ready.isEmpty { break }
            ready.forEach { add($0); parents.insert($0.id) }
            waiting.removeAll { parents.contains($0.id) }
        }
        for var e in wanted {
            if let f = e.folder, folder(f) == nil { e.folder = nil }
            entries[e.id] = e
            away[e.id] = nil
        }
        for d in documents { deleted[d] = nil }
    }
}

/// Reads and writes `library.json`, and matches it to the documents that are really there.
public struct LibraryStore: Sendable {
    public let disk: any Disk
    public init(disk: any Disk) { self.disk = disk }
    static let main = "library.json", spare = "library.previous.json"

    public struct Problem: Hashable, Sendable { public var document: DocumentID, reason: String }

    /// Documents that cannot be read now are listed as problems. They are never dropped.
    public func open() throws -> (library: Library, problems: [Problem]) {
        var library = Library(), found = false
        do {
            for path in [Self.main, Self.spare] where !found {
                guard let data = try disk.readIfPresent(path), let l = try? Coding.decode(Library.self, data) else { continue }
                guard l.format <= Library.currentFormat else { throw StoreError.readOnly }
                library = l
                found = true
            }
            var problems: [Problem] = []
            let here = Set(try disk.listIfPresent("Documents").compactMap { DocumentID($0) })
            for d in here where library.entries[d] == nil {
                do { library.update(try DocumentStore(disk: disk, id: d).open().manifest) }
                catch StoreError.notFound { continue }
                catch { problems.append(Problem(document: d, reason: "\(error)")) }
            }
            for d in library.entries.keys where !here.contains(d) { library.drop(d) }
            return (library, problems)
        } catch let e as DiskError { throw StoreError.unreadable("\(e)") }
    }

    /// Returns what it wrote. Given back as `last`, that need not be checked again, which takes a while for a big library.
    @discardableResult
    public func save(_ l: Library, last: Data? = nil) throws -> Data {
        if let old = try disk.readIfPresent(Self.main) {
            if old == last { try disk.swapIn(old, at: Self.spare) }
            else if let decoded = try? Coding.decode(Library.self, old) {
                guard decoded.format <= Library.currentFormat else { throw StoreError.readOnly }
                try disk.swapIn(old, at: Self.spare)
            } else { try disk.setAside(old, from: Self.main) }
        }
        let new = try Coding.file(l)
        try disk.swapIn(new, at: Self.main)
        return new
    }
    /// Deletes a document's files for good. Ask first.
    public func delete(_ d: DocumentID) throws { try disk.remove(DocumentStore(disk: disk, id: d).folder) }
}
