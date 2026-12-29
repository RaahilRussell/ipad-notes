import Foundation
import Testing
@testable import NotesCore

@Suite struct TidyTests {
    /// A word of small letters, each a stroke down, up and down again, on a line that may slope.
    func word(_ n: Int, x: Double, base: Double, small: Double, slope: Double = 0) -> [[Point]] {
        (0..<n).map { i in let l = x + Double(i) * small; func y(_ x2: Double, _ up: Double) -> Double { base + slope * (x2 - x) - up }
            return stride(from: 0.0, through: 1, by: 0.05).map { t in let px = l + small * 0.6 * t; return Point(px, y(px, small * abs(cos(t * .pi * 1.5)))) } }
    }
    func bases(_ w: [[[Point]]], _ m: [Tidy.Move]) -> [Double] { zip(w, m).map { s, m in Tidy.body(s.map { $0.map(m.apply) })!.base } }

    @Test func wordsComeOntoOneLineAndMoreAlike() {
        let w = [word(4, x: 50, base: 200, small: 20), word(5, x: 170, base: 209, small: 26), word(3, x: 330, base: 194, small: 19), word(5, x: 420, base: 203, small: 21)]
        let m = Tidy.moves(w), before = w.map { Tidy.body($0)!.base }, after = bases(w, m)
        func spread(_ v: [Double]) -> Double { v.max()! - v.min()! }
        #expect(spread(after) < spread(before) * 0.45)
        let sizes = zip(w, m).map { s, m in Tidy.body(s.map { $0.map(m.apply) })!.small }
        #expect(spread(sizes) < spread(w.map { Tidy.body($0)!.small }) * 0.7)
        // No word goes far, and none leaves its place in the row.
        for (s, m) in zip(w, m) { for p in s.joined() { let q = m.apply(p); #expect(abs(q.x - p.x) < 12 && abs(q.y - p.y) < 18) } }
    }
    @Test func aNeatRowHardlyMoves() {
        let w = [word(4, x: 50, base: 200, small: 20), word(5, x: 170, base: 200, small: 20)]
        for (s, m) in zip(w, Tidy.moves(w)) { for p in s.joined() { let q = m.apply(p); #expect(abs(q.x - p.x) < 0.6 && abs(q.y - p.y) < 0.6) } }
    }
    @Test func aSlopingWordIsTurned() {
        let w = [word(6, x: 50, base: 200, small: 20, slope: 0.12)], m = Tidy.moves(w)
        #expect(abs(Tidy.body(w[0].map { $0.map(m[0].apply) })!.slope) < 0.05)
    }
    @Test func nearlyOnALineOfThePaperGoesOntoIt() {
        let w = [word(4, x: 50, base: 206, small: 20)], m = Tidy.moves(w, rule: (0, 40))
        #expect(abs(bases(w, m)[0] - 200) < 3.5)
        let half = [word(4, x: 50, base: 220, small: 20)]
        #expect(abs(bases(half, Tidy.moves(half, rule: (0, 40)))[0] - Tidy.body(half[0])!.base) < 0.6, "halfway between two lines stays")
    }
    @Test func nothingBreaksOnOddInk() {
        for w in [[], [[]], [[[Point(1, 1)]]], [[[Point(1, 1), Point(1, 1)]]], [[[Point(0, 0), Point(500, 0)]]]] as [[[[Point]]]] {
            let m = Tidy.moves(w); #expect(m.count == w.count); #expect(m.allSatisfy { $0.isNothing })
        }
        #expect(Tidy.smooth([]).isEmpty); #expect(Tidy.smooth([Point(1, 1)]) == [Point(1, 1)])
        let corner = [Point(0, 0), Point(1, 0), Point(2, 0), Point(3, 0), Point(3, 1), Point(3, 2), Point(3, 3)]
        #expect(Tidy.smooth(corner)[3] == Point(3, 0))
    }
}
