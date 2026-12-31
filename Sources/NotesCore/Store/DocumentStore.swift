import Foundation

public enum StoreError: Error, Hashable, Sendable {
    case notFound
    /// Try again later. Nothing was changed.
    case unreadable(String)
    case readOnly
}

/// A page and its ink, as bytes.
public struct PageContent: Hashable, Sendable {
    public var page: Page
    public var ink: Data?
    public init(page: Page, ink: Data? = nil) { self.page = page; self.ink = ink }
}

public enum PageLoad: Hashable, Sendable {
    case ready(PageContent)
    /// The newest copy is damaged. This is the last good one.
    case older(PageContent)
    /// No good copy. Show a locked page. Never show it as blank.
    case damaged
    /// Cannot be read now. Offer to try again.
    case unreadable(String)
}

public struct OpenedDocument: Sendable {
    public enum Source: Hashable, Sendable { case current, previous, history, rebuilt }
    public var manifest: Manifest
    public var source: Source
    /// Made by a newer version of the app.
    public var isReadOnly: Bool
    /// The checksum of the list as it was read, in a folder that other apps can change.
    var mark: String?
}

/// Reads and writes one document's folder. Use it from one place at a time.
public struct DocumentStore: Sendable {
    public let disk: any Disk
    public let id: DocumentID
    private let place: String
    public init(disk: any Disk, id: DocumentID) { self.init(disk: disk, id: id, place: "Documents") }
    private init(disk: any Disk, id: DocumentID, place: String) { self.disk = disk; self.id = id; self.place = place }

    /// Where new documents are put together. Nothing looks for notes here, so one that is cut off never shows up half made.
    static let making = "Making"
    static func waiting(disk: any Disk, id: DocumentID, in place: String = making) -> DocumentStore { DocumentStore(disk: disk, id: id, place: place) }
    /// Moves a finished document from the waiting folder into the library, in one step.
    func moveIn() throws -> DocumentStore {
        let to = DocumentStore(disk: disk, id: id)
        try disk.move(folder, to: to.folder)
        return to
    }

    var folder: String { "\(place)/\(id)" }
    private var main: String { folder + "/manifest.json" }
    private var previous: String { folder + "/manifest.previous.json" }
    private var history: String { folder + "/history" }
    private func pages(_ p: PageID) -> String { "\(folder)/pages/\(p)" }
    private func pageFile(_ p: PageID, _ n: Int) -> String { "\(pages(p))/\(n).json" }
    private func inkFile(_ p: PageID, _ n: Int) -> String { "\(pages(p))/\(n).ink" }
    public func filePath(_ f: FileRef) -> String { "\(folder)/files/\(f.id).\(f.type)" }

    // MARK: Open

    private enum Found { case good(Manifest), newer(Manifest), bad, none }
    /// Throws only when the file may be there but cannot be read.
    private func look(_ path: String) throws -> Found {
        do {
            guard let data = try disk.readIfPresent(path) else { return .none }
            guard let m = try? Coding.decode(Manifest.self, data) else {
                struct Format: Decodable { var format: Int }
                if let f = try? Coding.decode(Format.self, data), f.format > Manifest.currentFormat { throw StoreError.readOnly }
                return .bad
            }
            guard m.id == id else { return .bad }
            return m.format > Manifest.currentFormat ? .newer(m) : .good(m)
        } catch let e as DiskError { throw StoreError.unreadable("\(e)") }
    }

    public func open() throws -> OpenedDocument {
        // Taken first: a change right after it is noticed at the next save.
        let mark = disk.isShared ? listMark() : nil
        for (path, source) in [(main, OpenedDocument.Source.current), (previous, .previous)] {
            switch try look(path) {
            case .good(let m): return OpenedDocument(manifest: try source == .current ? m : pastEverySavedFile(m), source: source, isReadOnly: false, mark: source == .current ? mark : nil)
            case .newer(let m): return OpenedDocument(manifest: m, source: source, isReadOnly: true)
            case .bad, .none: continue
            }
        }
        for n in try versions().reversed() {
            if case .good(let m) = try look("\(history)/\(n).json") {
                return OpenedDocument(manifest: try pastEverySavedFile(m), source: .history, isReadOnly: false)
            }
        }
        return OpenedDocument(manifest: try rebuild(), source: .rebuilt, isReadOnly: false)
    }

