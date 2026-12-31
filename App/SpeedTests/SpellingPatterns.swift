import NotesCore
import PencilKit
import SwiftUI
import XCTest
@testable import Notes

/// Handwritten spelling, on writing made by the same model that corrects it. Real writing is harder to read.
@MainActor final class SpellingPatterns: XCTestCase {
    /// Each word is written on its own, so that a misspelled one is written as it stands.
    static func ink(_ lines: [String], seed: Int = 0, small: Double = 16) throws -> PKDrawing {
        let w = try XCTUnwrap(Spelling.writer)
        var out: [PKStroke] = []
        for (n, line) in lines.enumerated() {
            var x = 70.0
            for (k, word) in line.split(separator: " ").map(String.init).enumerated() {
                let made = try XCTUnwrap((0..<5).lazy.compactMap { w.write(word, neatness: 1.5, seed: UInt64(seed * 100 + n * 10 + k + $0 * 1000)) }.first, word)
                let s = small / 170, all = made.joined(), left = all.map(\.x).min()!, right = all.map(\.x).max()!, y = 140 + Double(n) * small * 4.5
                for p in made {
                    let points = (p.count > 1 ? p : p + p).map { PKStrokePoint(location: CGPoint(x: x + ($0.x - left) * s, y: y + $0.y * s), timeOffset: 0, size: CGSize(width: 2.5, height: 2.5), opacity: 1, force: 1, azimuth: 0, altitude: 1) }
                    out.append(PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: Date())))
                }
                x += (right - left) * s + small * 1.3
            }
        }
        return PKDrawing(strokes: out)
    }

    func testMisspelledWordsAreFoundAndWrittenAgain() async throws {
        continueAfterFailure = true
        let pages: [([String], [String: String])] = [
            (["the letter you recieve", "is on the table"], ["recieve": "receive"]),
            (["keep them seperate today", "water and light"], ["seperate": "separate"]),
            (["this is definately right", "about the garden"], ["definately": "definitely"]),
            (["we beleive in people", "every single morning"], ["beleive": "believe"]),
            (["tommorow after school", "bring the notebook"], ["tommorow": "tomorrow"]),
            (["the weather is nice", "after the long winter"], [:]), (["force and mass", "speed over time"], [:]), (["read chapter three", "before the lecture"], [:])]
        let size = CGSize(width: 816, height: 1056)
        var found = 0, offered = 0, written = 0, wrong: [String] = [], all = 0, slowest = 0.0
        for (n, (lines, mistakes)) in pages.enumerated() {
            for seed in 0..<3 {
                let d = try Self.ink(lines, seed: n * 3 + seed), began = Date()
                let got = await Task.detached { await Spelling.find(d, size: size, ink: nil, avoid: []) }.value
                slowest = max(slowest, Date().timeIntervalSince(began))
                // A misspelled word that was read a little differently is still a mistake that was found.
                wrong += got.filter { g in !mistakes.keys.contains { $0.count == g.word.count && zip($0, g.word.lowercased()).filter { $0 != $1 }.count < 2 } }.map(\.word)
                for (bad, good) in mistakes {
                    all += 1
                    guard let m = got.first(where: { $0.word.lowercased() == bad }) else { continue }
                    found += 1
                    if m.guesses.contains(good) { offered += 1 }
                    let start = Date(), new = await Task.detached { Spelling.rewrite(m, as: good, in: d, writer: Spelling.writer!) }.value
                    print("PATTERN | \(good) written in \(String(format: "%.2f", Date().timeIntervalSince(start))) s")
                    guard let new else { continue }
                    written += 1
                    let b = PKDrawing(strokes: new).bounds
                    // Where the old word was already closer than that, the new one goes no further than it did.
                    XCTAssertLessThanOrEqual(b.maxX, max(m.room, m.frame.maxX) + 6, "\(good) runs into the next word")
                    XCTAssertEqual(b.minX, m.frame.minX, accuracy: 6)
                    XCTAssertEqual(new.first?.ink.color, d.strokes[m.strokes[0]].ink.color)
                    if seed == 0 {
                        let gone = Set(m.strokes), whole = PKDrawing(strokes: d.strokes.enumerated().filter { !gone.contains($0.offset) }.map(\.element) + new)
                        for (name, x) in [("before", d), ("after", whole)] {
                            guard let p = HandwritingReader.picture(x, size) else { continue }
                            let shot = XCTAttachment(image: UIImage(cgImage: p.image))
                            shot.name = "\(good) \(name)"; shot.lifetime = .keepAlways; add(shot)
                        }
                    }
                }
            }
        }
        print("PATTERN | spelling: \(all) mistakes, \(found) found, \(offered) with the right word offered, \(written) written again; good words marked: \(wrong); slowest page \(String(format: "%.2f", slowest)) s")
        XCTAssertGreaterThan(Double(written), Double(all) * 0.6)
        XCTAssertLessThanOrEqual(wrong.count, 2)
    }

    /// A line under a word, a ring around it or a line through it must never be taken for a part of the word.
    func testLinesAndRingsAreNotPartOfAWord() async throws {
        let size = CGSize(width: 816, height: 1056), d = try Self.ink(["the letter you recieve", "is on the table"])
        let plain = await Spelling.find(d, size: size, ink: nil, avoid: [])
        let word = try XCTUnwrap(plain.first { $0.word == "recieve" }).frame
        func with(_ p: [CGPoint]) -> PKDrawing {
            PKDrawing(strokes: d.strokes + [PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: p.map { PKStrokePoint(location: $0, timeOffset: 0, size: CGSize(width: 2.5, height: 2.5), opacity: 1, force: 1, azimuth: 0, altitude: 1) }, creationDate: Date()))])
        }
        let ring = (0...24).map { i in let a = Double(i) / 24 * 2 * .pi; return CGPoint(x: word.midX + cos(a) * word.width * 0.62, y: word.midY + sin(a) * word.height * 0.95) }
        func level(_ y: CGFloat, _ from: CGFloat = 0, _ to: CGFloat = 1) -> [CGPoint] { (0...6).map { CGPoint(x: word.minX + word.width * (from + (to - from) * CGFloat($0) / 6), y: y) } }
        for (name, p) in [("under", level(word.maxY + 3)), ("close under", level(word.maxY - 2)), ("short under", level(word.maxY + 1, 0.2, 0.8)), ("through", level(word.midY)), ("ring", ring)] {
            let x = with(p), found = await Spelling.find(x, size: size, ink: nil, avoid: [])
            for m in found { XCTAssertFalse(m.strokes.contains(x.strokes.count - 1), "\(name): the line would go with \(m.word)") }
            print("PATTERN | \(name): \(found.map(\.word))")
        }
        // Something close to the right of the word limits the room, on the page or in the ink.
        let box = CGRect(x: word.maxX + 20, y: word.minY - 20, width: 100, height: 100)
        let tight = await Spelling.find(d, size: size, ink: nil, avoid: [], items: [box])
        XCTAssertLessThan(try XCTUnwrap(tight.first { $0.word == "recieve" }).room, box.minX)
    }

    /// On the real screen: one mark, one choice, one undo step, and a sum is left alone.
    func testAFixIsOneStepAndStaysOnItsPage() async throws {
        setenv("NOTES_TEST_LIBRARY", UUID().uuidString, 1)
        let app = AppState()
        app.model.indexDelay = 1000
        await app.start()
        let window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        window.rootViewController = UIHostingController(rootView: RootView().environment(app))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let made = await app.model.create(title: "Spelling", pages: [Page(), Page()]), s = try XCTUnwrap(made), page = s.current
        let ink = try Self.ink(["the letter you recieve", "is on the table"])
        s.setDrawing(ink, on: page)
        func until(_ t: Double, _ what: () -> Bool) async -> Bool {
            for _ in 0..<Int(t * 20) { if what() { return true }; try? await Task.sleep(for: .seconds(0.05)) }
            return what()
        }
        let found = await until(20) { app.canvas.canvas?.spelling.words.isEmpty == false }
        XCTAssertTrue(found, "nothing was marked")
        let c = try XCTUnwrap(app.canvas.canvas), m = try XCTUnwrap(c.spelling.words.first)
        XCTAssertEqual(m.word, "recieve")
        let before = s.drawing(page)?.strokes.count
        c.spelling.fix?(m, "receive")
        // Turning the page meanwhile: nothing may land on the other page.
        let isFixed = await until(20) { s.drawing(page)?.strokes.count != before || c.spelling.words.isEmpty }
        XCTAssertTrue(isFixed, "not written")
        let old = Set(m.strokes), rest = ink.strokes.enumerated().filter { !old.contains($0.offset) }.map(\.element.renderBounds)
        for r in rest { XCTAssertTrue(s.drawing(page)!.strokes.contains { abs($0.renderBounds.midX - r.midX) < 1 && abs($0.renderBounds.midY - r.midY) < 1 }, "another word changed") }
        s.undo()
        XCTAssertEqual(s.drawing(page)?.strokes.count, before)
        XCTAssertEqual(s.drawing(page)?.bounds, ink.bounds)
        // A mark from before the undo is of older ink, so it does nothing.
        c.spelling.fix?(m, "receive")
        s.redo()
        let other = s.editor.order[1]
        await s.show(other)
        try? await Task.sleep(for: .seconds(3))
        XCTAssertNil(s.drawing(other)); XCTAssertTrue(c.spelling.words.isEmpty)
        app.checksSpelling = false
        await s.show(page)
        try? await Task.sleep(for: .seconds(3))
        XCTAssertTrue(app.canvas.canvas?.spelling.words.isEmpty == true)
    }

    /// An obvious mistake just written is corrected without asking, in one undo step, and not again after the undo. What was there before stays.
    func testObviousMistakesAreCorrectedOnce() async throws {
        setenv("NOTES_TEST_LIBRARY", UUID().uuidString, 1)
        let app = AppState()
        app.model.indexDelay = 1000
        app.tidiesWriting = false
        await app.start()
        let window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        window.rootViewController = UIHostingController(rootView: RootView().environment(app))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let made = await app.model.create(title: "Fix", pages: [Page()]), s = try XCTUnwrap(made), page = s.current
        func dated(_ d: PKDrawing, _ from: Double, _ down: CGFloat) -> [PKStroke] {
            d.strokes.enumerated().map { n, s in PKStroke(ink: s.ink, path: PKStrokePath(controlPoints: Array(s.path), creationDate: Date(timeIntervalSince1970: from + Double(n))), transform: CGAffineTransform(translationX: 0, y: down)) }
        }
        let old = dated(try Self.ink(["keep them seperate today"]), 1000, 400)
        s.setDrawing(PKDrawing(strokes: old), on: page)
        try await Task.sleep(for: .seconds(1))
        let c = try XCTUnwrap(app.canvas.canvas)
        func write(_ k: PKStroke) { c.delegate?.canvasViewDidBeginUsingTool?(c); c.drawing = PKDrawing(strokes: c.drawing.strokes + [k]); c.delegate?.canvasViewDidEndUsingTool?(c) }
        func bounds() -> [CGRect] { s.drawing(page)!.strokes.map(\.renderBounds) }
        for k in dated(try Self.ink(["the letter you recieve"]), 5000, 0) { write(k); try await Task.sleep(for: .seconds(0.03)) }
        let before = bounds()
        for _ in 0..<400 where bounds() == before { try await Task.sleep(for: .seconds(0.05)) }
        let after = bounds()
        XCTAssertNotEqual(after, before, "nothing was corrected")
        XCTAssertEqual(Array(after.prefix(old.count)), Array(before.prefix(old.count)), "older writing changed")
        let words = Spelling.read(s.drawing(page)!, CGSize(width: 816, height: 1056)).flatMap { $0 }.map { $0.text.lowercased() }
        XCTAssertTrue(words.contains("receive"), "\(words)")
        let shot = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) })
        shot.name = "corrected"; shot.lifetime = .keepAlways; add(shot)
        app.undo(s)
        XCTAssertEqual(bounds().count, before.count)
        try await Task.sleep(for: .seconds(7))
        XCTAssertEqual(bounds().count, before.count, "it was corrected again after the undo")
        XCTAssertFalse(c.spelling.words.isEmpty, "it is still marked")
    }
}
