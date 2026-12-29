import XCTest

/// Library, tabs, pages, typing, sharing and leaving, through the real screens.
/// From a plan written before the code was read (PLAN-library.md). Its expected results are not to be changed to match the app.
/// "Unclear" in a name means the app's description does not say, so a failure is a question and not yet a bug.
@MainActor final class LibraryScreenTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    // MARK: Library

    func testCase01_BlankNotesVanishAndUsedOnesStay() {
        let p = Person()
        for _ in 0..<5 { p.newNote(); p.library() }
        XCTAssertEqual(p.notes, 0, "five blank notes leave nothing")
        p.newNote(); p.draw(0.4, 0.5, 0.41, 0.5); p.library()
        XCTAssertEqual(p.notes, 1, "a tiny mark counts")
        p.newNote(); p.write("Text", "x", 0.3, 0.4); p.library()
        XCTAssertEqual(p.notes, 2, "one letter counts")
        p.newNote(); p.write("Math", "2+3=\n", 0.3, 0.4); p.library()
        XCTAssertEqual(p.notes, 3, "math counts")
        p.tap("Trash")
        XCTAssertEqual(p.notes, 0, "blank notes do not go to the Trash")
    }
    func testCase01e_DrawnThenUndoneIsStillBlank() {
        let p = Person()
        p.newNote(); p.draw(0.3, 0.4, 0.6, 0.4); p.expect(strokes: 1); p.tap("Undo"); p.expect(strokes: 0); p.library()
        XCTAssertEqual(p.notes, 0, "nothing is written on it, so it should disappear")
    }
    func testCase01d_Unclear_NamedBlankNoteStays() {
        let p = Person()
        p.newNote(); p.rename("Keep me"); p.library()
        XCTAssertTrue(p.has("Keep me"))
    }

    func testCase03and04_FoldersInsideFolders() {
        let p = Person()
        p.tap("New Folder"); p.answer("Alpha")
        for (outer, inner) in [("Alpha", "Beta"), ("Beta", "Gamma")] { p.hold(outer); p.tap("New Folder Inside"); p.answer(inner) }
        p.tap("Gamma"); p.note("Deep"); p.library()
        p.hold("Alpha"); p.tap("Move Into")
        // Moving a folder into its own child is not offered, or does nothing.
        let offered = p.app.collectionViews.buttons["Gamma"].firstMatch
        offered.waitForExistence(timeout: 2) ? offered.tap() : p.tapPage(0.95, 0.95)
        p.wait(0.6)
        for f in ["Alpha", "Beta", "Gamma"] { XCTAssertTrue(p.button(f).waitForExistence(timeout: 3), "\(f) is gone") }
        p.tap("Gamma")
        XCTAssertTrue(p.has("Deep"))
        p.forceQuitAndReopen()
        p.tap("Gamma")
        XCTAssertTrue(p.has("Deep"), "after opening the app again")
    }
    func testCase05and06_RemovingAFolderKeepsItsNotes() {
        let p = Person()
        p.tap("New Folder"); p.answer("Home")
        p.tap("Home"); p.note("Lodger", strokes: 2); p.library()
        p.menu("Options for Lodger", "Add to Favorites")
        p.hold("Home"); p.tap("Delete Folder"); p.tap("Delete Folder")      // it asks first
        p.wait(0.8)
        p.tap("Trash")      // unclear: the Trash, or up a level
        if p.has("Lodger", within: 2) { p.menu("Options for Lodger", "Put Back") }
        p.tap("All Notes"); XCTAssertTrue(p.has("Lodger"))
        p.tap("Favorites"); XCTAssertTrue(p.has("Lodger"), "it keeps its star")
        p.open("Lodger"); p.expect(strokes: 2)
    }
    func testCase07_DeleteForeverTakesOneAndOnlyAfterYes() {
        let p = Person()
        for t in ["First", "Second"] { p.note(t); p.library(); p.menu("Options for \(t)", "Move to Trash") }
        p.tap("Trash")
        p.menu("Options for First", "Delete Forever…")
        XCTAssertTrue(p.button("Delete Forever").waitForExistence(timeout: 4), "it asks first")
        p.tapPage(0.95, 0.95)
        XCTAssertTrue(p.has("First") && p.has("Second"), "saying no deletes nothing")
        p.menu("Options for First", "Delete Forever…", "Delete Forever")
        XCTAssertTrue(p.gone("First"))
        p.menu("Options for Second", "Put Back")
        p.forceQuitAndReopen()
        XCTAssertTrue(p.has("Second") && p.gone("First"))
        p.open("Second"); p.expect(strokes: 1)
    }
    func testCase08_TrashingANoteThatIsOpenInATab() {
        let p = Person()
        p.note("Stays"); p.library(); p.note("Goes"); p.draw(0.2, 0.7, 0.7, 0.7); p.library()
        p.menu("Options for Goes", "Move to Trash")
        p.open("Stays")
        XCTAssertFalse(p.button("Close Goes").exists, "a note in the Trash has no tab")
        p.expect(strokes: 1); p.library()
        p.tap("Trash"); p.menu("Options for Goes", "Put Back"); p.tap("All Notes")
        p.open("Goes"); p.expect(strokes: 2, nil, "the last stroke before the Trash is kept.")
    }
    func testCase09_SortsAndRememberingTheChoice_OrderUnclear() {
        let p = Person()
        for t in ["banana", "Apple", "cherry"] { p.note(t); p.library(); p.wait(1) }
        p.open("banana"); p.draw(0.2, 0.7, 0.7, 0.7); p.library(); p.wait(0.6)
        p.open("cherry"); p.library(); p.wait(0.6)      // only looked at
        for (name, order) in [("Last Edited", ["banana", "cherry", "Apple"]), ("Created", ["cherry", "Apple", "banana"]), ("Name", ["Apple", "banana", "cherry"])] {
            p.menu("Sort", name)
            XCTAssertEqual(p.order(["Apple", "banana", "cherry"]), order, name)
        }
        p.forceQuitAndReopen()
        XCTAssertEqual(p.order(["Apple", "banana", "cherry"]), ["Apple", "banana", "cherry"], "the choice is remembered")
        p.menu("Sort", "Last Edited")
    }
    func testCase10_HostileNames() {
        let p = Person()
        p.note("Old name"); p.library(); p.note("Other"); p.library()
        p.menu("Options for Old name", "Rename"); p.answer("   ")
        XCTAssertTrue(p.has("Old name"), "a name of spaces keeps the old one")
        var now = "Old name"
        for name in [#"a/b\c:d"#, "..", ".hidden", "👩‍👩‍👧 é ßÅ", "مرحبا", #""quotes" & <b>"#, String(repeating: "a", count: 300)] {
            p.menu("Options for \(now)", "Rename"); p.answer(name)
            XCTAssertTrue(p.has(name), "“\(name.prefix(20))” is not shown as typed")
            now = name
        }
        p.forceQuitAndReopen()
        XCTAssertTrue(p.has(now) && p.has("Other"))
    }
    func testCase11and12_SearchFollowsEdits() {
        let p = Person()
        p.newNote(); p.write("Text", "quokka here", 0.3, 0.4); p.rename("Animals"); p.library()
        p.note("Empty words"); p.library(); p.wait(6)
        p.search("QUOKKA")
        XCTAssertTrue(p.sees("quokka here", within: 8))
        XCTAssertFalse(p.words("Empty words").exists, "only the right note")
        p.words("quokka here").tap()
        XCTAssertTrue(p.button("Lasso").waitForExistence(timeout: 6))
        p.menu("Options", "Rename"); p.answer("Beasts")
        p.library(); p.wait(6)
        p.clearSearch(); p.search("nothinglikethis")
        XCTAssertTrue(p.sees("Nothing found"))
        p.clearSearch()
        XCTAssertTrue(p.has("Beasts") && p.has("Empty words"), "an empty search shows the library")
    }
    func testSearchMarksTheWordsOnThePage() {
        let p = Person()
        p.newNote(); p.write("Text", "quokka and quokka", 0.3, 0.4); p.library(); p.wait(6)
        p.search("quokka")
        XCTAssertTrue(p.sees("quokka and quokka", within: 8))
        p.words("quokka and quokka").tap()
        XCTAssertTrue(p.sees("1 of 2 on this page", within: 8))
        p.tap("Next Match"); XCTAssertTrue(p.sees("2 of 2 on this page"))
        p.tap("Next Match"); XCTAssertTrue(p.sees("1 of 2 on this page"), "goes round")
        p.tap("End Search"); XCTAssertTrue(p.doesNotSee("on this page"))
    }

    // MARK: Tabs

    func testCase14and17_TabsKeepTheirOwnInk() {
        let p = Person(), names = ["One", "Two", "Three"]
        for t in names { p.note(t); p.library() }
        for t in names { p.open(t); if t != "Three" { p.library() } }
        for round in 0..<3 { for t in names { p.tap(t); p.draw(0.2, 0.55 + 0.06 * Double(round), 0.7, 0.55 + 0.06 * Double(round)) } }
        for t in names { p.tap(t); p.wait(0.4); p.expect(strokes: 4, nil, t) }
        p.tap("Two"); p.tap("Undo"); p.expect(strokes: 3)
        p.tap("One"); p.expect(strokes: 4, nil, "undo in Two changed One.")
        p.tap("Two"); p.draw(0.2, 0.8, 0.7, 0.8); p.tap("Close Two")
        XCTAssertTrue(p.button("Lasso").waitForExistence(timeout: 4), "a neighbour is shown"); p.expect(strokes: 4)
        p.tap("Close Three"); p.expect(strokes: 4)
        p.tap("Close One")
        XCTAssertTrue(p.button("New").waitForExistence(timeout: 5), "closing the last tab shows the library")
        p.open("Two"); p.expect(strokes: 4, nil, "the stroke just before closing.")
    }

    // MARK: Notebooks and pages

    func testCase19_NotebookSheetCancelsAndCreates() {
        let p = Person()
        p.hold("New"); p.tap("Notebook…")
        let name = p.app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Never")
        p.tap("Cancel")
        XCTAssertTrue(p.gone("Never") && p.notes == 0)
        p.hold("New"); p.tap("Notebook…")
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Scores\n")
        p.tap("Plum"); p.app.buttons["Paper, Lined"].firstMatch.exists ? p.app.buttons["Paper, Lined"].firstMatch.tap() : p.words("Lined").tap()
        p.wait(0.5); p.tap("Music")
        p.tap("Create")
        XCTAssertTrue(p.button("Lasso").waitForExistence(timeout: 8))
        p.menu("Options", "Change Paper")
        XCTAssertTrue(p.app.buttons["Music"].firstMatch.waitForExistence(timeout: 4) && p.app.buttons["Music"].firstMatch.isSelected, "the paper that was picked")
        p.tapPage(0.95, 0.95); p.tapPage(0.95, 0.95); p.library()
        XCTAssertTrue(p.has("Scores")); XCTAssertEqual(p.notes, 1)
    }
    /// One tap: the next page, right after this one and open, with no menu.
    func testAddPageIsOneTap() {
        let p = Person()
        p.newNote(); p.marks(1)
        p.tap("Add Page"); p.wait(0.8)
        XCTAssertFalse(p.button("At the End").exists, "a menu opened")
        XCTAssertEqual(p.page, "2 of 2"); p.marks(2)
        p.goTo(1); p.tap("Add Page"); p.wait(0.8)
        XCTAssertEqual(p.page, "2 of 3"); p.expect(strokes: 0); p.marks(3)
        XCTAssertEqual(p.everyPage(), [1, 3, 2])
        p.goTo(3); p.tap("Add Page"); p.wait(0.8); XCTAssertEqual(p.page, "4 of 4")
        p.tap("Undo"); XCTAssertEqual(p.everyPage(), [1, 3, 2])
    }
    func testCase20_AddingPagesUndoAndRedo() {
        let p = Person()
        p.newNote(); p.marks(1); p.menu("Add Page", "At the End"); p.marks(2)
        p.menu("Add Page", "Before This Page"); p.marks(3)
        p.menu("Add Page", "After This Page"); p.marks(4)
        XCTAssertEqual(p.everyPage(), [1, 3, 4, 2])
        var undone = 0
        while p.canTap("Undo"), undone < 30 { p.tap("Undo"); undone += 1 }
        XCTAssertEqual(undone, 13, "10 strokes and 3 pages are 13 steps")
        XCTAssertEqual(p.page, "1 of 1"); p.expect(strokes: 0)
        for _ in 0..<undone { p.tap("Redo") }
        XCTAssertFalse(p.canTap("Redo"))
        XCTAssertEqual(p.everyPage(), [1, 3, 4, 2])
    }
    func testCase21to23_MoveBookmarkTrashAndPutBackInThePagesPanel() {
        let p = Person()
        p.newNote(); p.marks(1)
        for n in 2...4 { p.menu("Add Page", "At the End"); p.marks(n) }
        p.goTo(2); p.menu("Options", "Bookmark This Page")
        p.tap("Pages"); p.menu("2", "Move Later"); p.wait(0.5); p.tap("Pages")
        XCTAssertEqual(p.everyPage(), [1, 3, 2, 4])
        p.goTo(3); p.menu("Options", "Move Page to Trash")
        p.expect(strokes: 4, nil, "the page after it is shown.")
        p.tap("Pages"); p.tap("Bookmarks")
        XCTAssertTrue(p.sees("No bookmarks yet"), "no bookmark for a page that is in the trash")
        p.tapInPanel("Trash"); p.optionsInPanel(); p.tap("Put Back"); p.tapInPanel("Bookmarks")
        XCTAssertTrue(p.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Page '")).firstMatch.waitForExistence(timeout: 4), "the bookmark comes back with its page")
        p.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Page '")).firstMatch.tap(); p.wait(0.6); p.tap("Pages")
        p.expect(strokes: 2, nil, "the bookmark opens its own page.")
        XCTAssertEqual(p.everyPage().sorted(), [1, 2, 3, 4])
    }
    func testCase22_TheLastPageCannotGo() {
        let p = Person()
        p.newNote(); p.marks(1); p.menu("Add Page", "At the End"); p.marks(2)
        p.menu("Options", "Move Page to Trash"); p.expect(strokes: 1); XCTAssertEqual(p.page, "1 of 1")
        p.tap("Options")
        let b = p.button("Move Page to Trash")
        XCTAssertTrue(b.waitForExistence(timeout: 4))
        if b.isEnabled { b.tap(); p.wait(0.6) } else { p.tapPage(0.95, 0.95) }
        XCTAssertTrue(p.page.hasSuffix("of 1"), "there is always a page")
    }
    func testCase24_SwipingAtTheEndsAndWhileZoomed() {
        let p = Person(.pencilOnly)
        p.newNote()
        p.menu("Add Page", "At the End"); p.menu("Add Page", "At the End")
        p.swipe(left: true); XCTAssertEqual(p.page, "3 of 3", "the end does not wrap or add a page")
        for n in ["2 of 3", "1 of 3", "1 of 3"] { p.swipe(left: false); XCTAssertEqual(p.page, n) }
        p.swipe(left: true); XCTAssertEqual(p.page, "2 of 3", "one swipe, one page")
        for i in 0..<20 { i % 2 == 0 ? p.app.swipeLeft(velocity: .fast) : p.app.swipeRight(velocity: .fast) }
        p.wait(1); XCTAssertTrue(["1 of 3", "2 of 3", "3 of 3"].contains(p.page))
        let before = p.page
        for _ in 0..<20 { p.tap("Zoom In") }
        XCTAssertEqual(p.zoom, "400%")
        p.swipe(left: true); p.swipe(left: false)
        XCTAssertEqual(p.page, before, "a drag inside a zoomed page moves the page")
    }

    /// Decided on 28 December 2026: it adds a page and says so.
    func testCase24_SwipingPastAWrittenLastPageAddsOne() {
        let p = Person(.pencilOnly)
        p.newNote(); p.write("Text", "full", 0.3, 0.4); p.tap("Write"); p.wait(1)
        p.swipe(left: true)
        XCTAssertEqual(p.page, "2 of 2")
        XCTAssertTrue(p.sees("Page added", within: 1), "a page was added without saying so")
    }

    // MARK: Read Only

    func testCase25_ReadOnlyStopsKeyboardUndo() {
        let p = Person()
        p.newNote(); p.marks(2); p.tap("Read Only")
        p.app.typeKey("z", modifierFlags: .command); p.wait(0.6)
        p.expect(strokes: 2, nil, "Command-Z undid a stroke in Read Only.")
    }

    func testCase25_ReadOnlyStopsDrawingTypingAndUndo() {
        let p = Person()
        p.newNote(); p.marks(2); p.write("Text", "fixed", 0.3, 0.75); p.tap("Read Only")
        p.draw(0.2, 0.6, 0.7, 0.6); p.drag(0.32, 0.755, 0.6, 0.5); p.tapPage(0.32, 0.755)
        p.wait(0.5); p.expect(strokes: 2, nil, "drawing.")
        XCTAssertFalse(p.app.keyboards.firstMatch.exists, "typing")
        XCTAssertTrue(p.sees("fixed"))
        p.fingers(2); p.fingers(2); p.wait(0.5)
        p.expect(strokes: 2, nil, "a two-finger tap undid something in Read Only.")
        XCTAssertTrue(p.sees("fixed"), "a two-finger tap undid the text in Read Only")
        p.tap("Read Only"); p.tap("Write"); p.draw(0.2, 0.6, 0.7, 0.6); p.expect(strokes: 3, nil, "editing works again.")
    }
    func testCase25_ReadOnlyStopsAddingPages() {
        let p = Person()
        p.newNote(); p.marks(1); p.tap("Read Only")
        if p.canTap("Add Page") { p.tap("Add Page"); if p.button("At the End").waitForExistence(timeout: 2), p.button("At the End").isEnabled { p.tap("At the End") } }
        XCTAssertEqual(p.page, "1 of 1", "a page was added in Read Only")
    }
    func testCase25_ReadOnlyStopsTrashingPages() {
        let p = Person()
        p.newNote(); p.marks(1); p.menu("Add Page", "At the End"); p.marks(2); p.tap("Read Only")
        p.tap("Options")
        let b = p.button("Move Page to Trash")
        if b.waitForExistence(timeout: 3), b.isEnabled { b.tap(); p.wait(0.6) }
        XCTAssertEqual(p.page, "2 of 2", "a page went to the trash in Read Only")
    }

    // MARK: Typing

    func testCase27_LeavingInTheMiddleOfAWord() {
        let ways: [(String, (Person) -> Void)] = [
            ("closing the tab", { p in p.tap("Close Word"); p.library(); p.open("Word") }),
            ("going to the library", { p in p.library(); p.open("Word") }),
            ("turning the page", { p in p.tap("Next Page"); p.tap("Previous Page") }),
            ("another tab", { p in p.tap("Other"); p.tap("Word") }),
            ("leaving the app and closing it", { p in p.leaveAndReopen(); p.open("Word") })]
        for (why, leave) in ways {
            let p = Person()
            p.note("Other"); p.library(); p.newNote(); p.rename("Word"); p.menu("Add Page", "At the End"); p.tap("Previous Page")
            p.write("Text", "unfinished sen", 0.3, 0.35)
            leave(p)
            XCTAssertTrue(p.sees("unfinished sen"), why)
        }
    }
    func testCase28_EmptyBoxLeavesNothing() {
        let p = Person()
        p.newNote(); p.write("Text", "", 0.3, 0.4); p.tap("Write"); p.wait(1)
        XCTAssertFalse(p.canTap("Undo"), "an empty box is not a step")
        p.draw(0.25, 0.41, 0.6, 0.41); p.expect(strokes: 1, nil, "nothing invisible is in the way.")
        p.tap("Undo"); p.write("Text", "", 0.3, 0.4); p.library()
        XCTAssertEqual(p.notes, 0, "an empty box is not writing")
    }
    func testCase28_ABoxDraggedOffThePageCanBeBroughtBack() {
        let p = Person()
        p.newNote(); p.rotate(landscape: true)
        p.write("Text", "runaway", 0.4, 0.5); p.tap("Lasso"); p.wait(1.2)
        let was = p.words("runaway").frame, w = p.app.windows.firstMatch.frame
        func grab() -> (Double, Double) { let f = p.words("runaway").frame; return (max(f.minX + 15, 4) / w.width, f.midY / w.height) }
        var g = grab(); p.tapPage(g.0, g.1); p.drag(g.0, g.1, 0.99, 0.5)
        XCTAssertTrue(p.words("runaway").exists)
        g = grab(); XCTAssertLessThan(g.0, 1, "it is off the screen")
        p.tapPage(0.5, 0.7); p.tapPage(g.0, g.1); p.drag(g.0, g.1, 0.4, 0.5)
        XCTAssertEqual(p.words("runaway").frame.minX, was.minX, accuracy: 60, "it cannot be brought back")
    }
    func testCase31_ChangingANameChangesTheAnswerBelow() {
        let p = Person()
        p.newNote(); p.write("Math", "x = 5\n", 0.25, 0.35); p.write("Math", "2x+1 =\n", 0.25, 0.5)
        XCTAssertTrue(p.sees("2x+1 = 11"))
        p.tap("Math"); p.words("x = 5").tap(); XCTAssertTrue(p.app.textViews.firstMatch.waitForExistence(timeout: 4))
        p.app.typeText("0\n")
        XCTAssertTrue(p.sees("2x+1 = 101"))
        p.tap("Undo"); XCTAssertTrue(p.sees("2x+1 = 11"))
        p.leaveAndReopen(); p.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Note '")).firstMatch.tap()
        XCTAssertTrue(p.sees("2x+1 = 11"))
    }

    // MARK: Sharing, settings, compact mode

    func testCase37_SharingShowsTheSheetAndChangesNothing() {
        let p = Person()
        p.newNote(); p.marks(1); p.menu("Add Page", "At the End"); p.marks(2)
        for item in ["This Page as PDF", "Whole Document as PDF"] {
            p.menu("Share", item)
            XCTAssertTrue(p.app.otherElements["ActivityListView"].waitForExistence(timeout: 12), item)
            let close = p.app.buttons["header.closeButton"].firstMatch
            close.exists ? close.tap() : p.tapPage(0.03, 0.5)
            p.wait(1)
        }
        p.expect(strokes: 2); XCTAssertEqual(p.page, "2 of 2"); XCTAssertEqual(p.everyPage(), [1, 2])
    }
    func testCase38_FingerDrawingSetting() {
        let p = Person(.pencilOnly)
        func toggle() {
            p.menu("Options", "Settings")
            let s = p.app.switches["Draw with a finger"].firstMatch
            XCTAssertTrue(s.waitForExistence(timeout: 5)); s.switches.firstMatch.exists ? s.switches.firstMatch.tap() : s.tap(); p.tap("Done")
        }
        p.newNote(); p.drag(0.5, 0.7, 0.5, 0.5); p.expect(strokes: 0, nil, "a finger only moves the page.")
        toggle(); p.draw(0.2, 0.5, 0.7, 0.5); p.draw(0.2, 0.6, 0.7, 0.6); p.expect(strokes: 2)
        p.fingers(2); p.expect(strokes: 1, nil, "two fingers undo once and leave no dots.")
        toggle(); p.drag(0.5, 0.7, 0.5, 0.5); p.expect(strokes: 1)
    }
    func testCase39_Unclear_CompactModeReachesEverything() {
        let p = Person()
        p.newNote(); p.menu("Options", "Compact Mode"); p.rename("Small"); p.draw(0.2, 0.5, 0.7, 0.5); p.expect(strokes: 1)
        p.menu("Options", "Bookmark This Page"); p.menu("Add Page", "At the End"); XCTAssertEqual(p.page, "2 of 2")
        p.write("Text", "tiny words", 0.3, 0.5); p.write("Math", "6*7=\n", 0.3, 0.65); XCTAssertTrue(p.sees("6*7= 42"))
        p.menu("Options", "Move Page to Trash"); XCTAssertEqual(p.page, "1 of 1"); p.tap("Undo"); XCTAssertEqual(p.page, "2 of 2")
        for name in ["Library", "Pages", "Search", "Read Only", "Lasso", "Write", "Eraser", "Text", "Math", "Undo", "Redo", "Add Page", "Share", "Options", "Zoom In", "Zoom Out", "Previous Page"] { XCTAssertTrue(p.button(name).exists && p.button(name).isHittable, "\(name) cannot be reached") }
    }
    func testCase39_Unclear_CompactModeCanSwitchTabs() {
        let p = Person()
        p.note("First"); p.library(); p.note("Second"); p.menu("Options", "Compact Mode")
        XCTAssertTrue(p.button("First").waitForExistence(timeout: 3) && p.button("First").isHittable, "open tabs cannot be reached in compact mode")
    }

    // MARK: Any sequence

    /// P3 and P5: random steps, then the app is killed with no warning 1.6 seconds after the last one.
    func testP5_AnySequenceThenAHardKill() {
        for seed in 1...4 as ClosedRange<UInt64> {
            var r = Dice(state: seed), pages = [0], here = 0, log: [String] = []
            let p = Person()
            p.newNote(); p.rename("Dice")
            for _ in 0..<14 {
                switch r.roll(7) {
                case 0, 1, 2: if pages[here] < 8 { let y = 0.36 + 0.05 * Double(pages[here]); p.draw(0.2, y, 0.7, y); pages[here] += 1; log.append("stroke") }
                case 3: p.menu("Add Page", "Before This Page"); pages.insert(0, at: here); log.append("add before")
                case 4: p.menu("Add Page", "After This Page"); here += 1; pages.insert(0, at: here); log.append("add after")
                case 5: if pages.count > 1 { p.menu("Options", "Move Page to Trash"); pages.remove(at: here); here = min(here, pages.count - 1); log.append("trash") }
                default: if here > 0 { p.tap("Previous Page"); here -= 1; log.append("previous") }
                }
            }
            p.wait(1.6); p.forceQuitAndReopen(); p.open("Dice")
            XCTAssertEqual(p.everyPage(), pages, "seed \(seed): \(log.joined(separator: ", "))")
        }
    }
}

