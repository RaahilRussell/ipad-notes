import Foundation

/// The open document in memory: its pages, what changed, and one undo list for everything.
public struct DocumentEditor: Sendable {
    /// Page order, trash and bookmarks. Saved file numbers are kept apart, so undo never brings back old ones.
    struct Arrangement: Hashable, Sendable {
        struct Trashed: Hashable, Sendable { var id: PageID, position: Int, date: Date }
        var order: [PageID]
        var trashed: [Trashed]
        var bookmarks: [PageID: String]
        var all: Set<PageID> { Set(order + trashed.map(\.id)) }
    }
    enum Step: Hashable, Sendable {
        case page(PageID, before: Page, after: Page)
        case ink(PageID, before: InkID?, after: InkID?)
        case arrange(before: Arrangement, after: Arrangement)

        var reversed: Step {
            switch self {
            case .page(let p, let b, let a): .page(p, before: a, after: b)
            case .ink(let p, let b, let a): .ink(p, before: a, after: b)
            case .arrange(let b, let a): .arrange(before: a, after: b)
            }
        }
        /// One step that does this one, then `next`. Nil if they are about different things.
        func joined(_ next: Step) -> Step? {
            switch (self, next) {
            case (.page(let p, let b, _), .page(let q, _, let a)) where p == q: .page(p, before: b, after: a)
            case (.ink(let p, let b, _), .ink(let q, _, let a)) where p == q: .ink(p, before: b, after: a)
            default: nil
            }
        }
        var changesNothing: Bool {
            switch self {
            case .page(_, let b, let a): b == a
            case .ink(_, let b, let a): b == a
            case .arrange(let b, let a): b == a
            }
        }
    }
    struct Change: Hashable, Sendable { var steps: [Step], group: String? }

    public static let undoLimit = 100

    private var manifest: Manifest
    private var refs: [PageID: PageRef]
    private var arrangement: Arrangement
    private var pages: [PageID: Page] = [:]
    private var inks: [PageID: InkID] = [:]
    private var undoList: [Change] = [], redoList: [Change] = []
    /// What could be redone before the last group began. If the group ends up changing nothing, it comes back.
    private var spareRedo: [Change] = []
    /// Given a name or cover by hand, so it is wanted even if blank.
    private var isNamed = false
    private var dirtyPages: Set<PageID> = [], dirtyInk: Set<PageID> = [], dirtyList = false

    public init(_ m: Manifest) {
        manifest = m
        let all = m.pages + m.trashed.map(\.page)
        refs = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        arrangement = Arrangement(
            order: m.pages.map(\.id),
            trashed: m.trashed.map { .init(id: $0.page.id, position: $0.position, date: $0.date) },
            bookmarks: Dictionary(all.compactMap { r in r.bookmark.map { (r.id, $0) } }, uniquingKeysWith: { a, _ in a }))
    }

    // MARK: Reading

    public var id: DocumentID { manifest.id }
    public var title: String { manifest.title }
    public var order: [PageID] { arrangement.order }
    public var trashed: [PageID] { arrangement.trashed.map(\.id) }
    public var files: [FileRef] { manifest.files }
    public func ref(_ p: PageID) -> PageRef? { refs[p] }
    public func page(_ p: PageID) -> Page? { pages[p] }
    public func ink(_ p: PageID) -> InkID? { inks[p] }
    public func bookmark(_ p: PageID) -> String? { arrangement.bookmarks[p] }
    public var canUndo: Bool { !undoList.isEmpty }
    public var canRedo: Bool { !redoList.isEmpty }
    public var hasUnsaved: Bool { dirtyList || !dirtyPages.isEmpty || !dirtyInk.isEmpty }

    /// Ink the editor must still hold: on loaded pages, or needed to undo or redo.
    public var inksInUse: Set<InkID> {
        var out = Set(inks.values)
        for c in undoList + redoList + spareRedo { for case .ink(_, let b, let a) in c.steps { out.formUnion([b, a].compactMap { $0 }) } }
        return out
    }

    /// Hands over a page read from disk. A page already in memory is newer, so it stays.
    public mutating func loaded(_ page: Page, ink: InkID?) {
        guard refs[page.id] != nil, pages[page.id] == nil else { return }
        pages[page.id] = page
        inks[page.id] = ink
    }

    /// Frees a page's memory. Pages with unsaved changes or undo steps stay.
    public mutating func unload(_ p: PageID) { unload([p]) }
    /// Many at once, because after adding a long PDF there are hundreds to look at.
    public mutating func unload(_ list: Set<PageID>) {
        var free = list.subtracting(dirtyPages).subtracting(dirtyInk)
        for c in undoList + redoList + spareRedo {
            for s in c.steps {
                if free.isEmpty { return }
                switch s {
                case .page(let q, _, _), .ink(let q, _, _): free.remove(q)
                // Undoing or redoing this would need the whole page again.
                case .arrange(let b, let a): free.subtract(b.all.symmetricDifference(a.all))
                }
            }
        }
        for p in free { pages[p] = nil; inks[p] = nil }
    }

