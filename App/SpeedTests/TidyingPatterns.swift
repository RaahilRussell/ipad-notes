import NotesCore
import PencilKit
import XCTest
@testable import Notes

@MainActor final class TidyingPatterns: XCTestCase {
    /// Made-up writing on wavy lines, and what a person really wrote on an iPad.
    func testPicturesBeforeAndAfter() async throws {
        let size = CGSize(width: 816, height: 1056)
        var pages: [(String, PKDrawing)] = []
        for seed in 0..<2 {
            let d = try SpellingPatterns.ink(["the letter you wrote", "is on the table"], seed: seed)
            pages.append(("made \(seed)", PKDrawing(strokes: d.strokes.map { s in var s = s; let k = Int(s.renderBounds.midX / 130); s.transform = CGAffineTransform(translationX: 0, y: [0, 7, -6, 4, -8, 5, 0][min(k, 6)]); return s })))
        }
        if let f = Optional(URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Tests/NotesCoreTests/Real/five-plus-five.json").standardizedFileURL) {
            let all = try JSONDecoder().decode([[[Double]]].self, from: Data(contentsOf: f))
            pages.append(("real", PKDrawing(strokes: all.prefix(22).map { p in
                PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: p.map { PKStrokePoint(location: CGPoint(x: $0[0], y: $0[1]), timeOffset: 0, size: CGSize(width: 2.6, height: 2.6), opacity: 1, force: 1, azimuth: 0, altitude: 1) }, creationDate: Date(timeIntervalSinceReferenceDate: p[0][2])))
            })))
        } else { XCTFail("the real writing is not in the test bundle") }
        for (name, d) in pages {
            let start = Date(), after = await Task.detached { Tidying.tidy(d, size: size, paper: Paper(style: .lined), avoid: []) { _ in true } }.value
            print("PATTERN | tidy \(name): \(String(format: "%.2f", Date().timeIntervalSince(start))) s, changed \(after != nil)")
            let new = try XCTUnwrap(after, name)
            XCTAssertEqual(new.strokes.count, d.strokes.count)
            for (a, b) in zip(d.strokes, new.strokes) { XCTAssertLessThan(hypot(a.renderBounds.midX - b.renderBounds.midX, a.renderBounds.midY - b.renderBounds.midY), 30); XCTAssertEqual(a.path.creationDate, b.path.creationDate) }
            if name == "real" { for n in 16..<22 { XCTAssertEqual(d.strokes[n].renderBounds, new.strokes[n].renderBounds, "the sum moved") } }
            for (k, x) in [("before", d), ("after", new)] { if let p = HandwritingReader.picture(x, size) { let a = XCTAttachment(image: UIImage(cgImage: p.image)); a.name = "\(name) \(k)"; a.lifetime = .keepAlways; add(a) } }
            // Nothing is new, so nothing moves.
            XCTAssertNil(Tidying.tidy(d, size: size, paper: Paper(style: .lined), avoid: []) { _ in false })
        }
    }
}
