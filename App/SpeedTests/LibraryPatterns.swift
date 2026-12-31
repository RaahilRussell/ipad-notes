#if canImport(UIKit)
import NotesCore
import PDFKit
import PencilKit
import SwiftUI
import XCTest
@testable import Notes

/// PDFs, paper, sharing and zoom, with the real PDFKit and PencilKit.
/// From a plan written before the code was read (PLAN-library.md). Its expected results are not to be changed to match the app.
@MainActor final class LibraryPatterns: XCTestCase {
    // MARK: Helpers

    private func makeApp(_ name: String = UUID().uuidString) async -> AppState {
        setenv("NOTES_TEST_LIBRARY", name, 1)
        let a = AppState()
        await a.start()
        return a
    }
    private func show(_ app: AppState) -> UIWindow {
        let w = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        w.rootViewController = UIHostingController(rootView: RootView().environment(app))
        w.makeKeyAndVisible()
        return w
    }
    private func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    private func stroke(_ from: CGPoint, _ to: CGPoint, _ color: UIColor, width: CGFloat = 8) -> PKStroke {
        let points = (0...20).map { i in
            let t = CGFloat(i) / 20
            return PKStrokePoint(location: CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t), timeOffset: Double(t), size: CGSize(width: width, height: width), opacity: 1, force: 1, azimuth: 0, altitude: 1)
        }
        return PKStroke(ink: PKInk(.monoline, color: color), path: PKStrokePath(controlPoints: points, creationDate: Date()))
    }
    private func text(_ s: String, x: Double = 60, y: Double = 60, width: Double = 400) -> Item { .text(TextBox(frame: Rect(x: x, y: y, width: width, height: 0), text: s)) }

    /// A page as pixels, one for each point.
    private struct Pixels {
        let width: Int, height: Int, data: [UInt8]
        init(_ p: PDFPage) {
            let s = PDFRender.size(p)
            self.init(size: s) { c in UIColor.white.setFill(); c.fill(CGRect(origin: .zero, size: s)); c.translateBy(x: 0, y: s.height); c.scaleBy(x: 1, y: -1); p.draw(with: .cropBox, to: c) }
        }
        init(size: CGSize, _ body: (CGContext) -> Void) {
            width = Int(size.width.rounded()); height = Int(size.height.rounded())
            var d = [UInt8](repeating: 255, count: width * height * 4)
            let w = width, h = height
            d.withUnsafeMutableBytes { b in
                let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1)
                UIGraphicsPushContext(c); body(c); UIGraphicsPopContext()
            }
            data = d
        }
        func at(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) { let i = (y * width + x) * 4; return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2])) }
        /// The box around every pixel that passes, from 0 to 1 across the page.
        func box(_ pass: ((r: Int, g: Int, b: Int)) -> Bool) -> CGRect? {
            var a = (Int.max, Int.max), z = (-1, -1)
            for y in 0..<height { for x in 0..<width where pass(at(x, y)) { a = (min(a.0, x), min(a.1, y)); z = (max(z.0, x), max(z.1, y)) } }
            guard z.0 >= 0 else { return nil }
            return CGRect(x: Double(a.0) / Double(width), y: Double(a.1) / Double(height), width: Double(z.0 - a.0 + 1) / Double(width), height: Double(z.1 - a.1 + 1) / Double(height))
        }
        static func red(_ p: (r: Int, g: Int, b: Int)) -> Bool { p.r > 180 && p.g < 90 && p.b < 90 }
        static func blue(_ p: (r: Int, g: Int, b: Int)) -> Bool { p.b > 180 && p.r < 90 && p.g < 90 }
    }
    private func pdf(_ app: AppState, _ s: Session, _ pages: [PageID]) async throws -> PDFDocument {
        let made = await app.makePDF(s, pages: pages)
        return try XCTUnwrap(PDFDocument(url: try XCTUnwrap(made, "no PDF was made")))
    }
    private func strings(_ d: PDFDocument) -> [String] { (0..<d.pageCount).map { (d.page(at: $0)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines) } }
    private func save(_ d: Data, _ name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let u = folder.appendingPathComponent(name)
        try d.write(to: u)
        return u
    }
    /// 60 pages of mixed shapes. Each says "PAGE n" and has a red block off centre, so a turned or stretched page shows.
    private func difficultPDF() throws -> Data {
        let sizes = [CGSize(width: 612, height: 792), CGSize(width: 792, height: 612), CGSize(width: 612, height: 792), CGSize(width: 842, height: 1191), CGSize(width: 160, height: 90)]
        let d = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { c in
            for n in 1...60 {
                let s = sizes[(n - 1) % 5]
                c.beginPage(withBounds: CGRect(origin: .zero, size: s), pageInfo: [:])
                "PAGE \(n) zephyr\(n)x".draw(at: CGPoint(x: 10, y: 8), withAttributes: [.font: UIFont.systemFont(ofSize: 10)])
                UIColor(red: 1, green: 0, blue: 0, alpha: 1).setFill()
                c.fill(CGRect(x: s.width * 0.6, y: s.height * 0.3, width: s.width * 0.2, height: s.height * 0.1))
            }
        }
        let doc = try XCTUnwrap(PDFDocument(data: d))
        for i in stride(from: 2, to: 60, by: 5) { doc.page(at: i)!.rotation = 90 }
        return try XCTUnwrap(doc.dataRepresentation())
    }
    private func near(_ a: CGRect?, _ b: CGRect?, _ why: String, _ slack: Double = 0.025, line: UInt = #line) {
        guard let a, let b else { return XCTFail("\(why): nothing there", line: line) }
        for (x, y) in [(a.minX, b.minX), (a.minY, b.minY), (a.maxX, b.maxX), (a.maxY, b.maxY)] { XCTAssertEqual(x, y, accuracy: slack, why, line: line) }
    }

    // MARK: Cases

    /// A 14 wide gap in a 20 wide line stays open when the line gets thicker, and is still known after a move.
    func testErasedGapsStayErased() throws {
        var line = stroke(CGPoint(x: 100, y: 100), CGPoint(x: 500, y: 100), .red, width: 20)
        line.mask = UIBezierPath(cgPath: CGPath(rect: CGRect(x: 50, y: 50, width: 243, height: 100), transform: nil).union(CGPath(rect: CGRect(x: 307, y: 50, width: 250, height: 100), transform: nil)))
        func check(_ s: PKStroke, _ y: Int, _ why: String) {
            let i = PKDrawing(strokes: [s]).image(from: CGRect(x: 0, y: 0, width: 600, height: 600), scale: 1)
            let p = Pixels(size: CGSize(width: 600, height: 600)) { _ in UIColor.white.setFill(); UIRectFill(CGRect(x: 0, y: 0, width: 600, height: 600)); i.draw(at: .zero) }
            XCTAssertTrue(Pixels.red(p.at(200, y)) && Pixels.red(p.at(400, y)) && Pixels.red(p.at(103, y)) && Pixels.red(p.at(497, y)), why + ": the line")
            XCTAssertTrue(p.at(300, y).g > 230, why + ": the gap")
            XCTAssertEqual(s.visibleRanges.count, 2, why)
        }
        check(line, 100, "as erased")
        check(line.thickened(1.5), 100, "thicker")
        check(line.thickened(1.5).thickened(1.5), 100, "thicker twice")
        check(line.transformed(CGAffineTransform(translationX: 0, y: 300)), 400, "moved")
    }
    /// Three pages with a contents list and two links join a note of one page, as one step.
    func testAddingAPDFToANote() async throws {
        let made = try XCTUnwrap(PDFDocument(data: UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { c in
            for n in 1...3 { c.beginPage(); "PAGE \(n)".draw(at: CGPoint(x: 10, y: 8), withAttributes: [.font: UIFont.systemFont(ofSize: 10)]) }
        }))
        let root = PDFOutline(), entry = PDFOutline()
        entry.label = "Chapter Three"
        entry.destination = PDFDestination(page: made.page(at: 2)!, at: CGPoint(x: 0, y: 792))
        root.insertChild(entry, at: 0)
        made.outlineRoot = root
        // PDF places count from the bottom. These are 100 to 120 and 200 to 220 below the top.
        let inside = PDFAnnotation(bounds: CGRect(x: 100, y: 672, width: 80, height: 20), forType: .link, withProperties: nil)
        inside.action = PDFActionGoTo(destination: PDFDestination(page: made.page(at: 1)!, at: .zero))
        let web = PDFAnnotation(bounds: CGRect(x: 100, y: 572, width: 80, height: 20), forType: .link, withProperties: nil)
        web.action = PDFActionURL(url: URL(string: "https://example.com/a")!)
        made.page(at: 0)!.addAnnotation(inside)
        made.page(at: 0)!.addAnnotation(web)
        let url = try save(try XCTUnwrap(made.dataRepresentation()), "Three.pdf")

        let name = UUID().uuidString
        var app = await makeApp(name)
        await app.quickNote(in: nil)
        var s = try XCTUnwrap(app.model.session)
        let id = s.id, blank = s.current
        s.setDrawing(PKDrawing(strokes: [stroke(CGPoint(x: 50, y: 50), CGPoint(x: 300, y: 300), .blue)]), on: blank)
        await app.addPDF(url, to: s, after: blank)
        XCTAssertEqual(s.editor.order.count, 4)
        XCTAssertEqual(s.editor.order.first, blank)
        let pages = Array(s.editor.order.dropFirst())
        XCTAssertEqual(s.current, pages[0], "It shows the PDF's first page.")
        app.undo(s)
        XCTAssertEqual(s.editor.order, [blank])
        app.redo(s)
        XCTAssertEqual(s.editor.order, [blank] + pages)

        // The same after closing the app.
        await app.model.saveAll()
        app = await makeApp(name)
        await app.model.open(id)
        s = try XCTUnwrap(app.model.session)
        XCTAssertEqual(s.editor.order, [blank] + pages)
        await s.show(blank)
        XCTAssertEqual(s.drawing(blank)?.strokes.count, 1)
        await s.show(pages[0])
        let page = try XCTUnwrap(s.editor.page(pages[0])), shown = try XCTUnwrap(app.pdfs.page(page.background, in: s))
        XCTAssertEqual(shown.string?.trimmingCharacters(in: .whitespacesAndNewlines), "PAGE 1")
        let list = PDFContents.entries(shown.document, file: try XCTUnwrap(s.editor.files.first).id)
        XCTAssertEqual(list.map(\.title), ["Chapter Three"])
        XCTAssertEqual(list.first?.page, 2)
        let k = page.size.cg.width / 612
        XCTAssertEqual(PDFContents.link(at: CGPoint(x: 140 * k, y: 110 * k), on: shown, size: page.size.cg, reach: 4), .page(1))
        XCTAssertEqual(PDFContents.link(at: CGPoint(x: 140 * k, y: 210 * k), on: shown, size: page.size.cg, reach: 4), .web(URL(string: "https://example.com/a")!))
        XCTAssertNil(PDFContents.link(at: CGPoint(x: 400 * k, y: 400 * k), on: shown, size: page.size.cg, reach: 4))
    }

    /// A long PDF whose last pages are scans, as a new note: write on it, close, open, and share it.
    func testALongScannedPDF() async throws {
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let scan = UIGraphicsImageRenderer(size: CGSize(width: 1700, height: 2200)).image { c in
            UIColor(white: 0.93, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 1700, height: 2200))
            for n in 0..<40 { "Scanned line \(n) of an old handout".draw(at: CGPoint(x: 150, y: 120 + 50 * n), withAttributes: [.font: UIFont(name: "Times New Roman", size: 36)!]) }
        }
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { c in
            for n in 1...300 { c.beginPage(); if n > 295 { scan.draw(in: bounds) } else { "PAGE \(n)".draw(at: CGPoint(x: 60, y: 60), withAttributes: [.font: UIFont.systemFont(ofSize: 24)]) } }
        }
        let url = try save(data, "Long.pdf"), name = UUID().uuidString, start = Date()
        var app = await makeApp(name)
        await app.importPDF(url, into: nil)
        var s = try XCTUnwrap(app.model.session)
        print("PATTERN | a 300 page PDF (\(data.count / 1000) kB) opened in \(String(format: "%.2f", Date().timeIntervalSince(start))) s")
        XCTAssertEqual(s.editor.order.count, 300); XCTAssertEqual(s.editor.title, "Long")
        let id = s.id
        for n in [0, 150, 299] {
            let p = s.editor.order[n]
            await s.show(p)
            s.setDrawing(PKDrawing(strokes: [stroke(CGPoint(x: 100, y: 500), CGPoint(x: 600, y: 500), .blue, width: 12)]), on: p)
        }
        await app.model.saveAll()
        app = await makeApp(name)
        await app.model.open(id)
        s = try XCTUnwrap(app.model.session)
        for n in [0, 150, 299] { await s.show(s.editor.order[n]); XCTAssertEqual(s.drawing(s.editor.order[n])?.strokes.count, 1, "page \(n + 1)") }
        let again = Date(), out = try await pdf(app, s, s.editor.order)
        print("PATTERN | shared again in \(String(format: "%.1f", Date().timeIntervalSince(again))) s")
        XCTAssertEqual(out.pageCount, 300)
        XCTAssertTrue(out.page(at: 150)!.string?.contains("PAGE 151") == true, "its words can still be selected")
        for n in [0, 150, 299] { let p = Pixels(out.page(at: n)!).at(Int(262), Int(375)); XCTAssertGreaterThan(p.b, p.r + 60, "the ink is not on page \(n + 1): \(p)") }
        let gray = Pixels(out.page(at: 299)!).at(20, 20); XCTAssertLessThan(gray.r, 245, "the scan is missing")
    }
    func testCase35_ADifficultPDF() async throws {
        let name = UUID().uuidString, data = try difficultPDF(), url = try save(data, "Hard.pdf"), source = try XCTUnwrap(PDFDocument(data: data))
        var app = await makeApp(name)
        await app.importPDF(url, into: nil)
        var s = try XCTUnwrap(app.model.session)
        let first = s.editor.order
        XCTAssertEqual(first.count, 60)
        // Ink over the red block of pages 1, 30 and 60.
        for n in [1, 30, 60] {
            await s.show(first[n - 1])
            let size = try XCTUnwrap(s.editor.page(first[n - 1])).size, block = try XCTUnwrap(Pixels(source.page(at: n - 1)!).box(Pixels.red))
            let y = block.midY * size.height
            s.setDrawing(PKDrawing(strokes: [stroke(CGPoint(x: block.minX * size.width, y: y), CGPoint(x: block.maxX * size.width, y: y), UIColor(red: 0, green: 0, blue: 1, alpha: 1), width: 4)]), on: first[n - 1])
        }
        s.change { $0.setBookmark(first[29], "30") }
        s.change { $0.trash(first[1], date: Date()) }
        let grid = Page(size: .letter, paper: Paper(style: .grid, color: .white)), at = try XCTUnwrap(s.editor.order.firstIndex(of: first[29])) + 1
        s.change { $0.insert([grid], at: at) }
        await app.model.saveAll()
        let id = s.id
        app = await makeApp(name)
        let opened = await app.model.open(id)
        s = try XCTUnwrap(opened)
        XCTAssertEqual(s.editor.bookmark(first[29]), "30")
        let out = try await pdf(app, s, s.editor.order), order = [1] + Array(3...30) + [0] + Array(31...60)
        XCTAssertEqual(out.pageCount, 60)
        for (i, n) in order.enumerated() {
            let p = try XCTUnwrap(out.page(at: i))
            guard n > 0 else { XCTAssertFalse((p.string ?? "").contains("PAGE")); continue }
            let was = try XCTUnwrap(source.page(at: n - 1)), a = PDFRender.size(p), b = PDFRender.size(was)
            XCTAssertTrue((p.string ?? "").contains("zephyr\(n)x"), "place \(i + 1) should hold page \(n)")
            XCTAssertEqual(a.width, b.width, accuracy: 1, "page \(n)"); XCTAssertEqual(a.height, b.height, accuracy: 1, "page \(n)")
            guard n < 11 || [1, 30, 60].contains(n) else { continue }
            let got = Pixels(p), want = Pixels(was)
            near(got.box(Pixels.red), want.box(Pixels.red), "page \(n) is upright and not stretched")
            if [1, 30, 60].contains(n) {
                let ink = try XCTUnwrap(got.box(Pixels.blue), "the ink on page \(n) is missing"), block = want.box(Pixels.red)!
                XCTAssertEqual(ink.midX, block.midX, accuracy: 0.03, "ink on page \(n)"); XCTAssertEqual(ink.midY, block.midY, accuracy: 0.03, "ink on page \(n)")
            }
        }
        XCTAssertEqual(try Data(contentsOf: url), data, "the original file")
        XCTAssertEqual(try s.store.readFile(try XCTUnwrap(s.editor.files.first)), data, "the app's own copy")
        // PDF text can be searched (case 11).
        for _ in 0..<100 where app.model.search("zephyr57x").isEmpty { await pause(0.2) }
        XCTAssertEqual(app.model.search("ZEPHYR57X").map(\.page), [first[56]])
    }

    func testCase36_BadPDFs() async throws {
        let app = await makeApp(), good = try difficultPDF()
        let lockedURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).pdf")
        XCTAssertTrue(try XCTUnwrap(PDFDocument(data: good)).write(to: lockedURL, withOptions: [.userPasswordOption: "a", .ownerPasswordOption: "b"]))
        let bad = [("Empty.pdf", Data()), ("Text.pdf", Data("hello, not a PDF".utf8)), ("Locked.pdf", try Data(contentsOf: lockedURL))]
        for (name, data) in bad {
            app.model.notice = nil
            await app.importPDF(try save(data, name), into: nil)
            XCTAssertNotNil(app.model.notice, "\(name) gives no reason")
            XCTAssertTrue(app.model.library.entries.isEmpty, "\(name) left a cover")
        }
        // PDFKit can repair some cut files. Either way there must be no cover that cannot be used.
        app.model.notice = nil
        await app.importPDF(try save(good.prefix(good.count / 2), "Half.pdf"), into: nil)
        if let s = app.model.session {
            let first = await app.picture(s.current, in: s)
            XCTAssertNotNil(first?.pdf, "a cut-off PDF became a document with nothing in it")
            await app.model.trash(s.id)
        } else { XCTAssertNotNil(app.model.notice) }
        let before = app.model.library.documents(on: .all).count, url = try save(good, "Good.pdf")
        await app.importPDF(url, into: nil)
        let a = try XCTUnwrap(app.model.session)
        await app.importPDF(url, into: nil)
        let b = try XCTUnwrap(app.model.session)
        XCTAssertNotEqual(a.id, b.id); XCTAssertEqual(app.model.library.documents(on: .all).count, before + 2)
        b.setDrawing(PKDrawing(strokes: [stroke(.zero, CGPoint(x: 50, y: 50), .blue)]), on: b.current)
        XCTAssertNil(a.drawing(a.current), "writing on one leaves the other alone")
    }

    /// Case 37, and the last stroke before sharing.
    func testCase37_ThisPageAndTheWholeDocument() async throws {
        let app = await makeApp(), styles: [PaperStyle] = [.blank, .lined, .grid, .music, .cornell]
        let pages = (1...5).map { n in var p = Page(size: n == 2 ? PageSize.a4.turned : .letter, paper: Paper(style: styles[n - 1], color: n == 3 ? .grey : .white)); p.items = [text("mark\(n)")]; return p }
        let made = await app.model.create(title: "Five", pages: pages), s = try XCTUnwrap(made), w = show(app)
        defer { w.isHidden = true }
        s.change { $0.move(pages[2].id, to: 0) }
        s.change { $0.move(pages[4].id, to: 3) }
        s.change { $0.trash(pages[4].id, date: Date()) }
        await s.show(pages[1].id)
        await pause(1)
        let c = try XCTUnwrap(app.canvas.canvas), clean = Pixels(try await pdf(app, s, [s.current]).page(at: 0)!)
        // A chosen box and an open keyboard leave no trace in the PDF.
        c.items.select(pages[1].items[0].id)
        let chosen = Pixels(try await pdf(app, s, [s.current]).page(at: 0)!)
        XCTAssertEqual(chosen.data, clean.data, "the selection is in the PDF")
        c.items.edit(pages[1].items[0].id)
        let typing = Pixels(try await pdf(app, s, [s.current]).page(at: 0)!)
        XCTAssertEqual(typing.data, clean.data, "the typing cursor is in the PDF")
        // Drawn, then shared with no wait.
        c.delegate?.canvasViewDidBeginUsingTool?(c)
        c.drawing = PKDrawing(strokes: [stroke(CGPoint(x: 200, y: 400), CGPoint(x: 600, y: 400), UIColor(red: 0, green: 0, blue: 1, alpha: 1))])
        c.delegate?.canvasViewDidEndUsingTool?(c)
        let one = try await pdf(app, s, [s.current])
        XCTAssertEqual(one.pageCount, 1); XCTAssertEqual(strings(one), ["mark2"])
        let ink = try XCTUnwrap(Pixels(one.page(at: 0)!).box(Pixels.blue), "the last stroke is missing")
        XCTAssertEqual(ink.midX, 400 / 1123, accuracy: 0.02); XCTAssertEqual(ink.midY, 400 / 794, accuracy: 0.02)
        let order = s.editor.order, undo = s.editor.canRedo, all = try await pdf(app, s, order)
        XCTAssertEqual(strings(all), ["mark3", "mark1", "mark2", "mark4"])
        XCTAssertEqual(all.page(at: 2)!.bounds(for: .cropBox).width, 1123 * 0.75, accuracy: 1)
        XCTAssertEqual(s.editor.order, order); XCTAssertEqual(s.editor.canRedo, undo); XCTAssertEqual(s.current, pages[1].id)
    }

    func testCase18_EveryPaperInThePDF() async throws {
        let app = await makeApp()
        let colors: [PaperColor: (Int, Int, Int)] = [.cream: (255, 254, 250), .white: (255, 255, 255), .grey: (236, 236, 234), .dark: (36, 34, 31)]
        for size in [PageSize.letter, PageSize.a5.turned] {
            let all = PaperStyle.allCases.flatMap { s in PaperColor.allCases.map { Paper(style: s, color: $0) } }
            let made = await app.model.create(title: "Papers", pages: all.map { Page(size: size, paper: $0) }), s = try XCTUnwrap(made)
            let d = try await pdf(app, s, s.editor.order)
            for (i, paper) in all.enumerated() {
                let p = Pixels(d.page(at: i)!), name = "\(paper.color) \(paper.style)", back = colors[paper.color]!, corner = p.at(3, 3)
                for (x, y) in [(corner.r, back.0), (corner.g, back.1), (corner.b, back.2)] { XCTAssertEqual(Double(x), Double(y), accuracy: 4, "\(name): paper color") }
                let marks = p.box { abs($0.r - corner.r) + abs($0.g - corner.g) + abs($0.b - corner.b) > 12 }
                // A5 is not a whole number of dots wide, so the last column of dots is only partly page.
                guard paper.style != .blank else { XCTAssertTrue(marks == nil || marks!.minX > 0.995, "\(name): \(String(describing: marks))"); continue }
                let gap = paper.spacing * 96 / 25.4, m = try XCTUnwrap(marks, "\(name): no pattern")
                XCTAssertGreaterThan(m.maxX, 1 - 1.1 * gap / size.width, "\(name) reaches the right edge")
                if paper.style != .dotted, paper.style != .grid { XCTAssertLessThan(m.minX, 0.01, "\(name) reaches the left edge") }
                XCTAssertGreaterThan(m.maxY, paper.style == .cornell || paper.style == .music ? 0.6 : 1 - 1.1 * gap / size.height, "\(name) reaches the bottom")
            }
            // Pattern and colors are still there from disk.
            await app.model.saveAll()
            for (p, paper) in zip(s.editor.order, all) { if case .ready(let c) = s.store.load(s.editor.ref(p)!) { XCTAssertEqual(c.page.paper, paper) } else { XCTFail("a page did not save") } }
        }
    }
    /// White ink from light paper stays white when the paper is made dark, and is white again on light paper.
    func testWhiteInkStaysWhiteWhenThePaperChanges() async throws {
        let app = await makeApp()
        let made = await app.model.create(title: "White", pages: [Page(paper: Paper(style: .blank, color: .cream))]), s = try XCTUnwrap(made), page = s.current
        let red = UIColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)
        s.setDrawing(PKDrawing(strokes: [stroke(CGPoint(x: 100, y: 200), CGPoint(x: 700, y: 200), .black, width: 20), stroke(CGPoint(x: 100, y: 400), CGPoint(x: 700, y: 400), .white, width: 20), stroke(CGPoint(x: 100, y: 600), CGPoint(x: 700, y: 600), red, width: 20)]), on: page) { p in
            p.items = [.shape(PageShape(kind: .line, start: Point(100, 800), end: Point(700, 800), width: 20, color: RGBA(1, 1, 1)))]
        }
        func look() async throws -> [Double] { let p = Pixels(try await pdf(app, s, [page]).page(at: 0)!); return [150.0, 300, 600].map { let c = p.at(300, Int($0)); return Double(c.r + c.g + c.b) } }
        func colors() -> [RGBA] { s.drawing(page)!.strokes.map { RGBA(Color(uiColor: $0.ink.color)) } }
        let before = colors()
        s.setPaperColor(.dark, on: page)
        var now = try await look()
        XCTAssertGreaterThan(now[0], 450); XCTAssertGreaterThan(now[1], 700); XCTAssertGreaterThan(now[2], 700)
        // From disk too, where colors may be rounded.
        let data = s.drawing(page)!.dataRepresentation()
        s.setDrawing(try PKDrawing(data: data), on: page)
        s.setPaperColor(.white, on: page)
        now = try await look()
        XCTAssertLessThan(now[0], 150); XCTAssertGreaterThan(now[1], 700); XCTAssertGreaterThan(now[2], 700)
        for (a, b) in zip(before, colors()) { XCTAssertEqual(a.red, b.red, accuracy: 0.01); XCTAssertEqual(a.green, b.green, accuracy: 0.01); XCTAssertEqual(a.blue, b.blue, accuracy: 0.01) }
        app.undo(s); app.undo(s); app.undo(s)
        XCTAssertEqual(colors(), before); XCTAssertEqual(s.editor.page(page)?.paper.color, .cream)
    }
    /// "Ink keeps its chosen colour", on every paper colour.
    func testCase18_InkKeepsItsColorOnEveryPaper() async throws {
        continueAfterFailure = true
        let app = await makeApp()
        for paper in PaperColor.allCases {
            let made = await app.model.create(title: "Ink", pages: [Page(paper: Paper(style: .blank, color: paper))]), s = try XCTUnwrap(made)
            s.setDrawing(PKDrawing(strokes: [stroke(CGPoint(x: 100, y: 200), CGPoint(x: 700, y: 200), .black, width: 20), stroke(CGPoint(x: 100, y: 400), CGPoint(x: 700, y: 400), .white, width: 20)]), on: s.current)
            let p = Pixels(try await pdf(app, s, [s.current]).page(at: 0)!), black = p.at(300, 150), white = p.at(300, 300)
            // The owner decided on 28 December 2026: on dark paper, black ink must be light enough to read. The stored color stays.
            if paper == .dark {
                XCTAssertGreaterThan(black.r + black.g + black.b, 450, "black ink on dark paper is \(black)")
                XCTAssertEqual(s.drawing(s.current)?.strokes.first?.ink.color, .black)
            } else { XCTAssertLessThan(black.r + black.g + black.b, 150, "black ink on \(paper) paper is \(black)") }
            XCTAssertGreaterThan(white.r + white.g + white.b, 700, "white ink on \(paper) paper is \(white)")
        }
    }

    func testCase10_HostileNamesStillShare() async throws {
        continueAfterFailure = true
        let app = await makeApp()
        for name in [#"a/b\c:d"#, "..", ".", ".hidden", "con", "👩‍👩‍👧 é ßÅ", "مرحبا", String(repeating: "a", count: 300), String(repeating: "é👩‍👩‍👧", count: 60), "\"quotes\" & <b>"] {
            let made = await app.model.create(title: name), s = try XCTUnwrap(made), url = await app.makePDF(s, pages: s.editor.order)
            XCTAssertNotNil(url.flatMap { PDFDocument(url: $0) }, "a document named “\(name.prefix(20))” cannot be shared")
        }
    }
    func testCase26_LongTextIsAllInThePDF() async throws {
        let app = await makeApp(), made = await app.model.create(title: "Long"), s = try XCTUnwrap(made)
        let body = "Привет 你好 👩🏽‍🔬\n\n" + String(repeating: "q", count: 2000)
        s.change { $0.edit(s.current) { $0.items = [self.text(body, x: 40, y: 10, width: 740)] } }
        for width in [740.0, 600, 740] {
            s.change { $0.edit(s.current) { p in if case .text(var t) = p.items[0] { t.frame.width = width; p.items[0] = .text(t) } } }
            guard width == 740 else { continue }
            let words = strings(try await pdf(app, s, [s.current]))[0]
            XCTAssertEqual(words.filter { $0 == "q" }.count, 2000)
            XCTAssertTrue(words.contains("Привет") && words.contains("你好"))
        }
    }
    func testCase33_MathIsLiveInThePDFAndAfterOpening() async throws {
        let name = UUID().uuidString
        var app = await makeApp(name)
        let made = await app.model.create(title: "Circle"), s = try XCTUnwrap(made)
        func line(_ t: String, _ y: Double) -> Item { .math(MathLine(frame: Rect(x: 60, y: y, width: 300, height: 30), source: t)) }
        s.change { $0.edit(s.current) { $0.items = [line("r = 4", 100), line("pi*r^2 =", 160)] } }
        let before = strings(try await pdf(app, s, [s.current]))[0]
        XCTAssertTrue(before.contains("50.265"), before)
        s.change { $0.edit(s.current) { p in if case .math(var m) = p.items[0] { m.source = "r = 5"; p.items[0] = .math(m) } } }
        let now = strings(try await pdf(app, s, [s.current]))[0]
        XCTAssertTrue(now.contains("78.539") && !now.contains("50.265"), now)
        await app.model.saveAll()
        app = await makeApp(name)
        let opened = await app.model.open(s.id), t = try XCTUnwrap(opened), after = strings(try await pdf(app, t, [t.current]))[0]
        XCTAssertTrue(after.contains("78.539"), after)
        for _ in 0..<50 where app.model.search("r^2").isEmpty { await pause(0.2) }
        XCTAssertEqual(app.model.search("r^2").map(\.document), [s.id])
        // The answer is blue.
        let answer = ItemDrawing.math(MathLine(frame: Rect(x: 0, y: 0, width: 9, height: 9), source: "2+3="), NotebookMath.solve(["2+3="])[0], dark: false)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        (answer.attribute(.foregroundColor, at: answer.length - 1, effectiveRange: nil) as? UIColor)?.getRed(&r, green: &g, blue: &b, alpha: nil)
        XCTAssertGreaterThan(b, max(r, g))
    }
    func testCase24_ZoomStopsAtTheWholePageAndAt400() async throws {
        continueAfterFailure = true
        let app = await makeApp()
        for size in [PageSize.letter, PageSize.a4.turned, PageSize.a5] {
            let made = await app.model.create(title: "Zoom", size: size), w = show(app)
            _ = try XCTUnwrap(made)
            await pause(1)
            let c = try XCTUnwrap(app.canvas.canvas)
            for _ in 0..<30 { app.canvas.step(0.25); await pause(0.01) }
            XCTAssertEqual(c.zoomScale / c.fit, 4, accuracy: 0.01)
            for _ in 0..<30 { app.canvas.step(-0.25); await pause(0.01) }
            let shown = CGSize(width: size.width * c.zoomScale, height: size.height * c.zoomScale), room = CGSize(width: c.bounds.width - 40, height: c.bounds.height - c.topRoom - 20)
            XCTAssertTrue(shown.width <= room.width + 1 && shown.height <= room.height + 1, "the whole page can be seen")
            // The smallest page still fills the room one way: no smaller than "the whole page".
            XCTAssertGreaterThan(max(shown.width / min(room.width, 1000), shown.height / room.height), 0.97, "the page gets smaller than the whole page needs")
            w.isHidden = true
        }
    }

    // MARK: P8: the PDF is the document, and looking changes nothing

    private enum Act: CaseIterable { case ink, words, math, add, addPDF, move, trash, putBack, undo, redo, paper, zoom, turn, search, select, share, tab, sleep }
    private struct State: Equatable { var order: [PageID], trashed: [PageID], items: [PageID: [Item]], strokes: [PageID: Int], title: String, undo: Bool, redo: Bool }
    private func state(_ s: Session) async -> State {
        var items: [PageID: [Item]] = [:], strokes: [PageID: Int] = [:]
        for p in s.editor.order {
            if let page = s.editor.page(p) { items[p] = page.items; strokes[p] = s.drawing(p)?.strokes.count ?? 0 } else if case .ready(let c) = s.store.load(s.editor.ref(p)!) { items[p] = c.page.items; strokes[p] = c.ink.flatMap { try? PKDrawing(data: $0) }?.strokes.count ?? 0 }
        }
        return State(order: s.editor.order, trashed: s.editor.trashed, items: items, strokes: strokes, title: s.editor.title, undo: s.editor.canUndo, redo: s.editor.canRedo)
    }
    private func run(_ steps: [(act: Act, a: Int, b: Int)]) async throws -> String? {
        let name = UUID().uuidString, app = await makeApp(name), source = try difficultPDF()
        let made = await app.model.create(title: "other"), other = try XCTUnwrap(made)
        await app.importPDF(try save(source, "Ten.pdf"), into: nil)
        let s = try XCTUnwrap(app.model.session), w = show(app)
        defer { w.isHidden = true }
        for p in s.editor.order.dropFirst(5) { s.change { $0.trash(p, date: Date()) } }
        await pause(0.3)
        for (i, x) in steps.enumerated() {
            if app.model.current != s.id { _ = await app.model.open(s.id) }
            await s.show(s.current)
            let p = s.current, order = s.editor.order, any = order[x.a % order.count], c = app.canvas.canvas
            // A place of its own for each step, below the PDF's heading, or the words could not be read back.
            let slot = Rect(x: 5 + Double(i / 7 % 5) * 40, y: 30 + Double(i % 7) * 12, width: 39, height: 0)
            let looking = [.zoom, .turn, .search, .select, .share, .tab, .sleep].contains(x.act)
            await app.model.saveAll()
            let before = looking ? await state(s) : nil, edited = app.model.library.entries[s.id]?.modified
            switch x.act {
            case .ink: s.setDrawing(PKDrawing(strokes: (s.drawing(p)?.strokes ?? []) + [stroke(CGPoint(x: 10 + x.a % 80, y: 20 + x.b % 60), CGPoint(x: 100, y: 60), .blue)]), on: p)
            case .words: s.change { $0.edit(p) { var t = TextBox(frame: slot, text: "word\(i)w"); t.size = 8; $0.items.append(.text(t)) } }
            case .math: s.change { $0.edit(p) { var m = MathLine(frame: slot, source: "\(i)+1="); m.size = 5; $0.items.append(.math(m)) } }
            case .add: let n = Page(size: x.a % 2 == 0 ? .letter : PageSize.a5.turned, paper: Paper(style: .grid, color: x.b % 2 == 0 ? .grey : .cream)); s.change { $0.insert([n], at: x.b % (order.count + 1)) }; await s.show(n.id)
            case .addPDF: if let q = s.editor.trashed.first { s.change { $0.putBack(q) } }
            case .move: s.change { $0.move(any, to: x.b % order.count) }
            case .trash: s.change { $0.trash(any, date: Date()) }
            case .putBack: if let q = s.editor.trashed.last { s.change { $0.putBack(q) } }
            case .undo: s.undo()
            case .redo: s.redo()
            case .paper: s.change { $0.edit(p) { $0.paper.style = PaperStyle.allCases[x.a % 6] } }
            case .zoom: app.canvas.step([-1, 1.5, 3][x.a % 3])
            case .turn: await s.show(any)
            case .search: _ = app.model.search("word")
            case .select: if let id = s.editor.page(p)?.items.first?.id { c?.items.select(id) }
            case .share: _ = await app.makePDF(s, pages: [any])
            case .tab: _ = await app.model.open(other.id); await pause(0.05)
            case .sleep: await pause(0.3)
            }
            if let before {
                await app.model.saveAll()
                let after = await state(s)
                if after != before { return "\(x.act) changed the document, step \(i + 1)" }
                if app.model.library.entries[s.id]?.modified != edited { return "\(x.act) changed “last edited”, step \(i + 1)" }
            }
        }
        if app.model.current != s.id { _ = await app.model.open(s.id) }
        let now = await state(s), d = try await pdf(app, s, s.editor.order)
        guard d.pageCount == now.order.count else { return "the PDF has \(d.pageCount) pages, not \(now.order.count)" }
        for (i, p) in now.order.enumerated() {
            await s.show(p)
            guard let page = s.editor.page(p), let out = d.page(at: i) else { return "page \(i + 1) cannot be read" }
            let size = PDFRender.size(out), said = out.string ?? ""
            if abs(size.width - page.size.width * 0.75) > 1 || abs(size.height - page.size.height * 0.75) > 1 { return "page \(i + 1) has the wrong size" }
            if let b = page.background, !said.contains("zephyr\(b.page + 1)x") { return "page \(i + 1) should be PDF page \(b.page + 1)" }
            for case .text(let t) in page.items where t.frame.y < page.size.height - 30 && !said.contains(t.text) { return "“\(t.text)” is missing from page \(i + 1)" }
            if (Pixels(out).box(Pixels.blue) != nil) != ((now.strokes[p] ?? 0) > 0), page.items.isEmpty { return "the ink of page \(i + 1) is wrong" }
            let alone = try await pdf(app, s, [p])
            if Pixels(alone.page(at: 0)!).data != Pixels(out).data { return "page \(i + 1) shared alone looks different from the whole document" }
        }
        let after = await state(s)
        if after != now { return "sharing changed the document" }
        await app.model.saveAll()
        let again = await makeApp(name), opened = await again.model.open(s.id)
        guard let opened else { return "it does not open again" }
        var back = await state(opened)
        back.undo = now.undo; back.redo = now.redo      // undo steps are not promised across launches
        return back == now ? nil : "it is not the same after opening the app again"
    }
    func testP8_AnySequence() async throws {
        continueAfterFailure = true
        for seed in 1...10 as ClosedRange<UInt64> {
            var z = seed &* 0x9E37_79B9_7F4A_7C15
            func roll(_ n: Int) -> Int { z ^= z << 13; z ^= z >> 7; z ^= z << 17; return Int(z % UInt64(n)) }
            var steps = (0..<(8 + roll(18))).map { _ in (act: Act.allCases[roll(Act.allCases.count)], a: roll(1000), b: roll(1000)) }
            guard var why = try await run(steps) else { continue }
            // Cut it down to a short sequence that still fails.
            var i = 0
            while i < steps.count { var fewer = steps; fewer.remove(at: i); if let w = try await run(fewer) { steps = fewer; why = w } else { i += 1 } }
            XCTFail("seed \(seed): \(why). Shortest found: \(steps.map { "\($0.act)(\($0.a),\($0.b))" }.joined(separator: " "))")
        }
    }
}
#endif
