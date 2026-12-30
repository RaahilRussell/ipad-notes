import NotesCore
import ObjectiveC
import PencilKit
import XCTest
@testable import Notes

/// On 2026-12-29 the app crashed twice on the iPad while a picture that PencilKit had made was copied in the background.
/// So nothing that runs by itself may ask PencilKit for one.
@MainActor final class InkPicturePatterns: XCTestCase {
    private final class Count: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func add() { lock.lock(); n += 1; lock.unlock() }
        var value: Int { lock.lock(); defer { lock.unlock() }; return n }
    }
    private let size = CGSize(width: 816, height: 1056)

    /// The same writing with another tool.
    private func page(_ type: PKInk.InkType, width: CGFloat) throws -> PKDrawing {
        PKDrawing(strokes: try SpellingPatterns.ink(["the letter you recieve", "is on the table"]).strokes.map { s in
            PKStroke(ink: PKInk(type, color: .black), path: PKStrokePath(controlPoints: s.path.map { PKStrokePoint(location: $0.location, timeOffset: $0.timeOffset, size: CGSize(width: width, height: width), opacity: 1, force: 1, azimuth: 0, altitude: 1) }, creationDate: s.path.creationDate), transform: s.transform)
        })
    }

    func testNothingInTheBackgroundAsksPencilKitForAPicture() async throws {
        let method = try XCTUnwrap(class_getInstanceMethod(NSClassFromString("PKDrawing"), NSSelectorFromString("imageFromRect:scale:")))
        typealias Make = @convention(c) (AnyObject, Selector, CGRect, CGFloat) -> UIImage
        let old = method_getImplementation(method), make = unsafeBitCast(old, to: Make.self), calls = Count()
        let counted: @convention(block) (AnyObject, CGRect, CGFloat) -> UIImage = { d, r, k in calls.add(); return make(d, NSSelectorFromString("imageFromRect:scale:"), r, k) }
        method_setImplementation(method, imp_implementationWithBlock(counted))
        defer { method_setImplementation(method, old) }
        let pen = try page(.pen, width: 2.5), pencil = try page(.pencil, width: 4), size = size
        _ = pen.image(from: CGRect(x: 0, y: 0, width: 10, height: 10), scale: 1)
        XCTAssertEqual(calls.value, 1, "the count works")
        for (name, d) in [("pen", pen), ("pencil", pencil)] {
            let before = calls.value
            _ = await Task.detached { Tidying.tidy(d, size: size, paper: Paper(style: .lined), avoid: []) { _ in true } }.value
            XCTAssertEqual(calls.value, before, "\(name): tidying")
            _ = await Task.detached { await Spelling.find(d, size: size, ink: nil, avoid: []) }.value
            XCTAssertEqual(calls.value, before, "\(name): spelling")
            _ = await Task.detached { HandwritingReader.text(d.dataRepresentation(), Page()) }.value
            XCTAssertEqual(calls.value, before, "\(name): search")
            _ = await Task.detached { PagePicture(page: Page(), drawing: d, pdf: nil).image(width: 400) }.value
            XCTAssertEqual(calls.value, before, "\(name): small picture")
        }
    }

    /// What the reader gets is still readable, with every kind of ink.
    func testEveryInkCanBeRead() async throws {
        continueAfterFailure = true
        let size = size
        for (name, type, width) in [("pen", PKInk.InkType.pen, 3.2), ("monoline", .monoline, 3.2), ("fountain pen", .fountainPen, 5), ("pencil", .pencil, 4), ("thin pencil", .pencil, 2.4)] {
            let d = try page(type, width: width), p = try XCTUnwrap(HandwritingReader.picture(d, size))
            let shot = XCTAttachment(image: UIImage(cgImage: p.image)); shot.name = "read \(name)"; shot.lifetime = .keepAlways; add(shot)
            let words = await Task.detached { HandwritingReader.text(d.dataRepresentation(), Page()) ?? "" }.value.lowercased()
            print("PATTERN | \(name) reads: \(words.replacingOccurrences(of: "\n", with: " / "))")
            // A fountain pen crosses its t so thinly that PencilKit's picture was misread in the same way.
            XCTAssertTrue((type == .fountainPen || words.contains("letter")) && words.contains("table"), "\(name): \(words)")
        }
    }

    /// Many pages read at once, as a quick writer with spelling, tidying and search on can cause.
    func testManyAtOnce() async throws {
        let d = try page(.pen, width: 3), size = size, start = Date()
        await withTaskGroup(of: Void.self) { g in
            for _ in 0..<8 { g.addTask { for _ in 0..<40 { autoreleasepool { XCTAssertNotNil(HandwritingReader.picture(d, size)) } } } }
        }
        print("PATTERN | 320 pictures at once: \(String(format: "%.1f", Date().timeIntervalSince(start) / 320 * 1000)) ms each")
        // A full page, one at a time.
        let full = PKDrawing(strokes: (0..<12).flatMap { n in d.strokes.map { s in var s = s; s.transform = CGAffineTransform(translationX: 0, y: CGFloat(n) * 72); return s } }), one = Date()
        for _ in 0..<5 { autoreleasepool { _ = HandwritingReader.picture(full, size) } }
        print("PATTERN | full page, \(full.strokes.count) strokes: \(String(format: "%.0f", Date().timeIntervalSince(one) / 5 * 1000)) ms")
    }
}
