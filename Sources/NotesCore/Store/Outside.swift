import Foundation

/// Checksums of a note's files, as last read or written here. Anything else on disk came from another app.
struct Seen: Sendable {
    /// Nil means not known, so nothing is compared.
    var list: String?
    var files: [String: String] = [:]
    func after(_ m: Manifest, changed: Set<PageID>, in store: DocumentStore) -> Seen {
        var s = self
        s.list = store.mark(of: m)
        for r in m.pages + m.trashed.map(\.page) where changed.contains(r.id) { s.files.merge(store.marks(r)) { _, new in new } }
        return s
    }
}

extension DocumentStore {
    /// Nil if the list is not there or cannot be read now.
    func listMark() -> String? { (try? disk.read(manifestPath)).map(SHA256.text) }
    func mark(of m: Manifest) -> String? { (try? Coding.file(m)).map(SHA256.text) }
    /// Checksums of the page and ink files that make up a page.
    func marks(_ r: PageRef) -> [String: String] {
        var m = Manifest(title: "", date: Date(timeIntervalSince1970: 0))
        m.pages = [r]
        return files(of: m).reduce(into: [:]) { out, f in out[f] = (try? disk.read(f)).map(SHA256.text) }
    }
    /// A new list or new contents of a page, whole and readable. A half-written file does not count: what is on screen is better.
    func hasGoodChange(since seen: Seen, pages: [PageRef]) -> Bool {
        if let was = seen.list, let now = listMark(), now != was { return (try? open())?.source == .current }
        return pages.contains { r in
            guard marks(r).contains(where: { seen.files[$0.key] != nil && seen.files[$0.key] != $0.value }), case .ready = load(r) else { return false }
            return true
        }
    }

    /// Before a save. If another app changed the note since it was read here, its version becomes a note of its own, and `list` is moved on so
    /// that the save writes over none of its files. Returns the new note. Throws, so that nothing is saved yet, if that cannot be done now.
    func keepOutside(_ seen: Seen, saving pages: Set<PageID>, _ list: inout Manifest) throws -> Manifest? {
        guard disk.isShared, let was = seen.list, let data = try disk.readIfPresent(manifestPath) else { return nil }
        let refs = (list.pages + list.trashed.map(\.page)).filter { pages.contains($0.id) }
        let same = SHA256.text(data) == was && !refs.contains { r in marks(r).contains { f in seen.files[f.key].map { $0 != f.value } ?? false } }
        if same { return nil }
        list = try pastEverySavedFile(list)
        // Half written, or not ours at all. Saving keeps the damaged file beside the new one.
        let theirs: OpenedDocument
        do { theirs = try open() } catch StoreError.notFound { return nil }
        guard theirs.source == .current else { return nil }
        guard !theirs.isReadOnly else { throw StoreError.readOnly }
        // Always the same name for the same contents, so that trying again does not make another.
        let sums = files(of: theirs.manifest).filter { !$0.contains("/files/") }.map { (try? disk.read($0)).map(SHA256.text) ?? "-" }
        let new = LibraryMerge.name(for: id, SHA256.text(data) + sums.joined())
        if let there = try? DocumentStore(disk: disk, id: new).open() { return there.manifest }
        return try copy(theirs.manifest, to: new, title: theirs.manifest.title + " (changed outside)")
    }

    /// Copies the note as it is now into a new one. Files that are gone or damaged are left out, as they are in the note itself.
    func copy(_ m: Manifest, to id: DocumentID, title: String) throws -> Manifest {
        let making = DocumentStore.waiting(disk: disk, id: id)
        do {
            try disk.remove(making.folder)
            for (from, to) in zip(files(of: m), making.files(of: m)) {
                if let d = try disk.readIfPresent(from) { try disk.writeChecked(d, to: to) }
            }
            var new = m
            new.id = id
            new.title = title
            try disk.writeChecked(try Coding.file(new), to: making.manifestPath)
            _ = try making.moveIn()
            return new
        } catch { try? disk.remove(making.folder); throw error }
    }
}
