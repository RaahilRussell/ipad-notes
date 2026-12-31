import XCTest

/// Options > Scroll Through Pages. Fingers draw here, so two fingers would scroll. The page buttons move instead, except in Read Only.
@MainActor final class ScrollTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func notes(pages: Int) -> Person {
        let p = Person()
        p.newNote()
        for _ in 1..<pages { p.menu("Add Page", "At the End") }
        p.menu("Options", "Scroll Through Pages")
        p.wait(0.8)
        return p
    }

    /// Ink stays on its page after the page leaves the screen and comes back, and in one-page view.
    func testInkStaysOnItsPage() {
        let p = notes(pages: 4)
        XCTAssertEqual(p.page, "4 of 4")
        p.draw(0.3, 0.5, 0.6, 0.5)
        for _ in 0..<3 { p.tap("Previous Page"); p.wait(0.6) }
        XCTAssertEqual(p.page, "1 of 4")
        p.draw(0.3, 0.3, 0.6, 0.3); p.draw(0.3, 0.4, 0.6, 0.4)
        p.wait(1)
        p.menu("Options", "Scroll Through Pages")
        p.expect(strokes: 2, nil, "Page 1.")
        p.tap("Next Page"); p.expect(strokes: 0, nil, "Page 2.")
        p.tap("Next Page"); p.expect(strokes: 0, nil, "Page 3.")
        p.tap("Next Page"); p.expect(strokes: 1, nil, "Page 4.")
    }

    /// The page number follows the scroll, and undo goes back to the page it changes.
    func testNumberFollowsAndUndoScrollsBack() {
        let p = notes(pages: 4)
        for _ in 0..<3 { p.tap("Previous Page"); p.wait(0.6) }
        p.draw(0.3, 0.4, 0.6, 0.4)
        p.wait(1)
        p.tap("Read Only")
        for _ in 0..<4 { p.drag(0.5, 0.85, 0.5, 0.2) }
        p.wait(1)
        XCTAssertNotEqual(p.page, "1 of 4")
        p.tap("Read Only")
        p.tap("Undo")
        p.wait(1)
        XCTAssertEqual(p.page, "1 of 4")
        p.expect(strokes: 0)
    }

    /// Pulling past a written last page adds one. Past an empty one, nothing happens.
    func testPullingPastTheEnd() {
        let p = Person(.pencilOnly)
        p.newNote()
        p.menu("Options", "Scroll Through Pages")
        p.wait(0.8)
        for _ in 0..<2 { p.drag(0.5, 0.9, 0.5, 0.2) }
        XCTAssertEqual(p.page, "1 of 1")
        p.write("Text", "alpha", 0.3, 0.45)
        p.tap("Write")
        for _ in 0..<2 where p.page == "1 of 1" { p.drag(0.5, 0.9, 0.5, 0.2) }
        XCTAssertEqual(p.page, "2 of 2")
    }
}
