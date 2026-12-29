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
    /// Names this copy of the app in its backups.
    public var writer: String?

    @ObservationIgnored let disk: any Disk
    @ObservationIgnored let libraryStore: LibraryStore
    @ObservationIgnored private let codec: InkCodec<Drawing>
    @ObservationIgnored let worker = DiskWorker()
    @ObservationIgnored private let indexer = DiskWorker()
    @ObservationIgnored private var libraryChanged = false
    @ObservationIgnored private var librarySaving: Task<Void, Never>?
    @ObservationIgnored private var libraryRetry: Task<Void, Never>?
    @ObservationIgnored private var libraryWait = 2.0
    @ObservationIgnored private var lastLibrary: Data?
    private struct Left { weak var session: Session? }
    @ObservationIgnored private var closed: [DocumentID: Left] = [:]
    @ObservationIgnored private var saves: [DocumentID: Int] = [:]
    /// Counts changes made to documents that were not open.
    @ObservationIgnored private var edits: [DocumentID: Int] = [:]
    @ObservationIgnored private var index = SearchIndex()
    @ObservationIgnored private var indexing: Task<Void, Never>?
    @ObservationIgnored private var waiting: Set<DocumentID> = []
    /// The index has something its file does not.
    @ObservationIgnored private var indexChanged = false
    /// Text of one PDF page, given the file's path in the library.
    @ObservationIgnored private let pdfText: @Sendable (_ path: String, _ page: Int) -> String?
    /// Reads handwriting, given a page's ink as bytes.
    @ObservationIgnored private let inkText: @Sendable (_ ink: Data, _ page: Page) -> String?
    /// Reads a PDF page that is only a picture, given the file's path in the library. Nil if it was stopped or could not be read.
    @ObservationIgnored private let scanText: (@Sendable (_ path: String, _ page: Int) async -> String?)?
    /// PDF pages that could not be read. They are tried again the next time the app starts.
    @ObservationIgnored private var unreadable: Set<PDFBackground> = []
    @ObservationIgnored private var lastDrawn = Date.distantPast
    @ObservationIgnored private var scanned = 0
    @ObservationIgnored public var indexDelay = 4.0
    /// How long the Pencil must have rested before a scanned page is read.
    @ObservationIgnored public var scanRest = 2.0
    /// A new name when the index learns to read more, so that every page is read again.
    private static var indexPath: String { "search-2.json" }

    public init(disk: any Disk, codec: InkCodec<Drawing>, pdfText: @escaping @Sendable (String, Int) -> String? = { _, _ in nil },
                inkText: @escaping @Sendable (Data, Page) -> String? = { _, _ in nil }, scanText: (@Sendable (String, Int) async -> String?)? = nil) {
        self.disk = disk
        self.codec = codec
        self.pdfText = pdfText
        self.inkText = inkText
        self.scanText = scanText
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
            // Documents that were still being made when the app last quit.
            _ = try? await worker.run { try disk.remove(DocumentStore.making) }
            await removeUnusedQuickNotes()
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

    /// One-tap notes that were open and still blank when the app last quit. Leaving them would have removed them.
    private func removeUnusedQuickNotes() async {
        // Only the few that were never saved again are looked at, so that starting stays fast.
        for e in library.entries.values where e.pages == 1 && !e.isFavorite && e.trashed == nil && abs(e.modified.timeIntervalSince(e.created)) < 5 {
            let store = DocumentStore(disk: disk, id: e.id), libraryStore = libraryStore
            let gone = (try? await worker.run { () -> Bool in
                guard store.isUnusedQuickNote() else { return false }
                try libraryStore.delete(e.id)
                return true
            }) ?? false
            if gone { library.forget(e.id); libraryChanged = true }
        }
        if libraryChanged { Task { await writeLibrary() } }
    }

    private func saveLibrary() {
        guard isReady else { return }
        libraryChanged = true
        Task { await writeLibrary() }
    }
    /// One save at a time, always of the newest library, so an older one can never land last.
    private func writeLibrary() async {
        while let running = librarySaving { await running.value }
        guard libraryChanged else { return }
        let t = Task {
            defer { librarySaving = nil }
            while libraryChanged {
                libraryChanged = false
                let l = library, store = libraryStore, last = lastLibrary
                do {
                    lastLibrary = try await worker.run { try store.save(l, last: last) }
                    libraryWait = 2
                    if notice == Self.libraryNotice { notice = nil }
                } catch {
                    libraryChanged = true
                    if libraryWait == 2 { notice = Self.libraryNotice }
                    tryLibraryAgain()
                    return
                }
            }
        }
        librarySaving = t
        await t.value
    }
    private static var libraryNotice: String { "Folders and stars are not saved yet. Your notes are not affected. Trying again." }
    private func tryLibraryAgain() {
        let wait = libraryWait
        libraryWait = min(wait * 2, 60)
        libraryRetry?.cancel()
        libraryRetry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            await self?.writeLibrary()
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
        let store = DocumentStore(disk: disk, id: m.id), making = DocumentStore.waiting(disk: disk, id: m.id), first = m
        let changed = Dictionary(list.map { ($0.id, PageContent(page: $0)) }, uniquingKeysWith: { a, _ in a })
        do {
            m = try await worker.run {
                do {
                    for f in files { try making.disk.writeChecked(f.data, to: making.filePath(f.ref)) }
                    let saved = try making.save(first, changed: changed, inkChanged: [], now: Date())
                    if quick { making.markQuick() }
                    _ = try making.moveIn()
                    return saved
                } catch { try? making.disk.remove(making.folder); throw error }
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
        // A tab closed a moment ago may still be saving its last stroke.
        if sessions[id] == nil, let old = closed[id]?.session, old.editor.hasUnsaved { _ = await old.finish() }
        let isNew = sessions[id] == nil
        if sessions[id] == nil {
            let store = DocumentStore(disk: disk, id: id), mayClean = backupState != .running
            do {
                var o: OpenedDocument, before: Int?
                repeat {
                    // Read again if it was renamed meanwhile.
                    before = edits[id]
                    o = try await worker.run {
                        let o = try store.open()
                        // Leftovers of old saves go now, when no undo step can need them.
                        if mayClean, o.source == .current, !o.isReadOnly { _ = try? store.cleanUp() }
                        return o
                    }
                } while edits[id] != before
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
        if !isNew, disk.isShared { await refresh(id) }
        guard let s = sessions[id] else { return nil }
        let place = isNew ? library.entries[id]?.place : nil
        if !tabs.contains(id) { tabs.append(id) }
        current = id
        await s.show([page, place].compactMap { $0 }.first { s.editor.order.contains($0) } ?? s.current)
        return s
    }

    private func add(_ o: OpenedDocument, _ store: DocumentStore) -> Session {
        let s = Session(o, store: store, worker: worker, codec: codec), id = o.manifest.id
        s.onSave = { [weak self] m in
            guard let self else { return }
            self.changeLibrary { $0.update(m) }
            self.queueIndex(id)
            // Every save writes the whole page again, so a long evening of notes would leave hundreds of old copies.
            self.saves[id, default: 0] += 1
            if self.saves[id]! % 40 == 0, self.backupState != .running { Task { [worker] in _ = try? await worker.run { try store.cleanUp(whileOpen: true) } } }
        }
        s.onOutside = { [weak self] m in
            guard let self else { return }
            let folder = self.library.entries[id]?.folder
            self.changeLibrary { $0.update(m); $0.move(m.id, to: folder) }
            self.queueIndex(m.id)
            self.notice = "Another app changed this note while you were writing. Both versions are kept: the other one is “\(m.title)”."
        }
        sessions[id] = s
        if !tabs.contains(id) { tabs.append(id) }
        current = id
        return s
    }

    // MARK: A folder other apps can change

    /// Looks for changes that other apps made. Call when the app comes back. Only once the folder is known to be there.
    public func refresh() async {
        guard isReady, disk.isShared else { return }
        for id in tabs { await refresh(id) }
        await writeLibrary()
        let store = libraryStore, before = library
        guard let (l, p) = try? await worker.run({ try store.open() }), isReady, library == before, !libraryChanged else { return }
        // All at once is not somebody deleting a note.
        guard before.entries.isEmpty || !l.entries.isEmpty else { return }
        problems = p
        for (id, s) in sessions where l.entries[id] == nil && !p.contains(where: { $0.document == id }) {
            // With unsaved writing or a recording going on it stays, and is saved again.
            guard !s.editor.hasUnsaved, !s.isDrawing, s.onClose == nil else { return }
            notice = "“\(s.editor.title)” is no longer in your notes folder."
            remove(tab: id)
        }
        if l != before { library = l }
        waiting = Set(library.entries.keys)
        startIndexing(after: indexDelay)
    }
    /// Reads an open note again if another app changed it. Unsaved writing always stays; the next save then keeps both.
    private func refresh(_ id: DocumentID) async {
        guard let old = sessions[id], await old.isChangedOutside() else { return }
        let store = old.store
        guard let o = try? await worker.run({ try store.open() }), sessions[id] === old, !old.editor.hasUnsaved, !old.isDrawing, old.onClose == nil else { return }
        let was = current, page = old.current
        let s = add(o, store)
        current = was
        changeLibrary { $0.update(o.manifest) }
        queueIndex(id)
        await s.show(s.editor.order.contains(page) ? page : s.current)
    }

    /// Saves and closes everything, and then changes nothing more, so that the library can be copied. False if something cannot be saved.
    public func stop() async -> Bool {
        guard isReady, backupState != .running else { return false }
        for id in tabs { guard await close(id) else { return false } }
        await writeLibrary()
        guard !libraryChanged, sessions.isEmpty else { return false }
        isReady = false
        indexing?.cancel()
        return true
    }
    /// After `stop`, if the library stays in use after all.
    public func goOn() { isReady = true; startIndexing(after: 1) }

    /// Back to the library. Tabs stay open.
    public func goHome() async {
        guard let s = session else { return }
        rememberPlaces([s])
        current = nil
        if s.isQuickNote, s.editor.isUntouched { await close(s.id) } else { if await s.save() { await keepVersions([s]) } }
    }
    /// So that a document opens again on the page it was left on.
    private func rememberPlaces(_ list: [Session]) {
        let new = list.filter { s in library.entries[s.id].map { $0.place != s.current && ($0.place != nil || s.pageNumber > 1) } ?? false }
        if !new.isEmpty { changeLibrary { for s in new { $0.setPlace(s.id, s.current) } } }
    }
    /// A tab can stay open for days, so versions are also kept on leaving, at most one an hour.
    private func keepVersions(_ list: [Session]) async {
        let stores = list.filter { !$0.isReadOnly && $0.saveState == .saved && !($0.isQuickNote && $0.editor.isUntouched) }.map(\.store)
        guard !stores.isEmpty else { return }
        let c = Carried(value: codec)
        try? await worker.run { for s in stores { try? s.keepVersion(apart: 3600) { a, b in
            guard let holds = c.value.holds else { return a.count >= b.count }
            guard let x = c.value.decode(a), let y = c.value.decode(b) else { return false }
            return holds(x, y)
        } } }
    }
    /// Keeps the tab if its changes cannot be saved.
    @discardableResult public func close(_ id: DocumentID) async -> Bool {
        guard let s = sessions[id] else { return true }
        await s.onClose?()
        guard await s.finish() else {
            notice = "“\(s.editor.title)” is not saved yet, so it stays open."
            return false
        }
        // Only discard an empty quick note after a successful finish. Otherwise keep its undo history.
        if s.isQuickNote, s.editor.isUntouched {
            remove(tab: id)
            await delete(id)
            return true
        }
        if !s.isReadOnly {
            let store = s.store, mayClean = backupState != .running && !s.isAddingFile
            try? await worker.run {
                try store.keepVersion()
                if mayClean { try store.cleanUp() }
            }
        }
        // Something may have been written while the version was kept.
        if s.editor.hasUnsaved || s.saveState != .saved || s.isAddingFile { return await close(id) }
        remove(tab: id)
        return true
    }
    private func remove(tab id: DocumentID) {
        if let s = sessions[id] { rememberPlaces([s]) }
        let place = tabs.firstIndex(of: id)
        tabs.removeAll { $0 == id }
        closed = closed.filter { $0.value.session != nil }
        closed[id] = Left(session: sessions[id])
        sessions[id] = nil
        if current == id { current = place.flatMap { i in tabs.isEmpty ? nil : tabs[min(i, tabs.count - 1)] } }
    }
    /// Call when the app leaves the screen.
    public func saveAll() async {
        for s in sessions.values { _ = await s.finish() }
        rememberPlaces(Array(sessions.values))
        await writeLibrary()
        await keepVersions(Array(sessions.values))
    }

    public func rename(_ id: DocumentID, _ title: String) async { await edit(id) { $0.rename(title) } }
    public func setCover(_ id: DocumentID, _ cover: Cover) async { await edit(id) { $0.setCover(cover) } }
    private func edit(_ id: DocumentID, _ body: @escaping @Sendable (inout DocumentEditor) -> Void) async {
        if let s = sessions[id] { s.change(body); _ = await s.save(); return }
        let store = DocumentStore(disk: disk, id: id)
        do {
            // In one step, so that nothing else can come between reading and saving.
            let m = try await worker.run {
                let opened = try store.open()
                guard !opened.isReadOnly else { throw StoreError.readOnly }
                var e = DocumentEditor(opened.manifest)
                body(&e)
                return try store.save(e.currentManifest, changed: [:], inkChanged: [], now: Date())
            }
            edits[id, default: 0] += 1
            // It may have been opened just before that, and still have the old list.
            if let s = sessions[id] { s.expect(m); s.change(body); _ = await s.save(); return }
            changeLibrary { $0.update(m) }
            queueIndex(id)
        } catch { notice = "That change could not be saved. \(error)" }
    }

    // MARK: Older versions

    public struct Version: Hashable, Sendable, Identifiable { public var id: Int, date: Date, pages: Int }
    /// Newest first, without the one that is the same as now.
    public func versions(of id: DocumentID) async -> [Version] {
        // What is not saved yet is not in any version, so save it first. Then the newest version may be the same as now.
        let isSaved = await sessions[id]?.save() ?? true
        let store = DocumentStore(disk: disk, id: id), now = isSaved ? sessions[id]?.editor.currentManifest.revision : nil
        return (try? await worker.run {
            try store.versions().reversed().compactMap { n in
                guard n != now, let m = try? store.version(n) else { return nil }
                return Version(id: n, date: m.modified, pages: m.pages.count)
            }
        }) ?? []
    }
    /// Opens an older version as a new document. The one it came from is not touched.
    /// It is copied one file at a time, so that saving can go on in between.
    @discardableResult public func openCopy(of id: DocumentID, version n: Int) async -> Session? {
        guard isReady else { return nil }
        let from = DocumentStore(disk: disk, id: id), was = current, making = DocumentStore.waiting(disk: disk, id: DocumentID())
        do {
            guard var m = try await worker.run({ try from.version(n) }) else { throw StoreError.notFound }
            m.id = making.id
            m.revision = 0
            m.title += " (\(m.modified.formatted(date: .abbreviated, time: .shortened)))"
            m.created = Date()
            m.trashed = []
            var changed: [PageID: PageContent] = [:], older = 0, lost = 0, files: [FileRef] = []
            for r in m.pages {
                switch try await worker.run({ from.load(r) }) {
                case .ready(let c): changed[r.id] = c
                case .older(let c): changed[r.id] = c; older += 1
                case .damaged: lost += 1
                case .unreadable(let why): throw StoreError.unreadable(why)
                }
            }
            m.pages.removeAll { changed[$0.id] == nil }
            guard !m.pages.isEmpty else { throw StoreError.unreadable("None of its pages could be read") }
            for f in m.files {
                let isHere = try await worker.run { () -> Bool in
                    guard let d = try from.disk.readIfPresent(from.filePath(f)) else { return false }
                    try making.disk.writeChecked(d, to: making.filePath(f))
                    return true
                }
                if isHere { files.append(f) }
            }
            let missing = m.files.count - files.count, first: Manifest, all = changed
            m.files = files
            first = m
            m = try await worker.run {
                let saved = try making.save(first, changed: all, inkChanged: Set(all.keys), now: Date())
                _ = try making.moveIn()
                return saved
            }
            let folder = library.entries[id]?.folder, new = m
            changeLibrary { $0.update(new); $0.move(new.id, to: folder) }
            queueIndex(new.id)
            // If something else was opened meanwhile, do not take its place.
            let s = current == was ? await open(new.id) : nil
            var say: [String] = []
            if s == nil { say.append("“\(new.title)” is in your library.") }
            if older > 0 { say.append("\(older) damaged page\(older == 1 ? " is" : "s are") shown as an even older copy.") }
            if lost > 0 { say.append("\(lost) damaged page\(lost == 1 ? " is" : "s are") left out.") }
            if missing > 0 { say.append("\(missing) picture\(missing == 1 ? "" : "s") or PDF\(missing == 1 ? "" : "s") could not be found.") }
            if !say.isEmpty { notice = say.joined(separator: " ") }
            return s
        } catch {
            _ = try? await worker.run { try making.disk.remove(making.folder) }
            notice = error as? StoreError == .notFound ? "That version is no longer kept. Nothing was changed." : "That version could not be opened. Nothing was changed. \(error)"
            return nil
        }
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
        // Said first and done second. Cut off in between, the list must not name a note that is gone.
        if library.entries[id]?.trashed == nil { changeLibrary { $0.trash(id, date: Date()) }; await writeLibrary() }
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
    /// The pages of one document that a search finds.
    public func pages(with q: String, in id: DocumentID, similar: Bool) -> [PageID] {
        index.search(q, in: [id], limit: .max).filter { $0.isSimilar == similar }.compactMap(\.page)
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
            while let self, !Task.isCancelled {
                // Scans take long, so everything else comes first.
                if let id = self.waiting.first { await self.indexOne(id) } else if await !self.scanOne() { break }
            }
            if self?.indexChanged == true, !Task.isCancelled { await self?.saveIndex() }
        }
    }
    private func indexOne(_ id: DocumentID) async {
        waiting.remove(id)
        guard library.entries[id] != nil else { index.remove(id); indexChanged = true; return }
        let store = DocumentStore(disk: disk, id: id), pdfText = pdfText, inkText = inkText
        // A few pages at a time, so that writing can go on and a long document is not started over.
        while !Task.isCancelled {
            while session?.isDrawing == true { do { try await Task.sleep(for: .seconds(0.5)) } catch { break } }
            let before = index.only(id)
            let step = try? await indexer.run { () -> (index: SearchIndex, isNew: Bool, isDone: Bool, list: Manifest) in
                var i = before
                let m = try store.open().manifest, stale = i.update(m)
                for r in stale.prefix(6) {
                    guard case .ready(let c) = store.load(r) else { i.skip(r, in: id); continue }
                    let b = c.page.background, file = b.flatMap { b in m.files.first { $0.id == b.file } }
                    var extra: [SearchSource: String] = [:]
                    extra[.pdf] = file.flatMap { pdfText(store.filePath($0), b!.page) }
                    extra[.handwriting] = c.ink.flatMap { inkText($0, c.page) }
                    i.add(c.page, ref: r, extra: extra, in: id)
                }
                let unsure = i.unsure(in: id)
                i.settle(unsure.reduce(into: [:]) { $0[$1.id] = (try? store.background($1)) ?? nil }, in: id)
                return (i, i != before, stale.count <= 6, m)
            }
            guard let step, library.entries[id] != nil else { return }
            if step.isNew { index.take(id, from: step.index); indexChanged = true }
            // If the app was stopped between saving a document and the library, the library is behind.
            if let e = library.entries[id], e.modified < step.list.modified { changeLibrary { $0.update(step.list) } }
            if step.isDone { return }
        }
        // Stopped half way: go on next time.
        waiting.insert(id)
    }
    /// Reads one scanned PDF page. False if there is none left. It stops at once when someone writes, and that page is read again later.
    private func scanOne() async -> Bool {
        guard let scanText else { return false }
        let ids = [current].compactMap { $0 } + library.entries.values.filter { $0.trashed == nil && $0.id != current }.map(\.id)
        guard let (id, b) = ids.lazy.compactMap({ id in self.index.nextScan(in: id, except: self.unreadable).map { (id, $0) } }).first else { return false }
        while isDrawingNow || Date().timeIntervalSince(lastDrawn) < scanRest {
            do { try await Task.sleep(for: .seconds(min(0.25, scanRest))) } catch { return true }
        }
        let store = DocumentStore(disk: disk, id: id)
        guard let file = try? await indexer.run({ try store.open().manifest.files.first { $0.id == b.file } }) else { unreadable.insert(b); return true }
        let path = store.filePath(file), work = Task.detached(priority: .utility) { await scanText(path, b.page) }
        let watch = Task { [weak self] in
            while !Task.isCancelled {
                if self?.isDrawingNow == true { return work.cancel() }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        let text = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        watch.cancel()
        guard !work.isCancelled else { return true }
        guard let text else { unreadable.insert(b); return true }
        index.addScan(text, of: b, in: id)
        indexChanged = true
        scanned += 1
        // A long scan takes many minutes, and the app may be closed before the end.
        if scanned % 25 == 0 { await saveIndex() }
        return true
    }
    private var isDrawingNow: Bool {
        guard session?.isDrawing == true else { return false }
        lastDrawn = Date()
        return true
    }
    private func saveIndex() async {
        let i = index, disk = disk, path = Self.indexPath
        indexChanged = false
        // Only a cache, so a failure does not matter.
        try? await indexer.run { try disk.swapIn(try Coding.encode(i), at: path) }
    }

    // MARK: Backup

    /// Saves first, then copies. Writing can go on meanwhile.
    public func backUp(to target: any Disk) async {
        guard isReady, backupState != .running else { return }
        backupState = .running
        await saveAll()
        let engine = BackupEngine(library: disk, backup: target, writer: writer)
        do {
            let s = try await Task.detached(priority: .utility) {
                let last = try engine.list().last { $0.writer == engine.writer }?.date
                // Check everything once a week.
                let week = last.map { Int($0.timeIntervalSince1970) / 604_800 }, now = Date()
                return try engine.run(now: now, full: week != Int(now.timeIntervalSince1970) / 604_800)
            }.value
            lastBackup = s.date
            backupState = s.problems.isEmpty ? .idle : .failed(Self.missing(s.problems.count))
        } catch { backupState = .failed("The backup stopped, and your older backups are untouched. \(error)") }
    }
    private static func missing(_ n: Int) -> String { "\(n) damaged or missing file\(n == 1 ? "" : "s") could not be copied. Everything else was." }
    public func readBackups(in target: any Disk) async -> [Snapshot] {
        let engine = BackupEngine(library: disk, backup: target, writer: writer)
        let list = (try? await Task.detached { try engine.list() }.value) ?? []
        let own = list.last { $0.writer == writer }
        lastBackup = own?.date ?? lastBackup
        // A backup with something missing says so again after a new start.
        if backupState == .idle, let p = own?.problems, !p.isEmpty { backupState = .failed(Self.missing(p.count)) }
        return list
    }
    /// Adds what is missing. Nothing already here is replaced.
    public func restore(_ s: Snapshot, from target: any Disk) async {
        guard isReady, backupState != .running else { return }
        let was = backupState
        backupState = .running
        defer { backupState = was }
        let engine = BackupEngine(library: disk, backup: target, writer: writer), store = libraryStore
        do {
            let r = try await worker.run { try engine.restore(s) }
            changeLibrary { $0.addMissing(from: r.library, documents: r.added) }
            // Finds restored documents the old library did not list.
            let found = try await worker.run { try store.open().library }
            changeLibrary { $0.addMissing(from: found, documents: r.added) }
            // One that was in the Trash when the backup was made is there again, which looks as if nothing came back.
            let thrown = r.added.filter { library.entries[$0]?.trashed != nil }.count
            waiting.formUnion(r.added)
            startIndexing(after: 1)
            let bad = r.damaged.isEmpty ? "" : " This backup has \(r.damaged.count) damaged file\(r.damaged.count == 1 ? "" : "s"), so some pages or documents are missing. Look in an earlier backup for those."
            let later = r.away.isEmpty ? "" : " \(r.away.count) document\(r.away.count == 1 ? " is" : "s are") not on this iPad yet. Open the backup folder in the Files app, wait for the download, then restore again."
            notice = r.added.isEmpty && bad.isEmpty && later.isEmpty ? "Every document in this backup is already here. None were changed, even if the backup has newer pages." : "Added \(r.added.count) document\(r.added.count == 1 ? "" : "s"). " + (thrown == 0 ? "" : "\(thrown) \(thrown == 1 ? "is" : "are") in the Trash, as in the backup. ") + (r.alreadyHere.isEmpty ? "" : "\(r.alreadyHere.count) already here \(r.alreadyHere.count == 1 ? "was" : "were") not changed, even if the backup has newer pages.") + bad + later
        } catch { notice = "The backup could not be restored. \(error)" }
    }
}
