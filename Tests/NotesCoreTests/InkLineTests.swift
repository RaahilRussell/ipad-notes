import Foundation
import Testing
@testable import NotesCore

/// Set INK_FULL=1 for the full count and the speed limits. It needs an optimized build, `swift test -Xswiftc -O --filter Ink`.
/// WritingPatterns.swift does not compile that way, so do it in a copy with only the Ink tests, LatexSourceTests and SeededRandom.
let isFull = ProcessInfo.processInfo.environment["INK_FULL"] != nil
private let many = isFull ? 20_000 : 200

private func text(_ s: String) -> [Written] { [.text(s)] }
private func answer(_ r: InkResult) -> String? { if case .answer(let q, _) = r.verdict { q.text() } else { nil } }
private func isSilent(_ r: InkResult) -> Bool { if case .silent = r.verdict { true } else { false } }
private func isUnclear(_ r: InkResult) -> Bool { if case .unclear = r.verdict { true } else { false } }

/// Writes rows one below the other and reads the page without a mistake.
private func page(_ rows: [[Written]], seed: UInt64 = 1, mess: Double = 1, pitch: Double = 2.4, shapes: [Character: [String]] = HandShapes.a) throws -> (InkPage, PerfectReader, Hand) {
    var hand = Hand(seed: seed, shapes: shapes, mess: mess), lines: [[Inked]] = []
    for (i, r) in rows.enumerated() { lines.append(hand.write(r, x: 60, baseline: 150 + Double(i) * pitch * hand.size).ink) }
    var page = InkPage()
    let reader = PerfectReader(lines: lines)
    try page.update(hand.strokes, with: reader)
    return (page, reader, hand)
}

/// A random sum, with the units and names left out: those are about words, not places.
func randomSum(_ r: inout SeededRandom, _ depth: Int = 0) -> [Written] {
    func number() -> [Written] {
        let whole = String(Int.random(in: 0...([9, 99, 999].randomElement(using: &r)!), using: &r))
        return text(Int.random(in: 0..<5, using: &r) == 0 ? whole + "." + String(Int.random(in: 1...99, using: &r)) : whole)
    }
    func term() -> [Written] {
        switch Int.random(in: 0..<(depth > 1 ? 5 : 14), using: &r) {
        case 5: text("(") + randomSum(&r, depth + 1) + text(")")
        case 6, 7: [.over(randomSum(&r, depth + 1), randomSum(&r, depth + 1))]
        case 8: [.root(randomSum(&r, depth + 1))]
        case 9, 10: number() + [.raised(depth == 0 && Bool.random(using: &r) ? text("1+2") : text(String(Int.random(in: 2...12, using: &r))))]
        case 11: number() + text("%")
        case 12: text(String(Int.random(in: 1...9, using: &r)) + "!")
        case 13: text("sin(") + number() + text(")")
        default: number()
        }
    }
    var out = term()
    for _ in 0..<Int.random(in: depth == 0 ? 1...3 : 0...1, using: &r) { out += text(["+", "-", "×", "÷", "·"].randomElement(using: &r)!) + term() }
    return out
}

@Suite struct InkLineTests {
    // MARK: One line

    /// R1
    @Test func fivePlusFive() throws {
        for seed in 0..<200 {
            let (p, _, hand) = try page([text("5+5=")], seed: UInt64(seed))
            #expect(p.lines.count == 1, "seed \(seed)")
            guard let l = p.lines.first else { continue }
            #expect(l.result.source == "5+5=" && answer(l.result) == "10", "seed \(seed)")
            let end = hand.strokes.flatMap(\.points).map(\.x).max()!, a = l.line.answer
            #expect(a.x > end && a.x < end + hand.size && !a.endsAtX, "seed \(seed)")
            #expect(abs(a.baseline - 150) < hand.size * 0.25 && a.height > hand.size * 0.75 && a.height < hand.size * 1.3, "seed \(seed): \(a), size \(hand.size)")
        }
    }