private struct Dice {
    var state: UInt64
    mutating func roll(_ n: Int) -> Int {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int((z ^ (z >> 31)) % UInt64(n))
    }
}

extension Person {
    /// Covers on screen.
    var notes: Int { wait(0.5); return app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Options for '")).count }
    func has(_ title: String, within t: Double = 5) -> Bool { cover(title).waitForExistence(timeout: t) }
    func gone(_ title: String) -> Bool { cover(title).waitForNonExistence(timeout: 5) }
    func cover(_ title: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", "Options for \(title)")).firstMatch }
    func order(_ titles: [String]) -> [String] {
        wait(0.6)
        // Reading order: rows first, then across.
        let places: [(title: String, at: Double)] = titles.map { t in
            let f = cover(t).frame
            return (t, (Double(f.minY) / 60).rounded() * 10_000 + Double(f.minX))
        }
        return places.sorted { $0.at < $1.at }.map { $0.title }
    }
    func rename(_ s: String) { menu("Options", "Rename"); answer(s) }
    /// A note with a name and some strokes, left open.
    func note(_ title: String, strokes n: Int = 1) { newNote(); marks(n); rename(title) }
    func marks(_ n: Int) { for i in 0..<n { draw(0.2, 0.36 + 0.05 * Double(i), 0.7, 0.36 + 0.05 * Double(i)) }; expect(strokes: n) }
    func goTo(_ n: Int) {
        for _ in 0..<60 where !page.hasPrefix("1 of") { tap("Previous Page") }
        for _ in 1..<n { tap("Next Page") }
    }
    /// The number of strokes on each page, in order.
    func everyPage() -> [Int] {
        goTo(1)
        var out: [Int] = []
        for _ in 0..<60 {
            wait(0.7); out.append(strokes())
            guard canTap("Next Page") else { break }
            tap("Next Page")
        }
        return out
    }
    func tapInPanel(_ name: String) { app.segmentedControls.buttons[name].firstMatch.tap(); wait(0.5) }
    /// The menu under a page in the Pages panel's trash. The bar has a button with the same name.
    func optionsInPanel() {
        let b = app.buttons.matching(NSPredicate(format: "label == 'Options'")).allElementsBoundByIndex.first { $0.frame.maxX < 320 && $0.frame.minY > 120 }
        XCTAssertNotNil(b, "the trash has no page in it")
        b?.tap()
        wait(0.4)
    }
    func clearSearch() {
        let f = app.textFields.firstMatch
        f.tap()
        if let s = f.value as? String, s != "Search" { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: s.count)) }
        wait(0.4)
    }
}
