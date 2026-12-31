import XCTest

/// Hands and eyes for the tests: what a person can do in the app, and what they can see.
@MainActor final class Person {
    enum Mode { case finger, pencilOnly }
    let app = XCUIApplication()

    /// Starts the app with an empty library. `pencilOnly` is what a new owner gets: fingers do not draw.
    /// `library` keeps the same one between tests.
    init(_ mode: Mode = .finger, library: String? = nil, hidesBars: Bool = false) {
        XCUIDevice.shared.orientation = Self.isWide ? .landscapeLeft : .portrait
        app.launchEnvironment["NOTES_TEST_LIBRARY"] = library ?? UUID().uuidString
        if library != nil { app.launchEnvironment["NOTES_TEST_OFFER"] = "1" }
        app.launchEnvironment["NOTES_TEST_PENCIL"] = mode == .pencilOnly ? "1" : "0"
        app.launchEnvironment["NOTES_TEST_BARS"] = hidesBars ? "1" : "0"
        app.launchArguments = ["-appearance", "1"]
        app.launch()
    }

    /// `LANDSCAPE=1 tools/test-app.sh screens` runs every test with the iPad on its side.
    static var isWide: Bool { ProcessInfo.processInfo.environment["LANDSCAPE"] == "1" }

    // MARK: Do

    /// Taps the button with this exact name.
    func tap(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let b = button(name)
        guard b.waitForExistence(timeout: 6) else { return XCTFail("There is no “\(name)” button", file: file, line: line) }
        b.tap()
        wait(0.35)
    }
    /// Opens a menu button, then picks from it. `menu("Options", "Rename")`
    func menu(_ names: String..., file: StaticString = #filePath, line: UInt = #line) {
        // A tap on Add Page adds one at once. Its menu is behind a hold.
        for (i, n) in names.enumerated() { if n == "Add Page", i + 1 < names.count { hold(n) } else { tap(n, file: file, line: line) } }
    }
    func hold(_ name: String) { button(name).press(forDuration: 1); wait(0.5) }
    func wait(_ seconds: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds)) }
    /// A new blank note, open in the editor.
    func newNote(file: StaticString = #filePath, line: UInt = #line) {
        tap("New", file: file, line: line)
        XCTAssertTrue(button("Lasso").waitForExistence(timeout: 8), "The editor did not open", file: file, line: line)
        wait(0.6)
    }
    func library() { tap("Library"); _ = button("New").waitForExistence(timeout: 6); wait(0.4) }
    /// Opens a document from the library by its title.
    func open(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        tap(title, file: file, line: line)
        XCTAssertTrue(button("Lasso").waitForExistence(timeout: 8), "“\(title)” did not open", file: file, line: line)
        wait(0.6)
    }
    /// A straight line with the current tool. Places run from 0 to 1 across the screen; the page is clear between 0.2 and 0.9 down.
    func draw(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double) {
        at(x, y).press(forDuration: 0.01, thenDragTo: at(x2, y2), withVelocity: .fast, thenHoldForDuration: 0)
        wait(0.15)
    }
    func tapPage(_ x: Double, _ y: Double) { at(x, y).tap(); wait(0.3) }
    func drag(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double) { at(x, y).press(forDuration: 0.1, thenDragTo: at(x2, y2), withVelocity: .default, thenHoldForDuration: 0.1); wait(0.4) }
    /// The page. On the window, XCTest puts the outer fingers on the toolbar or cannot place them at all.
    var canvas: XCUIElement { app.descendants(matching: .any).matching(identifier: "Canvas").firstMatch }
    func fingers(_ n: Int) { canvas.tap(withNumberOfTaps: 1, numberOfTouches: n); wait(0.5) }
    func pinch(_ scale: Double) { canvas.pinch(withScale: scale, velocity: scale > 1 ? 2 : -2); wait(0.8) }
    func swipe(left: Bool) { left ? drag(0.85, 0.6, 0.15, 0.6) : drag(0.15, 0.6, 0.85, 0.6); wait(0.5) }
    func rotate(landscape: Bool) { XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait; wait(1.5) }
    /// Chooses "Text" or "Math", taps the page and types. End math with "\n" to finish it.
    func write(_ tool: String, _ s: String, _ x: Double, _ y: Double, file: StaticString = #filePath, line: UInt = #line) {
        tap(tool)
        at(x, y).tap()
        guard app.textViews.firstMatch.waitForExistence(timeout: 5) else { return XCTFail("Nothing to type in", file: file, line: line) }
        app.typeText(s)
        wait(0.3)
    }
    /// Types a name into the question on screen and accepts it.
    func answer(_ s: String) {
        let f = app.alerts.textFields.firstMatch
        _ = f.waitForExistence(timeout: 5)
        f.tap()
        if let old = f.value as? String, old != "Name" { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
        f.typeText(s)
        app.alerts.buttons["Done"].tap()
        wait(0.6)
    }
    func search(_ s: String) { let f = app.textFields.firstMatch; f.tap(); f.typeText(s); wait(0.6) }
    /// Kills the app without warning, then starts it again with the same library.
    func forceQuitAndReopen() { app.terminate(); app.launch(); wait(0.8) }
    /// Goes to the Home Screen, then kills the app and starts it again.
    func leaveAndReopen() { XCUIDevice.shared.press(.home); wait(0.6); forceQuitAndReopen() }

    // MARK: See

    func button(_ name: String) -> XCUIElement {
        // The keyboard shortcuts are hidden buttons with the same names.
        let all = app.buttons.matching(NSPredicate(format: "label == %@", name))
        return all.count > 1 ? all.allElementsBoundByIndex.first { $0.isHittable } ?? all.firstMatch : all.firstMatch
    }
    /// Strokes on the page now. Kinds: "Pen", "Pencil", "Highlighter".
    func strokes(_ kind: String? = nil) -> Int { ink(kind).count }
    func ink(_ kind: String? = nil) -> XCUIElementQuery {
        let names = kind.map { [$0 == "Highlighter" ? "Marker" : $0] } ?? ["Pen", "Pencil", "Marker"]
        return app.descendants(matching: .any).matching(NSCompoundPredicate(orPredicateWithSubpredicates: names.map { NSPredicate(format: "label BEGINSWITH %@", $0 + ", ") }))
    }
    /// Waits for the page to have exactly this many strokes.
    func expect(strokes n: Int, _ kind: String? = nil, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<12 { if strokes(kind) == n { return }; wait(0.4) }
        XCTFail("\(why) There are \(strokes(kind)) strokes, not \(n)", file: file, line: line)
    }
    /// True if these words are on screen: page text, math with its answer, titles, messages.
    func sees(_ s: String, within t: Double = 5) -> Bool { words(s).waitForExistence(timeout: t) }
    func doesNotSee(_ s: String, within t: Double = 5) -> Bool { words(s).waitForNonExistence(timeout: t) }
    func words(_ s: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch }
    /// Such as "2 of 5".
    var page: String { app.buttons.matching(NSPredicate(format: "label MATCHES '[0-9]+ of [0-9]+'")).firstMatch.label }
    /// Such as "100%".
    var zoom: String { app.buttons.matching(NSPredicate(format: "label MATCHES '[0-9]+%'")).firstMatch.label }
    func isOn(_ name: String) -> Bool { button(name).isSelected }
    func canTap(_ name: String) -> Bool { button(name).isEnabled }
    func at(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
}
