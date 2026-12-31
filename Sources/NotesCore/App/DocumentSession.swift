import Foundation
import Observation

/// Runs disk work one piece at a time, away from the screen.
public actor DiskWorker {
    public init() {}
    public func run<T: Sendable>(_ work: @Sendable () throws -> T) throws -> T { try work() }
}

/// Carries a value to the disk worker. Only for values that nothing changes afterwards.
struct Carried<T>: @unchecked Sendable { let value: T }

/// Turns the drawing app's own ink type into bytes and back.
public struct InkCodec<Drawing> {
    public var decode: (Data) -> Drawing?
    public var encode: (Drawing) -> Data
    /// Whether the first has everything that is in the second. Without it, only the sizes are compared.
    public var holds: ((Drawing, Drawing) -> Bool)?
    public init(decode: @escaping (Data) -> Drawing?, encode: @escaping (Drawing) -> Data, holds: ((Drawing, Drawing) -> Bool)? = nil) { self.decode = decode; self.encode = encode; self.holds = holds }
}

public enum PageState: Hashable, Sendable {
    case loading, ready
    /// Showing the last good copy, because the newest is damaged.
    case older
    /// Locked. Never shown as blank, and never saved over.
    case damaged
    case unreadable(String)
    public var canEdit: Bool { self == .ready || self == .older }
}

/// One open document: loads pages, keeps ink, and saves by itself.
@MainActor @Observable
public final class DocumentSession<Drawing> {
    public private(set) var editor: DocumentEditor
    public private(set) var states: [PageID: PageState] = [:]
    public private(set) var saveState = SaveState.saved
    public private(set) var current: PageID
    /// When scrolling through pages: those on screen. They stay in memory. Empty when one page shows at a time.
    public private(set) var seen: Set<PageID> = []
    @ObservationIgnored private var clear: Set<PageID> = []
    /// Goes up each time a page is asked for, and not when scrolling reaches one.
    public private(set) var jumps = 0
    /// Page sizes met so far. They are not in the list of pages, so a page never loaded has the usual size for now.
    @ObservationIgnored private var sizes: [PageID: PageSize] = [:]
    @ObservationIgnored private let usualSize: PageSize
    public let source: OpenedDocument.Source
    public let isReadOnly: Bool
    /// True for a one-tap note. If nothing is written, it goes away when closed.
    public var isQuickNote = false
    /// The Pencil is down. Saving waits a moment for it, but not for long.
    @ObservationIgnored public var isDrawing = false
    /// Called after each save.
    @ObservationIgnored public var onSave: ((Manifest) -> Void)?
    /// Called before the document is closed, so that a recording can be finished.
    @ObservationIgnored public var onClose: (() async -> Void)?
    /// Called when another app's version was kept as a new note.
    @ObservationIgnored var onOutside: ((Manifest) -> Void)?

    @ObservationIgnored public let store: DocumentStore
    @ObservationIgnored private let worker: DiskWorker
    @ObservationIgnored private let codec: InkCodec<Drawing>
    @ObservationIgnored private var inks: [InkID: Drawing] = [:]
    @ObservationIgnored private var clock = SaveClock()
    /// What its files held when they were last read or written here. Only used in a folder that other apps can change.
    @ObservationIgnored private var seenFiles = Seen()
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var saving: Task<Bool, Never>?
    /// A PDF being added. Closing waits for it.
    private var adding: Task<PageID?, Never>?
    @ObservationIgnored private var addingFiles = 0
    var isAddingFile: Bool { addingFiles > 0 || adding != nil }
    /// The PDF page behind each page, once known. It never changes.
    private var backgrounds: [PageID: PDFBackground?] = [:]

    public init(_ opened: OpenedDocument, store: DocumentStore, worker: DiskWorker, codec: InkCodec<Drawing>) {
        editor = DocumentEditor(opened.manifest)
        usualSize = opened.manifest.size
        source = opened.source
        isReadOnly = opened.isReadOnly
        current = opened.manifest.pages.first?.id ?? PageID()
        self.store = store
        self.worker = worker
        self.codec = codec
        if store.disk.isShared, opened.source == .current { seenFiles.list = opened.mark ?? store.mark(of: opened.manifest) }
    }

    /// The list was saved from elsewhere in this app, so it is not a change from outside.
    func expect(_ m: Manifest) { if store.disk.isShared { seenFiles.list = store.mark(of: m) } }
    /// Another app changed this note, and there is nothing of ours that would be lost by reading it again.
    func isChangedOutside() async -> Bool {
        // A recording going on belongs to this session, so the note is not read again under it.
        guard store.disk.isShared, !isReadOnly, !isDrawing, !isAddingPDF, onClose == nil, !editor.hasUnsaved, saveState == .saved, saving == nil else { return false }
        let store = store, seen = seenFiles, refs = (editor.order + editor.trashed).filter { editor.page($0) != nil }.compactMap { editor.ref($0) }
        let changed = (try? await worker.run { store.hasGoodChange(since: seen, pages: refs) }) ?? false
        return changed && !editor.hasUnsaved && saveState == .saved && saving == nil && !isDrawing && onClose == nil
    }

