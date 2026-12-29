import XCTest

/// Pictures of the main screens, to compare new ones with old ones. Saved in /tmp/notes-pictures on the Mac.
/// Goes on when a step fails, so that one missing button does not cost the rest.
@MainActor final class PictureTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }
    private func picture(_ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/notes-pictures")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let s = XCUIScreen.main.screenshot()
        try? s.pngRepresentation.write(to: folder.appendingPathComponent(name + ".png"))
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    private func fill(_ p: Person) {
        p.newNote()
        p.write("Text", "Derivatives, week 3", 0.25, 0.25)
        p.tap("Write")
        for (i, y) in [0.32, 0.37, 0.42].enumerated() { for k in 0..<5 { let x = 0.2 + 0.09 * Double(k); p.draw(x, y, x + 0.05, y + Double((k + i) % 2) * 0.02 - 0.01) } }
    }
    private func pick(_ p: Person, _ site: String) { p.tap("Website and Options"); let b = p.app.buttons[site].firstMatch; if b.waitForExistence(timeout: 3) { b.tap(); p.wait(0.8) } }

    private func tour(_ p: Person, _ n: String) {
        picture(n + "01-library")
        fill(p)
        picture(n + "02-page-closed")
        p.tap("Ask AI"); p.wait(1.2)
        picture(n + "03-page-open")
        p.tap("Teach me"); p.wait(2)
        picture(n + "04-first-time")
        p.app.buttons["Cancel"].firstMatch.tap(); p.wait(0.8)
        picture(n + "05-ready")
        pick(p, "Claude")
        p.tap("Check"); p.wait(2.5)
        picture(n + "06-copied")
        XCTAssertTrue(p.sees("Copied."), "Claude gets a copy")
        UIPasteboard.general.string = "# Derivatives\n\n## Power rule\n\n- Bring the power down\n- Lower it by one\n\n$$\\frac{d}{dx} x^2 = 2x$$\n\nWatch the sign when the power is negative."
        XCTAssertTrue(p.sees("Copied. Add it", within: 8), "A copied answer is offered")
        picture(n + "07-offer")
        let paste = p.app.buttons["Paste"].firstMatch
        if paste.waitForExistence(timeout: 3) { paste.tap(); p.wait(2.5) }
        picture(n + "08-preview")
        p.app.buttons["Beside My Writing"].firstMatch.tap(); p.wait(2)
        picture(n + "09-preview-beside")
        p.app.buttons["Add"].firstMatch.tap(); p.wait(1.5)
        picture(n + "10-added")
        XCTAssertTrue(p.sees("Bring the power down"), "The answer is on the page")
        p.tap("Undo"); p.wait(0.8)
        XCTAssertTrue(p.doesNotSee("Bring the power down"), "One undo takes it away")
        p.tap("Website and Options"); picture(n + "11-menu")
        XCTAssertEqual(p.app.keyboards.count, 0, "A menu does not bring up the keyboard")
        close(p)
        for _ in 0..<3 where !p.isOn("Lasso") { p.tap("Lasso"); p.wait(0.4) }
        XCTAssertTrue(p.isOn("Lasso"))
        picture(n + "12-lasso-bar")
        p.words("Derivatives, week 3").tap()      // tests can only draw straight lines, so nothing can be circled
        p.wait(1.2); picture(n + "13-chosen")
        // The one in the menu of what was circled, not the one in the bar.
        let ask = p.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Ask AI'")).allElementsBoundByIndex.last { $0.isHittable && $0.frame.minY > 130 }
        XCTAssertNotNil(ask, "The menu of the lasso has Ask AI")
        ask?.tap(); p.wait(1.2); picture(n + "14-ask-box")
        p.tapPage(0.1, 0.55); p.wait(0.8)
        p.tap("Ask AI"); p.wait(1)
        picture(n + "15-closed-again")
    }
    /// Puts a menu away.
    private func close(_ p: Person) { p.tapPage(0.3, 0.75); p.wait(0.8) }
    func testProbe() {
        for way in 5..<8 {
            let p = Person()
            p.app.terminate(); p.app.launchEnvironment["NOTES_PROBE"] = "\(way)"; p.app.launch(); p.wait(1)
            p.newNote()
            p.write("Text", "abc", 0.25, 0.25); p.tap("Write"); p.wait(1.5)
            p.tap("Options"); p.wait(1)
            print("PATTERN probe way \(way): keyboards \(p.app.keyboards.count)")
        }
        for way in [6, 10, 11, 12, 13] {
            let p = Person()
            p.app.terminate(); p.app.launchEnvironment["NOTES_PROBE"] = "\(way)"; p.app.launch(); p.wait(1)
            p.newNote()
            p.draw(0.2, 0.4, 0.7, 0.4); p.wait(1)
            print("PATTERN fingers way \(way): before \(p.strokes())")
            if way == 6 {
                let t = p.app.debugDescription.components(separatedBy: "\n")
                for l in t { print("PATTERN tree " + l.prefix(230)) }
            }
            p.canvas.tap(withNumberOfTaps: 1, numberOfTouches: 2); p.wait(1)
            print("PATTERN fingers way \(way): after \(p.strokes())")
        }
    }
    func testUpright() { XCUIDevice.shared.orientation = .portrait; tour(Person(), "upright-") }
    func testOnItsSide() {
        let p = Person()
        p.rotate(landscape: true)
        tour(p, "side-")
        p.rotate(landscape: false)
    }
    func testSoundAndSettings() {
        let p = Person()
        fill(p)
        p.tap("Record Sound"); p.wait(3); picture("sound-1-recording")
        p.tap("Stop Recording"); p.wait(2); picture("sound-2-stopped")
        p.tap("Transcript"); p.wait(2); picture("sound-3-transcript")
        p.tap("Playing Options"); picture("sound-3b-player-menu"); close(p)
        p.tap("Ask AI"); p.wait(1.5); picture("sound-4-sidebar")
        p.tap("Close Ask AI"); p.wait(0.6)
        p.tap("Options"); picture("sound-5-options")
        XCTAssertEqual(p.app.keyboards.count, 0, "A menu does not bring up the keyboard")
        close(p)
        p.tap("Close Recording"); p.wait(0.6); picture("sound-5b-closed")
        p.library(); p.tap("Settings"); p.wait(1); picture("sound-6-settings")
    }
    func testDark() {
        let p = Person()
        p.app.terminate(); p.app.launchArguments = ["-appearance", "2"]; p.app.launch(); p.wait(1)
        fill(p)
        picture("dark-1-closed")
        p.tap("Ask AI"); pick(p, "Claude"); p.tap("Check"); p.wait(2.5)
        picture("dark-2-copied")
        p.tap("Website and Options"); picture("dark-3-menu"); close(p)
        p.tap("Ask AI"); p.wait(0.8)
        p.tap("Record Sound"); p.wait(2.5); picture("dark-4-recording")
        p.tap("Stop Recording"); p.wait(1)
        p.library(); p.wait(3); picture("dark-5-library")
    }
    /// The real websites, signed out. Opens each once and does nothing there.
    func testWebsitesLoad() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "1"]
        app.launch()
        let new = app.buttons["New"].firstMatch
        _ = new.waitForExistence(timeout: 8); new.tap()
        let ask = app.buttons["Ask AI"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 8)); ask.tap()
        for s in ["ChatGPT", "Claude", "Gemini"] {
            app.buttons["Website and Options"].firstMatch.tap()
            let b = app.buttons[s].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 4)); b.tap()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 9))
            picture("web-\(s)")
        }
        // Safari's own close button closes the sidebar, and the website is still there afterwards.
        let close = app.buttons.matching(NSPredicate(format: "label IN {'Close', 'Done'}")).firstMatch
        if close.waitForExistence(timeout: 4) { close.tap() } else { XCTFail("Safari's view has no close button") }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.5))
        picture("web-closed")
        ask.tap()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 3))
        picture("web-opened-again")
    }
}
