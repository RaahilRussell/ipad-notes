import XCTest

/// The question box of the sidebar. No website loads in tests, so nothing is sent.
@MainActor final class AskTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    private func picture(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "ask-\(n)"; a.lifetime = .keepAlways; add(a) }

    /// Needs the simulator without a connected keyboard.
    func testKeyboardAndPages() {
        let p = Person()
        p.newNote()
        p.draw(0.3, 0.3, 0.6, 0.32)
        p.tap("Ask AI"); p.wait(1)
        let box = p.app.textViews["Ask your own question"].firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 4)); picture("1-empty")
        XCTAssertTrue(p.button("Add Picture").exists)
        box.tap()
        XCTAssertTrue(p.app.keyboards.firstMatch.waitForExistence(timeout: 4), "A tap brings the keyboard")
        box.typeText("Why is this so?"); picture("2-typing")
        p.app.keyboards.buttons["Hide keyboard"].firstMatch.tap(); p.wait(1)
        XCTAssertEqual(p.app.keyboards.count, 0)
        p.tap("Show Keyboard")
        XCTAssertTrue(p.app.keyboards.firstMatch.waitForExistence(timeout: 4), "The button brings it too")
        XCTAssertEqual(box.value as? String, "Why is this so?")
        // How many pages, and only words.
        p.tap("Pages That Go Along"); p.tap("Last 2 pages"); p.wait(0.6)
        XCTAssertEqual(p.button("Pages That Go Along").value as? String, "Last 2 pages")
        p.tap("Website and Options"); p.tap("Claude"); p.wait(0.8)
        p.tap("Copy"); p.wait(2); picture("3-copied")
        XCTAssertTrue(p.sees("Copied."))
        XCTAssertEqual(box.value as? String, "Why is this so?", "It stays, because a copy may never be pasted")
        XCTAssertEqual(p.app.keyboards.count, 0, "The keyboard makes room for the answer")
        // A button's words, to change them.
        p.tap("Clear"); p.wait(0.4)
        p.hold("Hint"); p.tap("Change Before Asking"); p.wait(1); picture("4-changing")
        XCTAssertTrue((box.value as? String ?? "").contains("small hint"))
        XCTAssertTrue(p.app.keyboards.firstMatch.waitForExistence(timeout: 4))
        // Closed, the page takes ink again, and what was written waits.
        p.tap("Ask AI"); p.wait(1)
        XCTAssertEqual(p.app.keyboards.count, 0, "Closing takes the keyboard along")
        p.draw(0.2, 0.4, 0.4, 0.42)
        p.expect(strokes: 2)
    }
}