    // MARK: Changing

    /// Changes with the same `group`, one after another, undo as one. Use it for typing and dragging.
    public mutating func edit(_ p: PageID, group: String? = nil, _ change: (inout Page) -> Void) {
        guard let before = pages[p] else { return }
        var after = before
        change(&after)
        after.id = p
        perform([.page(p, before: before, after: after)], group: group)
    }
    public mutating func setInk(_ p: PageID, to ink: InkID?) {
        guard pages[p] != nil else { return }
        perform([.ink(p, before: inks[p], after: ink)])
    }
    /// Changes ink and items together, such as when a stroke becomes a shape.
    public mutating func editWithInk(_ p: PageID, ink: InkID?, _ change: (inout Page) -> Void) {
        guard let before = pages[p] else { return }
        var after = before
        change(&after)
        after.id = p
        perform([.ink(p, before: inks[p], after: ink), .page(p, before: before, after: after)])
    }

    public mutating func insert(_ new: [Page], at index: Int) {
        let new = new.filter { refs[$0.id] == nil }
        guard !new.isEmpty else { return }
        for p in new {
            refs[p.id] = PageRef(id: p.id)
            pages[p.id] = p
        }
        arrange { $0.order.insert(contentsOf: new.map(\.id), at: min(max(index, 0), $0.order.count)) }
    }
    /// `index` is the page's place once it has moved.
    public mutating func move(_ p: PageID, to index: Int) {
        arrange { a in
            guard let i = a.order.firstIndex(of: p) else { return }
            a.order.remove(at: i)
            a.order.insert(p, at: min(max(index, 0), a.order.count))
        }
    }
    /// The last page cannot be removed.
    public mutating func trash(_ p: PageID, date: Date) {
        arrange { a in
            guard a.order.count > 1, let i = a.order.firstIndex(of: p) else { return }
            a.order.remove(at: i)
            a.trashed.append(.init(id: p, position: i, date: date))
        }
    }
    public mutating func putBack(_ p: PageID) {
        arrange { a in
            guard let i = a.trashed.firstIndex(where: { $0.id == p }) else { return }
            a.order.insert(p, at: min(a.trashed.remove(at: i).position, a.order.count))
        }
    }
    public mutating func setBookmark(_ p: PageID, _ name: String?) { arrange { $0.bookmarks[p] = name } }

    /// Removes a trashed page for good. This cannot be undone, so ask first.
    public mutating func deleteForever(_ p: PageID) {
        guard arrangement.trashed.contains(where: { $0.id == p }) else { return }
        arrangement.trashed.removeAll { $0.id == p }
        arrangement.bookmarks[p] = nil
        refs[p] = nil; pages[p] = nil; inks[p] = nil
        dirtyPages.remove(p); dirtyInk.remove(p)
        // Steps that mention the page can no longer be undone or redone.
        undoList = []
        redoList = []
        spareRedo = []
        dirtyList = true
    }
    public mutating func rename(_ title: String) { manifest.title = title; dirtyList = true; isNamed = true }
    public mutating func setCover(_ cover: Cover) { manifest.cover = cover; dirtyList = true; isNamed = true }
    public mutating func addFile(_ f: FileRef) { manifest.files.append(f); dirtyList = true }

    mutating func removeFile(_ id: FileID) { manifest.files.removeAll { $0.id == id }; dirtyList = true }

    // Recordings are not undo steps: undoing a word must not take a lecture away.
    public var recordings: [Recording] { manifest.recordings ?? [] }
    /// Adds a recording, or puts a changed one in its place.
    public mutating func setRecording(_ r: Recording) {
        var all = recordings
        if let i = all.firstIndex(where: { $0.id == r.id }) { all[i] = r } else { all.append(r) }
        manifest.recordings = all
        dirtyList = true
    }
    public mutating func removeRecording(_ id: RecordingID) {
        guard let r = recordings.first(where: { $0.id == id }) else { return }
        let files = Set(r.pieces.map(\.file) + [r.transcript].compactMap { $0 }), left = recordings.filter { $0.id != id }
        manifest.recordings = left.isEmpty ? nil : left
        manifest.files.removeAll { files.contains($0.id) }
        dirtyList = true
    }

    private mutating func arrange(_ change: (inout Arrangement) -> Void) {
        var after = arrangement
        change(&after)
        perform([.arrange(before: arrangement, after: after)])
    }

