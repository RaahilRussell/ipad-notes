import NotesCore
import PencilKit
import SwiftUI
import XCTest
@testable import Notes

/// The page moves up after writing near the bottom, the handle scrolls, and circled ink changes color.
@MainActor final class GlidePatterns: XCTestCase {
    private var window: UIWindow?, app: AppState!, s: Session!
    override func tearDown() async throws { window?.isHidden = true; window = nil }
    private func start(scrolling: Bool, pages: Int = 2) async throws {
        setenv("NOTES_TEST_LIBRARY", UUID().uuidString, 1)
        app = AppState()
        app.model.indexDelay = 1000
        app.scrollsPages = scrolling
        await app.start()
        window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        window!.rootViewController = UIHostingController(rootView: RootView().environment(app))
        window!.makeKeyAndVisible()
        let made = await app.model.create(title: "Glide", pages: (0..<pages).map { _ in Page() })
        s = try XCTUnwrap(made)
        await pause(900)
    }
    private func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    private var c: PageCanvas { app.canvas.canvas! }
    private func all<T: UIView>(_ t: T.Type, in v: UIView) -> [T] { (v as? T).map { [$0] } ?? v.subviews.flatMap { all(t, in: $0) } }
    private var scroll: UIScrollView { app.canvas.stack.map { $0.subviews.compactMap { $0 as? UIScrollView }.first! } ?? c }
    private func write(_ y: CGFloat) {
        c.delegate?.canvasViewDidBeginUsingTool?(c)
        c.drawing = PKDrawing(strokes: c.drawing.strokes + [ScribblePatterns.stroke(ScribblePatterns.lines([CGPoint(x: 100, y: y), CGPoint(x: 140, y: y + 12)]))])
        c.delegate?.canvasViewDidEndUsingTool?(c)
    }
    /// Page units for a height on the screen, from 0 to 1.
    private func place(_ part: CGFloat) -> CGFloat { let y = window!.bounds.height * part; return c.pictures.convert(CGPoint(x: 0, y: y), from: nil).y }

    func testWritingNearTheBottomMovesUp() async throws {
        continueAfterFailure = true
        for scrolling in [true, false] {
            try await start(scrolling: scrolling)
            let first = scroll.contentOffset.y
            write(place(0.4)); await pause(1800)
            XCTAssertEqual(scroll.contentOffset.y, first, accuracy: 1, "there is room")
            app.followsWriting = false
            write(place(0.93)); await pause(1800)
            XCTAssertEqual(scroll.contentOffset.y, first, accuracy: 1, "it is off")
            app.followsWriting = true
            // Quick strokes one after another never move it.
            for _ in 0..<6 { write(place(0.93)); await pause(300); XCTAssertEqual(scroll.contentOffset.y, first, accuracy: 1, "still writing") }
            await pause(1700)
            XCTAssertGreaterThan(scroll.contentOffset.y, first + 100, "scrolling \(scrolling)")
            let n = s.drawing(s.current)?.strokes.count
            XCTAssertEqual(n, 8)
            // The pen comes down while it moves.
            guard scrolling else { continue }
            write(place(0.93)); await pause(1100)
            app.canvas.stack?.holdStill()
            let held = scroll.contentOffset.y
            await pause(600)
            XCTAssertEqual(scroll.contentOffset.y, held, accuracy: 0.5, "it holds still")
        }
    }
    func testTheHandleScrollsAndLeavesNoInk() async throws {
        for scrolling in [true, false] {
            try await start(scrolling: scrolling, pages: scrolling ? 5 : 1)
            let h = try XCTUnwrap(all(ScrollHandle.self, in: window!).first)
            XCTAssertFalse(h.isHidden)
            let r = h.subviews[0].convert(h.subviews[0].bounds, to: nil), at = CGPoint(x: r.midX, y: r.midY)
            print("HANDLE", r, h.accessibilityFrame, window!.bounds)
            XCTAssertTrue(window!.hitTest(at, with: nil) === h, "nothing covers it: \(String(describing: window!.hitTest(at, with: nil)))")
            XCTAssertFalse(window!.hitTest(CGPoint(x: at.x, y: at.y + 200), with: nil) === h, "the rest of the edge is free")
            let before = scroll.contentOffset.y
            h.accessibilityIncrement(); await pause(700)
            XCTAssertGreaterThan(scroll.contentOffset.y, before + 50)
            if scrolling { for _ in 0..<8 { h.accessibilityIncrement() }; await pause(900); XCTAssertEqual(s.pageNumber, 5); XCTAssertNotNil(app.canvas.canvas) }
            for p in s.editor.order { XCTAssertEqual(s.drawing(p)?.strokes.count ?? 0, 0) }
        }
    }
    func testCircledInkChangesColorInOneStep() async throws {
        try await start(scrolling: true)
        for y in [200.0, 230, 600] { write(y); await pause(50) }
        app.tools.pick(.lasso); await pause(300)
        XCTAssertFalse(app.canvas.canColor)
        let g = LassoPatterns.Loop(), path = [CGPoint(x: 60, y: 160), CGPoint(x: 260, y: 160), CGPoint(x: 260, y: 290), CGPoint(x: 60, y: 290), CGPoint(x: 60, y: 162)]
        g.zoom = c.zoomScale
        g.path = [path[0]]; c.lasso.dragged(g)
        for n in 1...path.count { g.path = Array(path.prefix(n)); g.now = .changed; c.lasso.dragged(g) }
        g.now = .ended; c.lasso.dragged(g)
        await pause(200)
        XCTAssertTrue(app.canvas.canColor)
        let red = RGBA(hex: 0xC0392B), blue = RGBA(hex: 0x1F5FAF), before = c.drawing.strokes.map(\.renderBounds)
        app.canvas.lasso?.color(red); await pause(200)
        XCTAssertNotNil(app.canvas.lasso, "it stays circled")
        app.canvas.lasso?.color(blue); await pause(200)
        func colors() -> [RGBA] { s.drawing(s.current)!.strokes.map { RGBA(Color(uiColor: $0.ink.color)) } }
        func near(_ a: RGBA, _ b: RGBA) -> Bool { let r = abs(a.red - b.red), g = abs(a.green - b.green), l = abs(a.blue - b.blue); return r + g + l < 0.03 }
        XCTAssertTrue(near(colors()[0], blue) && near(colors()[1], blue) && !near(colors()[2], blue), "\(colors())")
        XCTAssertEqual(c.drawing.strokes.map(\.renderBounds), before, "as thick as it was")
        app.undo(s); await pause(200)
        XCTAssertTrue(near(colors()[0], red) && near(colors()[1], red), "\(colors())")
        app.undo(s); await pause(200)
        XCTAssertFalse(near(colors()[0], red))
        XCTAssertEqual(colors().count, 3)
    }
}