    /// After going back to an older list, new saves must not write over newer page files.
    func pastEverySavedFile(_ m: Manifest) throws -> Manifest {
        var m = m
        do {
            for p in try disk.listIfPresent(folder + "/pages") {
                for f in try disk.listIfPresent("\(folder)/pages/\(p)") { m.revision = max(m.revision, number(f) ?? 0) }
            }
        } catch { throw StoreError.unreadable("\(error)") }
        m.revision = max(m.revision, try versions().last ?? 0)
        return m
    }

    /// Both lists are lost: put together whatever pages can still be read.
    private func rebuild() throws -> Manifest {
        do {
            var found: [(first: Int, ref: PageRef)] = []
            for name in try disk.listIfPresent(folder + "/pages") {
                guard let p = PageID(name) else { continue }
                let files = try disk.listIfPresent(pages(p))
                let revisions = files.filter { $0.hasSuffix(".json") }.compactMap(number).sorted()
                let inks = files.filter { $0.hasSuffix(".ink") }.compactMap(number).sorted()
                let page = try revisions.last { try readPage(p, $0) != nil }
                let ink = try inks.last { try readInk(p, $0) != nil }
                // Ink without a readable page still counts.
                guard page != nil || ink != nil, let first = (revisions + inks).min() else { continue }
                found.append((first, PageRef(id: p, revision: page ?? 0, ink: ink)))
            }
            guard !found.isEmpty else { throw StoreError.notFound }
            var m = Manifest(title: "Recovered", date: Date(timeIntervalSince1970: 0))
            m.id = id
            m.pages = found.sorted { ($0.first, $0.ref.id.description) < ($1.first, $1.ref.id.description) }.map(\.ref)
            m.files = try disk.listIfPresent(folder + "/files").compactMap { name in
                let parts = name.split(separator: ".").map(String.init)
                guard parts.count == 2, let f = FileID(parts[0]) else { return nil }
                return FileRef(id: f, type: parts[1], name: "Recovered file")
            }
            // When each was recorded is lost, but it can still be played.
            let sounds = try m.files.filter { $0.type == "aac" }.compactMap { f in
                try disk.readIfPresent(filePath(f)).map { Recording(name: "Recovered recording", pieces: [.init(file: f.id, seconds: AACFrames.seconds(AACFrames.count($0).frames), last: 0)]) }
            }
            if !sounds.isEmpty { m.recordings = sounds }
            return try pastEverySavedFile(m)
        } catch let e as DiskError { throw StoreError.unreadable("\(e)") }
    }

    private func number(_ file: String) -> Int? { file.split(separator: ".").first.flatMap { Int($0) } }

    /// Made with one tap. The mark stays out of backups, so a note that was restored on purpose is never taken for one.
    private var quickMark: String { folder + "/quick" }
    func markQuick() { try? disk.write(Data(), to: quickMark) }
    /// True only for a one-tap note that is exactly as it was made. Any doubt, or any other file in its folder, means no.
    func isUnusedQuickNote() -> Bool {
        guard case .good(let m)? = try? look(main), m.revision == 1, m.pages.count == 1, m.trashed.isEmpty, m.files.isEmpty, m.pages[0].ink == nil,
              let page = try? readPage(m.pages[0].id, 1), page.items.isEmpty, page.background == nil,
              let all = try? disk.listIfPresent(folder), Set(all) == ["manifest.json", "pages", "quick"],
              let kept = try? disk.listIfPresent(folder + "/pages"), kept == ["\(page.id)"],
              let files = try? disk.listIfPresent(pages(page.id)), files == ["1.json"] else { return false }
        return true
    }

    // MARK: Pages

    private func readPage(_ p: PageID, _ n: Int) throws -> Page? {
        guard let d = try disk.readIfPresent(pageFile(p, n)), let page = try? Coding.decode(Page.self, d), page.id == p else { return nil }
        return page
    }
    private func readInk(_ p: PageID, _ n: Int) throws -> Data? { try disk.readIfPresent(inkFile(p, n)).flatMap(Sealed.open) }