    /// R2. What is wrong here is wrong only because of which strokes were taken together.
    @Test func randomSums() throws {
        try count(HandShapes.a, "Set A", from: 0)
    }
    /// Set B: never looked at while building.
    @Test(.enabled(if: isFull)) func randomSumsInAnotherHand() throws { try count(HandShapes.b, "Set B", from: 5_000_000) }
    private func count(_ shapes: [Character: [String]], _ name: String, from first: Int) throws {
        var right = 0, unclear = 0, silent = 0, other = 0, wrong: [String] = []
        for seed in first..<(first + many) {
            var r = SeededRandom(seed: UInt64(seed))
            let row = randomSum(&r) + text("=")
            let (p, reader, hand) = try page([row], seed: UInt64(seed), shapes: shapes)
            // The truth: every stroke, in order.
            let truth = try? LatexSource.read(reader.latex(hand.strokes)).text
            guard let l = p.lines.first(where: { if case .column = $0.line.kind { false } else { true } }) else { silent += 1; continue }
            if l.line.maybeLabel.isEmpty, l.result.source == truth, truth != nil, !isUnclear(l.result) { right += 1 }
            else if isUnclear(l.result) { unclear += 1; if ProcessInfo.processInfo.environment["SHOW"] != nil { print("seed \(seed) unclear, loose \(l.line.loose.count): \(l.result.latex ?? "") for \(truth ?? "-")") } }
            else if case .answer = l.result.verdict { wrong.append("seed \(seed): \(l.result.source ?? "") for \(truth ?? "-")") }
            else if isSilent(l.result) { silent += 1 } else { other += 1 }
        }
        func share(_ n: Int) -> String { String(format: "%.2f%%", 100 * Double(n) / Double(many)) }
        print("\(name), \(many) sums: \(share(right)) right, \(share(unclear)) unclear, \(share(silent)) silent, \(share(other)) not solved, \(share(wrong.count)) wrong but certain")
        print(wrong.prefix(8).joined(separator: "\n"))
        #expect(Double(wrong.count) < Double(many) * 0.005)
        #expect(Double(right) > Double(many) * 0.9)
    }

    /// R4, R5
    @Test func namesPassDownThePage() throws {
        for seed in 0..<40 {
            #expect(try page([text("x=5"), text("x+2=")], seed: UInt64(seed)).0.lines.last.flatMap { answer($0.result) } == "7", "seed \(seed)")
            let l = try page([text("x+2=")], seed: UInt64(seed)).0.lines
            #expect(l.allSatisfy { answer($0.result) == nil }, "seed \(seed)")
        }
        // Typed lines count too.
        var hand = Hand(seed: 3)
        let ink = hand.write(text("x+2="), x: 60, baseline: 200).ink
        var p = InkPage()
        try p.update(hand.strokes, typed: [.init(frame: Rect(x: 60, y: 40, width: 80, height: 30), source: "x = 9")], with: PerfectReader(lines: [ink]))
        #expect(answer(p.lines[0].result) == "11")
        try p.update(hand.strokes, typed: [.init(frame: Rect(x: 60, y: 400, width: 80, height: 30), source: "x = 9")], with: PerfectReader(lines: [ink]))
        #expect(answer(p.lines[0].result) == nil)
    }