    private mutating func perform(_ steps: [Step], group: String? = nil) {
        let steps = steps.filter { !$0.changesNothing }
        guard !steps.isEmpty else { return }
        steps.forEach { apply($0) }
        if let group, let last = undoList.last, last.group == group, last.steps.count == 1, steps.count == 1,
           let joined = last.steps[0].joined(steps[0]) {
            undoList.removeLast()
            if joined.changesNothing { (redoList, spareRedo) = (spareRedo, []) } else { undoList.append(Change(steps: [joined], group: group)) }
            return
        }
        spareRedo = group == nil ? [] : redoList
        redoList = []
        undoList.append(Change(steps: steps, group: group))
        if undoList.count > Self.undoLimit { undoList.removeFirst() }
    }

    private mutating func apply(_ s: Step) {
        switch s {
        case .page(let p, _, let after):
            pages[p] = after
            dirtyPages.insert(p)
        case .ink(let p, _, let after):
            inks[p] = after
            dirtyInk.insert(p)
        case .arrange(let before, let after):
            let had = Set(before.order + before.trashed.map(\.id))
            for p in after.order + after.trashed.map(\.id) where !had.contains(p) {
                dirtyPages.insert(p)
                dirtyInk.insert(p)
            }
            arrangement = after
            dirtyList = true
        }
    }

    /// Stops the next change from joining the last one.
    public mutating func endGroup() { if !undoList.isEmpty { undoList[undoList.count - 1].group = nil } }

    /// Returns the page to show, if one page changed.
    @discardableResult public mutating func undo() -> PageID? {
        guard let c = undoList.popLast() else { return nil }
        let was = Set(arrangement.order)
        spareRedo = []
        c.steps.reversed().forEach { apply($0.reversed) }
        redoList.append(Change(steps: c.steps, group: nil))
        endGroup()
        return place(c) ?? back(was)
    }
    @discardableResult public mutating func redo() -> PageID? {
        guard let c = redoList.popLast() else { return nil }
        let was = Set(arrangement.order)
        spareRedo = []
        c.steps.forEach { apply($0) }
        undoList.append(c)
        return place(c) ?? back(was)
    }
    /// A page that has just come back, such as one out of the Trash.
    private func back(_ was: Set<PageID>) -> PageID? { arrangement.order.first { !was.contains($0) } }
    private func place(_ c: Change) -> PageID? {
        for s in c.steps {
            switch s {
            case .page(let p, _, _), .ink(let p, _, _): return arrangement.order.contains(p) ? p : nil
            case .arrange: continue
            }
        }
        return nil
    }

    // MARK: Saving

    public struct Pending: Sendable {
        public var manifest: Manifest
        public var pages: [PageID: Page]
        /// The ink to save for each page. Turn it into bytes, then call the store.
        public var ink: [PageID: InkID?]
        public var inkChanged: Set<PageID>
        fileprivate var listChanged: Bool
    }

    /// Everything not yet saved. Later changes go into the next save.
    public mutating func takeUnsaved() -> Pending? {
        guard hasUnsaved else { return nil }
        let present = Set(arrangement.order + arrangement.trashed.map(\.id))
        let changed = dirtyPages.union(dirtyInk).intersection(present).filter { pages[$0] != nil }
        let p = Pending(manifest: currentManifest, pages: pages.filter { changed.contains($0.key) },
                        ink: Dictionary(uniqueKeysWithValues: changed.map { ($0, inks[$0]) }),
                        inkChanged: dirtyInk.intersection(changed), listChanged: dirtyList)
        dirtyPages = []; dirtyInk = []; dirtyList = false
        return p
    }
    public mutating func saved(_ m: Manifest) {
        manifest.revision = m.revision
        manifest.modified = m.modified
        for r in m.pages + m.trashed.map(\.page) where refs[r.id] != nil {
            refs[r.id]!.revision = r.revision
            refs[r.id]!.ink = r.ink
        }
    }
    /// The save did not work, so all of it is unsaved again.
    public mutating func saveFailed(_ p: Pending) {
        dirtyPages.formUnion(p.pages.keys)
        dirtyInk.formUnion(p.inkChanged)
        dirtyList = dirtyList || p.listChanged
    }

    public var currentManifest: Manifest {
        func ref(_ p: PageID) -> PageRef {
            var r = refs[p] ?? PageRef(id: p)
            r.bookmark = arrangement.bookmarks[p]
            return r
        }
        var m = manifest
        m.pages = arrangement.order.map(ref)
        m.trashed = arrangement.trashed.map { TrashedPage(page: ref($0.id), position: $0.position, date: $0.date) }
        return m
    }

    /// True for a new note with nothing on it, even if something was written and undone. It can be removed when you leave.
    public var isUntouched: Bool {
        guard !isNamed, arrangement.order.count == 1, arrangement.trashed.isEmpty, arrangement.bookmarks.isEmpty, manifest.files.isEmpty,
              let p = arrangement.order.first, let page = pages[p] else { return false }
        return page.items.isEmpty && inks[p] == nil && page.background == nil && page.paper == manifest.paper && page.size == manifest.size
    }
}
