import XCTest

/// Writing, with real taps and drags. Names such as W17 are cases in PLAN-writing.md, whose expected results are frozen.
/// The simulator has no Pencil: here fingers draw, except where a new owner's settings are tested.
@MainActor final class WritingTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    // MARK: Tools and fingers

    /// W01, W02: each tool keeps its own color and width, through the eraser and other tools.
    func testEveryToolKeepsItsColorAndWidth() {
        let p = Person(), mine = [("Pen", "Color 3", "Thick"), ("Pencil", "Color 2", "Thin"), ("Highlighter", "Color 4", "Medium")]
        p.newNote()
        for (tool, color, width) in mine { p.tap(tool); p.tap(color); p.tap(width) }
        p.tap("Eraser"); p.tap("Lasso"); p.tap("Write")
        XCTAssertTrue(p.isOn("Highlighter"), "Write goes back to the last tool")
        for (i, (tool, color, width)) in mine.enumerated() {
            p.tap(tool)
            XCTAssertTrue(p.isOn(color) && p.isOn(width), "\(tool) forgot \(color) or \(width)")
            p.draw(0.2, 0.3 + 0.1 * Double(i), 0.7, 0.3 + 0.1 * Double(i))
            p.expect(strokes: 1, tool)
        }
    }

    /// W11, W12: with a new owner's settings, a finger moves the page and leaves nothing.
    func testFingersNeverDrawByDefault() {
        let p = Person(.pencilOnly)
        p.newNote()
        p.write("Text", "alpha", 0.3, 0.45)
        p.tap("Write")
        p.wait(1)
        for _ in 0..<4 { p.tap("Zoom In") }
        for tool in ["Pen", "Pencil", "Highlighter"] {
            p.tap(tool)
            p.draw(0.3, 0.6, 0.6, 0.65); p.draw(0.6, 0.7, 0.4, 0.5); p.tapPage(0.5, 0.7)
        }
        p.tap("Eraser"); p.tap("Whole Stroke")
        let before = p.words("alpha").frame
        p.drag(0.5, 0.5, 0.5, 0.65)
        XCTAssertNotEqual(p.words("alpha").frame.minY, before.minY, accuracy: 20, "The finger should move the page")
        p.expect(strokes: 0)
        // Only the text can be undone.
        p.tap("Undo")
        XCTAssertTrue(p.doesNotSee("alpha"))
        XCTAssertFalse(p.canTap("Undo"), "A finger left an undo step")
    }

    /// A pinch so small that no finger goes far is still not a two-finger tap.
    func testSmallPinchIsNotUndo() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.4, 0.7, 0.4); p.draw(0.2, 0.5, 0.7, 0.5)
        p.expect(strokes: 2)
        for s in [1.6, 3, 0.6] { p.pinch(s); p.expect(strokes: 2, nil, "Pinch by \(s).") }
        p.tap(p.zoom)     // XCTest cannot place two fingers on a page zoomed past the screen
        p.fingers(2); p.expect(strokes: 1, nil, "A real tap still undoes.")
    }
    /// W13, W14, W37: pinching and many-finger taps leave no dots, and never clear redo.
    func testPinchAndTapsLeaveNoInk() {
        let p = Person()
        p.newNote()
        for i in 0..<3 { p.draw(0.2, 0.35 + 0.1 * Double(i), 0.7, 0.35 + 0.1 * Double(i)) }
        p.expect(strokes: 3)
        p.pinch(8)
        p.pinch(8)
        XCTAssertEqual(p.zoom, "400%", "W37: pinching out ends at 400%")
        p.pinch(0.2); p.pinch(0.2)
        p.tap(p.zoom)
        p.expect(strokes: 3)
        p.fingers(2); p.expect(strokes: 2)
        p.fingers(3); p.expect(strokes: 3)
        p.fingers(2); p.fingers(2); p.expect(strokes: 1)
        p.fingers(3); p.fingers(3); p.expect(strokes: 3)
        XCTAssertFalse(p.canTap("Redo"))
    }

    // MARK: Erasers

    /// W17: precise leaves two pieces, whole stroke leaves none, and undo gives back one stroke.
    func testPreciseAndWholeEraser() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.5, 0.8, 0.5)
        p.expect(strokes: 1)
        p.tap("Eraser"); p.tap("Precise")
        p.draw(0.5, 0.4, 0.5, 0.6)
        p.expect(strokes: 2, nil, "Cut in the middle.")
        p.tap("Undo"); p.expect(strokes: 1)
        p.tap("Whole Stroke")
        p.draw(0.5, 0.4, 0.5, 0.6)
        p.expect(strokes: 0)
        p.tap("Undo"); p.expect(strokes: 1)
    }

    /// W20: one drag over many strokes is one step.
    func testOneEraserDragIsOneStep() {
        let p = Person()
        p.newNote()
        for i in 0..<6 { p.draw(0.2, 0.3 + 0.07 * Double(i), 0.7, 0.3 + 0.07 * Double(i)) }
        p.expect(strokes: 6)
        p.tap("Eraser"); p.tap("Whole Stroke")
        p.draw(0.45, 0.25, 0.45, 0.75)
        p.expect(strokes: 0)
        p.tap("Undo"); p.expect(strokes: 6)
        p.tap("Redo"); p.expect(strokes: 0)
        p.tap("Undo"); p.tap("Undo"); p.expect(strokes: 5)
    }

    private func onlyErasesHighlighter(_ p: Person) {
        p.tap("Eraser"); p.tap("Whole Stroke"); p.tap("Eraser Options")
        for k in ["Pen", "Pencil"] {
            let s = p.app.switches[k].firstMatch
            XCTAssertTrue(s.waitForExistence(timeout: 4), k)
            s.switches.firstMatch.exists ? s.switches.firstMatch.tap() : s.tap()
            XCTAssertEqual(s.value as? String, "0")
        }
        p.tapPage(0.5, 0.93)      // closes the choices
        p.wait(0.5)
    }
    /// W19: only the highlight under the writing goes, and it stays gone.
    func testErasingOnlyTheHighlight() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.5, 0.7, 0.52)
        p.tap("Highlighter")
        p.draw(0.2, 0.51, 0.7, 0.51)
        onlyErasesHighlighter(p)
        p.draw(0.45, 0.42, 0.45, 0.6)
        p.expect(strokes: 0, "Highlighter"); p.expect(strokes: 1, "Pen")
        p.tap("Undo"); p.expect(strokes: 1, "Highlighter"); p.expect(strokes: 1, "Pen")
        p.tap("Redo"); p.expect(strokes: 0, "Highlighter"); p.expect(strokes: 1, "Pen")
        p.wait(1.5)
        p.forceQuitAndReopen()
        openOnlyNote(p)
        p.expect(strokes: 0, "Highlighter"); p.expect(strokes: 1, "Pen")
    }
    /// W18, W21: rubbing over ink that may not be erased changes nothing, so undo still takes the last stroke.
    func testRubbingProtectedInkCostsNoStep() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.4, 0.7, 0.4); p.draw(0.2, 0.6, 0.7, 0.6)
        p.expect(strokes: 2)
        onlyErasesHighlighter(p)
        p.draw(0.45, 0.33, 0.45, 0.7)
        p.expect(strokes: 2)
        p.tap("Undo")
        p.expect(strokes: 1, nil, "Undo should take away the last stroke, not an erase that erased nothing.")
    }

    // MARK: Objects, shapes and undo order

    private func line(_ p: Person) -> XCUIElement { p.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'line'")).firstMatch }
    /// W31, W32: a held line is clean, and is undone in its turn.
    func testHeldLineIsUndoneInOrder() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.3, 0.7, 0.3)
        p.at(0.2, 0.5).press(forDuration: 0.05, thenDragTo: p.at(0.7, 0.55), withVelocity: .default, thenHoldForDuration: 1.5)
        XCTAssertTrue(line(p).waitForExistence(timeout: 4), "The held line did not become a shape")
        p.expect(strokes: 1, nil, "The rough line is gone.")
        p.draw(0.2, 0.75, 0.7, 0.75)
        p.expect(strokes: 2)
        p.tap("Undo"); p.expect(strokes: 1); XCTAssertTrue(line(p).exists)
        p.tap("Undo")
        // One step, or two with the rough line in between. Both are allowed.
        XCTAssertTrue(line(p).waitForNonExistence(timeout: 4))
        if p.strokes() == 2 { p.tap("Undo") }
        p.expect(strokes: 1, nil, "The first stroke stays until the shape is gone.")
        while p.canTap("Redo") { p.tap("Redo") }
        XCTAssertTrue(line(p).waitForExistence(timeout: 4))
        p.expect(strokes: 2)
    }

    /// W22 for objects: move, duplicate and delete, undone in order.
    func testObjectMoveDuplicateDeleteUndo() {
        let p = Person()
        p.newNote()
        p.write("Text", "alpha", 0.3, 0.4)
        p.tap("Lasso")
        p.wait(1.2)
        let all = p.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'alpha'")), start = all.firstMatch.frame
        let grab = p.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: start.minX + 25, dy: start.midY))
        grab.tap()
        p.wait(0.8)
        grab.press(forDuration: 0.05, thenDragTo: grab.withOffset(CGVector(dx: 100, dy: 150)), withVelocity: .default, thenHoldForDuration: 0.1)
        p.wait(0.6)
        XCTAssertEqual(all.firstMatch.frame.minY, start.minY + 150, accuracy: 25)
        grab.withOffset(CGVector(dx: 100, dy: 150)).tap()
        choose(p, "Duplicate")
        XCTAssertEqual(all.count, 2)
        p.tap("Undo")
        XCTAssertEqual(all.count, 1)
        p.tap("Undo")
        XCTAssertEqual(all.firstMatch.frame.minY, start.minY, accuracy: 3, "The move is one step")
        XCTAssertEqual(all.firstMatch.frame.minX, start.minX, accuracy: 3)
        grab.tap()
        choose(p, "Delete")
        XCTAssertTrue(p.doesNotSee("alpha"))
        p.tap("Undo")
        XCTAssertTrue(p.sees("alpha"))
        p.expect(strokes: 0, nil, "Moving never draws.")
    }
    /// Everything below the line moves down with the drag, as one undo step.
    func testInsertSpace() {
        let p = Person()
        p.newNote()
        p.write("Text", "alpha", 0.3, 0.3)
        // The software keyboard can cover the lower page. Switch tools to commit
        // the first box before placing the second, with either keyboard setting.
        p.tap("Lasso")
        XCTAssertTrue(p.app.textViews.firstMatch.waitForNonExistence(timeout: 5))
        p.write("Text", "beta", 0.3, 0.5)
        p.tap("Lasso")
        p.wait(1.2)
        let above = p.words("alpha").frame.minY, below = p.words("beta").frame.minY, step = p.app.frame.height * 0.15
        p.tap("Insert Space")
        p.drag(0.6, 0.42, 0.6, 0.57)
        XCTAssertEqual(p.words("beta").frame.minY, below + step, accuracy: 25)
        XCTAssertEqual(p.words("alpha").frame.minY, above, accuracy: 3)
        XCTAssertFalse(p.isOn("Insert Space"), "It is for one drag")
        p.tap("Undo")
        XCTAssertEqual(p.words("beta").frame.minY, below, accuracy: 3)
    }
    /// A new color is one undo step, and the words stay.
    func testColorOfWhatIsChosen() {
        let p = Person()
        p.newNote()
        p.write("Text", "alpha", 0.3, 0.4)
        p.tap("Lasso")
        p.wait(1.2)
        p.words("alpha").tap()
        choose(p, "Color"); choose(p, "Color 2")
        p.tapPage(0.7, 0.8)
        p.tap("Undo")
        XCTAssertTrue(p.sees("alpha"), "Only the color was undone")
        p.tap("Undo")
        XCTAssertTrue(p.doesNotSee("alpha"))
    }
    private func choose(_ p: Person, _ name: String) {
        let m = p.app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
        XCTAssertTrue(m.waitForExistence(timeout: 4), "No “\(name)” in the menu")
        m.tap()
        p.wait(0.6)
    }

    /// W25: ink, text, math and a page, back and forward with taps, whichever page is showing.
    func testOneUndoOrderForEverything() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.3, 0.7, 0.3)
        p.write("Text", "alpha", 0.2, 0.42)
        p.write("Math", "2+3=\n", 0.2, 0.55)
        XCTAssertTrue(p.sees("2+3= 5"))
        p.menu("Add Page", "After This Page")
        p.tap("Write")
        p.draw(0.2, 0.4, 0.7, 0.4)
        p.expect(strokes: 1)
        XCTAssertEqual(p.page, "2 of 2")
        p.tap("Previous Page")
        p.fingers(2)      // the stroke on page 2
        XCTAssertTrue(p.sees("of 2")); XCTAssertTrue(p.canTap("Undo"))
        p.fingers(2)      // the page
        XCTAssertTrue(p.app.buttons["1 of 1"].waitForExistence(timeout: 4), "Then the page goes")
        XCTAssertTrue(p.sees("2+3= 5"))
        p.fingers(2)
        XCTAssertTrue(p.doesNotSee("2+3=")); XCTAssertTrue(p.sees("alpha"))
        p.fingers(2)
        XCTAssertTrue(p.doesNotSee("alpha")); p.expect(strokes: 1)
        p.fingers(2)
        p.expect(strokes: 0)
        XCTAssertFalse(p.canTap("Undo"))
        for _ in 0..<5 { p.fingers(3) }
        XCTAssertFalse(p.canTap("Redo"))
        XCTAssertTrue(p.sees("of 2"))
        if p.page == "1 of 2" { p.tap("Next Page") }
        p.expect(strokes: 1)
        p.tap("Previous Page")
        XCTAssertTrue(p.sees("2+3= 5") && p.sees("alpha")); p.expect(strokes: 1)
    }

    /// W30: undo stays in its own document.
    func testUndoStaysInItsTab() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.4, 0.7, 0.4); p.draw(0.2, 0.5, 0.7, 0.5)
        p.menu("Options", "Rename"); p.answer("Alpha")
        p.library()
        p.newNote()
        p.draw(0.2, 0.6, 0.7, 0.6)
        p.expect(strokes: 1)
        p.tap("Undo"); p.expect(strokes: 0)
        XCTAssertFalse(p.canTap("Undo"))
        p.tap("Alpha")
        p.expect(strokes: 2)
        p.tap("Undo"); p.expect(strokes: 1)
    }

    // MARK: Pages, zoom, turning

    /// W38: five fast rounds of write and turn.
    /// 1 + 1 = by hand is answered, the answer follows the ink, and a tap can make it typed.
    func testAHandwrittenSumIsAnswered() {
        let p = Person()
        p.newNote()
        func pen(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double) { p.at(x, y).press(forDuration: 0.02, thenDragTo: p.at(x2, y2), withVelocity: .default, thenHoldForDuration: 0) }
        pen(0.25, 0.40, 0.25, 0.44)
        pen(0.29, 0.42, 0.33, 0.42)
        pen(0.31, 0.405, 0.31, 0.435)
        pen(0.37, 0.40, 0.37, 0.44)
        pen(0.41, 0.415, 0.45, 0.415)
        pen(0.41, 0.427, 0.45, 0.427)
        XCTAssertTrue(p.sees("answer 2", within: 15))
        let shot = XCTAttachment(screenshot: p.app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        p.tap("Undo")
        XCTAssertTrue(p.doesNotSee("answer 2"), "Half an = sign asks for nothing.")
        p.tap("Redo")
        XCTAssertTrue(p.sees("answer 2"))
        p.forceQuitAndReopen()
        openOnlyNote(p)
        XCTAssertTrue(p.sees("answer 2", within: 15))
    }
    private func darkPixels(_ i: UIImage, _ part: CGRect) -> Int {
        guard let g = i.cgImage?.cropping(to: CGRect(x: part.minX * CGFloat(i.cgImage!.width), y: part.minY * CGFloat(i.cgImage!.height), width: part.width * CGFloat(i.cgImage!.width), height: part.height * CGFloat(i.cgImage!.height))) else { return -1 }
        var b = [UInt8](repeating: 0, count: g.width * g.height)
        CGContext(data: &b, width: g.width, height: g.height, bitsPerComponent: 8, bytesPerRow: g.width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)?.draw(g, in: CGRect(x: 0, y: 0, width: g.width, height: g.height))
        return b.filter { $0 < 90 }.count
    }
    private func onePlusOne(_ p: Person) {
        for (x, y, x2, y2) in [(0.25, 0.40, 0.25, 0.44), (0.29, 0.42, 0.33, 0.42), (0.31, 0.405, 0.31, 0.435), (0.37, 0.40, 0.37, 0.44), (0.41, 0.415, 0.45, 0.415), (0.41, 0.427, 0.45, 0.427)] {
            p.at(x, y).press(forDuration: 0.02, thenDragTo: p.at(x2, y2), withVelocity: .default, thenHoldForDuration: 0)
        }
    }
    /// Suggested answers wait for a tap, Off shows none, and a wrong reading can be put right.
    func testAnswerModesAndCorrections() {
        let p = Person()
        p.newNote()
        p.menu("Options", "Answer Handwritten Math", "Suggest")
        onePlusOne(p)
        XCTAssertTrue(p.sees("Suggested", within: 15))
        p.tap("Lasso")
        p.tapPage(0.515, 0.427)
        XCTAssertTrue(p.doesNotSee("Suggested"), "accepted")
        XCTAssertTrue(p.sees("answer 2"))
        p.menu("Options", "Answer Handwritten Math", "Off")
        XCTAssertTrue(p.doesNotSee("answer 2"))
        p.menu("Options", "Answer Handwritten Math", "Auto")
        XCTAssertTrue(p.sees("answer 2", within: 15))
        p.expect(strokes: 6)
        p.tapPage(0.515, 0.427)
        choose(p, "Correct Reading…")
        let field = p.app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.buttons.firstMatch.tap()      // clears it
        field.typeText("1+2=")
        p.app.alerts.buttons["Replace Once"].tap()
        XCTAssertTrue(p.sees("3", within: 8))
        p.expect(strokes: 0, nil, "the ink was replaced")
        p.tap("Lasso")
        XCTAssertTrue(p.sees("1+2="))
        p.wait(1)
        let shot = XCTAttachment(screenshot: p.app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        // Where the old 1 was tallest, below the typed math, the paper is empty again.
        XCTAssertLessThan(darkPixels(p.app.screenshot().image, CGRect(x: 0.24, y: 0.432, width: 0.03, height: 0.006)), 5, "old ink is still on screen")
        p.tap("Undo")
        p.expect(strokes: 6, nil, "one step brings the ink back")
        XCTAssertTrue(p.sees("answer 2", within: 15))
    }
    /// The slider over the keyboard changes a number, and one Undo takes the whole drag back.
    func testTheNumberSlider() {
        let p = Person()
        p.newNote()
        p.write("Math", "5+5=", 0.3, 0.4)
        XCTAssertTrue(p.sees("10"))
        let slider = p.app.sliders["Adjust number"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.adjust(toNormalizedSliderPosition: 0.8)
        XCTAssertTrue(p.doesNotSee("5+5="), "the number changed")
        p.tap("Lasso")
        p.tap("Undo")
        XCTAssertTrue(p.sees("5+5="))
        XCTAssertTrue(p.sees("10"))
    }
    /// A typed equation becomes a graph, and one Undo takes it away.
    func testAnEquationBecomesAGraph() {
        let p = Person()
        p.newNote()
        p.write("Math", "y = x^2", 0.3, 0.4)
        p.tap("Lasso")
        p.tapPage(0.33, 0.41)
        choose(p, "Make Graph")
        p.wait(1)
        let shot = XCTAttachment(screenshot: p.app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(p.sees("raph"))
        p.tap("Undo")
        XCTAssertTrue(p.doesNotSee("raph"))
        XCTAssertTrue(p.sees("y = x^2"))
    }
    func testWriteAndTurnFast() {
        let p = Person()
        p.newNote()
        p.menu("Add Page", "After This Page")
        for i in 0..<5 {
            for name in ["Previous Page", "Next Page"] {
                p.button(name).tap()
                p.wait(0.4)
                p.at(0.2, 0.3 + 0.08 * Double(i)).press(forDuration: 0.01, thenDragTo: p.at(0.7, 0.3 + 0.08 * Double(i)), withVelocity: .fast, thenHoldForDuration: 0)
            }
        }
        p.expect(strokes: 5, nil, "Page 2.")
        p.tap("Previous Page")
        p.expect(strokes: 5, nil, "Page 1.")
    }

    /// W39: swiping turns pages, not when zoomed in, and the ends stay the ends.
    func testSwipingAndTheEnds() {
        let p = Person()
        p.newNote()
        p.draw(0.3, 0.4, 0.6, 0.4)
        p.menu("Add Page", "After This Page")
        p.draw(0.3, 0.5, 0.6, 0.5)
        p.expect(strokes: 1)
        p.tap("Text")      // fingers draw in these tests, so not with a pen
        p.swipe(left: false); XCTAssertEqual(p.page, "1 of 2")
        p.swipe(left: false); XCTAssertEqual(p.page, "1 of 2", "Before the first page there is nothing")
        for _ in 0..<8 { p.tap("Zoom In") }
        p.drag(0.6, 0.6, 0.4, 0.6); XCTAssertEqual(p.page, "1 of 2", "Zoomed in, a drag moves the page")
        p.tap(p.zoom)
        p.swipe(left: true); XCTAssertEqual(p.page, "2 of 2")
        p.swipe(left: true); XCTAssertEqual(p.page, "3 of 3", "W39, decided on 28 December 2026: past a written last page, a page is added")
        p.swipe(left: true); XCTAssertEqual(p.page, "3 of 3", "Past an empty last page there is nothing")
    }

    /// W40: turning the iPad keeps the page, the tool and redo.
    func testTurningTheIPadKeepsEverything() {
        let p = Person()
        p.newNote()
        p.tap("Highlighter"); p.tap("Color 3"); p.tap("Thick")
        p.draw(0.2, 0.4, 0.7, 0.4); p.draw(0.2, 0.6, 0.7, 0.6)
        p.expect(strokes: 2)
        p.tap("Undo"); p.expect(strokes: 1)
        for wide in [true, false] {
            p.rotate(landscape: wide)
            XCTAssertTrue(p.isOn("Highlighter") && p.isOn("Color 3") && p.isOn("Thick"), "The tool changed")
            p.expect(strokes: 1)
            XCTAssertTrue(p.canTap("Redo"))
        }
        p.tap("Redo"); p.expect(strokes: 2)
    }

    // MARK: Read Only (W41)

    func testReadOnlyStopsTouches() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.4, 0.7, 0.4); p.draw(0.2, 0.6, 0.7, 0.6)
        p.tap("Undo"); p.expect(strokes: 1)
        p.tap("Read Only")
        p.draw(0.2, 0.5, 0.7, 0.5)
        p.fingers(2); p.expect(strokes: 1, nil, "Undo by tapping.")
        p.fingers(3); p.expect(strokes: 1, nil, "Redo by tapping.")
        p.tap("Read Only")
        XCTAssertTrue(p.canTap("Undo") && p.canTap("Redo"), "Undo and redo are as they were")
        p.tap("Redo"); p.expect(strokes: 2)
        p.draw(0.2, 0.75, 0.7, 0.75); p.expect(strokes: 3, nil, "The pen writes again.")
    }
    /// The page and options menus.
    func testReadOnlyStopsPageChanges() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.4, 0.7, 0.4)
        p.tap("Read Only")
        let add = p.button("Add Page")
        if add.exists, add.isEnabled {
            add.tap()
            let after = p.button("After This Page")
            if after.waitForExistence(timeout: 3), after.isEnabled { after.tap() } else { p.tapPage(0.5, 0.9) }
            p.wait(1)
        }
        XCTAssertTrue(p.app.buttons["1 of 1"].exists, "W41: a page was added in Read Only")
        p.expect(strokes: 1)
    }
    func testReadOnlyStopsAChosenObject() {
        let p = Person()
        p.newNote()
        p.write("Text", "alpha", 0.3, 0.4)
        p.tap("Lasso")
        p.wait(1.2)
        let start = p.words("alpha").frame, grab = p.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: start.minX + 25, dy: start.midY))
        grab.tap()
        p.wait(0.8)
        p.tap("Read Only")
        // The first tap may only have closed the object's menu.
        if !p.isOn("Read Only") { p.tap("Read Only") }
        XCTAssertTrue(p.isOn("Read Only"))
        let now = p.words("alpha").frame
        let from = p.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: now.minX + 25, dy: now.midY))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 120, dy: 0)), withVelocity: .default, thenHoldForDuration: 0.1)
        p.wait(0.8)
        XCTAssertEqual(p.words("alpha").frame.minX, now.minX, accuracy: 5, "W41: an object was moved in Read Only")
    }

    // MARK: Never losing ink

    private func openOnlyNote(_ p: Person, line: UInt = #line) {
        let note = p.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Note '")).firstMatch
        guard note.waitForExistence(timeout: 8) else { return XCTFail("The note is gone", line: line) }
        note.tap()
        XCTAssertTrue(p.button("Lasso").waitForExistence(timeout: 8), line: line)
        p.wait(0.6)
    }
    /// W43: force-quit 1.5 seconds after an erase, then after an undo. Nothing comes back from the dead.
    func testForceQuitAfterEraseAndUndo() {
        let p = Person()
        p.newNote()
        for i in 0..<4 { p.draw(0.2, 0.3 + 0.1 * Double(i), 0.7, 0.3 + 0.1 * Double(i)) }
        p.expect(strokes: 4)
        p.tap("Eraser"); p.tap("Whole Stroke")
        p.draw(0.45, 0.56, 0.45, 0.64)
        p.expect(strokes: 3)
        p.wait(1.5)
        p.forceQuitAndReopen(); openOnlyNote(p)
        p.expect(strokes: 3, nil, "After the erase.")
        p.tap("Write")
        p.draw(0.2, 0.75, 0.7, 0.75); p.expect(strokes: 4)
        p.tap("Undo"); p.expect(strokes: 3)
        p.wait(1.5)
        p.forceQuitAndReopen(); openOnlyNote(p)
        p.expect(strokes: 3, nil, "After the undo.")
    }
    /// Ink that was undone must not come back with the next stroke.
    func testUndoneInkStaysGone() {
        let p = Person()
        p.newNote()
        for i in 0..<3 { p.draw(0.2, 0.3 + 0.1 * Double(i), 0.7, 0.3 + 0.1 * Double(i)) }
        p.expect(strokes: 3)
        p.tap("Undo"); p.tap("Undo"); p.expect(strokes: 1)
        p.draw(0.2, 0.7, 0.7, 0.7); p.expect(strokes: 2)
        p.draw(0.2, 0.8, 0.7, 0.8); p.expect(strokes: 3)
        p.library(); openOnlyNote(p)
        p.expect(strokes: 3)
    }
    /// Decided on 28 December 2026: an earlier version opens as a new note, and this one stays.
    func testAnEarlierVersionOpensAsACopy() {
        let p = Person()
        p.newNote()
        p.draw(0.2, 0.4, 0.7, 0.4); p.expect(strokes: 1)
        p.menu("Options", "Rename"); p.answer("Alpha")
        p.library(); p.open("Alpha")
        p.draw(0.2, 0.6, 0.7, 0.6); p.expect(strokes: 2)
        p.menu("Options", "Earlier Versions")
        let old = p.app.buttons.matching(NSPredicate(format: "label CONTAINS '1 page'")).firstMatch
        XCTAssertTrue(old.waitForExistence(timeout: 5), "No version was kept on leaving")
        old.tap()
        XCTAssertTrue(p.sees("Alpha ("), "The copy has the date in its name")
        p.wait(1)
        p.expect(strokes: 1, nil, "The earlier version.")
        p.tap("Alpha")
        p.expect(strokes: 2, nil, "The note itself.")
    }
    /// W45: a dot keeps a quick note. One whose only stroke was undone goes.
    func testADotKeepsAQuickNote() {
        let p = Person(), notes = p.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Options for'"))
        p.newNote()
        p.draw(0.5, 0.5, 0.503, 0.502)
        p.expect(strokes: 1)
        p.library()
        XCTAssertEqual(notes.count, 1, "The dot was lost with its note")
        p.newNote()
        p.draw(0.2, 0.5, 0.7, 0.5); p.expect(strokes: 1)
        p.tap("Undo"); p.expect(strokes: 0)
        p.library()
        p.wait(1)
        XCTAssertEqual(notes.count, 1, "W45: a note with nothing on it stayed")
    }
}

