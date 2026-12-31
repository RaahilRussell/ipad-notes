#if canImport(CoreML)
import CoreML
import Foundation
import Testing
@testable import NotesCore

/// The real model on made-up writing: strokes to answer. The shapes were drawn by hand in code, so the numbers say
/// that the parts fit together. They do not say how well a person's writing is read.
private enum Real {
    /// Compiled once for all tests. Xcode does this for the app.
    static let reader: Task<ModelReader<MathModel>, any Error> = Task {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../App/Notes/MathReader").standardizedFileURL
        async let e = MLModel.compileModel(at: folder.appending(path: "MathEncoder.mlpackage"))
        async let d = MLModel.compileModel(at: folder.appending(path: "MathDecoder.mlpackage"))
        return try await ModelReader(encoder: e, decoder: d, vocabulary: folder.appending(path: "vocab.json"))
    }
}

private struct Case: Sendable, CustomStringConvertible {
    /// Rows, each with the text it must be read as.
    var rows: [(ink: [Written], source: String)], answer: String
    var description: String { rows.map(\.source).joined(separator: " ; ") }
    init(_ text: String, _ source: String, _ answer: String) { rows = [([.text(text)], source)]; self.answer = answer }
    init(_ ink: [Written], _ source: String, _ answer: String) { rows = [(ink, source)]; self.answer = answer }
    init(_ rows: [(String, String)], _ answer: String) { self.rows = rows.map { ([.text($0.0)], $0.1) }; self.answer = answer }
}
private let cases: [Case] = [
    Case("5+5=", "5+5=", "10"), Case("12-7=", "12-7=", "5"), Case("3×4=", "3*4=", "12"), Case("8÷2=", "8/2=", "4"), Case("36+48=", "36+48=", "84"),
    Case("2.5+1=", "2.5+1=", "3.5"), Case("(3+4)×2=", "(3+4)*2=", "14"), Case("25%×80=", "25%*80=", "20"), Case("4!=", "4!=", "24"),
    Case([.over([.text("1")], [.text("2")]), .text("=")], "1/2=", "0.5"), Case([.over([.text("1+2")], [.text("3")]), .text("+4=")], "(1+2)/3+4=", "5"),
    Case([.text("3"), .raised([.text("2")]), .text("+1=")], "3^2+1=", "10"), Case([.root([.text("16")]), .text("=")], "sqrt(16)=", "4"),
    Case([.text("sin(π)=")], "sin(π)=", "0"), Case([("x=5", "x=5"), ("2x=", "2x=")], "10"), Case([("a=3", "a=3"), ("a+4=", "a+4=")], "7"),
]

@Suite struct InkReadingTests {
    private struct Tally { var right = 0, unclear = 0, silent = 0, unsolved = 0, wrong: [String] = [], times: [Double] = [] }

    private func run(_ shapes: [Character: [String]], _ name: String, seeds: Range<Int>) async throws {
        let reader = try await Real.reader.value
        let all = try await withThrowingTaskGroup(of: (Int, Tally).self) { group in
            for (n, c) in cases.enumerated() {
                group.addTask {
                    var t = Tally()
                    for seed in seeds {
                        var hand = Hand(seed: UInt64(seed * 100 + n), shapes: shapes)
                        for (i, r) in c.rows.enumerated() { hand.write(r.ink, x: 60, baseline: 150 + Double(i) * hand.size * 2.3) }
                        var p = InkPage()
                        let start = ContinuousClock.now
                        try p.update(hand.strokes, with: reader)
                        t.times.append((ContinuousClock.now - start) / .milliseconds(1) / Double(max(p.reads, 1)))
                        #expect(!p.readerFailed)
                        guard let l = p.lines.last, p.lines.count == c.rows.count else { t.silent += 1; continue }
                        switch l.result.verdict {
                        case .answer(let q, _): if q.text() == c.answer { t.right += 1 } else { t.wrong.append("seed \(seed): \(l.result.source ?? "")") }
                        case .unclear: t.unclear += 1
                        case .unsolved: t.unsolved += 1
                        default: t.silent += 1
                        }
                        if ProcessInfo.processInfo.environment["SHOW"] != nil {
                            for l in p.lines { let r = try reader.read(hand.strokes.filter { l.line.strokes.contains($0.id) }.flatMap { l.line.sign == [$0.id] ? $0.asTwoLines : [$0] }); print("SHOW \(c) | \(l.result.verdict)".prefix(70), "| loose \(l.line.loose.count) |", r.prefix(3).map { "\($0.latex) \(String(format: "%.2f least %.2f", $0.score, $0.tokens.map(\.confidence).min() ?? 0))" }.joined(separator: " | ")) }
                        }
                    }
                    return (n, t)
                }
            }
            return try await group.reduce(into: [Int: Tally]()) { $0[$1.0] = $1.1 }
        }
        var sum = Tally()
        for (n, c) in cases.enumerated() {
            let t = all[n]!
            print("\(name) \(c): \(t.right) right, \(t.unclear) unclear, \(t.silent) silent, \(t.unsolved) not solved, \(t.wrong.count) wrong of \(seeds.count)", t.wrong)
            sum.right += t.right; sum.unclear += t.unclear; sum.silent += t.silent; sum.unsolved += t.unsolved; sum.wrong += t.wrong; sum.times += t.times
        }
        sum.times.sort()
        let count = Double(sum.times.count)
        print("\(name) in all, \(sum.times.count): \(sum.right) right, \(sum.unclear) unclear, \(sum.silent) silent, \(sum.unsolved) not solved, \(sum.wrong.count) wrong but certain. One line, several at once: \(Int(sum.times[Int(count / 2)])) ms, slowest \(Int(sum.times.last!)) ms")
        #expect(Double(sum.right) > count * 0.5)
        #expect(Double(sum.wrong.count) <= count * 0.01)
    }