    public func load(_ ref: PageRef) -> PageLoad {
        do {
            let page = try readPage(ref.id, ref.revision)
            let ink = try ref.ink.map { try readInk(ref.id, $0) }
            // `ink` is nil when the page has none, and .some(nil) when its file is bad.
            let inkIsBad = ref.ink != nil && ink! == nil
            if let page, !inkIsBad { return .ready(PageContent(page: page, ink: ink ?? nil)) }

            let files = try disk.listIfPresent(pages(ref.id))
            func older(_ end: String, than n: Int) -> [Int] {
                files.filter { $0.hasSuffix(end) }.compactMap(number).filter { $0 < n }.sorted(by: >)
            }
            var good = page
            if good == nil {
                for n in older(".json", than: ref.revision) { good = try readPage(ref.id, n); if good != nil { break } }
            }
            var goodInk = ink ?? nil
            if inkIsBad {
                for n in older(".ink", than: ref.ink!) { goodInk = try readInk(ref.id, n); if goodInk != nil { break } }
                if goodInk == nil { return .damaged }
            }
            if good == nil, goodInk != nil {
                good = Page()
                good!.id = ref.id
            }
            guard let good else { return .damaged }
            return .older(PageContent(page: good, ink: goodInk))
        } catch { return .unreadable("\(error)") }
    }

    /// The PDF page behind a page, without reading its ink. Throws if the page cannot be read.
    func background(_ ref: PageRef) throws -> PDFBackground? {
        if let p = try readPage(ref.id, ref.revision) { return p.background }
        switch load(ref) {
        case .ready(let c), .older(let c): return c.page.background
        case .damaged, .unreadable: throw StoreError.unreadable("A page could not be read")
        }
    }

    // MARK: Save

    /// Saves changed pages, then swaps in the new list. Returns the list as saved.
    /// Ink is written only for the pages in `inkChanged`.
    public func save(_ manifest: Manifest, changed: [PageID: PageContent], inkChanged: Set<PageID>, now: Date) throws -> Manifest {
        guard manifest.format <= Manifest.currentFormat else { throw StoreError.readOnly }
        var m = manifest
        m.revision += 1
        m.modified = now
        let revision = m.revision
        func updated(_ old: PageRef) throws -> PageRef {
            guard let c = changed[old.id] else { return old }
            var ref = old
            try disk.writeChecked(try Coding.file(c.page), to: pageFile(ref.id, revision))
            ref.revision = revision
            if inkChanged.contains(ref.id) {
                if let ink = c.ink {
                    try disk.writeChecked(Sealed.close(ink), to: inkFile(ref.id, revision))
                    ref.ink = revision
                } else { ref.ink = nil }
            }
            return ref
        }
        m.pages = try m.pages.map(updated)
        for i in m.trashed.indices { m.trashed[i].page = try updated(manifest.trashed[i].page) }

        // Keep the old list only if it is good. A bad one must not replace a good spare.
        if let old = try disk.readIfPresent(main) {
            if let decoded = try? Coding.decode(Manifest.self, old) {
                guard decoded.format <= Manifest.currentFormat else { throw StoreError.readOnly }
                try disk.swapIn(old, at: previous)
            } else { try disk.setAside(old, from: main) }
        }
        try disk.swapIn(try Coding.file(m), at: main)
        return m
    }

    public func addFile(_ data: Data, type: String, name: String) throws -> FileRef {
        let f = FileRef(type: type, name: name)
        try disk.writeChecked(data, to: filePath(f))
        return f
    }
    public func readFile(_ f: FileRef) throws -> Data { try disk.read(filePath(f)) }

    // MARK: Versions and cleaning up

