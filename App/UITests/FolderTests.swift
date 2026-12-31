import XCTest

/// The system's own folder picker, which alone can give access to a folder outside the app.
@MainActor final class FolderTests: XCTestCase {
    func testPickingAFolderAndOpeningAgain() throws {
        continueAfterFailure = false
        let app = XCUIApplication(), name = "Notes test \(Int.random(in: 1000...9999))"
        app.launchEnvironment = ["NOTES_TEST_LIBRARY": UUID().uuidString, "NOTES_TEST_OFFER": "1"]
        app.launch()
        let choose = app.buttons["Choose Folder…"]
        XCTAssertTrue(choose.waitForExistence(timeout: 20))
        choose.tap()
        let place = app.staticTexts["On My iPad"].firstMatch
        if place.waitForExistence(timeout: 10), place.isHittable { place.tap() }
        // The library has a button with the same name, behind the picker.
        let new = app.navigationBars.buttons["New Folder"].firstMatch
        if !new.waitForExistence(timeout: 5) { print(app.debugDescription); return XCTFail("no New Folder button") }
        new.tap()
        app.typeText(name + "\n")
        let open = app.buttons["Open"].firstMatch
        sleep(2)
        if !open.isHittable { print(app.debugDescription) }
        open.tap()
        let done = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Your notes are now in'")).firstMatch
        if !done.waitForExistence(timeout: 20) { print(app.debugDescription); return XCTFail("the notes were not moved") }
        app.terminate()
        app.launch()
        // The saved access still works, and the offer does not come again.
        XCTAssertTrue(app.staticTexts["All Notes"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["Your notes folder can't be opened"].exists)
        XCTAssertFalse(choose.exists)
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["“\(name)” in Files"].waitForExistence(timeout: 5) || app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.exists)
    }

    // MARK: One folder for every version of the app. `tools/test-folder.sh` runs these in turn and installs or deletes the app in between.

    private func start() -> Person { continueAfterFailure = false; return Person(library: "one-folder") }
    private func openPicker(_ app: XCUIApplication) {
        let choose = app.buttons["Choose Folder…"]
        XCTAssertTrue(choose.waitForExistence(timeout: 20))
        choose.tap()
        let place = app.staticTexts["On My iPad"].firstMatch
        if place.waitForExistence(timeout: 10), place.isHittable { place.tap() }
    }
    private func seesTheNote(_ app: XCUIApplication) {
        let note = app.buttons["Options for One folder"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 20), "the note is not there")
        XCTAssertFalse(app.staticTexts["Your notes folder can't be opened"].exists)
    }
    func testStep1_WriteANoteAndPickAFolder() {
        let p = start(), app = p.app
        p.note("One folder", strokes: 2); p.library()
        openPicker(app)
        let new = app.navigationBars.buttons["New Folder"].firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 8)); new.tap()
        app.typeText("One folder test\n"); sleep(2)
        app.buttons["Open"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Your notes are now in'")).firstMatch.waitForExistence(timeout: 20))
        seesTheNote(app)
    }
    /// After an update nobody picks anything.
    func testStep2_AnUpdateFindsItByItself() {
        let p = start(), app = p.app
        seesTheNote(app)
        XCTAssertFalse(app.buttons["Choose Folder…"].exists)
        p.open("One folder"); p.expect(strokes: 2)
        // marks(1) assumes an empty page. Append to the two strokes verified above.
        p.draw(0.2, 0.46, 0.7, 0.46)
        p.expect(strokes: 3); p.library()
    }
    /// The app was deleted, so it is empty until the same folder is picked.
    func testStep3_AfterDeletingTheAppTheSameFolderBringsEverythingBack() {
        let p = start(), app = p.app
        XCTAssertTrue(app.buttons["Choose Folder…"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Options for One folder"].exists)
        openPicker(app)
        let folder = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'One folder test'")).firstMatch
        XCTAssertTrue(folder.waitForExistence(timeout: 8)); folder.tap(); sleep(2)
        app.buttons["Open"].firstMatch.tap()
        seesTheNote(app)
        p.open("One folder"); p.expect(strokes: 3)
    }
}
