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
}