    private static func time() -> TimeInterval { ProcessInfo.processInfo.systemUptime }
    public var id: DocumentID { editor.id }

    // MARK: Pages

    public var pageNumber: Int { (editor.order.firstIndex(of: current) ?? 0) + 1 }
    public func neighbor(_ step: Int) -> PageID? {
        guard let i = editor.order.firstIndex(of: current), editor.order.indices.contains(i + step) else { return nil }
        return editor.order[i + step]
    }
    /// Shows a page, gets its neighbors ready, and lets go of far ones.
    public func show(_ p: PageID) async {
        guard editor.order.contains(p) else { return }
        current = p
        jumps += 1
        await load(p)
        guard current == p else { return }
        await tidy()
    }
    public func size(of p: PageID) -> PageSize { editor.page(p)?.size ?? sizes[p] ?? usualSize }
    /// Scrolling has moved. `showing` are the pages on screen, `clearly` those that show well enough not to scroll to them.
    public func scrolled(to p: PageID, showing: Set<PageID>, clearly: Set<PageID>) {
        let there = showing.intersection(editor.order)
        clear = clearly.intersection(there)
        if editor.order.contains(p), current != p { current = p }
        guard seen != there else { return }
        seen = there
        if !there.isEmpty { Task { await tidy() } }
    }
    /// The person writes or taps on a page that is on screen. Nothing moves.
    public func touched(_ p: PageID) { if seen.contains(p), current != p { current = p } }

    /// Gets the pages around ready, and lets go of far ones.
    private func tidy() async {
        // Refresh after every suspension. Scrolling and page order can change during a load.
        var tried: Set<PageID> = []
        var keep: Set<PageID>
        while true {
            let page = current, order = editor.order
            keep = seen
            keep.insert(page)
            if let i = order.firstIndex(of: page) {
                if i > 0 { keep.insert(order[i - 1]) }
                if i + 1 < order.count { keep.insert(order[i + 1]) }
            }
            guard let n = keep.first(where: { states[$0] == nil && !tried.contains($0) }) else { break }
            tried.insert(n)
            await load(n)
        }
        // A running save may not be on disk yet, so wait for "saved" before freeing anything.
        guard saveState == .saved, !editor.hasUnsaved else { return }
        // On a copy, so that the screens hear of it once, and only if something went.
        var far: Set<PageID> = []
        for (id, state) in states where state.canEdit && !keep.contains(id) { far.insert(id) }
        if !far.isEmpty {
            var e = editor
            far.forEach { sizes[$0] = e.page($0)?.size ?? sizes[$0] }
            e.unload(far)
            let gone = far.filter { e.page($0) == nil }
            if !gone.isEmpty { editor = e; gone.forEach { states[$0] = nil } }
        }
        if !inks.isEmpty { dropUnusedInk() }
    }
    public func retry(_ p: PageID) async {
        states[p] = nil
        await load(p)
    }
    /// Loads that are running. Who asks for the same page waits for the same load, and does not go on without it.
    private var loads: [PageID: Task<Void, Never>] = [:]
    private func load(_ p: PageID) async {
        if let t = loads[p] { return await t.value }
        guard states[p] == nil else { return }
        let t = Task { await read(p); loads[p] = nil }
        loads[p] = t
        await t.value
    }
    private func read(_ p: PageID) async {
        guard states[p] == nil else { return }
        if editor.page(p) != nil { states[p] = .ready; return }
        guard let ref = editor.ref(p) else { return }
        states[p] = .loading
        let store = store
        let decode = Carried(value: codec.decode)
        // Ink is unpacked away from the screen too, because a full page takes a while.
        let (result, drawing, marks) = (try? await worker.run { () -> (PageLoad, Carried<Drawing?>, [String: String]) in
            let marks = store.disk.isShared ? store.marks(ref) : [:]
            let r = store.load(ref)
            switch r {
            case .ready(let c), .older(let c): return (r, Carried(value: c.ink.flatMap(decode.value)), marks)
            case .damaged, .unreadable: return (r, Carried(value: nil), marks)
            }
        }) ?? (.unreadable(""), Carried(value: nil), [:])
        guard editor.page(p) == nil else { states[p] = .ready; return }
        seenFiles.files.merge(marks) { _, new in new }
        switch result {
        case .ready(let c): accept(c, drawing.value, as: .ready)
        case .older(let c): accept(c, drawing.value, as: .older)
        case .damaged: states[p] = .damaged
        case .unreadable(let why): states[p] = .unreadable(why)
        }
    }
    private func accept(_ c: PageContent, _ drawing: Drawing?, as state: PageState) {
        sizes[c.page.id] = c.page.size
        var id: InkID?
        if c.ink != nil {
            guard let d = drawing else { states[c.page.id] = .damaged; return }
            id = InkID()
            inks[id!] = d
        }
        editor.loaded(c.page, ink: id)
        states[c.page.id] = state
    }

