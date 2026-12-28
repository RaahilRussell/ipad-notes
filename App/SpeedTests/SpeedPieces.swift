import NotesCore
import PDFKit
import PencilKit
import SwiftUI
import XCTest
@testable import Notes

/// Times each piece of work by itself. `SpeedTests` times what a person feels; this shows where that time goes.
///
///     SPEED | piece | total | main | other | stall | times
///
/// Every number is "median (worst)" in milliseconds. "main" is work done by the main thread, and only that makes writing stutter.
/// "other" is work done by all other threads. Both count only time spent working, so waiting for the disk shows up in "total" alone.
/// "stall" is the longest stretch in which the main thread could not answer. "screen" pieces are the 0.25 s after something
/// happened, so compare them with "nothing happens".
@MainActor final class SpeedPieces: XCTestCase {
    @MainActor final class Piece {
        private struct Took { var total, main, other, stall: Double }
        let name: String
        private var rows: [Took] = []
        init(_ name: String) { self.name = name }

        private static func now() -> (wall: Double, main: Double, all: Double) {
            (CACurrentMediaTime() * 1000, Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6, Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)) / 1e6)
        }
        private func add(_ a: (wall: Double, main: Double, all: Double), _ stall: Double) {
            let b = Self.now(), main = b.main - a.main
            rows.append(Took(total: b.wall - a.wall, main: main, other: max(0, b.all - a.all - main), stall: stall))
        }
        /// Work that never waits.
        @discardableResult func run<T>(_ body: () throws -> T) rethrows -> T {
            let a = Self.now(), out = try body()
            add(a, Self.now().wall - a.wall)
            return out
        }
        /// Work that waits for other threads or for the screen.
        @discardableResult func wait<T>(_ body: @MainActor () async throws -> T) async rethrows -> T {
            let stall = SpeedTests.Stall()
            stall.reset()
            let a = Self.now(), out = try await body()
            add(a, stall.worst)
            return out
        }
        func screen() async { await wait { await SpeedPieces.pause(0.25) } }
        func report() {
            guard !rows.isEmpty else { return }
            func both(_ k: KeyPath<Took, Double>) -> String {
                let v = rows.map { $0[keyPath: k] }.sorted()
                return String(format: "%.2f (%.2f)", v[v.count / 2], v.last!)
            }
            print("SPEED | \(name) | total \(both(\.total)) | main \(both(\.main)) | other \(both(\.other)) | stall \(both(\.stall)) | \(rows.count)")
        }
    }

    private var window: UIWindow?
    private static let library = URL.applicationSupportDirectory.appendingPathComponent("Tests", isDirectory: true)
    static func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    private func memory(_ when: String) { print("SPEED | memory \(when) | \(String(format: "%.0f", SpeedTests.memory())) MB") }
    private func until(_ s: Double = 30, _ what: () -> Bool) async -> Bool {
        let end = CACurrentMediaTime() + s
        while !what() { if CACurrentMediaTime() > end { return false }; try? await Task.sleep(for: .milliseconds(1)) }
        return true
    }
    override func tearDown() async throws { window?.isHidden = true; window = nil }

    private func makeApp(_ name: String = UUID().uuidString) -> AppState {
        setenv("NOTES_TEST_LIBRARY", name, 1)
        return AppState()
    }
    private func show(_ app: AppState) {
        let w = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        w.rootViewController = UIHostingController(rootView: RootView().environment(app))
        w.makeKeyAndVisible()
        window = w
    }
    /// The editor on screen with one page holding this much ink.
    private func desk(strokes n: Int, items: [Item] = []) async throws -> (app: AppState, s: Session, c: PageCanvas) {
        let app = makeApp()
        app.model.indexDelay = 1000
        await app.start()
        show(app)
        let made = await app.model.create(title: "Speed"), s = try XCTUnwrap(made)
        let ready = await until { app.canvas.canvas?.items.page.id == s.current }
        XCTAssertTrue(ready)
        let c = app.canvas.canvas!
        if !items.isEmpty { s.change { $0.edit(s.current) { $0.items = items } } }
        if n > 0 { s.setDrawing(PKDrawing(strokes: Self.ink(n)), on: s.current) }
        await Self.pause(2.5)
        XCTAssertEqual(c.drawing.strokes.count, n)
        return (app, s, c)
    }
    /// Mostly pen, with some highlighter.
    private static func ink(_ n: Int) -> [PKStroke] {
        SpeedTests.strokes(n).enumerated().map { i, s in i % 10 == 9 ? PKStroke(ink: PKInk(.marker, color: .yellow), path: s.path) : s }
    }
    private static func math(_ n: Int) -> [Item] {
        let kinds = ["a% = % * 12 + 4", "a% * 3 / 7 =", "sqrt(a%) + sin(%) =", "3 km + % m =", "% * 1.5 - 2^3 ="]
        return (0..<n).map { i in
            .math(MathLine(frame: Rect(x: 40 + Double(i % 3) * 250, y: 60 + Double(i / 3) * 45, width: 220, height: 30), source: kinds[i % 5].replacingOccurrences(of: "%", with: "\(i - i % 5 + 1)")))
        }
    }

    // MARK: Ink

    private func write(strokes n: Int, _ page: String) async throws {
        let (app, s, c) = try await desk(strokes: n), more = SpeedTests.strokes(n + 20).suffix(20)
        let idle = Piece("\(page): nothing happens for 0.25 s"), hand = Piece("\(page): stroke handed over"), screen = Piece("\(page): screen after a stroke"), save = Piece("\(page): saving the stroke")
        let back = Piece("\(page): undo"), backScreen = Piece("\(page): screen after undo"), again = Piece("\(page): redo"), againScreen = Piece("\(page): screen after redo")
        for _ in 0..<5 { await idle.screen() }
        for k in more {
            // PencilKit draws the stroke first. That part is its own and is not counted.
            c.delegate?.canvasViewDidBeginUsingTool?(c)
            var d = c.drawing
            d.strokes.append(k)
            c.drawing = d
            await Self.pause(0.15)
            hand.run { c.delegate?.canvasViewDidEndUsingTool?(c); c.flush?() }
            await screen.screen()
            await save.wait { await s.save() }
            await Self.pause(0.1)
        }
        XCTAssertEqual(s.drawing(s.current)?.strokes.count, n + 20, "every stroke is kept")
        for _ in 0..<20 { back.run { app.undo(s) }; await backScreen.screen() }
        XCTAssertEqual(c.drawing.strokes.count, n)
        for _ in 0..<20 { again.run { app.redo(s) }; await againScreen.screen() }
        XCTAssertEqual(c.drawing.strokes.count, n + 20)
        [idle, hand, screen, save, back, backScreen, again, againScreen].forEach { $0.report() }
        memory("after writing, \(page.lowercased())")
    }
    func testStrokeOnAnEmptyPage() async throws { try await write(strokes: 0, "Empty page") }
    func testStrokeOnAFullPage() async throws { try await write(strokes: 1500, "Full page") }

    /// What each PencilKit call costs, to see which are worth avoiding.
    func testPencilKitCalls() async throws {
        let (_, _, c) = try await desk(strokes: 1500)
        let a = c.drawing, extra = SpeedTests.strokes(1501).last!, bytes = a.dataRepresentation()
        var b = a
        b.strokes.append(extra)
        let calls: [(String, () -> Void)] = [
            ("read canvas.drawing", { _ = c.drawing }), ("compare, one stroke more", { _ = a == b }), ("compare with itself", { _ = a == a }),
            ("read strokes", { _ = a.strokes }), ("count strokes", { _ = a.strokes.count }), ("filter strokes by kind", { _ = a.strokes.filter { $0.kind == .pen } }),
            ("a drawing from strokes", { _ = PKDrawing(strokes: a.strokes) }), ("scribble check", { _ = InkRules.scribble(b) }), ("eraser check", { _ = InkRules.isSame(a, b, [.pen]) }),
            ("into bytes", { _ = b.dataRepresentation() }), ("from bytes", { _ = try? PKDrawing(data: bytes) }),
        ]
        for (name, call) in calls {
            let p = Piece("1500 strokes: \(name)")
            for _ in 0..<20 { p.run(call) }
            p.report()
        }
        print("SPEED | 1500 strokes: size | \(bytes.count / 1024) KB")
    }

    func testErasingOnAFullPage() async throws {
        let (app, s, c) = try await desk(strokes: 1500)
        app.tools.pick(.eraser)
        app.tools.eraser = .stroke
        for (name, erases) in [("everything", Set(WritingKind.allCases)), ("pen only", [.pen])] {
            app.tools.erases = erases
            await Self.pause(0.3)
            let hand = Piece("Full page: erased a stroke, \(name)"), screen = Piece("Full page: screen after erasing, \(name)")
            for i in 0..<15 {
                let had = c.drawing.strokes.count
                c.delegate?.canvasViewDidBeginUsingTool?(c)
                var d = c.drawing
                d.strokes.remove(at: i * 20)
                c.drawing = d
                await Self.pause(0.15)
                hand.run { c.delegate?.canvasViewDidEndUsingTool?(c); c.flush?() }
                await screen.screen()
                XCTAssertEqual(s.drawing(s.current)?.strokes.count, had - 1)
            }
            hand.report()
            screen.report()
        }
    }

    func testLassoOnAFullPage() async throws {
        let (app, s, c) = try await desk(strokes: 1500)
        app.tools.pick(.lasso)
        await Self.pause(0.5)
        let choose = Piece("Full page: lasso chooses 1/4 of the ink"), lift = Piece("Full page: lasso picks it up"), step = Piece("Full page: lasso drags one step")
        let down = Piece("Full page: lasso puts it down"), screen = Piece("Full page: screen after lasso")
        func play(_ g: LassoPatterns.Loop, _ state: UIGestureRecognizer.State, _ path: [CGPoint]) { g.path = path; g.now = state; c.lasso.dragged(g) }
        for i in 0..<10 {
            c.lasso.clear()
            let g = LassoPatterns.Loop()
            g.zoom = c.zoomScale
            let around = (0...200).map { let a = Double($0) / 100 * .pi; return CGPoint(x: 400 + cos(a) * 200, y: 480 + sin(a) * 200) }
            play(g, .began, [around[0]])
            play(g, .changed, around)
            choose.run { play(g, .ended, around) }
            XCTAssertTrue(c.lasso.isPicking)
            await Self.pause(0.5)
            let from = CGPoint(x: 400, y: 480), way = i % 2 == 0 ? 1.0 : -1.0
            lift.run { play(g, .began, [from]) }
            await Self.pause(0.2)
            for n in 1...10 { step.run { play(g, .changed, [from, CGPoint(x: 400 + way * Double(n), y: 480)]) } }
            down.run { play(g, .ended, [from, CGPoint(x: 400 + way * 10, y: 480)]) }
            await screen.screen()
        }
        XCTAssertEqual(s.drawing(s.current)?.strokes.count, 1500)
        [choose, lift, step, down, screen].forEach { $0.report() }
    }

    // MARK: Turning pages

    func testTurningFullPages() async throws {
        let (app, s, _) = try await desk(strokes: 1500)
        let pages = (0..<9).map { _ in Page() }
        s.change { $0.insert(pages, at: 1) }
        for (i, p) in pages.enumerated() { s.setDrawing(PKDrawing(strokes: Array(Self.ink(1500 + i))), on: p.id) }
        await s.save()
        await app.model.close(s.id)
        let opened = await app.model.open(s.id), t = try XCTUnwrap(opened), order = t.editor.order
        await Self.pause(1.5)
        let near = Piece("Full pages: swipe until the next page shows"), rest = Piece("Full pages: 0.25 s from then on"), far = Piece("Full pages: jump to a page not in memory")
        func turn(_ p: PageID, _ piece: Piece) async throws {
            let c = try XCTUnwrap(app.canvas.canvas)
            await piece.wait {
                c.finishEditing()
                Task { await t.show(p) }
                let shown = await self.until { c.items.page.id == p }
                XCTAssertTrue(shown)
            }
        }
        for p in order.dropFirst() + order.dropLast().reversed() { try await turn(p, near); await rest.screen(); await Self.pause(0.6) }
        for i in [5, 0, 8, 2, 6, 0, 9, 3] { try await turn(order[i], far); await Self.pause(1) }
        [near, rest, far].forEach { $0.report() }
        memory("after turning full pages")

        // The steps of one turn, played one by one on the same canvas.
        let now = try XCTUnwrap(app.canvas.canvas)
        let snapshot = Piece("Turn, step 1: picture of the old page"), decode = Piece("Turn, step 2: ink from bytes (in the background)"), set = Piece("Turn, step 3: ink into the canvas")
        let layout = Piece("Turn, step 4: layout"), draw = Piece("Turn, step 5: PencilKit draws, 0.25 s")
        let bytes = [PKDrawing(strokes: Self.ink(1500)).dataRepresentation(), PKDrawing(strokes: Self.ink(1400)).dataRepresentation()], keep = now.delegate
        now.delegate = nil
        for i in 0..<12 {
            snapshot.run { _ = now.snapshotView(afterScreenUpdates: false) }
            let d = try decode.run { try PKDrawing(data: bytes[i % 2]) }
            set.run { now.drawing = d }
            layout.run { now.setNeedsLayout(); now.layoutIfNeeded() }
            await draw.screen()
        }
        now.delegate = keep
        [snapshot, decode, set, layout, draw].forEach { $0.report() }
    }

    func testLongPDFPieces() async throws {
        let app = makeApp()
        app.model.indexDelay = 1000
        await app.start()
        show(app)
        let url = SpeedTests.pdf(pages: 400)
        memory("before the PDF")
        let bring = Piece("400-page PDF: import until shown")
        for _ in 0..<3 {
            await bring.wait { await app.importPDF(url, into: nil) }
            await Self.pause(1.5)
        }
        bring.report()
        memory("after importing it 3 times")
        let s = try XCTUnwrap(app.model.session), c = try XCTUnwrap(app.canvas.canvas), order = s.editor.order
        let near = Piece("400-page PDF: swipe until the next page shows"), quick = Piece("400-page PDF: swipe again at once"), rest = Piece("400-page PDF: 0.25 s from then on"), far = Piece("400-page PDF: jump to a far page")
        func turn(_ p: PageID, _ piece: Piece) async {
            await piece.wait {
                c.finishEditing()
                Task { await s.show(p) }
                let shown = await self.until { c.items.page.id == p }
                XCTAssertTrue(shown)
            }
        }
        for i in 1...12 { await turn(order[i], near); await rest.screen(); await Self.pause(0.6) }
        for i in 13...24 { await turn(order[i], quick) }
        await Self.pause(1)
        for i in [200, 20, 399, 100, 300, 50] { await turn(order[i], far); await Self.pause(0.8) }
        [near, rest, quick, far].forEach { $0.report() }

        let zoom = Piece("400-page PDF: one step of a pinch"), after = Piece("400-page PDF: screen after a pinch step")
        for i in 0..<12 { zoom.run { c.setRelativeZoom(1.2 + CGFloat(i) * 0.1) }; await after.screen() }
        [zoom, after].forEach { $0.report() }
        memory("after turning and zooming the PDF")

        let read = Piece("400-page PDF: open the file"), small = Piece("PDF page: quick small picture"), sharp = Piece("PDF page: sharp picture (in the background)")
        for _ in 0..<5 { read.run { _ = PDFDocument(url: url)?.page(at: 0) } }
        let d = try XCTUnwrap(PDFDocument(url: url))
        for i in 0..<12 {
            let p = try XCTUnwrap(d.page(at: 100 + i))
            small.run { _ = PDFRender.image(p, pixels: CGSize(width: 600, height: 776)) }
            sharp.run { _ = PDFRender.image(p, pixels: CGSize(width: 2000, height: 2588)) }
        }
        [read, small, sharp].forEach { $0.report() }
    }

    // MARK: Documents and the library

    /// Pages with a little ink, written straight to disk.
    private static func document(_ title: String, pages n: Int, in disk: FolderDisk) throws -> DocumentStore {
        let ink = PKDrawing(strokes: SpeedTests.strokes(40)).dataRepresentation()
        var m = Manifest(title: title, date: Date()), changed: [PageID: PageContent] = [:]
        for i in 0..<n {
            var p = Page()
            p.items = [.text(TextBox(frame: Rect(x: 40, y: 40, width: 300, height: 0), text: "\(title) page \(i) about photosynthesis and rivers"))]
            m.pages.append(PageRef(id: p.id))
            changed[p.id] = PageContent(page: p, ink: ink)
        }
        let store = DocumentStore(disk: disk, id: m.id)
        _ = try store.save(m, changed: changed, inkChanged: Set(changed.keys), now: Date())
        return store
    }

    func testOpeningAndSavingLongDocuments() async throws {
        for n in [1, 100, 500] {
            let name = UUID().uuidString, disk = FolderDisk(root: Self.library.appendingPathComponent(name, isDirectory: true)), store = try Self.document("Long", pages: n, in: disk)
            let app = makeApp(name)
            app.model.indexDelay = 1000
            await app.start()
            show(app)
            await Self.pause(3)
            let open = Piece("\(n) pages: open"), screen = Piece("\(n) pages: screen after opening"), change = Piece("\(n) pages: stroke handed over"), after = Piece("\(n) pages: screen after a stroke"), save = Piece("\(n) pages: saving one stroke")
            for _ in 0..<8 {
                await open.wait { await app.model.open(store.id) }
                await screen.screen()
                await app.model.close(store.id)
                await Self.pause(0.3)
            }
            let opened = await app.model.open(store.id), s = try XCTUnwrap(opened)
            await Self.pause(1)
            let c = try XCTUnwrap(app.canvas.canvas), more = SpeedTests.strokes(60).suffix(20)
            for k in more {
                c.delegate?.canvasViewDidBeginUsingTool?(c)
                var d = c.drawing
                d.strokes.append(k)
                c.drawing = d
                await Self.pause(0.1)
                change.run { c.delegate?.canvasViewDidEndUsingTool?(c); c.flush?() }
                await after.screen()
                await save.wait { await s.save() }
            }
            [open, screen, change, after, save].forEach { $0.report() }
            window?.isHidden = true
        }
    }

    func testKeepingVersionsAndCleaningUp() async throws {
        let disk = FolderDisk(root: Self.library.appendingPathComponent(UUID().uuidString, isDirectory: true)), store = try Self.document("Versions", pages: 500, in: disk)
        let ink = PKDrawing(strokes: SpeedTests.strokes(1500)).dataRepresentation()
        func change() throws {
            let m = try store.open().manifest, r = m.pages[7]
            guard case .ready(let c) = store.load(r) else { return XCTFail("the page is gone") }
            _ = try store.save(m, changed: [r.id: PageContent(page: c.page, ink: ink)], inkChanged: [r.id], now: Date())
        }
        for _ in 0..<30 { try change(); try store.keepVersion() }
        let open = Piece("500 pages: read the page list"), save = Piece("500 pages: store one page (in the background)"), keep = Piece("500 pages, 30 versions: keepVersion"), hourly = Piece("500 pages, 30 versions: keepVersion, one an hour")
        let clean = Piece("500 pages, 30 versions: cleanUp"), whileOpen = Piece("500 pages, 30 versions: cleanUp while open")
        for _ in 0..<8 {
            try open.run { _ = try store.open() }
            try save.run { try change() }
            try keep.run { try store.keepVersion() }
            try change()
            try hourly.run { try store.keepVersion(apart: 3600) }
            try change()
            try whileOpen.run { try store.cleanUp(whileOpen: true) }
            try clean.run { try store.cleanUp() }
        }
        [open, save, keep, hourly, clean, whileOpen].forEach { $0.report() }
        XCTAssertEqual(try store.open().manifest.pages.count, 500)
    }

    func testStartAndSearchWith2000Notes() async throws {
        let name = UUID().uuidString, disk = FolderDisk(root: Self.library.appendingPathComponent(name, isDirectory: true))
        for i in 0..<2000 { _ = try Self.document("Note \(i)", pages: 1, in: disk) }
        let maker = makeApp(name)
        let first = Piece("2000 notes: first start, no library file"), build = Piece("2000 notes: read all for search")
        await first.wait { await maker.start() }
        await build.wait { let done = await until(180) { maker.model.search("photosynthesis 1999").count + maker.model.search("photosynthesis 0").count > 1 }; XCTAssertTrue(done) }
        // Writes library.json, and lets the search file be saved.
        maker.model.changeLibrary { $0.add(Folder(name: "Speed", color: RGBA(hex: 0x553C63))) }
        await Self.pause(20)
        [first, build].forEach { $0.report() }

        let ready = Piece("2000 notes: start until the library shows"), all = Piece("2000 notes: start until search is ready"), after = Piece("2000 notes: the 8 s after starting")
        var app = maker
        for _ in 0..<5 {
            app = makeApp(name)
            show(app)
            var work: Task<Void, Never>?
            await all.wait {
                await ready.wait {
                    work = Task { await app.start() }
                    let ok = await until { app.model.isReady }
                    XCTAssertTrue(ok)
                }
                await work!.value
            }
            await after.wait { await Self.pause(8) }
        }
        [ready, all, after].forEach { $0.report() }
        memory("with 2000 notes")

        for q in ["p", "note 1", "photosynthesis", "rivers 77", "nothing like this"] {
            let p = Piece("2000 notes: search “\(q)”")
            for _ in 0..<15 { p.run { _ = app.model.search(q) } }
            p.report()
        }
        for by in SortOrder.allCases {
            let p = Piece("2000 notes: list sorted by \(by.rawValue)")
            for _ in 0..<15 { p.run { _ = app.model.library.documents(on: .all, by: by) } }
            p.report()
        }
        let star = Piece("2000 notes: star a note"), screen = Piece("2000 notes: screen after a star"), id = try XCTUnwrap(app.model.library.entries.keys.first)
        for i in 0..<10 { star.run { app.model.changeLibrary { $0.setFavorite(id, i % 2 == 0) } }; await screen.screen() }
        [star, screen].forEach { $0.report() }
    }

    // MARK: Typed math

    func testMathOnAPage() async throws {
        for n in [20, 60, 200] {
            var page = Page()
            page.items = Self.math(n)
            let p = Piece("\(n) math lines: solve")
            for _ in 0..<20 { p.run { _ = page.solved() } }
            p.report()
        }
        let (_, s, c) = try await desk(strokes: 0, items: Self.math(60))
        let hand = Piece("60 math lines: stroke handed over"), screen = Piece("60 math lines: screen after a stroke"), letter = Piece("60 math lines: one letter typed"), after = Piece("60 math lines: screen after a letter")
        for k in SpeedTests.strokes(12) {
            c.delegate?.canvasViewDidBeginUsingTool?(c)
            var d = c.drawing
            d.strokes.append(k)
            c.drawing = d
            await Self.pause(0.1)
            hand.run { c.delegate?.canvasViewDidEndUsingTool?(c); c.flush?() }
            await screen.screen()
        }
        let last = try XCTUnwrap(s.editor.page(s.current)?.items.last)
        c.items.edit(last.id)
        await Self.pause(0.8)
        let v = try XCTUnwrap(c.items.subviews.compactMap { $0 as? UITextView }.first)
        for i in 0..<12 { letter.run { v.insertText("\(i % 10)") }; await after.screen() }
        c.finishEditing()
        [hand, screen, letter, after].forEach { $0.report() }
    }
}
