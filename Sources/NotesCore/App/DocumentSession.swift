import Foundation
import Observation

/// Runs disk work one piece at a time, away from the screen.
public actor DiskWorker {
    public init() {}
    public func run<T: Sendable>(_ work: @Sendable () throws -> T) throws -> T { try work() }
}

/// Turns the drawing app's own ink type into bytes and back.
public struct InkCodec<Drawing> {
    public var decode: (Data) -> Drawing?
    public var encode: (Drawing) -> Data
    public init(decode: @escaping (Data) -> Drawing?, encode: @escaping (Drawing) -> Data) { self.decode = decode; self.encode = encode }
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
    public let source: OpenedDocument.Source
    public let isReadOnly: Bool
    /// True for a one-tap note. If nothing is written, it goes away when closed.
    public var isQuickNote = false
    /// The Pencil is down. Saving waits a moment for it, but not for long.
    @ObservationIgnored public var isDrawing = false
    /// Called after each save.
    @ObservationIgnored public var onSave: ((Manifest) -> Void)?

    @ObservationIgnored public let store: DocumentStore
    @ObservationIgnored private let worker: DiskWorker
    @ObservationIgnored private let codec: InkCodec<Drawing>
    @ObservationIgnored private var inks: [InkID: Drawing] = [:]
    @ObservationIgnored private var clock = SaveClock()
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var saving: Task<Bool, Never>?

    public init(_ opened: OpenedDocument, store: DocumentStore, worker: DiskWorker, codec: InkCodec<Drawing>) {
        editor = DocumentEditor(opened.manifest)
        source = opened.source
        isReadOnly = opened.isReadOnly
        current = opened.manifest.pages.first?.id ?? PageID()
        self.store = store
        self.worker = worker
        self.codec = codec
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
        await load(p)
        guard current == p else { return }
        let near = Set([p, neighbor(-1), neighbor(1)].compactMap { $0 })
        for n in near { await load(n) }
        // A running save may not be on disk yet, so wait for "saved" before freeing anything.
        guard saveState == .saved, !editor.hasUnsaved else { return }
        for far in states.keys where !near.contains(far) && far != current && states[far]?.canEdit == true {
            editor.unload(far)
            if editor.page(far) == nil { states[far] = nil }
        }
        dropUnusedInk()
    }
    public func retry(_ p: PageID) async {
        states[p] = nil
        await load(p)
    }
    private func load(_ p: PageID) async {
        guard states[p] == nil else { return }
        if editor.page(p) != nil { states[p] = .ready; return }
        guard let ref = editor.ref(p) else { return }
        states[p] = .loading
        let store = store
        let result = (try? await worker.run { store.load(ref) }) ?? .unreadable("")
        guard editor.page(p) == nil else { states[p] = .ready; return }
        switch result {
        case .ready(let c): accept(c, as: .ready)
        case .older(let c): accept(c, as: .older)
        case .damaged: states[p] = .damaged
        case .unreadable(let why): states[p] = .unreadable(why)
        }
    }
    private func accept(_ c: PageContent, as state: PageState) {
        var id: InkID?
        if let data = c.ink {
            guard let d = codec.decode(data) else { states[c.page.id] = .damaged; return }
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
        for p in editor.order where states[p] == nil && editor.page(p) != nil { states[p] = .ready }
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
    public func undo() { step { $0.undo() } }
    public func redo() { step { $0.redo() } }
    private func step(_ body: (inout DocumentEditor) -> PageID?) {
        var place: PageID?
        change { place = body(&$0) }
        if let place, place != current { go(to: place) }
    }
    /// Changes page at once, then loads it, unless the person has moved on by then.
    private func go(to p: PageID) {
        current = p
        Task { if current == p { await show(p) } }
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
        guard let p = editor.takeUnsaved() else { clock.succeeded(); saveState = clock.state; return true }
        do {
            var changed: [PageID: PageContent] = [:]
            for (id, page) in p.pages {
                var data: Data?
                if p.inkChanged.contains(id), let ink = p.ink[id] ?? nil {
                    // Saving "no ink" by mistake would lose it, so stop instead.
                    guard let d = inks[ink] else { throw DiskError.failed("The ink for a page is missing") }
                    data = codec.encode(d)
                }
                changed[id] = PageContent(page: page, ink: data)
            }
            let store = store, pages = changed, inkChanged = p.inkChanged, list = p.manifest
            let m = try await worker.run { try store.save(list, changed: pages, inkChanged: inkChanged, now: Date()) }
            editor.saved(m)
            clock.succeeded()
            saveState = clock.state
            onSave?(m)
            schedule()
            return !editor.hasUnsaved
        } catch {
            editor.saveFailed(p)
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
        editor.endGroup()
        // More than once, because changes can arrive during a save. After a failure, the timer tries again.
        for _ in 0..<3 where editor.hasUnsaved || saving != nil {
            _ = await save()
            if case .failed = saveState { return false }
        }
        if editor.hasUnsaved { return false }
        timer?.cancel()
        return true
    }
}