@MainActor final class TypingTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    /// Two taps to type, and one back to the pen. Size, bold and moving are at hand without another tool.
    func testTypeStyleMoveAndWriteOn() {
        let p = Person()
        p.newNote(); p.write("Text", "Chemistry", 0.3, 0.4)
        let small = p.app.textViews.firstMatch.frame.height
        for _ in 0..<4 { p.tap("Bigger Text") }
        p.tap("Bold")
        XCTAssertTrue(p.app.textViews.firstMatch.exists, "changing the look ends typing")
        XCTAssertGreaterThan(p.app.textViews.firstMatch.frame.height, small * 1.3)
        p.app.typeText(" notes")
        // By its edge, while typing.
        let f = p.app.textViews.firstMatch.frame, w = p.app.windows.firstMatch.frame
        p.drag((f.minX + 60) / w.width, (f.minY - 10) / w.height, (f.minX + 60) / w.width, (f.minY + 140) / w.height)
        XCTAssertEqual(p.app.textViews.firstMatch.frame.minY, f.minY + 150, accuracy: 25)
        p.tap("Write")
        XCTAssertTrue(p.sees("Chemistry notes"))
        p.draw(0.2, 0.3, 0.6, 0.3); p.expect(strokes: 1)
        // The next text looks the same.
        p.write("Text", "Second", 0.3, 0.7)
        XCTAssertGreaterThan(p.app.textViews.firstMatch.frame.height, small * 1.3)
        // Older text shows its own look, and can be changed.
        p.tap("Smaller Text"); p.app.typeText("!")
        p.tap("Write"); XCTAssertTrue(p.sees("Second!"))
        // A new note starts with the pen.
        p.tap("Text"); p.library(); p.newNote(); XCTAssertTrue(p.isOn("Write"))
    }

    /// The palette follows a drag to any edge, tucks into a corner, and comes back where it was.
    /// Page 1, held and dragged onto page 3, becomes page 3.
    func testDraggingAPageInThePagesPanel() {
        let p = Person()
        p.newNote(); p.marks(1)
        for n in 2...3 { p.menu("Add Page", "At the End"); p.marks(n) }
        p.tap("Pages"); p.wait(0.8)
        p.button("Page 1").press(forDuration: 1, thenDragTo: p.button("Page 3"), withVelocity: .slow, thenHoldForDuration: 0.8)
        p.wait(1); p.tap("Pages")
        XCTAssertEqual(p.everyPage(), [2, 3, 1])
        p.tap("Undo"); XCTAssertEqual(p.everyPage(), [1, 2, 3])
    }
    func testThePaletteMovesAndTucksAway() {
        let p = Person()
        p.newNote()
        let w = p.app.windows.firstMatch.frame, grip = { p.button("Tuck Away Palette") }
        func pull(_ e: XCUIElement, to x: Double, _ y: Double) { let f = e.frame; p.drag(f.midX / w.width, f.midY / w.height, x, y); p.wait(0.6) }
        for (x, y, upright) in [(0.97, 0.5, true), (0.03, 0.5, true), (0.5, 0.95, false), (0.5, 0.15, false), (0.97, 0.5, true)] {
            pull(grip(), to: x, y)
            for name in ["Undo", "Pen", "Highlighter", "Erase", "Medium", "Color 2", "Style"] { XCTAssertTrue(p.button(name).isHittable, "\(name) at \(x), \(y)") }
            let a = p.button("Pen").frame, b = p.button("Highlighter").frame
            XCTAssertEqual(abs(a.midX - b.midX) < 5, upright, "at \(x), \(y)")
            let shot = XCTAttachment(screenshot: p.app.screenshot()); shot.name = "palette \(x) \(y)"; shot.lifetime = .keepAlways; add(shot)
        }
        p.tap("Erase"); XCTAssertTrue(p.isOn("Eraser")); p.tap("Pen"); XCTAssertTrue(p.isOn("Write"))
        p.draw(0.2, 0.3, 0.6, 0.3); p.expect(strokes: 1)
        pull(grip(), to: 0.98, 0.98)
        XCTAssertFalse(p.button("Highlighter").exists, "it is not tucked away")
        p.draw(0.2, 0.4, 0.6, 0.4); p.expect(strokes: 2)
        pull(p.button("Show Palette"), to: 0.02, 0.98)
        XCTAssertLessThan(p.button("Show Palette").frame.midX, w.width / 2)
        p.tap("Show Palette"); XCTAssertTrue(p.button("Highlighter").isHittable)
        p.tap("Tuck Away Palette"); XCTAssertFalse(p.button("Highlighter").exists); p.tap("Show Palette")
    }
}