    public func drawing(_ p: PageID) -> Drawing? { editor.ink(p).flatMap { inks[$0] } }
    private func dropUnusedInk() {
        let used = editor.inksInUse
        inks = inks.filter { used.contains($0.key) }
    }

    // MARK: Changing

    /// Every change goes through here, so every change is saved.
    public func change(_ body: (inout DocumentEditor) -> Void) {
        guard !isReadOnly else { return }
        let place = pageNumber - 1
        // On a copy, so that `body` may also read the session.
        var e = editor
        body(&e)
        editor = e
        let known = states      // read once, because this runs for every page after every stroke
        for p in e.order where known[p] == nil && e.page(p) != nil { states[p] = .ready }
        if !editor.order.contains(current), !editor.order.isEmpty {
            // The page shown was removed: show the one now in its place.
            let next = editor.order[min(place, editor.order.count - 1)]
            go(to: next)
        }
        noteChange()
    }

    public func setDrawing(_ d: Drawing?, on p: PageID, items: ((inout Page) -> Void)? = nil) {
        guard !isReadOnly, states[p]?.canEdit == true else { return }
        var id: InkID?
        if let d { id = InkID(); inks[id!] = d }
        change { if let items { $0.editWithInk(p, ink: id, items) } else { $0.setInk(p, to: id) } }
        if inks.count > 150 { dropUnusedInk() }
    }
    /// Keeps a picture with the document. Put it on a page afterwards.
    public func addFile(_ data: Data, type: String, name: String) async -> FileRef? {
        guard !isReadOnly else { return nil }
        let store = store
        addingFiles += 1
        defer { addingFiles -= 1 }
        guard let f = try? await worker.run({ try store.addFile(data, type: type, name: name) }) else { return nil }
        change { $0.addFile(f) }
        return f
    }

    // MARK: PDFs

    public var isAddingPDF: Bool { adding != nil }
    /// Adds a PDF's pages after a page, or at the end, as one undo step. Returns the first new page.
    /// The file is written first, so a page never points to a file that is not there.
    /// Undo leaves the file in the document's list, so cleaning up never takes what redo needs.
    public func addPDF(_ data: Data, name: String, sizes: [PageSize], after p: PageID?) async -> PageID? {
        guard !isReadOnly, adding == nil, !sizes.isEmpty else { return nil }
        let store = store
        let t = Task { () -> PageID? in
            defer { adding = nil }
            // What was just written should not have to wait for a long PDF.
            _ = await save()
            guard let f = try? await worker.run({ try store.addFile(data, type: "pdf", name: name) }) else { return nil }
            let new = sizes.enumerated().map { i, s in
                Page(size: s, paper: Paper(style: .blank, color: .white), background: PDFBackground(file: f.id, page: i))
            }
            for n in new { backgrounds.updateValue(n.background, forKey: n.id) }
            change { e in
                e.addFile(f)
                e.insert(new, at: p.flatMap { e.order.firstIndex(of: $0) }.map { $0 + 1 } ?? e.order.count)
            }
            return new[0].id
        }
        adding = t
        return await t.value
    }

    /// Finds out which PDF page is behind each page. A few at a time, so that saving can go on in between.
    public func readBackgrounds() async {
        for p in editor.order + editor.trashed where backgrounds[p] == nil {
            if let page = editor.page(p) { backgrounds.updateValue(page.background, forKey: p) }
        }
        let left = (editor.order + editor.trashed).filter { backgrounds[$0] == nil }.compactMap { editor.ref($0) }, store = store
        for i in stride(from: 0, to: left.count, by: 50) {
            let some = Array(left[i..<min(i + 50, left.count)])
            let found = try? await worker.run { some.map { r in (r.id, Result { try store.background(r) }) } }
            for case (let p, .success(let b)) in found ?? [] { backgrounds.updateValue(b, forKey: p) }
        }
    }
    /// Where each PDF page is in the document now. Call `readBackgrounds` first. Of two copies, the first counts.
    public var pdfPlaces: [PDFBackground: PageID] {
        Dictionary(editor.order.compactMap { p in (backgrounds[p] ?? nil).map { ($0, p) } }, uniquingKeysWith: { a, _ in a })
    }
    /// PDFs with a page in the document or its trash. An undone one has none.
    public var pdfsInUse: [FileRef] {
        let used = Set((editor.order + editor.trashed).compactMap { (backgrounds[$0] ?? nil)?.file })
        return editor.files.filter { used.contains($0.id) }
    }

