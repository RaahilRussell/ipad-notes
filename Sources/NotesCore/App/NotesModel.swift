import Foundation
import Observation

public enum BackupState: Hashable, Sendable { case idle, running, failed(String) }

/// The whole app without its screens: library, open tabs, search and backup.
@MainActor @Observable
public final class NotesModel<Drawing> {
    public typealias Session = DocumentSession<Drawing>

    public private(set) var library = Library()
    public private(set) var problems: [LibraryStore.Problem] = []
    public private(set) var isReady = false
    /// Shown until dismissed. Plain words.
    public var notice: String?
    public private(set) var tabs: [DocumentID] = []
    /// The document on screen. Nil means the library.
    public private(set) var current: DocumentID?
    public private(set) var sessions: [DocumentID: Session] = [:]
    public private(set) var backupState = BackupState.idle
    public private(set) var lastBackup: Date?

    @ObservationIgnored private let disk: any Disk
    @ObservationIgnored private let libraryStore: LibraryStore
    @ObservationIgnored private let codec: InkCodec<Drawing>
    @ObservationIgnored private let worker = DiskWorker()
    @ObservationIgnored private let indexer = DiskWorker()
    @ObservationIgnored private var index = SearchIndex()
    @ObservationIgnored private var indexing: Task<Void, Never>?
    @ObservationIgnored private var waiting: Set<DocumentID> = []
    /// Text of one PDF page, given the file's path in the library.
    @ObservationIgnored private let pdfText: @Sendable (_ path: String, _ page: Int) -> String?
    @ObservationIgnored public var indexDelay = 4.0
    private static var indexPath: String { "search.json" }

    public init(disk: any Disk, codec: InkCodec<Drawing>, pdfText: @escaping @Sendable (String, Int) -> String? = { _, _ in nil }) {
        self.disk = disk
        self.codec = codec
        self.pdfText = pdfText
        libraryStore = LibraryStore(disk: disk)
    }

    public var session: Session? { current.flatMap { sessions[$0] } }

    // MARK: Start

    public func start() async {
        let store = libraryStore, disk = disk
        do {
            let (l, p) = try await worker.run { try store.open() }
            library = l
            problems = p
            isReady = true
            if !p.isEmpty { notice = "\(p.count) document\(p.count == 1 ? "" : "s") could not be read just now. Nothing was changed." }
        } catch {
            // Showing an empty library here could look like lost notes.
            notice = "Your library could not be read. Nothing was changed. Try again."
            return
        }
        let path = Self.indexPath
        if let i = try? await indexer.run({ try Coding.decode(SearchIndex.self, try disk.read(path)) }) { index = i }
        waiting = Set(library.entries.keys)
        startIndexing(after: 1)
    }

    private func saveLibrary() {
        guard isReady else { return }
        let l = library, store = libraryStore
        Task {
            do { try await worker.run { try store.save(l) } }
            catch { notice = "Folders and stars could not be saved. Your notes are not affected." }
        }
    }
    public func changeLibrary(_ body: (inout Library) -> Void) {
        // On a copy, so that `body` may also read the library.
        var l = library
        body(&l)
        library = l
        saveLibrary()
    }

    // MARK: Documents

    /// Makes a document and opens it. Imported pages come with their file.
    @discardableResult
    public func create(title: String, paper: Paper = Paper(), size: PageSize = .letter, cover: Cover = Cover(), folder: FolderID? = nil,
                       pages: [Page]? = nil, files: [(ref: FileRef, data: Data)] = [], quick: Bool = false) async -> Session? {
        guard isReady else { return nil }
        var m = Manifest(title: title, date: Date())
        m.cover = cover
        m.size = size
        m.paper = paper
        m.files = files.map(\.ref)
        let list = pages?.isEmpty == false ? pages! : [Page(size: size, paper: paper)]
        m.pages = list.map { PageRef(id: $0.id) }
        let store = DocumentStore(disk: disk, id: m.id), first = m
        let changed = Dictionary(list.map { ($0.id, PageContent(page: $0)) }, uniquingKeysWith: { a, _ in a })
        do {
            m = try await worker.run {
                for f in files { try store.disk.writeChecked(f.data, to: store.filePath(f.ref)) }
                return try store.save(first, changed: changed, inkChanged: [], now: Date())
            }
        } catch {
            notice = "The document could not be made: \(error)"
            return nil
        }
        changeLibrary { $0.update(m); $0.move(m.id, to: folder) }
        let s = add(OpenedDocument(manifest: m, source: .current, isReadOnly: false), store)
        s.isQuickNote = quick
        queueIndex(m.id)
        await s.show(m.pages[0].id)
        return s
    }

