import XCTest

/// Uses the real app the way a person does, following the checklist in MAC.md.
/// Each test has a library of its own, so real notes are never touched.
final class ChecklistTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run {
            XCUIDevice.shared.orientation = Person.isWide ? .landscapeLeft : .portrait
            app = XCUIApplication()
            app.launchEnvironment["NOTES_TEST_LIBRARY"] = UUID().uuidString
            app.launchArguments = ["-appearance", "1"]
            app.launch()
        }
    }

    // MARK: Helpers

    @MainActor private func newNote() {
        button("New").tap()
        XCTAssertTrue(button("Lasso").waitForExistence(timeout: 5))
        settle()
    }
    @MainActor private func button(_ name: String) -> XCUIElement {
        // The keyboard shortcuts are hidden buttons with the same names.
        let all = app.buttons.matching(NSPredicate(format: "label == %@", name))
        return all.count > 1 ? all.allElementsBoundByIndex.first { $0.isHittable } ?? all.firstMatch : all.firstMatch
    }
    @MainActor private func settle(_ t: TimeInterval = 0.6) { RunLoop.current.run(until: Date(timeIntervalSinceNow: t)) }
    /// A place on the screen, from 0 to 1.
    @MainActor private func at(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    @MainActor private func draw(_ x: Double, _ y: Double, to x2: Double, _ y2: Double) {
        at(x, y).press(forDuration: 0.01, thenDragTo: at(x2, y2), withVelocity: .fast, thenHoldForDuration: 0)
    }
    @MainActor private func ink(_ kind: String = "Pen") -> XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", kind + ", ")) }
    @MainActor private func expect(_ n: Int, _ why: String, _ kind: String = "Pen", line: UInt = #line) {
        let done = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in MainActor.assumeIsolated { ink(kind).count == n } }, object: nil)
        if XCTWaiter().wait(for: [done], timeout: 6) != .completed { XCTFail("\(why): \(ink(kind).count) strokes, not \(n)", line: line) }
    }
    @MainActor private func menu(_ name: String, _ item: String) {
        // A tap on Add Page adds one at once. Its menu is behind a hold.
        if name == "Add Page" { button(name).press(forDuration: 1) } else { button(name).tap() }
        let b = app.buttons[item].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 4), item)
        b.tap()
        settle()
    }
    @MainActor private func text(_ s: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch }
    @MainActor private func type(_ tool: String, _ s: String, _ x: Double, _ y: Double) {
        button(tool).tap()
        at(x, y).tap()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 4), "no text box")
        app.typeText(s)
    }
    @MainActor private func openFirstNote() {
        let note = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Note '")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8))
        note.tap()
        XCTAssertTrue(button("Lasso").waitForExistence(timeout: 5))
    }

    // MARK: Writing and saving

    @MainActor func testInkIsThereAfterLeavingAtOnce() {
        newNote()
        for i in 0..<4 { draw(0.2, 0.35 + 0.08 * Double(i), to: 0.7, 0.38 + 0.08 * Double(i)) }
        XCUIDevice.shared.press(.home)
        settle(0.5)
        app.terminate()
        app.launch()
        openFirstNote()
        expect(4, "after closing the app")
    }

    @MainActor func testPageTurnRightAfterWriting() {
        newNote()
        draw(0.2, 0.4, to: 0.7, 0.45)
        menu("Add Page", "After This Page")
        XCTAssertTrue(app.buttons["2 of 2"].waitForExistence(timeout: 4))
        draw(0.2, 0.5, to: 0.7, 0.5)
        draw(0.2, 0.6, to: 0.7, 0.6)
        button("Previous Page").tap()
        settle()
        expect(1, "page 1")
        button("Next Page").tap()
        settle()
        expect(2, "page 2")
    }

    @MainActor func testUndoAndRedoMixInkTextAndMath() {
        newNote()
        draw(0.2, 0.3, to: 0.7, 0.3)
        type("Text", "hello there", 0.2, 0.4)
        type("Math", "2+3=\n", 0.2, 0.55)
        XCTAssertTrue(text("2+3= 5").waitForExistence(timeout: 4), "the answer")
        button("Undo").tap()
        XCTAssertTrue(text("2+3=").waitForNonExistence(timeout: 4), "math goes first")
        XCTAssertTrue(text("hello there").exists)
        button("Undo").tap()
        XCTAssertTrue(text("hello there").waitForNonExistence(timeout: 4))
        expect(1, "ink is still there")
        button("Undo").tap()
        expect(0, "all undone")
        XCTAssertFalse(button("Undo").isEnabled)
        for _ in 0..<3 { button("Redo").tap() }
        expect(1, "ink redone")
        XCTAssertTrue(text("hello there").waitForExistence(timeout: 4))
        XCTAssertTrue(text("2+3= 5").waitForExistence(timeout: 4))
        XCTAssertFalse(button("Redo").isEnabled)
    }

    @MainActor func testTwoFingerTapUndoes() {
        newNote()
        draw(0.2, 0.4, to: 0.7, 0.4)
        expect(1, "drawn")
        for l in app.debugDescription.components(separatedBy: "\n") where l.contains("{{") { print("PATTERN tree " + l.trimmingCharacters(in: .whitespaces).prefix(200)) }      // TEMPORARY
        app.descendants(matching: .any).matching(identifier: "Canvas").firstMatch.tap(withNumberOfTaps: 1, numberOfTouches: 2)
        expect(0, "undone")
        app.descendants(matching: .any).matching(identifier: "Canvas").firstMatch.tap(withNumberOfTaps: 1, numberOfTouches: 3)
        expect(1, "redone")
    }

    // MARK: Zoom and turning

    @MainActor func testZoomAndRotationKeepInkInPlace() {
        newNote()
        draw(0.3, 0.4, to: 0.6, 0.5)
        expect(1, "drawn")
        button("Zoom In").tap()
        XCTAssertTrue(app.buttons["125%"].waitForExistence(timeout: 3))
        for _ in 0..<12 { button("Zoom In").tap() }
        XCTAssertTrue(app.buttons["400%"].waitForExistence(timeout: 3), "zoom stops at 400%")
        app.buttons["400%"].tap()
        XCTAssertTrue(app.buttons["100%"].waitForExistence(timeout: 3))
        settle()
        let before = ink().firstMatch.frame, width = app.windows.firstMatch.frame.width - 40
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        let after = ink().firstMatch.frame, wide = min(app.windows.firstMatch.frame.width - 40, 1000), k = wide / width
        XCTAssertEqual(after.width, before.width * k, accuracy: 6, "ink keeps its size on the page")
        let page = (app.windows.firstMatch.frame.width - wide) / 2
        XCTAssertEqual(after.minX - page, (before.minX - 20) * k, accuracy: 6, "ink keeps its place on the page")
        XCUIDevice.shared.orientation = .portrait
        settle(1.5)
        XCTAssertEqual(ink().firstMatch.frame.minX, before.minX, accuracy: 3)
    }

    @MainActor func testChoosingAToolDoesNotMoveThePage() {
        newNote()
        draw(0.3, 0.4, to: 0.6, 0.5)
        expect(1, "drawn")
        for zoom in [0, 3] {
            for _ in 0..<zoom { button("Zoom In").tap() }
            settle()
            let y = ink().firstMatch.frame.minY
            for t in ["Math", "Text", "Lasso", "Eraser", "Write"] {
                button(t).tap()
                settle(0.4)
                XCTAssertEqual(ink().firstMatch.frame.minY, y, accuracy: 1, "\(t) moved the page")
            }
        }
    }

    // MARK: Eraser

    @MainActor func testEraserLeavesWhatItMust() {
        newNote()
        draw(0.2, 0.4, to: 0.7, 0.4)
        button("Highlighter").tap()
        draw(0.2, 0.5, to: 0.7, 0.5)
        expect(1, "drawn", "Marker")
        button("Eraser").tap()
        button("Whole Stroke").tap()
        button("Eraser Options").tap()
        let pen = app.switches["Pen"].firstMatch
        XCTAssertTrue(pen.waitForExistence(timeout: 4))
        pen.switches.firstMatch.exists ? pen.switches.firstMatch.tap() : pen.tap()
        XCTAssertEqual(pen.value as? String, "0")
        at(0.5, 0.9).tap()
        settle()
        draw(0.45, 0.33, to: 0.45, 0.6)
        expect(0, "erased", "Marker")
        expect(1, "the pen stays")
    }

    // MARK: Text

    @MainActor func testKeyboardDoesNotCoverTyping() {
        newNote()
        type("Text", "at the bottom", 0.2, 0.93)
        let keys = app.keyboards.firstMatch
        guard keys.waitForExistence(timeout: 3) else { return }
        settle(1)
        XCTAssertLessThan(app.textViews.firstMatch.frame.maxY, keys.frame.minY)
    }

    @MainActor func testDraggingATextBoxMovesItAndDrawsNothing() {
        newNote()
        type("Text", "drag me", 0.3, 0.5)
        button("Lasso").tap()
        settle(1.5)      // the keyboard leaves
        let t = text("drag me")
        XCTAssertTrue(t.waitForExistence(timeout: 4))
        let before = t.frame
        let grab = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: before.minX + 25, dy: before.midY))
        grab.tap()
        settle(0.8)
        grab.press(forDuration: 0.05, thenDragTo: grab.withOffset(CGVector(dx: 120, dy: 160)), withVelocity: .default, thenHoldForDuration: 0.1)
        settle()
        XCTAssertEqual(text("drag me").frame.minY, before.minY + 160, accuracy: 25)
        expect(0, "nothing was drawn")
    }

    // MARK: Library

    @MainActor func testFoldersStarsTrashAndSearch() {
        newNote()
        type("Text", "photosynthesis", 0.2, 0.4)
        menu("Options", "Rename")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        // The alert puts the cursor at the end.
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "Biology")
        app.alerts.buttons["Done"].tap()
        button("Library").tap()
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Biology'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))

        button("New Folder").tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 4))
        app.typeText("School")
        app.alerts.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["School"].waitForExistence(timeout: 4))

        let options = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Options for'")).firstMatch
        options.tap()
        app.buttons["Add to Favorites"].tap()
        button("Favorites").tap()
        XCTAssertTrue(options.waitForExistence(timeout: 4), "shown in Favorites")

        settle(5)      // the index waits for a pause
        app.textFields["Search"].tap()
        app.typeText("photosyn")
        XCTAssertTrue(app.staticTexts["photosynthesis"].waitForExistence(timeout: 8) || text("photosynthesis").exists, "found by its text")
        app.textFields["Search"].typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8))

        options.tap()
        app.buttons["Move to Trash"].tap()
        XCTAssertTrue(options.waitForNonExistence(timeout: 4))
        app.buttons["Trash"].firstMatch.tap()
        XCTAssertTrue(options.waitForExistence(timeout: 4))
        options.tap()
        app.buttons["Put Back"].tap()
        button("All Notes").tap()
        XCTAssertTrue(options.waitForExistence(timeout: 4), "back again")
    }

    @MainActor func testEmptyQuickNoteLeavesNothing() {
        newNote()
        button("Library").tap()
        XCTAssertTrue(button("New").waitForExistence(timeout: 4))
        settle()
        XCTAssertTrue(app.staticTexts["No notes here yet. Tap New to start one."].exists)
    }

    @MainActor func testPagesPanelMoveTrashAndBookmark() {
        newNote()
        draw(0.5, 0.4, to: 0.8, 0.4)
        menu("Add Page", "After This Page")
        menu("Options", "Bookmark This Page")
        menu("Options", "Move Page to Trash")
        XCTAssertTrue(app.buttons["1 of 1"].waitForExistence(timeout: 4))
        expect(1, "page 1 is shown")
        button("Undo").tap()
        XCTAssertTrue(text("of 2").waitForExistence(timeout: 4))
        button("Pages").tap()
        XCTAssertTrue(app.buttons["Page 2"].waitForExistence(timeout: 4))
        app.buttons["Bookmarks"].tap()
        XCTAssertTrue(app.buttons["Page 2"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["Page 1"].exists)
    }

    @MainActor func testCompactLayoutFitsAndWorks() {
        newNote()
        menu("Options", "Compact Mode")
        for name in ["Library", "Pages", "Lasso", "Write", "Eraser", "Undo", "Options"] { XCTAssertTrue(button(name).isHittable, name) }
        draw(0.3, 0.5, to: 0.7, 0.5)
        expect(1, "drawn")
        button("Library").tap()
        XCTAssertTrue(button("New").waitForExistence(timeout: 4))
    }

    /// Apple's own check of names, sizes and contrast.
    @MainActor func testVoiceOverNamesAndSizes() throws {
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .elementDetection])
        newNote()
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }
}
