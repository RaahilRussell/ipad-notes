#if canImport(UIKit)
import NotesCore
import PDFKit
import PencilKit
import XCTest
@testable import Notes

/// Shared PDFs: sharp ink, links, contents and words that can be searched.
@MainActor final class PDFExportPatterns: XCTestCase {
    private func makeApp() async -> AppState {
        setenv("NOTES_TEST_LIBRARY", UUID().uuidString, 1)
        let a = AppState()
        await a.start()
        return a
    }
    private func file(_ d: Data, _ name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let u = folder.appendingPathComponent(name)
        try d.write(to: u)
        return u
    }
    private func export(_ app: AppState, _ s: Session, _ pages: [PageID]? = nil) async throws -> PDFDocument {
        let u = await app.makePDF(s, pages: pages ?? s.editor.order)
        return try XCTUnwrap(PDFDocument(url: try XCTUnwrap(u, "no PDF was made")))
    }
    private func keep(_ i: UIImage, _ name: String) { let a = XCTAttachment(image: i); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func picture(_ size: CGSize, _ scale: CGFloat, _ body: (CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = scale; f.opaque = true; f.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: f).image { c in UIColor.white.setFill(); c.fill(CGRect(origin: .zero, size: size)); body(c.cgContext) }
    }
    private func bytes(_ i: UIImage) -> [UInt8] {
        let g = i.cgImage!, w = g.width, h = g.height
        var b = [UInt8](repeating: 0, count: w * h * 4)
        b.withUnsafeMutableBytes { p in
            CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return b
    }
    /// How many pictures a PDF page has.
    private func pictures(_ p: PDFPage) -> Int {
        var r: CGPDFDictionaryRef?, x: CGPDFDictionaryRef?
        guard let d = p.pageRef?.dictionary, CGPDFDictionaryGetDictionary(d, "Resources", &r), let r, CGPDFDictionaryGetDictionary(r, "XObject", &x), let x else { return 0 }
        var n = 0
        CGPDFDictionaryApplyBlock(x, { _, o, _ in
            var s: CGPDFStreamRef?, name: UnsafePointer<CChar>?
            if CGPDFObjectGetValue(o, .stream, &s), let s, let d = CGPDFStreamGetDictionary(s), CGPDFDictionaryGetName(d, "Subtype", &name), let name, String(cString: name) == "Image" { n += 1 }
            return true
        }, nil)
        return n
    }

    // MARK: Ink

    private func point(_ x: Double, _ y: Double, _ w: Double, angle: Double = 0, opacity: Double = 1) -> PKStrokePoint {
        PKStrokePoint(location: CGPoint(x: x, y: y), timeOffset: 0, size: CGSize(width: w, height: w), opacity: opacity, force: 1, azimuth: angle, altitude: 1)
    }
    private func stroke(_ t: PKInkingTool.InkType, _ c: UIColor, _ p: [PKStrokePoint], _ move: CGAffineTransform = .identity, _ mask: UIBezierPath? = nil) -> PKStroke {
        PKStroke(ink: PKInk(t, color: c), path: PKStrokePath(controlPoints: p, creationDate: Date()), transform: move, mask: mask)
    }
    private func wave(_ y: Double, _ width: (Double) -> Double, angle: Double = 0, opacity: Double = 1) -> [PKStrokePoint] {
        (0...80).map { i in let t = Double(i) / 80; return point(60 + t * 640, y + 26 * sin(t * 25), width(t), angle: angle, opacity: opacity) }
    }

    func testInkInThePDFLooksLikeInkOnThePage() async throws {
        continueAfterFailure = true
        let hole = UIBezierPath(rect: CGRect(x: 0, y: 500, width: 300, height: 100))
        hole.append(UIBezierPath(rect: CGRect(x: 330, y: 500, width: 500, height: 100)))
        // How far each may be from PencilKit's own picture. A highlighter has one shade here, and soft edges and streaks there.
        let turns = (0...50).map { (i: Int) -> PKStrokePoint in point(60 + Double(i / 3) * 38, i / 3 % 2 == 0 ? 370 : 430, 7) }
        let loops = (0...90).map { (i: Int) -> PKStrokePoint in let t = Double(i) / 90 * 24; return point(70 + t * 22 + 16 * cos(t * 2), 480 + 20 * sin(t * 2), 3.4) }
        let kinds: [(name: String, most: Double, shapes: Bool, stroke: PKStroke)] = [
            ("pen", 0.06, true, stroke(.pen, .black, wave(70) { 3.6 + 1.5 * sin($0 * 20) })),
            ("pen, quickly wider", 0.06, true, stroke(.pen, .blue, wave(150) { 2.6 + 7 * abs(sin($0 * 30)) })),
            ("fountain pen", 0.06, true, stroke(.fountainPen, .black, wave(230, { _ in 9 }, angle: 0.8))),
            ("monoline", 0.06, true, stroke(.monoline, .red, wave(310) { _ in 4 })),
            ("sharp turns", 0.06, true, stroke(.pen, .black, turns)),
            ("loops", 0.08, true, stroke(.pen, .black, loops)),
            ("partly erased", 0.06, true, stroke(.pen, .black, wave(550) { _ in 6 }, .identity, hole)),
            ("moved, turned, smaller", 0.06, true, stroke(.pen, .purple, wave(0) { _ in 4 }, CGAffineTransform(translationX: 80, y: 600).rotated(by: 0.06).scaledBy(x: 0.8, y: 0.8))),
            ("highlighter", 0.4, true, stroke(.marker, .yellow, wave(740) { _ in 20 })),
            ("light highlighter", 0.6, true, stroke(.marker, .green, wave(820, { _ in 20 }, angle: 0.8, opacity: 0.3))),
            ("pencil", 0.12, false, stroke(.pencil, .black, wave(900) { _ in 6 })),
            ("dot", 0.06, true, stroke(.pen, .black, [point(400, 980, 8)]))]
        let app = await makeApp(), white = Paper(style: .blank, color: .white)
        let pages = (0...kinds.count).map { _ in Page(paper: white) }, made = await app.model.create(title: "Ink", pages: pages), s = try XCTUnwrap(made)
        for (p, k) in zip(pages, kinds) { await s.show(p.id); s.setDrawing(PKDrawing(strokes: [k.stroke]), on: p.id) }
        let all = PKDrawing(strokes: kinds.map(\.stroke))
        await s.show(pages.last!.id)
        s.setDrawing(all, on: pages.last!.id)
        let d = try await export(app, s), size = CGSize(width: 816, height: 1056)
        func both(_ n: Int, _ ink: PKDrawing) -> (UIImage, UIImage) {
            let page = d.page(at: n)!
            var i: UIImage!
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent { i = ink.image(from: CGRect(origin: .zero, size: size), scale: 2) }
            return (picture(size, 2) { PDFRender.draw(page, in: CGRect(origin: .zero, size: size), $0) }, picture(size, 2) { _ in i.draw(at: .zero) })
        }
        for (n, k) in kinds.enumerated() {
            let (a, b) = both(n, PKDrawing(strokes: [k.stroke])), x = bytes(a), y = bytes(b)
            var ink = 0, off = 0
            for i in stride(from: 0, to: x.count, by: 4) { ink += (0..<3).map { 255 - Int(y[i + $0]) }.max()!; off += (0..<3).map { abs(Int(x[i + $0]) - Int(y[i + $0])) }.max()! }
            let part = Double(off) / Double(max(ink, 1))
            print("PATTERN | \(k.name): differs by \(String(format: "%.3f", part)) of its ink")
            XCTAssertGreaterThan(ink, 1000, k.name)
            XCTAssertLessThan(part, k.most, k.name)
            XCTAssertEqual(pictures(d.page(at: n)!), k.shapes ? 0 : 1, "\(k.name): shapes or a picture")
        }
        let (a, b) = both(kinds.count, all)
        keep(a, "all kinds in the PDF"); keep(b, "all kinds by PencilKit")
        let zoom = picture(CGSize(width: 800, height: 600), 1) { c in c.scaleBy(x: 8, y: 8); c.translateBy(x: -60, y: -30); PDFRender.draw(d.page(at: kinds.count)!, in: CGRect(origin: .zero, size: size), c) }
        keep(zoom, "PDF at 8 times")
    }

    /// The highlighter leaves black words under it black, and the order of a picture among shapes stays.
    func testOrderAndHighlighterOverWords() async throws {
        let app = await makeApp(), made = await app.model.create(title: "Order", pages: [Page(paper: Paper(style: .blank, color: .white))]), s = try XCTUnwrap(made)
        func line(_ t: PKInkingTool.InkType, _ c: UIColor, _ w: Double, down: Bool) -> PKStroke {
            stroke(t, c, (0...20).map { (i: Int) -> PKStrokePoint in down ? point(300, 100 + Double(i) * 10, w) : point(200 + Double(i) * 10, 200, w) })
        }
        s.setDrawing(PKDrawing(strokes: [line(.pen, .red, 14, down: false), line(.crayon, .blue, 40, down: true), line(.pen, .black, 8, down: false), line(.marker, .yellow, 40, down: false)]), on: s.current)
        let page = try await export(app, s).page(at: 0)!, size = CGSize(width: 816, height: 1056)
        let i = picture(size, 1) { PDFRender.draw(page, in: CGRect(origin: .zero, size: size), $0) }, b = bytes(i)
        keep(i, "order")
        func at(_ x: Int, _ y: Int) -> [Int] { (0..<3).map { Int(b[(y * 816 + x) * 4 + $0]) } }
        XCTAssertLessThan(at(300, 200).max()!, 60, "black is on top of the crayon and seen through the highlighter")
        XCTAssertEqual(pictures(page), 1)
    }

    // MARK: Links and contents

    /// Pages say "PAGE n". Page 1 links to page 3 and to the web, page 3 is turned, page 4 is cut, page 5 links back.
    private func linked(_ count: Int = 5) throws -> Data {
        let made = try XCTUnwrap(PDFDocument(data: UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { c in
            for n in 1...count { c.beginPage(); "PAGE \(n)".draw(at: CGPoint(x: 100, y: 100), withAttributes: [.font: UIFont.systemFont(ofSize: 24)]) }
        }))
        func page(_ n: Int) -> PDFPage { made.page(at: n - 1)! }
        page(3).rotation = 90
        page(4).setBounds(CGRect(x: 50, y: 92, width: 500, height: 650), for: .cropBox)
        func link(_ on: Int, _ r: CGRect, _ a: PDFAction) { let l = PDFAnnotation(bounds: r, forType: .link, withProperties: nil); l.action = a; page(on).addAnnotation(l) }
        func go(_ n: Int, _ x: Double, _ y: Double) -> PDFActionGoTo { PDFActionGoTo(destination: PDFDestination(page: page(n), at: CGPoint(x: x, y: y))) }
        link(1, CGRect(x: 100, y: 600, width: 80, height: 20), go(3, 100, 700))
        link(1, CGRect(x: 100, y: 500, width: 80, height: 20), PDFActionURL(url: URL(string: "https://example.com/a?b=c")!))
        link(1, CGRect(x: 100, y: 400, width: 80, height: 20), go(2, 0, 792))
        link(3, CGRect(x: 100, y: 600, width: 80, height: 20), PDFActionURL(url: URL(string: "https://example.com/turned")!))
        link(5, CGRect(x: 300, y: 300, width: 50, height: 50), go(4, 100, 700))
        let root = PDFOutline()
        func title(_ t: String, _ n: Int, in o: PDFOutline) -> PDFOutline { let e = PDFOutline(); e.label = t; e.destination = PDFDestination(page: page(n), at: CGPoint(x: 100, y: 700)); o.insertChild(e, at: o.numberOfChildren); return e }
        _ = title("One", 1, in: root)
        let two = title("Two", 2, in: root)
        _ = title("Three, inside", 3, in: two)
        _ = title("Four", 4, in: root)
        _ = title("Second again", 2, in: root)
        made.outlineRoot = root
        return try XCTUnwrap(made.dataRepresentation())
    }

    func testLinksAndContentsLeadToTheirPages() async throws {
        continueAfterFailure = true
        let app = await makeApp()
        await app.importPDF(try file(try linked(), "Linked.pdf"), into: nil)
        let s = try XCTUnwrap(app.model.session), was = s.editor.order
        // Now: a new page, 5, 1, 4, 3. Page 2 is gone.
        let blank = Page()
        s.change { $0.trash(was[1], date: Date()) }
        s.change { $0.move(was[4], to: 0) }
        s.change { $0.insert([blank], at: 0) }
        s.change { $0.move(was[3], to: 3) }
        XCTAssertEqual(s.editor.order, [blank.id, was[4], was[0], was[3], was[2]])
        let d = try await export(app, s), said = (0..<d.pageCount).map { (d.page(at: $0)!.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        XCTAssertEqual(said, ["", "PAGE 5", "PAGE 1", "PAGE 4", "PAGE 3"], "the PDF's words are still words")
        XCTAssertEqual((0..<5).map { pictures(d.page(at: $0)!) }, [0, 0, 0, 0, 0], "and its pages are not pictures")

        func links(_ n: Int) -> [PDFContents.Area] { PDFContents.links(on: d.page(at: n)!).sorted { $0.bounds.minY > $1.bounds.minY } }
        func near(_ a: CGRect, _ b: CGRect, _ why: String) { for (x, y) in [(a.minX, b.minX), (a.minY, b.minY), (a.maxX, b.maxX), (a.maxY, b.maxY)] { XCTAssertEqual(x, y, accuracy: 1.5, why) } }
        func near(_ a: Point?, _ x: Double, _ y: Double, _ why: String) { XCTAssertEqual(a?.x ?? -1, x, accuracy: 1.5, why); XCTAssertEqual(a?.y ?? -1, y, accuracy: 1.5, why) }
        let one = links(2)
        XCTAssertEqual(one.map(\.link), [.page(4), .web(URL(string: "https://example.com/a?b=c")!)], "a link to a page that is gone goes too")
        if one.count == 2 {
            near(one[0].bounds, CGRect(x: 100, y: 600, width: 80, height: 20), "link to page 3")
            near(one[1].bounds, CGRect(x: 100, y: 500, width: 80, height: 20), "web link")
            // Page 3 was turned right, so what was 100 across and 700 up is now 700 across and 100 down of 612.
            near(one[0].at, 700, 512, "place on the turned page")
        }
        let five = links(1)
        XCTAssertEqual(five.map(\.link), [.page(3)])
        near(five.first?.at, 50, 608, "place on the cut page")
        let three = links(4)
        XCTAssertEqual(three.map(\.link), [.web(URL(string: "https://example.com/turned")!)])
        if let l = three.first { near(l.bounds, CGRect(x: 600, y: 432, width: 20, height: 80), "link on the turned page") }

        let list = PDFContents.entries(d, file: FileID())
        XCTAssertEqual(list.map(\.title), ["One", "Two", "Three, inside", "Four"])
        XCTAssertEqual(list.map(\.depth), [0, 0, 1, 0])
        XCTAssertEqual(list.map(\.page), [2, 4, 4, 3])
        if list.count == 4 { near(list[0].at, 100, 700, "One"); near(list[2].at, 700, 512, "Three"); near(list[3].at, 50, 608, "Four") }

        // Only some of the pages.
        let some = try await export(app, s, [was[3], was[0]])
        XCTAssertEqual(PDFContents.entries(some, file: FileID()).map(\.page), [1, 0])
        XCTAssertEqual(PDFContents.links(on: some.page(at: 1)!).count, 1)
    }

    func testHandwritingInThePDFCanBeSearched() async throws {
        let app = await makeApp(), made = await app.model.create(title: "Words", pages: [Page(paper: Paper(style: .blank, color: .white))]), s = try XCTUnwrap(made)
        let ink = try SpellingPatterns.ink(["keep the garden today", "water and light"], small: 22)
        s.setDrawing(ink, on: s.current)
        let d = try await export(app, s), page = d.page(at: 0)!, words = page.string ?? ""
        print("PATTERN | read in the PDF: \(words)")
        let found = try XCTUnwrap(d.findString("garden", withOptions: .caseInsensitive).first, "garden is not in \(words)").bounds(for: page)
        // Handwriting starts 140 down in our units. PDF places count from the bottom.
        XCTAssertEqual(792 - found.midY, 140 * 0.75, accuracy: 25)
        XCTAssertGreaterThan(found.minX, 70); XCTAssertLessThan(found.maxX, 400)
        XCTAssertEqual(pictures(page), 0)
        let i = picture(CGSize(width: 816, height: 1056), 1) { PDFRender.draw(page, in: CGRect(x: 0, y: 0, width: 816, height: 1056), $0) }
        keep(i, "the words that were read are not seen")
    }

    func testALongPDFKeepsEverything() async throws {
        let app = await makeApp()
        await app.importPDF(try file(try linked(300), "Long.pdf"), into: nil)
        let s = try XCTUnwrap(app.model.session), p = s.editor.order[0]
        await s.show(p)
        let ink = (0..<200).map { (n: Int) -> PKStroke in
            let x = 60 + Double(n % 10) * 70, y = 300 + Double(n / 10) * 30
            return stroke(.pen, .black, (0...20).map { (i: Int) -> PKStrokePoint in point(x + Double(i) * 3, y + 8 * sin(Double(i)), 3) })
        }
        s.setDrawing(PKDrawing(strokes: ink), on: p)
        let began = Date(), made = await app.makePDF(s, pages: s.editor.order), url = try XCTUnwrap(made), took = Date().timeIntervalSince(began)
        let d = try XCTUnwrap(PDFDocument(url: url)), bytes = try XCTUnwrap(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        print("PATTERN | 300 pages shared in \(String(format: "%.1f", took)) s, \(bytes / 1000) KB")
        XCTAssertEqual(d.pageCount, 300)
        XCTAssertTrue(d.page(at: 299)!.string?.contains("PAGE 300") == true)
        XCTAssertEqual(PDFContents.entries(d, file: FileID()).count, 5)
        XCTAssertLessThan(took, 60)
    }
}
#endif
