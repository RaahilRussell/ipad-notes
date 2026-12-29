import Foundation
import Testing
@testable import NotesCore

@Suite struct ScribbleTests {
    /// Points close together along corners.
    static func path(_ c: [Point]) -> [Point] {
        var out = [c[0]]
        for (a, b) in zip(c, c.dropFirst()) { let n = max(1, Int(a.distance(to: b) / 4)); for i in 1...n { let t = Double(i) / Double(n); out.append(Point(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)) } }
        return out
    }
    /// Back and forth over a box, moving along, at an angle, with an unsteady hand. The first and last pass are longer.
    static func scratch(_ r: Rect, passes: Int, angle: Double, _ g: inout SeededRandom, loose: Double = 0.25) -> [Point] {
        let m = r.center, x = cos(angle), y = sin(angle), w = abs(r.width * x) + abs(r.height * y), h = abs(r.width * y) + abs(r.height * x)
        return path((0...passes).map { i in
            let side = i % 2 == 0 ? -0.5 : 0.5, end = i < 2 || i > passes - 1
            let u = (Double(i) / Double(passes) - 0.5) * w * 0.95, v = side * h * (end ? 1 : 1 - Double.random(in: 0...loose, using: &g))
            return Point(m.x + u * x - v * y, m.y + u * y + v * x)
        })
    }
    static func box(_ s: [InkStroke]) -> Rect { let p = s.flatMap { $0.points.map(\.point) }; return Rect(around: p)! }

    @Test func itIsEasy() {
        var rows: [String] = [], all = 0, right = 0
        for passes in [4, 5, 6, 8, 12] {
            for degrees in [0.0, 30, 60, 90, 120, 150] {
                var good = 0, n = 0
                for seed in 0..<30 {
                    var g = SeededRandom(seed: UInt64(seed * 31 + passes)), hand = Hand(seed: UInt64(seed), shapes: seed % 2 == 0 ? HandShapes.a : HandShapes.b)
                    hand.write([.text(["garden", "is", "total", "x+y=", "mass", "25"][seed % 6])], x: 60, baseline: 150)
                    let ink = hand.strokes.map { Scribble.Ink($0.points.map(\.point)) }
                    let gone = Scribble.erased(by: Self.scratch(Self.box(hand.strokes), passes: passes, angle: degrees * .pi / 180, &g), over: ink)
                    n += 1; if Double(gone.count) >= Double(ink.count) * 0.8 { good += 1 }
                }
                all += n; right += good
                rows.append("\(passes) passes at \(Int(degrees)): \(good) of \(n)")
            }
        }
        print("SCRIBBLE \(right) of \(all)", rows)
        #expect(Double(right) > Double(all) * 0.85)
    }

    /// Every stroke of ordinary writing, words and sums, with all that was written before it. Nothing goes.
    @Test func writingErasesNothing() throws {
        var bad: [String] = [], n = 0
        func check(_ s: [InkStroke], _ name: String) {
            for k in s.indices {
                n += 1
                let gone = Scribble.erased(by: s[k].points.map(\.point), over: s[..<k].map { .init($0.points.map(\.point)) })
                if !gone.isEmpty { bad.append("\(name) stroke \(k) took \(gone)") }
            }
        }
        #if canImport(CoreML)      // the real handwriting is read by a test that needs a Mac
        check(try RealInkTests.strokes("five-plus-five"), "real")
        #endif
        for seed in 0..<(isFull ? 400 : 60) {
            var hand = Hand(seed: UInt64(seed + 100), shapes: seed % 2 == 0 ? HandShapes.a : HandShapes.b)
            for (i, t) in ["mummy mum", "x+y=8", "(3+4)×2=", "www wm mw", "8%×5!=", "aluminum"].enumerated() { hand.write([.text(t)], x: 60, baseline: 150 + Double(i) * hand.size * 2) }
            check(hand.strokes, "seed \(seed)")
        }
        print("SCRIBBLE writing: \(n) strokes, \(bad.count) wrong", bad.prefix(8))
        #expect(bad.isEmpty)
    }