    @discardableResult
    public func open(_ id: DocumentID, page: PageID? = nil) async -> Session? {
        if sessions[id] == nil {
            let store = DocumentStore(disk: disk, id: id), mayClean = backupState != .running
            do {
                let o = try await worker.run {
                    let o = try store.open()
                    // Leftovers of old saves go now, when no undo step can need them.
                    if mayClean, o.source == .current, !o.isReadOnly { _ = try? store.cleanUp() }
                    return o
                }
                if sessions[id] == nil { _ = add(o, store) }
                switch o.source {
                case .current: break
                case .previous, .history: notice = "The newest copy of this document was damaged, so the one before it was opened."
                case .rebuilt: notice = "This document's page list was lost. Its pages were found, but may be out of order."
                }
                if o.isReadOnly { notice = "This document was made by a newer version of the app, so it is read only." }
            } catch {
                notice = "This document could not be opened. Nothing was changed. \(error)"
                return nil
            }
        }
        let s = sessions[id]!
        if !tabs.contains(id) { tabs.append(id) }
        current = id
        await s.show(page.flatMap { s.editor.order.contains($0) ? $0 : nil } ?? s.current)
        return s
    }

    private func add(_ o: OpenedDocument, _ store: DocumentStore) -> Session {
        let s = Session(o, store: store, worker: worker, codec: codec), id = o.manifest.id
        s.onSave = { [weak self] m in
            guard let self else { return }
            self.changeLibrary { $0.update(m) }
            self.queueIndex(id)
        }
        sessions[id] = s
        if !tabs.contains(id) { tabs.append(id) }
        current = id
        return s
    }

    /// Back to the library. Tabs stay open.
    public func goHome() async {
        guard let s = session else { return }
        current = nil
        if s.isQuickNote, s.editor.isUntouched { await close(s.id) } else { await s.save() }
    }
    /// Keeps the tab if its changes cannot be saved.
    @discardableResult public func close(_ id: DocumentID) async -> Bool {
        guard let s = sessions[id] else { return true }
        if s.isQuickNote, s.editor.isUntouched {
            _ = await s.finish()
            // Something may have been written meanwhile.
            guard s.editor.isUntouched else { return await close(id) }
            remove(tab: id)
            await delete(id)
            return true
        }
        guard await s.finish() else {
            notice = "“\(s.editor.title)” is not saved yet, so it stays open."
            return false
        }
        if !s.isReadOnly {
            let store = s.store
            try? await worker.run { try store.keepVersion() }
        }
        // Something may have been written while the version was kept.
        if s.editor.hasUnsaved { return await close(id) }
        remove(tab: id)
        return true
    }
    private func remove(tab id: DocumentID) {
        let place = tabs.firstIndex(of: id)
        tabs.removeAll { $0 == id }
        sessions[id] = nil
        if current == id { current = place.flatMap { i in tabs.isEmpty ? nil : tabs[min(i, tabs.count - 1)] } }
    }
    /// Call when the app leaves the screen.
    public func saveAll() async {
        for s in sessions.values { _ = await s.finish() }
    }

    public func rename(_ id: DocumentID, _ title: String) async { await edit(id) { $0.rename(title) } }
    public func setCover(_ id: DocumentID, _ cover: Cover) async { await edit(id) { $0.setCover(cover) } }
    private func edit(_ id: DocumentID, _ body: (inout DocumentEditor) -> Void) async {
        if let s = sessions[id] { s.change(body); _ = await s.save(); return }
        let store = DocumentStore(disk: disk, id: id)
        do {
            let opened = try await worker.run { try store.open() }
            // It may have been opened while this waited.
            if let s = sessions[id] { s.change(body); _ = await s.save(); return }
            guard !opened.isReadOnly else { throw StoreError.readOnly }
            var e = DocumentEditor(opened.manifest)
            body(&e)
            let changed = e.currentManifest
            let m = try await worker.run { try store.save(changed, changed: [:], inkChanged: [], now: Date()) }
            changeLibrary { $0.update(m) }
            queueIndex(id)
        } catch { notice = "That change could not be saved. \(error)" }
    }

