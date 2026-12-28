import Foundation
import Testing
@testable import NotesCore

/// Gives chances from a table: what is likely after each run of tokens. It keeps each beam's tokens itself and only
/// follows `parents`, as the real one does, so a mix-up of beams gives the wrong chances.
private struct TableModel: InkModel {
    let size: Int
    var next: @Sendable ([Int]) -> [Double]
    func encode(_ image: InkImage) -> Int { image.width }
    func step(_ tokens: [Int], parents: [Int], position: Int, memory: Int, past: [[Int]]?) -> (chances: [Float], past: [[Int]]) {
        let kept = zip(tokens, parents).map { (past?[$1] ?? []) + [$0] }
        #expect(kept.allSatisfy { $0.first == InkVocabulary.begin && $0.count == position + 1 })
        return (kept.flatMap { next(Array($0.dropFirst())).map { Float(log($0)) } }, kept)
    }
}
private let dot = InkImage([[Point(0, 0), Point(1, 1)]])!

@Suite struct InkModelTests {
    // MARK: M1, worked out by hand from data.py

    @Test func aLevelStrokeIsDrawnByTheRule() throws {
        // 1e-5 is the slack of its own test. A flat drawing counts as 1e-6 high, which moves the line by about that.
        // 10 wide, so the scale is 2.8 and the line runs from 6 to 34 at height 16 in a 40 × 32 drawing.
        let i = try #require(InkImage([[Point(100, 50), Point(110, 50)]]))
        #expect(i.width == 40 && i.height == 32)
        func at(_ x: Int, _ y: Int) -> Float { i.pixels[y * 40 + x] }
        // The middle of row 15 is 0.5 from the line: 1.2 + 0.5 − 0.5 is more than 1. Row 14 is 1.5 away: 0.2.
        #expect(at(20, 15) == 1 && at(20, 16) == 1)
        #expect(abs(at(20, 14) - 0.2) < 1e-5 && abs(at(20, 17) - 0.2) < 1e-5)
        #expect(at(20, 13) == 0 && at(20, 18) == 0)
        // A round end: the middle of pixel 5 is 0.5 left of the end and 0.5 above it.
        #expect(abs(at(5, 15) - Float(1.7 - 0.5.squareRoot())) < 1e-5)
        #expect(abs(at(4, 15) - Float(max(1.7 - 2.5.squareRoot(), 0))) < 1e-5)
        #expect(at(3, 15) == 0)
    }
    @Test func theSizeComesFromTheMiddleStroke() throws {
        // Sizes 10, 20 and 40, and a point that does not count: the middle is 20, so the scale is 1.4.
        let strokes = [[Point(0, 0), Point(10, 0)], [Point(0, 0), Point(0, 20)], [Point(0, 0), Point(40, 0)], [Point(5, 5)]]
        #expect(InkImage.symbolSize(strokes) == 20)
        #expect(InkImage.symbolSize(Array(strokes[..<2])) == 15)
        #expect(InkImage.symbolSize([[Point(3, 3)]]) == 1)
        let i = try #require(InkImage(strokes))
        #expect(i.width == 56 + 12 && i.height == 28 + 12)
    }
    @Test func aDrawingIsNeverTooBig() throws {
        // 100 dashes of 10 in a row 10,000 long would be 28,000 wide.
        let wide = try #require(InkImage((0..<100).map { [Point(Double($0) * 100, 0), Point(Double($0) * 100 + 10, 0)] }))
        #expect(wide.width == 1280 && wide.height == 32)
        let tall = try #require(InkImage((0..<100).map { [Point(0, Double($0) * 100), Point(10, Double($0) * 100)] }))
        #expect(tall.height == 256)
        let one = try #require(InkImage([[Point(7, 7)]]))
        // The dot is on the corner of four pixels, so their middles are √0.5 away.
        #expect(one.width == 13 && one.height == 32 && abs(one.pixels.max()! - Float(1.7 - 0.5.squareRoot())) < 1e-5)
    }
    @Test func noInkIsNoDrawing() {
        #expect(InkImage([]) == nil)
        #expect(InkImage([[]]) == nil)
        #expect(InkImage([[Point(.nan, 0)]]) == nil)
        #expect(InkImage([[Point(0, 0), Point(.infinity, 0)]]) == nil)
        #expect(InkImage([[Point(-1.5e308, 0), Point(1.5e308, 0)]]) == nil)
    }

    // MARK: M2, the cases of its own test

    @Test func decodesAsTheOriginalDoes() throws {
        let v = InkVocabulary(["<pad>", "<s>", "</s>", "<unk>", "\\pi", "x", "2", "\\frac", "{", "}"])
        #expect(v.decode([1, 4, 5, 6, 2, 5]) == "\\pi x2")
        #expect(v.decode([7, 8, 5, 9, 8, 6, 9]) == "\\frac{x}{2}")
        #expect(try InkVocabulary(json: Data("[\n\"a\\\"b\",\n\"\\\\%\",\n\"\\u00e9\"\n]".utf8)).tokens == ["a\"b", "\\%", "é"])
        #expect(v.encode("\\frac{x}{\\pi 2}q") == [1, 7, 8, 5, 9, 8, 4, 6, 9, 3, 2])
        #expect(LatexTokens.split("\\sin(30^{\\circ})\\%\\{") == ["\\sin", "(", "3", "0", "^", "{", "\\circ", "}", ")", "\\%", "\\{"])
    }