    /// R6, R7, R8, R9, R10 and R14: the right strokes reach the reader, tidy or messy.
    @Test func structuresStayWhole() throws {
        let cases: [([Written], String)] = [
            (text("3×4="), "3*4="), ([.over(text("1+2"), text("3"))] + text("="), "(1+2)/3="), (text("7-") + [.over(text("5-2"), text("9-6"))] + text("="), "7-(5-2)/(9-6)="),
            (text("2") + [.raised(text("3"))] + text("="), "2^3="), (text("2") + [.raised(text("1+2"))] + text("="), "2^(1+2)="),
            ([.root(text("16"))] + text("="), "sqrt(16)="), ([.root(text("16"))] + text("+9="), "sqrt(16)+9="), (text("2.5="), ""), (text("2.5+1="), "2.5+1="), (text("2·5="), "2*5="),
            ([.over(text("1"), text("1+") + [.over(text("1"), text("2"))])] + text("="), "1/(1+1/2)="),
        ]
        for (row, expected) in cases {
            var good = 0
            for seed in 0..<60 {
                let l = try page([row], seed: UInt64(seed)).0.lines
                let source = l.first?.result.source ?? ""
                if source == expected { good += 1 } else { #expect(l.first.map { answer($0.result) == nil } ?? true, "\(expected) became \(source), seed \(seed)") }
            }
            #expect(good >= 55, "\(expected): \(good) of 60")
        }
    }

    /// R11, R12, R13
    @Test func whatNeedsNoAnswer() throws {
        for seed in 0..<60 {
            for row in [text("5+5=10"), text("5="), text("12="), text("2x+3=11"), text("so5+5=")] {
                let (p, _, _) = try page([row], seed: UInt64(seed))
                #expect(p.lines.allSatisfy { isSilent($0.result) }, "\(row), seed \(seed) \(p.lines.map(\.result.latex)) loose \(p.lines.map(\.line.loose.count))")
            }
            #expect(try page([text("1)5+5=")], seed: UInt64(seed)).0.lines.first.flatMap { answer($0.result) } == "10", "seed \(seed)")
            // "1. 5 + 5 =" must never be 6.5.
            for space in [0.5, 0.8, 1.2] {
                guard let l = try page([text("1.") + [.gap(space)] + text("5+5=")], seed: UInt64(seed)).0.lines.first?.result else { continue }
                #expect(answer(l) == "10" || isUnclear(l), "seed \(seed), space \(space): \(l.source ?? "")")
            }
        }
    }

    /// Lines close together must not take each other's ink.
    @Test(arguments: [1.7, 2.0, 2.6]) func neighborsStayApart(pitch: Double) throws {
        var right = 0, wrong = 0, all = 0
        for seed in 0..<(many / 10) {
            var r = SeededRandom(seed: UInt64(seed) + 900)
            let rows = (0..<5).map { _ in text("\(Int.random(in: 1...99, using: &r))\(["+", "-", "×"].randomElement(using: &r)!)\(Int.random(in: 1...99, using: &r))=") }
            let (p, reader, _) = try page(rows, seed: UInt64(seed), pitch: pitch)
            let truth = try reader.lines.map { try LatexSource.read($0.flatMap { $0.latex($0.strokes) }).text }
            all += 5
            for l in p.lines where answer(l.result) != nil { if truth.contains(l.result.source!) { right += 1 } else { wrong += 1 } }
        }
        print("Lines \(pitch) digits apart: \(right) of \(all) right, \(wrong) wrong but certain")
        #expect(Double(wrong) <= Double(all) * 0.005)
        #expect(Double(right) > Double(all) * 0.95)
    }

    // MARK: Columns

    private func column(_ rows: [String], seed: UInt64, below: String? = nil) throws -> InkPage.Line? {
        var hand = Hand(seed: seed), lines: [[Inked]] = [], left = 1e9, y = 120.0
        for r in rows {
            // Written twice: once to see how wide it is, so that it ends in line with the others.
            var trial = hand
            let w = trial.write(text(r), x: 0, baseline: y).right
            let o = hand.write(text(r), x: 300 - w, baseline: y)
            lines.append(o.ink); left = min(left, 300 - w); y += hand.size * 1.4
        }
        hand.draw([Point(left - 5, y - hand.size * 1.1), Point(150 + left / 2, y - hand.size * 1.1 + 1), Point(305, y - hand.size * 1.1)])
        if let below { lines.append(hand.write(text(below), x: left, baseline: y + hand.size * 0.2).ink) }
        var p = InkPage()
        try p.update(hand.strokes, with: PerfectReader(lines: lines))
        #expect(p.lines.count <= 1)
        return p.lines.first
    }
    /// C1, C2, C3
    @Test func columnsAreWorkedOut() throws {
        for (rows, source, result) in [(["12", "34"], "12+34=", "46"), (["12", "+34"], "12+34=", "46"), (["50", "-20", "-7"], "50-20-7=", "23"), (["12", "×3"], "12*3=", "36"),
                                       (["1", "2", "3", "4"], "1+2+3+4=", "10"), (["10", "5", "×2"], "(10+5)*2=", "30"), (["1.25", "0.5"], "1.25+0.5=", "1.75")] {
            var good = 0
            for seed in 0..<60 {
                let l = try column(rows, seed: UInt64(seed))
                if let l, answer(l.result) == result, l.result.source == source {
                    good += 1
                    #expect(l.line.answer.endsAtX && abs(l.line.answer.x - 300) < l.line.size, "seed \(seed)")
                } else { #expect(l.map { answer($0.result) == nil } ?? true, "\(rows) became \(l?.result.source ?? ""), seed \(seed)"); print("seed \(seed) column \(rows): \(l?.result.latex ?? "none") \(l.map { "\($0.line.kind)".count } ?? 0)") }
            }
            #expect(good >= 54, "\(rows): \(good) of 60")
        }
        for seed in 0..<40 { #expect(try column(["12", "34"], seed: UInt64(seed), below: "46") == nil, "seed \(seed)") }
    }

    // MARK: Not math

    private static let words = "the cat sat on mat and then we went home to read about how light bends in water milk eggs bread call mom about trip notes from class today plan budget list force mass".split(separator: " ").map(String.init)

    /// N1, N2, N4. The reader reads the words, so this tests what is done with them.
    @Test func wordsAreNotMath() throws {
        var asked = 0, taken = 0, pages = 0
        for seed in 0..<(many / 4) {
            var r = SeededRandom(seed: UInt64(seed) + 50)
            func word() -> [Written] { text(Self.words.randomElement(using: &r)!) }
            var hand = Hand(seed: UInt64(seed)), lines: [[Inked]] = []
            for i in 0..<4 {
                let y = 100 + Double(i) * hand.size * 2.2
                let row: [Written] = switch Int.random(in: 0..<6, using: &r) {
                case 0: text("-") + [.gap(0.5)] + word() + [.gap(0.6)] + word()
                case 1: text("\(i + 1).") + [.gap(0.5)] + word()
                case 2: word() + [.gap(0.3)] + text("=") + [.gap(0.3)] + word()
                case 3: word() + [.gap(0.6)] + text(String(Int.random(in: 1...2030, using: &r)))
                default: word() + [.gap(0.6)] + word() + [.gap(0.6)] + word()
                }
                let o = hand.write(row, x: 60, baseline: y)
                lines.append(o.ink)
                // One line under it, or two.
                for k in 0..<Int.random(in: 0...2, using: &r) { hand.draw((0...10).map { Point(60 + (o.right - 60) * Double($0) / 10, y + hand.size * (0.3 + 0.15 * Double(k))) }) }
            }
            var p = InkPage()
            try p.update(hand.strokes, with: PerfectReader(lines: lines))
            pages += 1; asked += p.reads
            for l in p.lines where !isSilent(l.result) { taken += 1; print("words taken for math: \(l.result.latex ?? ""), seed \(seed)") }
        }
        print("\(pages) pages of words: the reader was asked \(asked) times, \(taken) lines taken for math")
        #expect(taken == 0)
    }

    /// N3
    @Test func drawingsAreNotMath() throws {
        var found = 0, answers = 0
        for seed in 0..<(many / 4) {
            var hand = Hand(seed: UInt64(seed)), r = SeededRandom(seed: UInt64(seed) + 77), lines: [[Inked]] = []
            func n(_ a: Double, _ b: Double) -> Double { .random(in: a...b, using: &r) }
            func line(_ a: Point, _ b: Point) { hand.draw((0...12).map { Point(a.x + (b.x - a.x) * Double($0) / 12, a.y + (b.y - a.y) * Double($0) / 12) }) }
            switch seed % 5 {
            case 0:
                // An arrow with two lines, and one with one.
                let x = n(50, 200), y = n(50, 200), w = n(20, 90), g = n(4, 14)
                line(Point(x, y), Point(x + w, y)); line(Point(x, y + g), Point(x + w, y + g))
                hand.draw([Point(x + w - g, y - g), Point(x + w + g, y + g / 2), Point(x + w - g, y + 2 * g)])
            case 1:
                // A table of numbers.
                let w = hand.size * n(2.2, 3), h = hand.size * n(1.5, 2)
                for i in 0...3 { line(Point(50, 50 + Double(i) * h), Point(50 + 3 * w, 50 + Double(i) * h)); line(Point(50 + Double(i) * w, 50), Point(50 + Double(i) * w, 50 + 3 * h)) }
                for i in 0..<3 { for j in 0..<3 { lines.append(hand.write(text(String(Int(n(1, 99)))), x: 50 + Double(i) * w + hand.size * 0.4, baseline: 50 + Double(j) * h + h * 0.8).ink) } }
            case 2:
                // Boxes with words, joined by lines.
                for i in 0..<3 {
                    let x = 40 + Double(i) * 180, o = hand.write(text(Self.words.randomElement(using: &r)!), x: x, baseline: 140)
                    lines.append(o.ink)
                    hand.draw([Point(x - 10, 100), Point(o.right + 10, 100), Point(o.right + 10, 160), Point(x - 10, 160), Point(x - 10, 100)].flatMap { [$0, $0] })
                    line(Point(o.right + 10, 130), Point(x + 170, 130))
                }
            case 3:
                for _ in 0..<12 { var p = Point(n(40, 400), n(40, 400)); hand.draw((0..<20).map { _ in p = Point(p.x + n(-25, 25), p.y + n(-25, 25)); return p }) }
            default:
                // A graph: two axes, small marks and a curve.
                line(Point(60, 40), Point(60, 300)); line(Point(60, 300), Point(360, 300))
                for i in 1...6 { line(Point(55, 300 - Double(i) * 40), Point(65, 300 - Double(i) * 40)); line(Point(60 + Double(i) * 45, 295), Point(60 + Double(i) * 45, 305)) }
                hand.draw((0...30).map { Point(60 + Double($0) * 9, 300 - Double($0 * $0) * 0.25) })
            }
            var p = InkPage()
            try p.update(hand.strokes, with: PerfectReader(lines: lines))
            found += p.lines.count
            for l in p.lines where !isSilent(l.result) { answers += 1; print("drawing \(seed % 5) taken for math: \(l.result.latex ?? ""), seed \(seed)") }
        }
        print("\(many / 4) drawings: \(found) looked at, \(answers) taken for math")
        #expect(answers == 0)
    }

    // MARK: Changes

    /// Counts what it is asked.
    /// L1, L2
    @Test func changesGiveTheSameAsAFreshPage() throws {
        for seed in 0..<(many / 40) {
            var r = SeededRandom(seed: UInt64(seed)), hand = Hand(seed: UInt64(seed)), lines: [[Inked]] = []
            for i in 0..<5 { lines.append(hand.write(text(["x=\(i)", "x+\(i)=", "\(i)+7=", "9-\(i)=", "the=\(i)"].randomElement(using: &r)!), x: 60, baseline: 80 + Double(i) * hand.size * 2.2).ink) }
            let reader = PerfectReader(lines: lines)
            var p = InkPage(), now: [InkStroke] = []
            for _ in 0..<12 {
                // Some strokes come, some go.
                now = hand.strokes.filter { _ in Int.random(in: 0..<10, using: &r) != 0 }
                try p.update(now, with: reader)
                var fresh = InkPage()
                try fresh.update(now, with: reader)
                #expect(p.lines.map(\.line) == fresh.lines.map(\.line) && p.lines.map { "\($0.result)" } == fresh.lines.map { "\($0.result)" }, "seed \(seed)")
            }
        }
    }
    @Test func onlyTheTouchedLineIsReadAgain() throws {
        var hand = Hand(seed: 5, mess: 0.5), lines: [[Inked]] = []
        for i in 0..<30 { lines.append(hand.write(text("\(i)+12="), x: 60, baseline: 80 + Double(i) * 100).ink) }
        var p = InkPage()
        try p.update(hand.strokes, with: PerfectReader(lines: lines))
        #expect(p.reads == 30 && p.lines.allSatisfy { answer($0.result) != nil })
        // A 3 in front of the tenth.
        lines.append(hand.write(text("3"), x: 60 - hand.size * 0.9, baseline: 80 + 9 * 100).ink)
        try p.update(hand.strokes, with: PerfectReader(lines: lines))
        #expect(p.reads == 31)
        try p.update(hand.strokes, with: PerfectReader(lines: lines))
        #expect(p.reads == 31)
    }

    /// L5
    @Test func oddInkIsHarmless() throws {
        let odd: [[InkPoint]] = [[], [InkPoint(5, 5)], [InkPoint(5, 5), InkPoint(5, 5)], [InkPoint(.nan, 1), InkPoint(2, 2)], [InkPoint(.infinity, 1)], [InkPoint(-1e300, 0), InkPoint(1e300, 0)],
                                 [InkPoint(0, 0), InkPoint(1e6, 0)], [InkPoint(0, 10), InkPoint(1e6, 10)], (0..<5000).map { InkPoint(Double($0 % 7), Double($0 % 11)) }]
        var r = SeededRandom(seed: 1)
        for _ in 0..<300 {
            let s = (0..<Int.random(in: 0...12, using: &r)).map { _ in InkStroke(points: odd.randomElement(using: &r)!) }
            var p = InkPage()
            try p.update(s, with: PerfectReader(lines: []))
            #expect(p.lines.allSatisfy { isSilent($0.result) })
        }
        // The same stroke twice.
        var hand = Hand(seed: 2)
        let ink = hand.write(text("5+5="), x: 60, baseline: 100).ink
        var p = InkPage()
        try p.update(hand.strokes + hand.strokes, with: PerfectReader(lines: [ink]))
        #expect(p.lines.allSatisfy { answer($0.result) == nil || answer($0.result) == "10" })
    }

    /// S1
    @Test func aFullPageIsQuick() throws {
        var hand = Hand(seed: 8, mess: 0.6), lines: [[Inked]] = []
        hand.size = 26
        for i in 0..<30 { lines.append(hand.write(i % 3 == 0 ? text("12+34×5-678=") : text("the cat sat on the mat and read"), x: 40, baseline: 60 + Double(i) * 60).ink) }
        let strokes = hand.strokes, clock = ContinuousClock()
        var times: [Duration] = []
        for _ in 0..<20 { times.append(clock.measure { _ = LineFinder().lines(in: strokes) }) }
        times.sort()
        var p = InkPage()
        try p.update(strokes, with: PerfectReader(lines: lines))
        let again = try clock.measure { try p.update(strokes, with: PerfectReader(lines: lines)) }
        var draw = Duration.zero
        let one = strokes.filter { Set(p.lines[0].line.strokes).contains($0.id) }.map { $0.points.map(\.point) }
        draw = clock.measure { _ = InkImage(one) }
        print("A page of \(strokes.count) strokes: finding lines \(times[10]), slowest \(times[19]); the whole update \(again); drawing one line for the model \(draw)")
        #expect(p.lines.filter { answer($0.result) != nil }.count == 10)
        if isFull { #expect(times[10] < .milliseconds(15) && again < .milliseconds(15)) }
    }
}