    /// The last thing a person wants is to lose what they shade, cross out or write over.
    @Test func shadingAndCrossingOutEraseNothing() throws {
        var g = SeededRandom(seed: 4)
        for size in [30.0, 60, 140] {
            let r = Rect(x: 100, y: 100, width: size * 1.4, height: size), c = [Point(r.x, r.y), Point(r.maxX, r.y), Point(r.maxX, r.maxY), Point(r.x, r.maxY), Point(r.x, r.y)]
            let ring = Self.path((0...40).map { Point(r.center.x + cos(Double($0) / 40 * 2 * .pi) * r.width / 2, r.center.y + sin(Double($0) / 40 * 2 * .pi) * r.height / 2) })
            for angle in [0, 0.5, 0.8, 1.2] {
                for passes in [6, 9, 14] {
                    // Filling in stays inside, more or less.
                    let s = Self.scratch(r, passes: passes, angle: angle, &g).map { Point(min(max($0.x, r.x + 1), r.maxX - 1), min(max($0.y, r.y - 2), r.maxY + 2)) }
                    // What went side to side many times always counted, also in a box.
                    if Geometry.isScribble(s) { continue }
                    if size > 30 { #expect(Scribble.erased(by: s, over: [.init(Self.path(c))]).isEmpty, "a box, \(size) \(angle) \(passes)"); #expect(Scribble.erased(by: s, over: [.init(ring)]).isEmpty, "a ring, \(size) \(angle) \(passes)") }
                    #expect(Scribble.erased(by: s, over: zip(c, c.dropFirst()).map { .init(Self.path([$0, $1])) }).isEmpty, "a box of four lines, \(size) \(angle) \(passes)")
                    #expect(Scribble.erased(by: s, over: []).isEmpty)
                }
            }
        }
        var hand = Hand(seed: 3)
        hand.write([.text("garden")], x: 60, baseline: 150)
        let b = Self.box(hand.strokes), ink = hand.strokes.map { Scribble.Ink($0.points.map(\.point)) }
        #expect(Scribble.erased(by: Self.path([Point(b.x - 4, b.center.y), Point(b.maxX + 4, b.center.y)]), over: ink).isEmpty)
        #expect(Scribble.erased(by: Self.path([Point(b.x, b.y), Point(b.maxX, b.maxY), Point(b.x, b.maxY), Point(b.maxX, b.y)]), over: ink).isEmpty)
        #expect(Scribble.erased(by: Self.path((0...10).map { Point(b.x + b.width * Double($0) / 10, b.center.y + ($0 % 2 == 0 ? 1 : -1) * b.height * 0.15) }), over: ink).isEmpty, "a low wave")
        #expect(Scribble.erased(by: Self.scratch(b, passes: 8, angle: 0, &g), over: [.init(Self.path([Point(b.x, b.center.y), Point(b.maxX, b.center.y)]), isHighlighter: true)]).isEmpty, "a word over a highlight")
    }
}

/// Found on December 29, 2026: filling in a drawing took its outline away.
@Suite struct ShadingTests {
    private func box(_ r: Rect) -> [Point] { ScribbleTests.path([Point(r.x, r.y), Point(r.maxX, r.y), Point(r.maxX, r.maxY), Point(r.x, r.maxY), Point(r.x, r.y)]) }
    private func ring(_ r: Rect) -> [Point] { (0...60).map { let a = Double($0) / 60 * 2 * .pi; return Point(r.center.x + cos(a) * r.width / 2, r.center.y + sin(a) * r.height / 2) } }

    @Test func shadingLeavesTheOutline() {
        for size in [(60.0, 60.0), (120, 80), (200, 140), (60, 120)] {
            for gap in [2.0, 5, 8] {
                for passes in [6, 8, 12] {
                    for angle in [0.0, 45, 90] {
                        let r = Rect(x: 100, y: 100, width: size.0, height: size.1), inner = Rect(x: r.x + gap, y: r.y + gap, width: r.width - 2 * gap, height: r.height - 2 * gap)
                        var g = SeededRandom(seed: UInt64(passes))
                        // As it is drawn when filling in: it stays inside.
                        let shade = ScribbleTests.scratch(inner, passes: passes, angle: angle * .pi / 180, &g).map { Point(min(max($0.x, inner.x), inner.maxX), min(max($0.y, inner.y), inner.maxY)) }
                        for outline in [box(r), ring(r)] { #expect(Scribble.erased(by: shade, over: [.init(outline)]).isEmpty, "\(size) \(gap) \(passes) \(angle)") }
                    }
                }
            }
        }
    }
    @Test func aLargeLetterIsScratchedOut() {
        for k in [30.0, 45, 60, 90] {
            var scratch: [Point] = []
            for i in 0..<9 { for j in 0..<8 { let t = Double(j) / 8, x = i % 2 == 0 ? t : 1 - t; scratch.append(Point(100 - k * 0.475 + k * 0.95 * x, 100 - k * 0.55 + k * 1.1 * (Double(i) + t) / 9)) } }
            #expect(Scribble.erased(by: scratch, over: [.init(ring(Rect(x: 100 - k * 0.4, y: 100 - k * 0.5, width: k * 0.8, height: k)))]) == [0], "O of \(k)")
        }
    }
}
