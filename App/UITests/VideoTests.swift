import XCTest

/// A video above the notes. Pictures go to /tmp/notes-pictures on the Mac.
@MainActor final class VideoTests: XCTestCase {
    private func picture(_ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/notes-pictures")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("video-" + name + ".png"))
    }
    /// The way from Claude and Gemini: copy the link there, then Paste.
    private func openVideo(_ app: XCUIApplication, _ link: String) {
        UIPasteboard.general.string = link
        let paste = app.buttons["Paste"].firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 10), "What was copied is offered")
        paste.tap()
        XCTAssertTrue(app.buttons["Close Video"].firstMatch.waitForExistence(timeout: 6), "The video opened")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
    }
    /// While things settle, not only afterwards. A gap lasts a moment, so there are many looks and each counts.
    private func expectLinesAllAlong(_ name: String, _ from: Double, _ to: Double, line: UInt = #line) {
        picture(name + "-at-once")
        let end = Date(timeIntervalSinceNow: 2)
        var counts: [Int] = []
        repeat { counts.append(expectLines(from, to, line: line)) } while Date() < end
        // A row of tiles right at the edge is missing in every place alike, but comes later.
        XCTAssertLessThanOrEqual((counts.max() ?? 0) - (counts.min() ?? 0), 1, "Lines came later: \(counts)", line: line)
        picture(name)
    }
    /// The ruled lines go all the way across: in each place there are equally many, one after another without a gap. Returns how many.
    @discardableResult private func expectLines(_ from: Double, _ to: Double, line: UInt = #line) -> Int {
        guard let i = XCUIScreen.main.screenshot().image.cgImage else { XCTFail("No picture", line: line); return 0 }
        let w = i.width, h = i.height
        var grey = [UInt8](repeating: 0, count: w * h)
        guard let c = CGContext(data: &grey, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { XCTFail("No picture", line: line); return 0 }
        c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        let counts = [0.08, 0.2, 0.7, 0.8, 0.9].map { x -> Int in
            var found: [Int] = [], isIn = false
            let column = Int(x * Double(w)), rows = Int(from * Double(h))..<Int(to * Double(h)), paper = rows.map { grey[$0 * w + column] }.max() ?? 255
            for y in rows { let dark = Int(paper) - Int(grey[y * w + column]) > 12; if dark, !isIn { found.append(y) }; isIn = dark }
            let steps = zip(found.dropFirst(), found).map { $0 - $1 }.sorted()
            if let widest = steps.last { XCTAssertLessThan(Double(widest), 1.5 * Double(steps[steps.count / 2]), "Lines are missing between others at \(x)", line: line) }
            return found.count
        }
        XCTAssertGreaterThan(counts[0], 3, "Lines on the page: \(counts)", line: line)
        XCTAssertEqual(Set(counts).count, 1, "Lines are missing in places: \(counts)", line: line)
        return counts[0]
    }
    private func start(_ p: Person) {
        p.newNote()
        p.draw(0.3, 0.3, 0.6, 0.32)
        p.expect(strokes: 1)
        p.tap("Ask AI"); p.wait(1)
        openVideo(p.app, "https://www.youtube.com/watch?v=aircAruvnKk")
    }

    func testOpensAboveAndEverythingComesBack() {
        let p = Person()
        XCUIDevice.shared.orientation = .portrait
        start(p)
        expectLinesAllAlong("1-above", 0.68, 0.92)
        XCTAssertFalse(p.button("Close Ask AI").exists, "The chat made room")
        XCTAssertEqual(p.zoom, "100%")
        // Writing, two fingers and pinching work below it.
        p.draw(0.3, 0.75, 0.6, 0.78)
        p.expect(strokes: 2, nil, "Writing below the video.")
        p.fingers(2)
        p.expect(strokes: 1, nil, "Two fingers undo below the video.")
        p.pinch(1.6); p.expect(strokes: 1, nil, "A small pinch is not an undo.")
        p.pinch(8)
        XCTAssertNotEqual(p.zoom, "100%", "Pinching zooms below the video")
        p.expect(strokes: 1, nil, "A pinch is not an undo.")
        p.tap(p.zoom); p.wait(0.6)      // back to the whole page
        // The chat and back.
        p.tap("Show ChatGPT"); p.wait(0.8); picture("2-chat")
        XCTAssertTrue(p.button("Close Ask AI").exists)
        p.tap("Back to Notes"); p.wait(0.6)
        XCTAssertFalse(p.button("Close Ask AI").exists)
        p.button("Close Video").tap(); p.wait(0.25); expectLinesAllAlong("3-closed", 0.2, 0.5)
        XCTAssertFalse(p.button("Close Video").exists)
        XCTAssertTrue(p.button("Close Ask AI").exists, "The chat came back")
        p.expect(strokes: 1)
    }
    func testBesideOnItsSide() {
        let p = Person()
        p.rotate(landscape: true)
        start(p)
        picture("4-side-above")
        p.tap("Video Beside Notes"); p.wait(0.8); picture("5-side-beside")
        p.draw(0.65, 0.6, 0.85, 0.63)
        p.expect(strokes: 2, nil, "Writing beside the video.")
        p.tap("Show ChatGPT"); p.wait(0.8); picture("6-side-beside-chat")
        XCTAssertTrue(p.button("Lasso").isHittable, "The notes stay in sight beside the chat")
        // Upright there is no room beside, so it goes above.
        p.rotate(landscape: false); picture("7-turned")
        XCTAssertTrue(p.button("Close Video").isHittable)
        p.tap("Close Video"); p.wait(0.8)
        p.expect(strokes: 2)
    }
    /// The bars go away while writing, over a page that stays where it is.
    func testBarsGoAwayWhileWriting() {
        let p = Person(hidesBars: true)
        XCUIDevice.shared.orientation = .portrait
        p.newNote(); picture("bars-1-shown")
        p.draw(0.3, 0.4, 0.6, 0.42)
        p.expect(strokes: 1)
        XCTAssertTrue(p.button("Options").waitForNonExistence(timeout: 3), "The bars went away")
        picture("bars-2-away")
        XCTAssertTrue(p.button("Lasso").isHittable && p.button("Erase").isHittable, "The palette has the main tools now")
        let before = p.ink().firstMatch.frame
        p.draw(0.3, 0.5, 0.6, 0.52); p.expect(strokes: 2)
        p.fingers(2); p.expect(strokes: 1, nil, "Two fingers undo without the bars.")
        p.tap("Show Toolbar"); p.wait(0.5)
        XCTAssertTrue(p.button("Options").isHittable)
        XCTAssertEqual(p.ink().firstMatch.frame.minY, before.minY, accuracy: 1, "The page stayed where it was")
        p.tap("Hide Toolbar"); p.wait(0.5)
        XCTAssertFalse(p.button("Options").exists)
        p.pinch(1.6); p.expect(strokes: 1, nil, "A small pinch is not an undo.")
        p.pinch(8); XCTAssertNotEqual(p.zoom, "100%"); p.expect(strokes: 1, nil, "A pinch is not an undo.")
        p.tap(p.zoom); p.wait(0.6)      // back to the whole page
        // Recording stays in sight.
        p.tap("Show Toolbar"); p.tap("Record Sound"); p.wait(2)
        p.draw(0.3, 0.6, 0.6, 0.62); p.wait(1); picture("bars-3-recording")
        XCTAssertFalse(p.button("Options").exists)
        XCTAssertTrue(p.button("Stop Recording").isHittable, "Recording can be seen and stopped without the bars")
        p.tap("Stop Recording"); p.wait(1)
        // With a video, its own row brings them.
        p.tap("Show Toolbar"); p.tap("Ask AI"); p.wait(1)
        openVideo(p.app, "https://www.youtube.com/watch?v=aircAruvnKk")
        XCTAssertFalse(p.button("Options").exists); picture("bars-4-video")
        p.tap("Show Toolbar"); p.wait(0.5); picture("bars-5-video-shown")
        XCTAssertTrue(p.button("Options").isHittable)
        p.tap("Close Video"); p.wait(1)
        XCTAssertTrue(p.button("Options").isHittable, "The bars are as they were before the video")
        p.library()
    }
    /// The real YouTube player. Needs the internet, and shows whether YouTube accepts the app (error 153 if not).
    func testRealVideoPlays() {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-appearance", "1"]
        app.launch()
        let new = app.buttons["New"].firstMatch
        _ = new.waitForExistence(timeout: 8); new.tap()
        let ask = app.buttons["Ask AI"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 8)); ask.tap()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 2))
        openVideo(app, "https://www.youtube.com/watch?v=aircAruvnKk&t=60s")
        let size = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Video Size'")).firstMatch
        var plays = false
        for _ in 0..<20 where !plays { RunLoop.current.run(until: Date(timeIntervalSinceNow: 1)); plays = (size.value as? String)?.contains("playing") == true }
        picture("8-real")
        XCTAssertTrue(plays, "YouTube's player plays inside the app")
        app.buttons["Close Video"].firstMatch.tap()
    }
}
