import NotesCore
import PencilKit
import SwiftUI
import XCTest
@testable import Notes

/// Scribbling over writing erases it, on every page and however the hand goes.
@MainActor final class ScribblePatterns: XCTestCase {
    private var window: UIWindow?, app: AppState!, s: Session!
    override func tearDown() async throws { window?.isHidden = true; window = nil }
    private func start(scrolling: Bool) async throws {
        setenv("NOTES_TEST_LIBRARY", UUID().uuidString, 1)
        app = AppState()
        app.model.indexDelay = 1000
        app.scrollsPages = scrolling
        await app.start()
        window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        window!.rootViewController = UIHostingController(rootView: RootView().environment(app))
        window!.makeKeyAndVisible()
        let made = await app.model.create(title: "Scribble", pages: [Page()])
        s = try XCTUnwrap(made)
        await pause(900)
    }
    private func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    private var c: PageCanvas { app.canvas.canvas! }
    static func stroke(_ p: [CGPoint]) -> PKStroke {
        PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: p.enumerated().map { PKStrokePoint(location: $1, timeOffset: Double($0) * 0.008, size: CGSize(width: 2.5, height: 2.5), opacity: 1, force: 1, azimuth: 0, altitude: 1) }, creationDate: Date()))
    }
    private func write(_ k: PKStroke) { c.delegate?.canvasViewDidBeginUsingTool?(c); c.drawing = PKDrawing(strokes: c.drawing.strokes + [k]); c.delegate?.canvasViewDidEndUsingTool?(c) }
    static func lines(_ corners: [CGPoint]) -> [CGPoint] {
        var out = [corners[0]]
        for (a, b) in zip(corners, corners.dropFirst()) { for i in 1...10 { let t = CGFloat(i) / 10; out.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)) } }
        return out
    }
    /// Ways to scribble over a box.
    static func ways(_ r: CGRect) -> [(String, [CGPoint])] {
        func zigzag(_ n: Int, _ b: CGRect) -> [CGPoint] { lines((0...n).map { CGPoint(x: b.minX + b.width * CGFloat($0) / CGFloat(n), y: $0 % 2 == 0 ? b.maxY : b.minY) }) }
        return [("side to side", lines((0...7).map { CGPoint(x: $0 % 2 == 0 ? r.minX : r.maxX, y: r.minY + r.height * CGFloat($0) / 7) })),
                ("up and down, close", zigzag(16, r)), ("up and down, wide", zigzag(9, r)), ("long ends", lines([CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX + r.width * 0.08, y: r.minY)] + (2...12).map { CGPoint(x: r.minX + r.width * CGFloat($0) / 14, y: r.midY + ($0 % 2 == 0 ? 1 : -1) * r.height * 0.2) } + [CGPoint(x: r.maxX - r.width * 0.05, y: r.minY), CGPoint(x: r.maxX, y: r.maxY)])), ("a little small", zigzag(12, r.insetBy(dx: r.width * 0.04, dy: r.height * 0.12)))]
    }

    /// Saving shows nothing. A failure does, until the writing is safe.
    func testOnlyAFailedSaveShows() async throws {
        try await start(scrolling: true)
        let root = try XCTUnwrap((app.place.disk as? FolderDisk)?.root), files = FileManager.default
        let all = [root] + (files.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey])?.compactMap { $0 as? URL }.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true } ?? [])
        func lock(_ on: Bool) throws { for u in all { try files.setAttributes([.posixPermissions: on ? 0o555 : 0o755], ofItemAtPath: u.path) } }
        defer { try? lock(false) }
        write(Self.stroke(Self.lines([CGPoint(x: 100, y: 200), CGPoint(x: 300, y: 220)]))); await pause(1500)
        XCTAssertEqual(s.saveState, .saved)
        XCTAssertNil(app.model.notice)
        try lock(true)
        write(Self.stroke(Self.lines([CGPoint(x: 100, y: 300), CGPoint(x: 300, y: 320)]))); await pause(1500)
        XCTAssertEqual(app.model.notice, SaveProblem.message)
        try lock(false)
        for _ in 0..<60 where s.saveState != .saved { await pause(200) }
        await pause(200)
        XCTAssertEqual(s.saveState, .saved)
        XCTAssertNil(app.model.notice)
        XCTAssertEqual(s.drawing(s.current)?.strokes.count, 2)
    }

    func testScribblingOnNewAndOldPages() async throws {
        continueAfterFailure = true
        var log: [String] = []
        for scrolling in [true, false] {
            try await start(scrolling: scrolling)
            for place in ["old page", "new page", "new page by swiping"] {
                if place == "new page" { app.addPage(to: s, at: s.pageNumber) } else if place != "old page" { app.goPastEnd(s) }
                await pause(place == "old page" ? 100 : 900)
                for (word, gap, some) in [("garden", 40, 0..<5), ("garden", 1200, 1..<4), ("is", 500, 0..<5)] {
                    for n in some {
                        s.setDrawing(nil, on: s.current); app.canvas.catchUp(); await pause(120)
                        let ink = try SpellingPatterns.ink([word], seed: 1).strokes
                        for k in ink { write(k); await pause(15) }
                        await pause(gap)
                        let area = c.drawing.bounds, way = Self.ways(area)[n]
                        write(Self.stroke(way.1))
                        await pause(450)
                        let left = s.drawing(s.current)?.strokes.count ?? 0
                        app.undo(s)
                        if s.drawing(s.current)?.strokes.count != ink.count { log.append("\(place), \(way.0): one undo gave \(s.drawing(s.current)?.strokes.count ?? 0) of \(ink.count)") }
                        if left != 0 { log.append("\(scrolling ? "scrolling" : "single"), \(place), \(word) after \(gap) ms, \(way.0): \(left) of \(ink.count + 1) left") }
                    }
                }
                // Something on the page, so that a swipe adds another.
                write(Self.stroke(Self.lines([CGPoint(x: 100, y: 500), CGPoint(x: 300, y: 500)]))); await pause(400)
            }
            window?.isHidden = true
        }
        for l in log { print("PATTERN | fail", l) }
        XCTAssertTrue(log.isEmpty, "\(log.count) of 78")
    }

    /// At the very top, in the middle and at the very bottom, also where the scribble goes over the edge of the page.
    func testScribblingAtTheEdgesOfThePage() async throws {
        continueAfterFailure = true
        try await start(scrolling: true)
        for isNew in [false, true] {
            if isNew { app.addPage(to: s, at: s.pageNumber); await pause(900) }
            let word = try SpellingPatterns.ink(["garden"], seed: 1), b = word.bounds, size = c.pageSize.cg
            for (name, y) in [("top", 3.0), ("near the top", 50), ("middle", size.height / 2), ("bottom", size.height - b.height - 3)] {
                for n in 0..<5 {
                    s.setDrawing(nil, on: s.current); app.canvas.catchUp(); await pause(100)
                    for k in word.strokes { var k = k; k.transform = CGAffineTransform(translationX: 0, y: y - b.minY); write(PKStroke(ink: k.ink, path: k.path, transform: k.transform)); await pause(10) }
                    await pause(300)
                    write(Self.stroke(Self.ways(c.drawing.bounds.insetBy(dx: 0, dy: -8))[n].1)); await pause(400)
                    XCTAssertEqual(s.drawing(s.current)?.strokes.count ?? 0, 0, "\(isNew ? "new" : "old") page, \(name), way \(n)")
                }
            }
        }
    }

    /// What looks a little like it stays: shading, writing, a wavy line through a word, and words over a highlight.
    func testOtherStrokesEraseNothing() throws {
        func box(_ r: CGRect) -> PKStroke { Self.stroke(Self.lines([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY)])) }
        func zigzag(_ r: CGRect, _ n: Int) -> PKStroke { Self.stroke(Self.lines((0...n).map { CGPoint(x: r.minX + r.width * CGFloat($0) / CGFloat(n), y: $0 % 2 == 0 ? r.maxY : r.minY) })) }
        let r = CGRect(x: 100, y: 100, width: 120, height: 80)
        XCTAssertNil(InkRules.scribble(PKDrawing(strokes: [box(r), zigzag(r.insetBy(dx: 4, dy: 3), 14)])), "shading a box")
        XCTAssertNil(InkRules.scribble(PKDrawing(strokes: [zigzag(r, 14)])), "on blank paper")
        let mark = PKStroke(ink: PKInk(.marker, color: .yellow), path: Self.stroke(Self.lines([CGPoint(x: 100, y: 140), CGPoint(x: 220, y: 140)])).path)
        XCTAssertNil(InkRules.scribble(PKDrawing(strokes: [mark, zigzag(r, 12)])), "a word over a highlight")
        let word = try SpellingPatterns.ink(["garden"], seed: 1), b = word.bounds
        XCTAssertNil(InkRules.scribble(PKDrawing(strokes: word.strokes + [zigzag(CGRect(x: b.minX, y: b.midY - 6, width: b.width, height: 9), 10)])), "a wavy line through a word")
        XCTAssertNil(InkRules.scribble(PKDrawing(strokes: word.strokes + [Self.stroke(Self.lines([CGPoint(x: b.minX, y: b.midY), CGPoint(x: b.maxX, y: b.midY)]))])), "a line through a word")
        // Whole pages of ordinary writing, stroke by stroke.
        for (n, l) in [["minimum mummy running", "summer immune"], ["the letter you wrote", "is on the table"], ["www common aluminium", "communism"]].enumerated() {
            let all = try SpellingPatterns.ink(l, seed: n).strokes
            for k in 1...all.count { XCTAssertNil(InkRules.scribble(PKDrawing(strokes: Array(all.prefix(k)))), "\(l) at stroke \(k)") }
        }
    }
}