    public func trash(_ id: DocumentID) async {
        guard await close(id) else { return }
        changeLibrary { $0.trash(id, date: Date()) }
    }
    /// Removes a trashed document for good. Ask first.
    public func deleteForever(_ id: DocumentID) async {
        guard library.entries[id]?.trashed != nil else { return }
        guard await close(id) else { return }
        await delete(id)
    }
    private func delete(_ id: DocumentID) async {
        guard backupState != .running else { notice = "Wait for the backup to finish, then try again."; return }
        let store = libraryStore
        do {
            try await worker.run { try store.delete(id) }
            changeLibrary { $0.forget(id) }
            index.remove(id)
        } catch { notice = "It could not be deleted. \(error)" }
    }

    // MARK: Search

    public func search(_ q: String) -> [SearchHit] {
        index.search(q, in: Set(library.entries.values.filter { $0.trashed == nil }.map(\.id)))
    }
    private func queueIndex(_ id: DocumentID) {
        waiting.insert(id)
        startIndexing(after: indexDelay)
    }
    /// Reads changed pages in the background, one document at a time, once writing has paused.
    private func startIndexing(after delay: Double) {
        indexing?.cancel()
        indexing = Task(priority: .utility) { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            var did = false
            while let self, let id = self.waiting.first, !Task.isCancelled {
                await self.indexOne(id)
                did = true
            }
            if did, !Task.isCancelled { await self?.saveIndex() }
        }
    }
    private func indexOne(_ id: DocumentID) async {
        waiting.remove(id)
        guard library.entries[id] != nil else { index.remove(id); return }
        let store = DocumentStore(disk: disk, id: id), pdfText = pdfText, before = index
        let after = try? await indexer.run {
            var i = before
            let m = try store.open().manifest
            for r in i.update(m) {
                guard case .ready(let c) = store.load(r) else { continue }
                let b = c.page.background, file = b.flatMap { b in m.files.first { $0.id == b.file } }
                let pdf = file.flatMap { pdfText(store.filePath($0), b!.page) }
                i.add(c.page, ref: r, extra: pdf.map { [.pdf: $0] } ?? [:], in: id)
            }
            return i
        }
        if let after, library.entries[id] != nil { index = after }
    }
    private func saveIndex() async {
        let i = index, disk = disk, path = Self.indexPath
        // Only a cache, so a failure does not matter.
        try? await indexer.run { try disk.swapIn(try Coding.encode(i), at: path) }
    }

    // MARK: Backup

    /// Saves first, then copies. Writing can go on meanwhile.
    public func backUp(to target: any Disk) async {
        guard isReady, backupState != .running else { return }
        backupState = .running
        await saveAll()
        let engine = BackupEngine(library: disk, backup: target)
        do {
            let s = try await Task.detached(priority: .utility) {
                let last = try engine.list().last?.date
                // Check everything once a week.
                let week = last.map { Int($0.timeIntervalSince1970) / 604_800 }, now = Date()
                return try engine.run(now: now, full: week != Int(now.timeIntervalSince1970) / 604_800)
            }.value
            lastBackup = s.date
            backupState = s.problems.isEmpty ? .idle : .failed("\(s.problems.count) damaged or missing file\(s.problems.count == 1 ? "" : "s") could not be copied. Everything else was.")
        } catch { backupState = .failed("The backup stopped, and your older backups are untouched. \(error)") }
    }
    public func readBackups(in target: any Disk) async -> [Snapshot] {
        let engine = BackupEngine(library: disk, backup: target)
        let list = (try? await Task.detached { try engine.list() }.value) ?? []
        lastBackup = list.last?.date ?? lastBackup
        return list
    }
    /// Adds what is missing. Nothing already here is replaced.
    public func restore(_ s: Snapshot, from target: any Disk) async {
        guard isReady, backupState != .running else { return }
        backupState = .running
        defer { backupState = .idle }
        let engine = BackupEngine(library: disk, backup: target), store = libraryStore
        do {
            let r = try await worker.run { try engine.restore(s) }
            changeLibrary { $0.addMissing(from: r.library, documents: r.added) }
            // Finds restored documents the old library did not list.
            let found = try await worker.run { try store.open().library }
            changeLibrary { $0.addMissing(from: found, documents: r.added) }
            waiting.formUnion(r.added)
            startIndexing(after: 1)
            notice = r.added.isEmpty ? "Everything in this backup is already here." : "Added \(r.added.count) document\(r.added.count == 1 ? "" : "s"). Nothing was replaced."
        } catch BackupError.damaged(let files) {
            notice = "This backup has \(files.count) damaged file\(files.count == 1 ? "" : "s"), so that document was not added. Try an earlier backup."
        } catch { notice = "The backup could not be restored. \(error)" }
    }
}
