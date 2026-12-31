#if canImport(Accelerate) && canImport(CoreGraphics)
import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import NotesCore

@Suite struct PenWriterTests {
    static let writer = (try? Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../App/Notes/PenWriter/writer.bin").standardizedFileURL)).flatMap { PenWriter($0) }

    @Test func everyWordEnds() throws {
        let w = try #require(Self.writer)
        var lost: [String] = [], n = 0
        for word in ["is", "on", "the", "letter", "receive", "table", "you", "separate", "Friday", "believe"] {
            for neatness in [Float(1.2), 3] { for seed in 0..<3 {
                n += 1
                guard let s = w.write(word, neatness: neatness, seed: UInt64(seed)) else { lost.append("\(word) \(neatness) \(seed)"); continue }
                #expect(s.joined().allSatisfy { $0.x.isFinite && $0.y.isFinite })
            } }
        }
        print("\(n) words written, \(lost.count) never ended:", lost)
        #expect(lost.count <= n / 10)
        #expect(!PenWriter.canWrite("né")); #expect(w.write("né", neatness: 1, seed: 0) == nil); #expect(!PenWriter.canWrite(""))
        #expect(PenWriter(Data(count: 100)) == nil)
    }
    @Test func aWordFitsWhereTheOldOneWas() throws {
        let strokes = [[Point(0, 0), Point(100, 50)], [Point(100, 0), Point(200, 50)]], box = Rect(x: 40, y: 60, width: 80, height: 30)
        let s = try #require(WordFit.place(strokes, saying: "sun", over: "sum", at: box, room: 200)), b = try #require(Rect(around: s.flatMap { $0 }))
        #expect(abs(b.x - 40) < 0.01); #expect(abs(b.maxY - 90) < 0.01); #expect(abs(b.height - 30) < 0.01)
        // Pressed together a little if the next word is close, but never beyond reading.
        let tight = try #require(WordFit.place(strokes, saying: "sun", over: "sum", at: box, room: 125)), t = try #require(Rect(around: tight.flatMap { $0 }))
        #expect(t.maxX <= 125.01)
        #expect(WordFit.place(strokes, saying: "sun", over: "sum", at: Rect(x: 0, y: 0, width: 20, height: 30), room: 25) == nil)
        #expect(WordFit.place([], saying: "a", over: "b", at: box, room: 100) == nil)
    }

    /// SHOW=<file.png> draws some words, to look at.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SHOW"] != nil)) func look() throws {
        let w = try #require(Self.writer)
        let c = CGContext(data: nil, width: 1500, height: 1500, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 1500, height: 1500))
        c.setLineWidth(2.5); c.setLineCap(.round); c.setLineJoin(.round)
        func draw(_ s: [[Point]], _ x: Double, _ y: Double, _ k: Double, blue: Bool = false) {
            c.setStrokeColor(blue ? CGColor(red: 0, green: 0, blue: 1, alpha: 1) : CGColor(gray: 0, alpha: 1))
            for l in s where l.count > 0 { c.move(to: CGPoint(x: x + l[0].x * k, y: 1500 - y - l[0].y * k)); for p in l { c.addLine(to: CGPoint(x: x + p.x * k, y: 1500 - y - p.y * k)) }; c.strokePath() }
        }
        for (i, word) in ["receive", "separate", "definitely", "because", "their"].enumerated() {
            for seed in 0..<4 {
                let t = ContinuousClock.now, s = w.write(word, neatness: 1.5, seed: UInt64(seed))
                let b = s.flatMap { Rect(around: $0.flatMap { $0 }) }
                print("WRITER \(word) \(seed) \(ContinuousClock.now - t) small \(b.map { WordFit.size(of: word, in: $0).small } ?? -1) points \(s?.joined().count ?? 0)")
                if let s, let b { draw(s.map { $0.map { Point($0.x - b.x, $0.y - b.y) } }, 30 + Double(seed) * 360, 40 + Double(i) * 130, 0.18) }
            }
            // After made-up writing in two hands.
            for (n, shapes) in [HandShapes.a, HandShapes.b].enumerated() {
                var hand = Hand(seed: UInt64(n + 3), shapes: shapes, mess: 0.3)
                hand.write([.text("mountain")], x: 0, baseline: 0)
                let lines = hand.strokes.map { $0.points.map(\.point) }
                let s = w.write(word, like: ("mountain", lines), neatness: 1.5, seed: 1)
                draw(lines, 30 + Double(n) * 740, 780 + Double(i) * 130, 30 / hand.size, blue: true)
                if let s, let b = Rect(around: s.flatMap { $0 }) { draw(s.map { $0.map { Point($0.x - b.x, $0.y - b.y) } }, 330 + Double(n) * 740, 730 + Double(i) * 130, 0.18) }
            }
        }
        let url = URL(filePath: ProcessInfo.processInfo.environment["SHOW"]!), d = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d)
    }
}
#endif