    // MARK: M3 and M4

    @Test func followsTheLikelyPath() throws {
        // a (3) is likelier at first, but b (4) then ends for sure: 0.6 × 0.5 against 0.4 × 1.
        let m = TableModel(size: 5) { t in
            switch t {
            case []: [1e-9, 1e-9, 1e-9, 0.6, 0.4]
            case [3]: [1e-9, 1e-9, 0.5, 0.25, 0.25]
            default: [1e-9, 1e-9, 1, 1e-9, 1e-9]
            }
        }
        let r = try BeamSearch(beams: 2, steps: 5).run(m, dot)
        // By average: b is ln(0.4) / 2 = −0.458, a is ln(0.3) / 2 = −0.602, and aa is ln(0.15) / 3 = −0.632.
        #expect(r[0].ids == [4] && r[0].isFinished)
        #expect(abs(r[0].score - log(0.4)) < 1e-6)
        #expect(r[0].chances.count == 2)
        #expect(r[1].ids == [3])
        // One beam goes for the likelier first token and never sees it.
        let one = try BeamSearch(beams: 1, steps: 5).run(m, dot)
        #expect(one[0].ids == [3])
    }
    @Test func aWideSearchFindsTheBestOfAll() throws {
        for seed in 0..<30 {
            // Chances from the seed and the tokens so far, over 3 tokens and the end, at most 3 long.
            let m = TableModel(size: 6) { t in
                var r = SeededRandom(seed: UInt64(seed) &+ t.reduce(7) { $0 &* 31 &+ UInt64($1) })
                var c = (0..<6).map { $0 < 2 ? 1e-9 : Double.random(in: 0.01...1, using: &r) }
                if t.count >= 3 { c = [1e-9, 1e-9, 1, 1e-9, 1e-9, 1e-9] }
                let sum = c.reduce(0, +)
                return c.map { $0 / sum }
            }
            var best: ([Int], Double) = ([], -.infinity)
            func tryAll(_ t: [Int], _ score: Double) {
                let c = m.next(t), all = (score + log(c[2])) / Double(t.count + 1)
                if all > best.1 { best = (t, all) }
                if t.count < 3 { for id in 3..<6 { tryAll(t + [id], score + log(c[id])) } }
            }
            tryAll([], 0)
            let r = try BeamSearch(beams: 60, steps: 6).run(m, dot)
            #expect(r[0].ids == best.0, "seed \(seed)")
            #expect(abs(r[0].average - best.1) < 1e-5)
        }
    }
    @Test func oneThatNeverEndsIsNotFinished() throws {
        let m = TableModel(size: 4) { _ in [1e-9, 1e-9, 1e-9, 1] }
        let r = try BeamSearch(beams: 3, steps: 7).run(m, dot)
        #expect(r[0].ids == Array(repeating: 3, count: 7) && !r[0].isFinished)
    }
    @Test func theBestFewKeepTheirOrder() {
        #expect(BeamSearch.top(3, of: [1, 5, 5, 0, 7][...]) == [4, 1, 2])
        #expect(BeamSearch.top(9, of: [1, 2][...]) == [1, 0])
    }
    @Test func badOutputIsAnErrorNotAReading() {
        struct Bad: InkModel {
            var chances: [Float]
            func encode(_ image: InkImage) {}
            func step(_ tokens: [Int], parents: [Int], position: Int, memory: Void, past: Int?) -> (chances: [Float], past: Int) { (chances, 0) }
        }
        #expect(throws: InkModelError.self) { try BeamSearch().run(Bad(chances: [0, 0, .nan, 0]), dot) }
        #expect(throws: InkModelError.self) { try BeamSearch().run(Bad(chances: []), dot) }
    }
    @Test func aCancelledReadingStops() async {
        let m = TableModel(size: 4) { _ in [1e-9, 1e-9, 1e-9, 1] }
        let task = Task { () -> Bool in
            while !Task.isCancelled { await Task.yield() }
            do { _ = try BeamSearch().run(m, dot); return false } catch { return error is CancellationError }
        }
        task.cancel()
        #expect(await task.value)
    }
    @Test func aModelReadsStrokes() throws {
        let words = InkVocabulary(["<pad>", "<s>", "</s>", "<unk>", "5", "="])
        let m = TableModel(size: 6) { t in t == [] ? [0.001, 0.001, 0.001, 0.001, 0.9, 0.096] : t == [4] ? [0.001, 0.001, 0.001, 0.196, 0.001, 0.8] : [0.001, 0.001, 0.9, 0.001, 0.001, 0.096] }
        let r = try ModelReader(model: m, vocabulary: words).read([InkStroke(points: [InkPoint(0, 0), InkPoint(5, 5)])])
        #expect(r[0].latex == "5=" && abs(r[0].tokens[1].confidence - 0.8) < 1e-6)
        // A token that is not text stays in, so the reading is refused and not read without it.
        #expect(r.contains { $0.latex == "5<unk>" })
        #expect(try ModelReader(model: m, vocabulary: words).read([]).isEmpty)
    }
}