    public func undo() { step { $0.undo() } }
    public func redo() { step { $0.redo() } }
    private func step(_ body: (inout DocumentEditor) -> PageID?) {
        var place: PageID?
        change { place = body(&$0) }
        guard let place else { return }
        if clear.contains(place) { current = place } else if place != current || !seen.isEmpty { go(to: place) }
    }
    /// Changes page at once, then loads it, unless the person has moved on by then.
    private func go(to p: PageID) {
        current = p
        jumps += 1
        Task { if current == p { await load(p); if current == p { await tidy() } } }
    }

    private func noteChange() {
        guard editor.hasUnsaved else { return }
        clock.changed(at: Self.time())
        saveState = clock.state
        schedule()
    }

    // MARK: Saving

    private func schedule() {
        timer?.cancel()
        guard let due = clock.due else { return }
        timer = Task { [weak self] in
            while true {
                guard let self else { return }
                let now = Self.time()
                // Do not turn ink into bytes mid-stroke, unless it has waited 2 seconds.
                let wait = now < due ? due - now : self.isDrawing && now < due + 2 ? 0.05 : 0
                if wait == 0 { break }
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            }
            // A new task, so that the next change cannot cancel a save that has begun.
            Task { [weak self] in await self?.save() }
        }
    }

    /// Saves now. True if everything is on disk.
    @discardableResult public func save() async -> Bool {
        if let saving {
            _ = await saving.value
            // Whatever changed during that save still needs one.
            if self.saving == nil, !editor.hasUnsaved { return saveState == .saved }
            if self.saving != nil { return await self.saving!.value }
        }
        let t = Task { await self.write() }
        saving = t
        let ok = await t.value
        return ok
    }

    private func write() async -> Bool {
        defer { saving = nil }
        timer?.cancel()
        guard editor.hasUnsaved else { return saveState == .saved }
        guard clock.begin() else { return false }
        saveState = clock.state
        // `_editor`, here and below: what is saved shows nowhere on the page, so the screens need not be drawn again.
        guard let p = _editor.takeUnsaved() else { clock.succeeded(); saveState = clock.state; return true }
        do {
            var drawings: [PageID: Drawing] = [:]
            for id in p.pages.keys {
                if p.inkChanged.contains(id), let ink = p.ink[id] ?? nil {
                    // Saving "no ink" by mistake would lose it, so stop instead.
                    guard let d = inks[ink] else { throw DiskError.failed("The ink for a page is missing") }
                    drawings[id] = d
                }
            }
            let store = store, pages = p.pages, inkChanged = p.inkChanged, list = p.manifest
            let ink = Carried(value: drawings), encode = Carried(value: codec.encode)
            let seen = seenFiles
            let (m, now, kept) = try await worker.run {
                var list = list
                // If another app changed the note meanwhile, its version is kept as a note of its own.
                let kept = try store.keepOutside(seen, saving: Set(pages.keys), &list)
                var changed: [PageID: PageContent] = [:]
                for (id, page) in pages { changed[id] = PageContent(page: page, ink: ink.value[id].map(encode.value)) }
                let m = try store.save(list, changed: changed, inkChanged: inkChanged, now: Date())
                return (m, store.disk.isShared ? seen.after(m, changed: Set(pages.keys), in: store) : seen, kept)
            }
            // Pages may have been loaded during the save.
            seenFiles.list = now.list
            seenFiles.files.merge(now.files) { _, new in new }
            _editor.saved(m)
            clock.succeeded()
            saveState = clock.state
            onSave?(m)
            if let kept { onOutside?(kept) }
            schedule()
            return !editor.hasUnsaved
        } catch {
            _editor.saveFailed(p)
            clock.failed(Self.reason(error), at: Self.time())
            saveState = clock.state
            schedule()
            return false
        }
    }
    private static func reason(_ e: Error) -> String {
        switch e {
        case DiskError.failed(let s), DiskError.missing(let s), DiskError.unreadable(let s), StoreError.unreadable(let s): s
        case StoreError.readOnly: "This document was made by a newer version of the app"
        default: "\(e)"
        }
    }

    /// Saves everything before closing. False means something is still unsaved: keep the document open.
    public func finish() async -> Bool {
        while isAddingFile { if let adding { _ = await adding.value } else { try? await Task.sleep(for: .milliseconds(10)) } }
        editor.endGroup()
        // More than once, because changes can arrive during a save. After a failure, the timer tries again.
        for _ in 0..<3 where editor.hasUnsaved || saving != nil {
            _ = await save()
            if case .failed = saveState { return false }
        }
        if editor.hasUnsaved || saving != nil { return false }
        timer?.cancel()
        return true
    }
}
