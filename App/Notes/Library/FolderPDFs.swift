import NotesCore
import PDFKit
import PencilKit
import UIKit

/// Keeps a PDF of each note beside the library, when that is in a folder. It works from the saved files, away from the screen,
/// and waits while the Pencil is down.
@MainActor final class FolderPDFs {
    private unowned let app: AppState
    private var running: Task<Void, Never>?
    private var loop: Task<Void, Never>?
    private var last: Library?, isBehind = true
    /// Notes whose PDF could not be made, and their date then. Tried again after the next change.
    private var failed: [DocumentID: Date] = [:]
    /// When a note may be done again. A long one takes a while, so it is done less often.
    private var rest: [DocumentID: Date] = [:]
    init(_ app: AppState) { self.app = app }

    /// Looks every few seconds whether something has changed.
    func start(every seconds: Double = 5) {
        loop?.cancel()
        last = nil
        isBehind = true
        failed = [:]
        guard app.place.isShared else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                guard let self else { return }
                // Saving fails if the folder is taken away while the app is open. Say so at once.
                if self.app.place.problem == nil, self.app.model.sessions.values.contains(where: { if case .failed = $0.saveState { true } else { false } }) { await self.app.checkFolder() }
                await self.run()
            }
        }
    }

    /// `leaving`: the app goes away, so the note on screen is done too.
    func run(leaving: Bool = false) async {
        while let running { await running.value; if !leaving { return } }
        // Cleared inside the task. Waiting for a finished task does not pause, so the loop above would never let go of the main thread.
        let t = Task { defer { running = nil }; await update(leaving) }
        running = t
        await t.value
    }

    private func update(_ leaving: Bool) async {
        let model = app.model
        guard let disk = app.place.shared, app.place.problem == nil, app.place.progress == nil, model.isReady, isBehind || model.library != last, model.session?.isDrawing != true else { return }
        let l = model.library, shelf = PDFShelf(disk: disk)
        guard let stale = try? await Task.detached(priority: .utility, operation: { try shelf.tidy(l) }).value else { return }
        last = l
        isBehind = false
        for id in stale {
            guard app.model === model, let e = l.entries[id], failed[id] != e.modified else { continue }
            let age = Date().timeIntervalSince(e.modified), isOpen = model.current == id
            if !leaving, isOpen ? age < 60 || rest[id].map({ $0 > Date() }) == true : age < 2 { isBehind = true; continue }
            let began = Date()
            guard let (data, date) = await make(id, model) else { failed[id] = e.modified; continue }
            let now = model.library
            do {
                try await Task.detached(priority: .utility) { try shelf.put(data, for: id, modified: date, in: now) }.value
                if date != now.entries[id]?.modified { isBehind = true }
            } catch { isBehind = true; return }
            rest[id] = Date() + Date().timeIntervalSince(began) * 20
        }
    }

    /// Tells the drawing thread to wait while the person writes.
    private final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var closed = false
        var isClosed: Bool { get { lock.withLock { closed } } set { lock.withLock { closed = newValue } } }
    }

    private func make(_ id: DocumentID, _ model: Model) async -> (Data, Date)? {
        let store = DocumentStore(disk: model.sessions[id]?.store.disk ?? app.place.disk, id: id), root = app.place.root, tools = app.tools
        guard let m = await Task.detached(priority: .utility, operation: { try? store.open().manifest }).value else { return nil }
        // First what needs the main thread or the math reader, one page at a time.
        var graphs: [PageID: [ItemID: GraphPicture]] = [:], written: [PageID: [WrittenLine]] = [:]
        for r in m.pages {
            while model.session?.isDrawing == true { try? await Task.sleep(for: .seconds(0.3)) }
            guard let (page, ink) = await Task.detached(priority: .utility, operation: { Self.read(store, r) }).value else { continue }
            let list = page.items.compactMap { i -> Graph? in if case .graph(let g) = i { g } else { nil } }
            if !list.isEmpty {
                let read = page.graphReadings(degrees: tools.degrees), dark = page.isDark(app: false)
                graphs[r.id] = list.reduce(into: [:]) { $0[$1.id] = GraphPicture($1, read, dark: dark) }
            }
            if tools.answersInk, let ink, let math = app.math {
                let solved = page.solved(degrees: tools.degrees)
                let typed = page.items.compactMap { i -> InkPage.Typed? in if case .math(let l) = i { InkPage.Typed(frame: Rect(ItemDrawing.frame(i, solved[i.id])), source: l.source) } else { nil } }
                written[r.id] = (try? await math.lines(r.id, ink, typed: typed, degrees: tools.degrees, size: page.size.cg).lines.filter { !$0.text.isEmpty && $0.presented(on: r.id, mode: tools.inkAnswerMode).suggestion == nil }) ?? []
            }
        }
        let gate = Gate(), allGraphs = graphs, allWritten = written
        let watch = Task { while !Task.isCancelled { gate.isClosed = model.session?.isDrawing == true; try? await Task.sleep(for: .seconds(0.1)) } }
        defer { watch.cancel() }
        let data = await Task.detached(priority: .utility) { () -> Data? in
            var pdfs: [FileID: PDFDocument] = [:], count = 0
            func url(_ f: FileID) -> URL? { m.files.first { $0.id == f }.map { root.appendingPathComponent(store.filePath($0)) } }
            let k = 72.0 / 96
            let d = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { c in
                for r in m.pages {
                    while gate.isClosed { Thread.sleep(forTimeInterval: 0.1) }
                    autoreleasepool {
                        // One page in memory at a time, because a note can have hundreds.
                        guard let (page, ink) = Self.read(store, r) else { return }
                        if let b = page.background, pdfs[b.file] == nil { pdfs[b.file] = url(b.file).flatMap { PDFDocument(url: $0) } }
                        var x = PagePicture(page: page, drawing: ink, pdf: page.background.flatMap { pdfs[$0.file]?.page(at: $0.page) }, dark: page.isDark(app: false))
                        for case .image(let p) in page.items where x.pictures[p.file] == nil { x.pictures[p.file] = url(p.file).flatMap { PictureFile.small($0, longest: 2400) } }
                        x.degrees = tools.degrees
                        x.graphs = allGraphs[r.id] ?? [:]
                        x.written = allWritten[r.id] ?? []
                        c.beginPage(withBounds: CGRect(x: 0, y: 0, width: page.size.width * k, height: page.size.height * k), pageInfo: [:])
                        c.cgContext.scaleBy(x: k, y: k)
                        x.draw(in: c.cgContext, isPlain: true)
                        count += 1
                    }
                }
            }
            return count > 0 ? d : nil
        }.value
        return data.map { ($0, m.modified) }
    }
    /// Nil if the page cannot be read. Then the PDF has the others.
    nonisolated private static func read(_ store: DocumentStore, _ r: PageRef) -> (Page, PKDrawing?)? {
        switch store.load(r) {
        case .ready(let c), .older(let c):
            guard let data = c.ink else { return (c.page, nil) }
            return (try? PKDrawing(data: data)).map { (c.page, $0) }
        case .damaged, .unreadable: return nil
        }
    }
}
