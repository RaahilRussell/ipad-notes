import NotesCore
import PencilKit
import SwiftUI
import XCTest
@testable import Notes

@MainActor final class TidyingPatterns: XCTestCase {
    /// Made-up writing on wavy lines, and what a person really wrote on an iPad.
    func testPicturesBeforeAndAfter() async throws {
        let size = CGSize(width: 816, height: 1056)
        var pages: [(String, PKDrawing)] = []
        for seed in 0..<2 {
            let d = try SpellingPatterns.ink(["the letter you wrote", "is on the table"], seed: seed)
            pages.append(("made \(seed)", PKDrawing(strokes: d.strokes.map { s in var s = s; let k = Int(s.renderBounds.midX / 130); s.transform = CGAffineTransform(translationX: 0, y: [0, 7, -6, 4, -8, 5, 0][min(k, 6)]); return s })))
        }
        if let f = Optional(URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Tests/NotesCoreTests/Real/five-plus-five.json").standardizedFileURL) {
            let all = try JSONDecoder().decode([[[Double]]].self, from: Data(contentsOf: f))
            pages.append(("real", PKDrawing(strokes: all.prefix(22).map { p in
                PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: p.map { PKStrokePoint(location: CGPoint(x: $0[0], y: $0[1]), timeOffset: 0, size: CGSize(width: 2.6, height: 2.6), opacity: 1, force: 1, azimuth: 0, altitude: 1) }, creationDate: Date(timeIntervalSinceReferenceDate: p[0][2])))
            })))
        } else { XCTFail("the real writing is not in the test bundle") }
        for (name, d) in pages {
            let start = Date(), after = await Task.detached { Tidying.tidy(d, size: size, paper: Paper(style: .lined), avoid: []) { _ in true } }.value
            print("PATTERN | tidy \(name): \(String(format: "%.2f", Date().timeIntervalSince(start))) s, changed \(after != nil)")
            let new = try XCTUnwrap(after, name)
            XCTAssertEqual(new.strokes.count, d.strokes.count)
            for (a, b) in zip(d.strokes, new.strokes) { XCTAssertLessThan(hypot(a.renderBounds.midX - b.renderBounds.midX, a.renderBounds.midY - b.renderBounds.midY), 30); XCTAssertEqual(a.path.creationDate, b.path.creationDate) }
            if name == "real" { for n in 16..<22 { XCTAssertEqual(d.strokes[n].renderBounds, new.strokes[n].renderBounds, "the sum moved") } }
            for (k, x) in [("before", d), ("after", new)] { if let p = HandwritingReader.picture(x, size) { let a = XCTAttachment(image: UIImage(cgImage: p.image)); a.name = "\(name) \(k)"; a.lifetime = .keepAlways; add(a) } }
            // Nothing is new, so nothing moves.
            XCTAssertNil(Tidying.tidy(d, size: size, paper: Paper(style: .lined), avoid: []) { _ in false })
        }
    }

    /// On a real page: it happens by itself after a pause, is one undo step, leaves older ink alone, and can be turned off.
    func testItTidiesAPageAsItIsWritten() async throws { try await tidies(scrolling: false) }
    func testItTidiesWhileScrollingThroughPages() async throws { try await tidies(scrolling: true) }
    private func tidies(scrolling: Bool) async throws {
        setenv("NOTES_TEST_LIBRARY", UUID().uuidString, 1)
        let app = AppState()
        app.model.indexDelay = 1000
        app.scrollsPages = scrolling
        await app.start()
        let window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        window.rootViewController = UIHostingController(rootView: RootView().environment(app))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let made = await app.model.create(title: "Tidy", pages: [Page()]), s = try XCTUnwrap(made), page = s.current
        func wavy(_ lines: [String], _ y: Double, from date: Double) throws -> [PKStroke] {
            try SpellingPatterns.ink(lines, seed: 1).strokes.enumerated().map { n, s in
                let k = Int(s.renderBounds.midX / 130)
                let path = PKStrokePath(controlPoints: Array(s.path), creationDate: Date(timeIntervalSince1970: date + Double(n)))
                return PKStroke(ink: s.ink, path: path, transform: s.transform.concatenating(CGAffineTransform(translationX: 0, y: y + [0, 7, -6, 4, -8, 5, 0][min(k, 6)])))
            }
        }
        // Old writing, there before the page was opened for writing.
        let old = try wavy(["on the table"], 500, from: 1000)
        s.setDrawing(PKDrawing(strokes: old), on: page)
        try await Task.sleep(for: .seconds(1))
        let c = try XCTUnwrap(app.canvas.canvas)
        func write(_ all: [PKStroke]) { c.delegate?.canvasViewDidBeginUsingTool?(c); c.drawing = PKDrawing(strokes: all); c.delegate?.canvasViewDidEndUsingTool?(c) }
        func bounds() -> [CGRect] { s.drawing(page)!.strokes.map(\.renderBounds) }
        let new = try wavy(["the letter you wrote"], 0, from: 5000)
        for n in 1...new.count { write(c.drawing.strokes + [new[n - 1]]); try await Task.sleep(for: .seconds(0.03)) }
        let before = bounds()
        XCTAssertEqual(before.count, old.count + new.count)
        for _ in 0..<200 where bounds() == before { try await Task.sleep(for: .seconds(0.05)) }
        let after = bounds()
        XCTAssertNotEqual(after, before, "nothing was tidied")
        XCTAssertEqual(after.count, before.count)
        XCTAssertEqual(Array(after.prefix(old.count)), Array(before.prefix(old.count)), "older writing moved")
        func undone() -> Bool { zip(bounds(), before).allSatisfy { abs($0.midX - $1.midX) < 0.01 && abs($0.midY - $1.midY) < 0.01 } }
        app.undo(s)
        XCTAssertTrue(undone(), "undo is not one step")
        try await Task.sleep(for: .seconds(4))
        XCTAssertTrue(undone(), "it was tidied again after the undo")
        app.redo(s); XCTAssertEqual(bounds(), after); app.undo(s)
        app.tidiesWriting = false
        let all = c.drawing.strokes + (try wavy(["is on the table"], 250, from: 9000)), off = all.map(\.renderBounds)
        write(all)
        try await Task.sleep(for: .seconds(4))
        XCTAssertEqual(bounds(), off, "it was off")
    }

    /// A color picked on dark paper is the color that shows.
    func testWhitePickedOnDarkPaperIsWhite() {
        let stored = PKInkingTool.convertColor(.white, from: .dark, to: .light), shown = PKInkingTool.convertColor(stored, from: .light, to: .dark)
        var w: CGFloat = 0
        shown.getWhite(&w, alpha: nil)
        XCTAssertGreaterThan(w, 0.9)
    }
}