    @Test func strokesToAnswers() async throws { try await run(HandShapes.a, "Set A", seeds: 0..<(isFull ? 60 : 4)) }
    @Test(.enabled(if: isFull)) func strokesToAnswersInAnotherHand() async throws { try await run(HandShapes.b, "Set B", seeds: 5000..<5060) }

    /// R2 with the real model: random sums, each in another hand of Set B.
    @Test(.enabled(if: isFull)) func randomSumsThroughTheModel() async throws {
        let reader = try await Real.reader.value
        let all = try await withThrowingTaskGroup(of: [(kind: String, text: String)].self) { group in
            for part in 0..<8 {
                group.addTask {
                    try (0..<250).map { n in
                        let seed = UInt64(9_000_000 + part * 1000 + n)
                        var r = SeededRandom(seed: seed), hand = Hand(seed: seed, shapes: HandShapes.b)
                        let ink = hand.write(randomSum(&r) + [.text("=")], x: 60, baseline: 200).ink
                        let truth = try LatexSource.read(PerfectReader(lines: [ink]).latex(hand.strokes)).text
                        var p = InkPage()
                        try p.update(hand.strokes, with: reader)
                        guard let l = p.lines.first else { return ("silent", "") }
                        let same = l.result.source == truth
                        switch l.result.verdict {
                        case .answer: return (same ? "right" : "wrong", "seed \(seed): \(l.result.source ?? "") for \(truth)")
                        case .unsolved: return (same ? "right" : "not solved", "")
                        case .unclear: return ("unclear", "")
                        default: return ("silent", "")
                        }
                    }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        func count(_ k: String) -> Int { all.filter { $0.kind == k }.count }
        print("Set B, \(all.count) random sums through the model:", ["right", "unclear", "silent", "not solved", "wrong"].map { "\(count($0)) \($0)" }.joined(separator: ", "))
        for w in all where w.kind == "wrong" { print(w.text) }
        #expect(Double(count("wrong")) <= Double(all.count) * 0.005)
    }

    /// N4, C1 and C2 with the real model.
    @Test func wordsAndColumnsThroughTheModel() async throws {
        let reader = try await Real.reader.value, words = "cat dog force mass time total light milk eggs plan trip to do list area cost note work is so".split(separator: " ").map(String.init)
        var silent = 0, asked = 0, certain: [String] = [], n = 0
        for seed in 0..<(isFull ? 400 : 30) {
            var hand = Hand(seed: UInt64(seed) + 40_000, shapes: seed % 2 == 0 ? HandShapes.a : HandShapes.b), r = SeededRandom(seed: UInt64(seed))
            func word() -> String { words.randomElement(using: &r)! }
            let line = [word() + " = " + word(), word() + " " + word() + " =", word() + " = " + word() + " " + word()][seed % 3]
            hand.write([.text(line)], x: 60, baseline: 100)
            var p = InkPage()
            try p.update(hand.strokes, with: reader)
            n += 1
            switch p.lines.first?.result.verdict {
            case nil, .silent?: silent += 1
            case .answer?, .set?, .graph?: certain.append(line + " as " + (p.lines[0].result.source ?? ""))
            default: asked += 1
            }
        }
        print("\(n) lines of words with an =, through the model: \(silent) silent, \(asked) unclear or not solved, \(certain.count) certain", certain)
        #expect(Double(certain.count) <= Double(n) * 0.005)

        var right = 0, doubted = 0, wrong: [String] = [], all = 0
        for seed in 0..<(isFull ? 60 : 4) {
            for (rows, expected) in [(["12", "34"], "46"), (["50", "-20"], "30"), (["24", "×3"], "72"), (["1.5", "2.5", "+6"], "10")] {
                var hand = Hand(seed: UInt64(seed) + 50_000), y = 120.0, left = 300.0
                for row in rows {
                    var trial = hand
                    let w = trial.write([.text(row)], x: 0, baseline: y).right
                    hand.write([.text(row)], x: 300 - w, baseline: y)
                    left = min(left, 300 - w); y += hand.size * 1.4
                }
                hand.draw([Point(left - 5, y - hand.size * 1.1), Point(305, y - hand.size * 1.1)])
                var p = InkPage()
                try p.update(hand.strokes, with: reader)
                all += 1
                if case .answer(let q, _)? = p.lines.first?.result.verdict { if q.text() == expected { right += 1 } else { wrong.append("\(rows) as \(p.lines[0].result.source ?? "")") } } else { doubted += 1 }
            }
        }
        print("\(all) columns through the model: \(right) right, \(doubted) unclear or silent, \(wrong.count) wrong", wrong)
        #expect(Double(wrong.count) <= Double(all) * 0.01)
    }

    /// Letters alone, with no number in the sum.
    @Test func lettersThroughTheModel() async throws {
        let reader = try await Real.reader.value
        let all: [(rows: [String], answer: String)] = [
            (["x=5", "y=3", "x+y="], "8"), (["a=2", "b=4", "a×b="], "8"), (["a=7", "b=4", "a-b="], "3"), (["x=5", "x+x="], "10"),
            (["x=5", "y=3", "2x+3y="], "19"), (["x=5", "y=3", "x+y+2="], "10"), (["m=4", "n=6", "m+n="], "10"), (["x=6", "y=3", "x÷y="], "2"), (["x=5", "y=3", "xy="], "15"), (["x+y="], "x has no value yet"), (["a+b="], "a has no value yet"), (["x=5", "x+y="], "y has no value yet"),
        ]
        var right = 0, wrong: [String] = []
        for (n, c) in all.enumerated() {
            var seen: [String] = []
            for seed in 0..<8 {
                var hand = Hand(seed: UInt64(seed * 100 + n), shapes: seed % 2 == 0 ? HandShapes.a : HandShapes.b)
                for (i, r) in c.rows.enumerated() { hand.write([.text(r)], x: 60, baseline: 150 + Double(i) * hand.size * 2.3) }
                var p = InkPage()
                try p.update(hand.strokes, with: reader)
                var said = "silent"
                switch p.lines.last?.result.verdict {
                case .answer(let q, _)?: said = q.text(); if said == c.answer { right += 1 } else { wrong.append("\(c.rows) as \(p.lines.last?.result.source ?? "")") }
                case .unclear?: said = "unclear"
                case .unsolved(let t)?: said = t.message; if said == c.answer { right += 1 }
                default: break
                }
                if said != c.answer, let l = p.lines.last { let r = try reader.read(hand.strokes.filter { l.line.strokes.contains($0.id) }.flatMap { l.line.sign == [$0.id] ? $0.asTwoLines : [$0] }); said += " loose \(l.line.loose.count) label \(l.line.maybeLabel.count) \(l.line.kind) (\(p.lines.count) lines: " + p.lines.map { $0.result.source ?? "-" }.joined(separator: ";") + " | " + r.prefix(2).map { "\($0.latex) \(String(format: "%.2f", $0.tokens.map(\.confidence).min() ?? 0))" }.joined(separator: ", ") + ")" }
                seen.append(said)
            }
            print("LETTERS \(c.rows) want \(c.answer):", seen)
        }
        print("LETTERS \(right) right, wrong", wrong)
        #expect(wrong.isEmpty)
        #expect(right >= 80)
        // Both values on one row, close together, far apart or with a comma.
        for (g, between) in [[Written.gap(1.0)], [.gap(2)], [.gap(3.5)], [.text(","), .gap(0.8)]].enumerated() {
            var seen: [String] = []
            for seed in 0..<8 {
                var hand = Hand(seed: UInt64(seed + 700), shapes: seed % 2 == 0 ? HandShapes.a : HandShapes.b)
                hand.write([.text("x=5")] + between + [.text("y=5")], x: 60, baseline: 150)
                hand.write([.text("y+x=")], x: 60, baseline: 150 + hand.size * 2.4)
                var p = InkPage()
                try p.update(hand.strokes, with: reader)
                if case .answer(let q, _)? = p.lines.last?.result.verdict { seen.append(q.text()) } else { seen.append("\(p.lines.map { "\($0.result.source ?? "-") \($0.result.verdict)".prefix(60) })") }
            }
            print("LETTERS one row \(g):", seen)
            #expect(seen.filter { $0 == "10" }.count >= 6)
        }
        for (ink, want) in [([Written.text("x"), .raised([.text("2")]), .text("=")], "25"), ([.text("x"), .raised([.text("2")]), .text("+y=")], "30"), ([.text("2(x+y)=")], "20"), ([.over([.text("x+y")], [.text("2")]), .text("=")], "5"), ([.root([.text("x×y")]), .text("=")], "5"), ([.text("3x-y=")], "10"), ([.text("y+x=")], "10")] {
            var seen: [String] = []
            for seed in 0..<8 {
                var hand = Hand(seed: UInt64(seed + 800), shapes: seed % 2 == 0 ? HandShapes.a : HandShapes.b)
                hand.write([.text("x=5")], x: 60, baseline: 150); hand.write([.text("y=5")], x: 60, baseline: 150 + hand.size * 2.3)
                hand.write(ink, x: 60, baseline: 150 + hand.size * 5.4)
                var p = InkPage()
                try p.update(hand.strokes, with: reader)
                if case .answer(let q, _)? = p.lines.last?.result.verdict { seen.append(q.text()); #expect(q.text() == want) } else { if let l = p.lines.last { let r = try reader.read(hand.strokes.filter { l.line.strokes.contains($0.id) }.flatMap { l.line.sign == [$0.id] ? $0.asTwoLines : [$0] }); print("LETTERS why", r.prefix(2).map(\.latex), l.line.loose.count, l.line.strokes.count, hand.strokes.count) }; seen.append("\(p.lines.last?.result.source ?? "-") \(p.lines.last.map { "\($0.result.verdict)" } ?? "")") }
            }
            print("LETTERS want \(want):", seen)
        }
        // The other way round: the sum first, the values under it.
        var hand = Hand(seed: 2, shapes: HandShapes.a), p = InkPage()
        for (i, r) in ["x+y=", "x=5", "y=3"].enumerated() {
            hand.write([.text(r)], x: 60, baseline: 150 + Double(i) * hand.size * 2.3)
            try p.update(hand.strokes, with: reader)
        }
        guard case .answer(let q, _)? = p.lines.first?.result.verdict else { Issue.record("\(p.lines.map(\.result))"); return }
        #expect(q.text() == "8")
    }

    /// Notes mix the two: a sum after some words is answered, and a line of words is left alone.
    @Test func sumsAfterWords() async throws {
        let reader = try await Real.reader.value
        let words = "total cost area force mass time homework answer left milk trip light price speed weight".split(separator: " ").map(String.init)
        let sums = [("5+5=", "10"), ("12-7=", "5"), ("3×4=", "12"), ("36+48=", "84"), ("2.5+1=", "3.5"), ("(3+4)×2=", "14")]
        var right = 0, silent = 0, unclear = 0, wrong: [String] = [], alone = 0
        for seed in 0..<(isFull ? 300 : 36) {
            var r = SeededRandom(seed: UInt64(seed) + 900), hand = Hand(seed: UInt64(seed) + 70_000, shapes: seed % 2 == 0 ? HandShapes.a : HandShapes.b)
            let (sum, answer) = sums[seed % sums.count], word = words.randomElement(using: &r)!, more = words.randomElement(using: &r)!
            let gap = [0.5, 0.9, 1.6, 2.4][seed / 6 % 4]
            hand.write([.text(seed % 3 == 0 ? word + " " + more : word), .gap(gap), .text(sum)], x: 60, baseline: 100)
            var p = InkPage()
            try p.update(hand.strokes, with: reader)
            var plain = InkPage(), same = Hand(seed: UInt64(seed) + 70_000, shapes: seed % 2 == 0 ? HandShapes.a : HandShapes.b)
            same.write([.text(sum)], x: 60, baseline: 100)
            try plain.update(same.strokes, with: reader)
            if case .answer? = plain.lines.first?.result.verdict { alone += 1 }
            switch p.lines.first?.result.verdict {
            case .answer(let q, _)?: if q.text() == answer { right += 1 } else { wrong.append("\(word) \(sum) as \(p.lines[0].result.source ?? "")") }
            case nil, .silent?: silent += 1
            default: unclear += 1
            }
        }
        print("Sums after words: \(right) right, \(silent) silent, \(unclear) unclear or not solved, \(wrong.count) wrong; without the words \(alone) answered", wrong)
        #expect(wrong.isEmpty)
        #expect(Double(right) > Double(alone) * 0.6)
    }

    @Test(.enabled(if: isFull)) func oneLineAtATime() async throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../App/Notes/MathReader").standardizedFileURL
        let e = try await MLModel.compileModel(at: folder.appending(path: "MathEncoder.mlpackage")), d = try await MLModel.compileModel(at: folder.appending(path: "MathDecoder.mlpackage"))
        let reader = try ModelReader(encoder: e, decoder: d, vocabulary: folder.appending(path: "vocab.json"))
        var times: [Double] = []
        for text in ["5+5=", "5+5=", "12.5+7×(3-1)="] {
            var hand = Hand(seed: 3, mess: 0.3)
            hand.write([.text(text)], x: 60, baseline: 100)
            for _ in 0..<(times.isEmpty ? 1 : 15) { let s = ContinuousClock.now; _ = try reader.read(hand.strokes); times.append((ContinuousClock.now - s) / .milliseconds(1)) }
        }
        print("Set up and first reading \(Int(times[0])) ms, then 5+5= in \(Int(times[1...15].sorted()[7])) ms and 12.5+7×(3-1)= in \(Int(times[16...].sorted()[7])) ms")
    }

    /// The way the app calls it.
    @Test func throughTheActor() async throws {
        let math = WrittenMath(reader: try await Real.reader.value), page = PageID()
        var hand = Hand(seed: 1, mess: 0.3)
        hand.write([.text("5+5=")], x: 60, baseline: 100)
        let p = try await math.update(page, strokes: hand.strokes)
        guard case .answer(let q, _)? = p.lines.first?.result.verdict else { Issue.record("\(p.lines)"); return }
        #expect(q.text() == "10")
        #expect(try await math.update(page, strokes: hand.strokes).reads == 1)
        #expect(try await math.update(page, strokes: []).lines.isEmpty)
        let stopped = Task { [ink = hand.strokes] in
            while !Task.isCancelled { await Task.yield() }
            return try await math.update(PageID(), strokes: ink)
        }
        stopped.cancel()
        await #expect(throws: CancellationError.self) { try await stopped.value }
    }
}
#endif

#if canImport(CoreML)
/// What a person really wrote on an iPad with a Pencil: "yo how is it going", 5 + 5 = under it, and then a drawing right beside it.
@Suite struct RealInkTests {
    static func strokes(_ name: String) throws -> [InkStroke] {
        let f = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Real/\(name).json")
        return try JSONDecoder().decode([[[Double]]].self, from: Data(contentsOf: f)).map { InkStroke(points: $0.map { InkPoint($0[0], $0[1], time: $0[2]) }) }
    }
    @Test func fivePlusFiveIsAnswered() async throws {
        let all = try Self.strokes("five-plus-five"), reader = try await Real.reader.value
        for n in [22, 24] {
            var p = InkPage()
            try p.update(Array(all.prefix(n)), with: reader)
            let answers = p.lines.compactMap { if case .answer(let q, _) = $0.result.verdict { q.text() } else { nil } }
            // The drawing takes the place where the answer would go, so then it may stay away, but never be another number.
            #expect(n == 22 ? answers == ["10"] : answers.allSatisfy { $0 == "10" })
        }
    }
}
#endif