    public func versions() throws -> [Int] {
        do { return try disk.listIfPresent(history).filter { $0.hasSuffix(".json") }.compactMap(number).sorted() }
        catch { throw StoreError.unreadable("\(error)") }
    }
    public func version(_ n: Int) throws -> Manifest? {
        if case .good(let m) = try look("\(history)/\(n).json") { return m }
        return nil
    }
    /// Keeps the saved document as a version you can go back to. The oldest go once there are more than `limit`.
    /// With `apart`, there is about one for each such stretch of time: until it is over, the newest one is replaced.
    /// It is replaced only if nothing in it was taken out since. Otherwise both stay, whatever the time.
    public func keepVersion(limit: Int = 30, apart: TimeInterval = 0, holds: (Data, Data) -> Bool = { $0.count >= $1.count }) throws {
        guard case .good(let m) = try look(main) else { return }
        var all = try versions()
        guard all.last != m.revision else { return }
        var replaced: Int?
        if apart > 0, let n = all.last, let last = try version(n) {
            let before = try all.dropLast().last.flatMap { try version($0) }?.modified ?? m.created
            if abs(last.modified.timeIntervalSince(before)) < apart, try has(m, allOf: last, holds) { replaced = n }
        }
        try disk.swapIn(try Coding.file(m), at: "\(history)/\(m.revision).json")
        if let replaced { try removeVersion(replaced); all.removeLast() }
        all.append(m.revision)
        for n in all.dropLast(limit) { try removeVersion(n) }
    }
    /// Whether every page and file is still there, with at least as much on each page. If in doubt, no.
    private func has(_ m: Manifest, allOf old: Manifest, _ holds: (Data, Data) -> Bool) throws -> Bool {
        guard Set(old.files).isSubset(of: m.files) else { return false }
        let now = Dictionary(m.pages.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for o in old.pages {
            guard let n = now[o.id] else { return false }
            if o.ink != n.ink, let a = o.ink {
                guard let b = n.ink, let was = try readInk(o.id, a), let ink = try readInk(o.id, b), holds(ink, was) else { return false }
            }
            if o.revision != n.revision {
                guard let was = try readPage(o.id, o.revision), let page = try readPage(o.id, n.revision) else { return false }
                guard page.paper == was.paper, page.background == was.background, was.items.allSatisfy(page.items.contains) else { return false }
            }
        }
        return true
    }
    public func removeVersion(_ n: Int) throws { try disk.remove("\(history)/\(n).json") }

    /// Every file a list needs, relative to the disk.
    public func files(of m: Manifest) -> [String] {
        (m.pages + m.trashed.map(\.page)).flatMap { r in
            [pageFile(r.id, r.revision)] + (r.ink.map { [inkFile(r.id, $0)] } ?? [])
        } + m.files.map(filePath)
    }
    var manifestPath: String { main }

    /// Removes files nothing uses. Does nothing at all if any list cannot be read. Returns what went.
    @discardableResult
    /// While the document is open, pages and pictures that were taken out stay, because redo can bring them back.
    public func cleanUp(whileOpen: Bool = false) throws -> [String] {
        guard case .good(let current) = try look(main) else { return [] }
        var lists = [current]
        switch try look(previous) {
        case .good(let m): lists.append(m)
        case .none: break
        case .bad, .newer: return []
        }
        for n in try versions() {
            guard case .good(let m) = try look("\(history)/\(n).json") else { return [] }
            lists.append(m)
        }
        let needed = Set(lists.flatMap(files))
        let refs = Dictionary((current.pages + current.trashed.map(\.page)).map { ($0.id.description, $0) }, uniquingKeysWith: { a, _ in a })
        var extra: [String] = []
        for p in try disk.listIfPresent(folder + "/pages") {
            let all = try disk.listIfPresent("\(folder)/pages/\(p)")
            var spare: Set<String> = []
            if whileOpen, refs[p] == nil { continue }
            // Also keep the copy before the current one, in case the current one is damaged.
            if let r = refs[p] {
                for (end, n) in [(".json", r.revision), (".ink", r.ink ?? Int.max)] {
                    if let k = all.filter({ $0.hasSuffix(end) }).compactMap(number).filter({ $0 < n }).max() { spare.insert("\(k)\(end)") }
                }
            }
            // In a shared folder, a file newer than the list may be from an app that is still saving.
            for f in all where !spare.contains(f) && !(disk.isShared && (number(f) ?? .max) > current.revision) { extra.append("\(folder)/pages/\(p)/\(f)") }
        }
        // In a shared folder, another copy of the app may have added a file that its list does not name yet.
        if !whileOpen, !disk.isShared { for f in try disk.listIfPresent(folder + "/files") { extra.append("\(folder)/files/\(f)") } }
        extra.removeAll { needed.contains($0) }
        for f in extra { try disk.remove(f) }
        return extra
    }
}
