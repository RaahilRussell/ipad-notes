import Foundation
@testable import NotesCore

/// A made-up person who writes math, to test where lines begin and end. It is not a stand-in for real handwriting.
/// Shapes are lines, curves and arcs with y pointing up, a digit 1 high, and the baseline at 0.
/// M x y starts a stroke, L x y is a line, Q cx cy x y a curve, A cx cy rx ry from to an arc in degrees.
enum HandShapes {
    /// Used while building.
    static let a: [Character: [String]] = [
        "0": ["M .3 1 A .3 .5 .28 .5 90 450", "M .28 1 A .28 .5 .22 .5 95 470"],
        "1": ["M .1 1 L .1 0", "M 0 .78 L .2 1 L .2 0", "M 0 .75 L .2 1 L .2 0 M 0 0 L .42 0"],
        "2": ["M .03 .75 Q .08 1 .3 1 Q .58 .98 .55 .7 Q .5 .45 .02 0 L .6 0", "M .05 .8 A .28 .74 .24 .26 160 -40 Q .2 .1 .02 .02 Q .05 .22 .25 .1 Q .4 0 .6 .06"],
        "3": ["M .04 .88 A .25 .75 .23 .25 140 -80 A .26 .26 .29 .26 80 -140", "M .02 1 L .5 1 L .24 .6 A .25 .3 .28 .3 85 -140"],
        "4": ["M .12 1 L .03 .42 L .62 .42 M .46 .8 L .44 0", "M .42 0 L .42 1 L 0 .35 L .64 .35", "M .4 1 L 0 .38 L .62 .36 M .42 1 L .42 0"],
        "5": ["M .52 1 L .1 1 L .06 .57 A .27 .31 .28 .31 130 -140", "M .1 .98 L .07 .55 Q .3 .7 .5 .5 Q .65 .2 .35 .02 Q .15 -.04 .02 .1 M .1 .98 L .55 1"],
        "6": ["M .42 1 Q .02 .7 .04 .28 A .28 .27 .24 .27 180 510"],
        "7": ["M 0 1 L .55 1 L .2 0", "M 0 1 L .55 1 L .2 0 M .12 .5 L .5 .52"],
        "8": ["M .46 .86 Q .3 1.08 .12 .88 Q .02 .68 .3 .52 Q .62 .35 .5 .1 Q .28 -.1 .06 .12 Q 0 .35 .28 .52 Q .52 .68 .46 .88"],
        "9": ["M .5 .82 A .27 .74 .24 .26 20 370 L .46 0"],
        "+": ["M 0 .5 L .55 .5 M .27 .78 L .27 .22", "M .25 .75 L .25 .2 M 0 .48 L .5 .48"],
        "-": ["M 0 .48 L .45 .48", "M 0 .5 L .6 .5"],
        "×": ["M 0 .72 L .45 .25 M .45 .72 L 0 .25"],
        "÷": ["M 0 .5 L .55 .5 M .27 .75 L .28 .74 M .27 .25 L .28 .24"],
        "/": ["M .45 1.05 L 0 -.08"],
        "=": ["M 0 .6 L .55 .6 M 0 .38 L .55 .38", "M 0 .62 L .5 .63 M .03 .4 L .52 .4", "M 0 .64 L .55 .64 L .02 .36 L .56 .37"],
        "(": ["M .25 1.1 Q -.12 .5 .25 -.12"],
        ")": ["M 0 1.1 Q .37 .5 0 -.12"],
        "%": ["M .15 1 A .14 .82 .13 .17 90 450 M .62 1 L .08 0 M .56 .36 A .56 .18 .13 .17 90 450"],
        "!": ["M .05 1 L .05 .3 M .05 .03 L .06 .01"],
        "π": ["M 0 .55 Q .3 .66 .62 .6 M .18 .58 L .12 0 M .42 .6 L .42 .1 Q .46 -.02 .58 .04"],
        ".": ["M 0 .03 L .02 .01"], "·": ["M 0 .5 L .02 .49"], ",": ["M .06 .08 Q .07 -.05 0 -.17"],
        "a": ["M .42 .52 Q .2 .7 .05 .4 Q 0 .1 .15 .01 Q .35 0 .44 .52 L .44 .12 Q .46 0 .56 .04"],
        "b": ["M .03 1 L .03 .05 Q .4 -.1 .42 .3 Q .38 .62 .05 .42"], "c": ["M .42 .5 A .24 .3 .23 .3 45 315"],
        "d": ["M .4 .45 Q .1 .7 .03 .28 Q .1 -.1 .4 .2 M .42 1 L .43 0"], "e": ["M .04 .32 L .42 .34 Q .4 .62 .22 .6 Q .02 .55 .03 .28 Q .08 -.05 .42 .08"],
        "f": ["M .42 .92 Q .2 1.1 .18 .8 L .17 0 M 0 .55 L .36 .55"], "g": ["M .42 .5 A .22 .33 .2 .26 40 360 L .42 -.1 Q .35 -.45 .04 -.28"],
        "h": ["M .03 1 L .04 0 L .05 .35 Q .3 .75 .4 .35 L .4 0"], "i": ["M .04 .6 L .04 0 M .04 .82 L .05 .8"],
        "k": ["M .03 1 L .03 0 M .36 .58 L .04 .28 L .38 0"], "l": ["M .05 1 L .05 0"],
        "m": ["M .03 .6 L .04 0 L .05 .35 Q .2 .75 .3 .4 L .3 0 L .32 .35 Q .5 .75 .58 .4 L .6 0"], "n": ["M .03 .6 L .04 0 L .05 .35 Q .28 .78 .38 .4 L .4 0"],
        "o": ["M .22 .6 A .22 .3 .22 .3 90 450"], "p": ["M .04 .6 L .04 -.38 M .04 .35 A .23 .3 .2 .28 170 -170"],
        "r": ["M .03 .6 L .04 0 L .05 .3 Q .14 .6 .36 .55"], "s": ["M .36 .52 Q .2 .7 .05 .48 Q .08 .32 .22 .3 Q .42 .22 .34 .06 Q .18 -.08 .01 .1"],
        "t": ["M .17 .88 L .17 .12 Q .2 -.02 .36 .06 M 0 .58 L .36 .58"], "u": ["M .03 .6 Q .02 0 .2 0 Q .38 .02 .4 .6 L .42 0"],
        "x": ["M 0 .58 L .42 0 M .42 .58 L 0 0"], "y": ["M .02 .6 L .22 .12 M .42 .6 Q .25 .05 .05 -.35"], "z": ["M .02 .58 L .4 .58 L 0 .01 L .43 .01"],
        "v": ["M 0 .6 L .2 0 L .4 .6"], "w": ["M 0 .6 L .15 0 L .3 .5 L .45 0 L .6 .6"], "q": ["M .42 .5 A .22 .33 .2 .26 40 360 L .42 -.4"], "j": ["M .2 .6 L .2 -.2 Q .15 -.4 0 -.3 M .2 .82 L .21 .8"],
    ]
    /// Other ways to write. Run only after building was done.
    static let b: [Character: [String]] = a.merging([
        "0": ["M .4 .95 A .25 .5 .25 .5 60 -300"], "1": ["M .18 1.02 L .08 0", "M .05 .62 L .28 1 L .24 0"],
        "2": ["M .05 .88 Q .3 1.12 .5 .85 Q .55 .55 .3 .3 L .02 .02 L .52 -.02"], "3": ["M .08 .95 Q .5 1.05 .42 .75 Q .35 .55 .15 .52 Q .52 .48 .48 .2 Q .4 -.05 .05 .02"],
        "4": ["M .2 1 Q .1 .7 .02 .45 Q .3 .4 .58 .45 M .42 .72 Q .4 .3 .36 -.05", "M .06 1 L .04 .55 L .42 .52 L .48 1 L .42 0"],
        "5": ["M .15 1 Q .1 .8 .1 .6 Q .45 .65 .48 .35 Q .48 .02 .05 0 M .14 .98 Q .3 .95 .5 1.02"], "6": ["M .22 1 Q .02 .5 .1 .15 Q .2 -.05 .42 .08 Q .55 .3 .38 .45 Q .2 .5 .08 .25"],
        "7": ["M .05 .8 L .05 .98 Q .3 .95 .55 1 Q .28 .5 .25 -.03", "M 0 .95 L .5 1 L .28 0 M .1 .45 L .46 .55"], "9": ["M .45 .88 Q .25 1.05 .08 .85 Q .02 .6 .2 .52 Q .4 .55 .48 .85 Q .5 .4 .35 -.02"],
        "+": ["M .02 .45 L .5 .52 M .28 .85 L .24 .12"], "-": ["M 0 .46 L .4 .5", "M 0 .5 Q .25 .54 .5 .48"], "×": ["M .02 .68 L .42 .28 M .38 .74 L .03 .22"],
        "=": ["M .02 .6 L .5 .64 M 0 .36 L .52 .4", "M 0 .63 Q .25 .66 .48 .62 M .05 .42 L .55 .4", "M 0 .7 L .4 .68 M .02 .3 L .44 .32"],
        "(": ["M .3 1.05 Q -.02 .8 .02 .45 Q .05 .05 .28 -.1"], ")": ["M .02 1.08 Q .3 .8 .28 .45 Q .22 .05 -.02 -.1"], "/": ["M .38 1.02 Q .2 .5 0 -.05"],
        ".": ["M 0 .04 Q .02 .05 .02 .02"], "·": ["M 0 .47 Q .02 .5 .03 .47"], "x": ["M 0 .55 Q .12 .65 .22 .3 Q .3 -.05 .46 .06 M .44 .58 Q .3 .5 .22 .3 Q .12 0 0 .02"],
    ]) { $1 }

    static func strokes(_ path: String) -> [[Point]] {
        var out: [[Point]] = [], words = path.split(separator: " ")[...]
        func n() -> Double { Double(words.removeFirst())! }
        func add(_ steps: Int, _ at: (Double) -> Point) { for i in 1...steps { out[out.count - 1].append(at(Double(i) / Double(steps))) } }
        while let command = words.popFirst() {
            if command == "M" { out.append([Point(n(), n())]); continue }
            let from = out[out.count - 1].last!
            switch command {
            case "L":
                let to = Point(n(), n())
                add(8) { Point(from.x + $0 * (to.x - from.x), from.y + $0 * (to.y - from.y)) }
            case "Q":
                let c = Point(n(), n()), to = Point(n(), n())
                add(10) { t in
                    let u = 1 - t
                    return Point(u * u * from.x + 2 * u * t * c.x + t * t * to.x, u * u * from.y + 2 * u * t * c.y + t * t * to.y)
                }
            default:
                let x = n(), y = n(), rx = n(), ry = n(), a = n() * .pi / 180, b = n() * .pi / 180
                add(24) { Point(x + rx * cos(a + (b - a) * $0), y + ry * sin(a + (b - a) * $0)) }
            }
        }
        return out
    }
}

/// What to write.
indirect enum Written: Sendable {
    case text(String), gap(Double), raised([Written]), low([Written]), over([Written], [Written]), root([Written])
}
/// The same with its strokes.
indirect enum Inked: Sendable {
    case symbol(Character, Set<StrokeID>), raised([Inked]), low([Inked]), over(StrokeID, [Inked], [Inked]), root(StrokeID, [Inked])

    /// What a perfect reader would say if it saw only some of the strokes. Part of a symbol is read as "?".
    func latex(_ seen: Set<StrokeID>) -> [String] {
        func row(_ r: [Inked]) -> [String] { r.flatMap { $0.latex(seen) } }
        func group(_ r: [Inked]) -> [String] { let g = row(r); return g.isEmpty ? [] : ["{"] + g + ["}"] }
        switch self {
        case .symbol(let c, let ids):
            if ids.isDisjoint(with: seen) { return [] }
            return ids.isSubset(of: seen) ? [["×": "\\times", "÷": "\\div", "·": "\\cdot", "π": "\\pi", "%": "\\%"][c] ?? String(c)] : ["?"]
        case .raised(let r): let g = group(r); return g.isEmpty ? [] : ["^"] + g
        case .low(let r): let g = group(r); return g.isEmpty ? [] : ["_"] + g
        case .over(let bar, let a, let b): return seen.contains(bar) ? ["\\frac"] + group(a) + group(b) : row(a) + row(b)
        case .root(let sign, let r): return (seen.contains(sign) ? ["\\sqrt"] : []) + group(r)
        }
    }
    var strokes: Set<StrokeID> {
        switch self {
        case .symbol(_, let ids): ids
        case .raised(let r), .low(let r): Set(r.flatMap(\.strokes))
        case .over(let bar, let a, let b): Set((a + b).flatMap(\.strokes) + [bar])
        case .root(let sign, let r): Set(r.flatMap(\.strokes) + [sign])
        }
    }
}

/// One person's hand: the same slant, size and shakiness throughout.
struct Hand {
    var random: SeededRandom
    var shapes = HandShapes.a, size = 30.0, slant = 0.0, wide = 1.0, wobble = 0.0, space = 0.16, slope = 0.0, mess = 1.0
    var strokes: [InkStroke] = []
    private var time = 0.0, chosen: [Character: Int] = [:]

    init(seed: UInt64, shapes: [Character: [String]] = HandShapes.a, mess: Double = 1) {
        random = SeededRandom(seed: seed)
        self.shapes = shapes
        self.mess = mess
        size = .random(in: 16...46, using: &random)
        slant = mess * (some(0.25) + 0.05)
        wide = 1 + mess * some(0.2)
        wobble = mess * .random(in: 0.005...0.035, using: &random)
        space = .random(in: 0.1...0.28, using: &random)
        slope = mess * some(0.035)
    }
    /// Anything from -most to most, more often near 0.
    mutating func some(_ most: Double) -> Double { most * (.random(in: -1...1, using: &random) + .random(in: -1...1, using: &random)) / 2 }
    mutating func chance(_ p: Double) -> Bool { .random(in: 0..<1, using: &random) < p }

    @discardableResult
    mutating func draw(_ p: [Point]) -> StrokeID {
        let id = StrokeID(), back = p.count > 3 && chance(0.08 * mess)
        strokes.append(InkStroke(id: id, points: (back ? p.reversed() : p).map { time += 1 / 120; return InkPoint($0.x + some(0.01) * size, $0.y + some(0.01) * size, time: time) }))
        time += 0.1
        return id
    }

    private mutating func symbol(_ c: Character, x: Double, baseline: Double, scale: Double) -> (Inked, right: Double) {
        guard let ways = shapes[c] else { fatalError("no shape for \(c)") }
        let way = chosen[c] ?? Int.random(in: 0..<ways.count, using: &random)
        chosen[c] = way
        let turn = mess * some(0.09), sx = scale * wide * (1 + mess * some(0.14)), sy = scale * (1 + mess * some(0.14)), lift = mess * some(0.08) * scale
        let phase = (0..<2).map { _ in Double.random(in: 0...6.28, using: &random) }
        var parts = HandShapes.strokes(ways[way])
        for i in parts.indices {
            let dx = parts.count > 1 ? mess * some(0.05) : 0, dy = parts.count > 1 ? mess * some(0.04) : 0
            parts[i] = parts[i].map { p in
                let x = p.x + dx + wobble * sin(p.y * 5 + phase[0]), y = p.y + dy + wobble * sin(p.x * 6 + phase[1])
                return Point(((x + slant * y) * cos(turn) - (y - 0.5) * sin(turn)) * sx, ((x - 0.25) * sin(turn) + y * cos(turn)) * sy + lift)
            }
        }
        let left = parts.joined().map(\.x).min()!, right = parts.joined().map(\.x).max()!
        if chance(0.15 * mess) { parts.shuffle(using: &random) }
        let ids = parts.map { part in draw(part.map { Point(x + $0.x - left, baseline - $0.y + slope * x) }) }
        return (.symbol(c, Set(ids)), x + right - left)
    }

    /// Writes a row from x. Gives what it wrote, its right end, and how far it goes above and below the baseline.
    @discardableResult
    mutating func write(_ row: [Written], x: Double, baseline: Double, scale: Double? = nil) -> (ink: [Inked], right: Double, up: Double, down: Double) {
        let scale = scale ?? size
        var x = x, up = scale, down = scale * 0.1, ink: [Inked] = []
        func shift(_ range: Range<Int>, _ dx: Double, _ dy: Double) {
            for i in range { strokes[i].points = strokes[i].points.map { InkPoint($0.x + dx, $0.y + dy, time: $0.time) } }
        }
        for part in row {
            switch part {
            case .gap(let g): x += g * scale
            case .text(let s):
                for c in s {
                    if c == " " { x += scale * 0.5; continue }
                    let isLoose = "+-×÷=·".contains(c)
                    if isLoose { x += scale * .random(in: 0.05...0.4, using: &random) }
                    let r = symbol(c, x: x, baseline: baseline, scale: scale)
                    ink.append(r.0)
                    x = r.right + scale * space * .random(in: 0.7...1.4, using: &random)
                    if isLoose { x += scale * .random(in: 0.05...0.4, using: &random) }
                    if "gpqyj,()/".contains(c) { down = max(down, scale * 0.4) }
                }
            case .raised(let inner):
                let high = scale * .random(in: 0.6...0.8, using: &random)
                let r = write(inner, x: x - scale * 0.03, baseline: baseline - high, scale: scale * .random(in: 0.5...0.68, using: &random))
                ink.append(.raised(r.ink)); x = r.right; up = max(up, high + r.up)
            case .low(let inner):
                let r = write(inner, x: x - scale * 0.03, baseline: baseline + scale * 0.25, scale: scale * 0.5)
                ink.append(.low(r.ink)); x = r.right; down = max(down, scale * 0.35)
            case .over(let a, let b):
                let small = scale * .random(in: 0.72...0.95, using: &random), axis = baseline - scale * 0.48, start = x + scale * 0.25
                let one = strokes.count, top = write(a, x: start, baseline: axis, scale: small)
                let two = strokes.count, low = write(b, x: start, baseline: axis, scale: small)
                let three = strokes.count, right = max(top.right, low.right), above = small * .random(in: 0.08...0.22, using: &random), below = small * .random(in: 0.1...0.22, using: &random)
                shift(one..<two, (right - top.right) / 2, -top.down - above)
                shift(two..<three, (right - low.right) / 2, low.up + below)
                let bar = draw([Point(x + scale * 0.1, axis + slope * x), Point((x + right) / 2, axis + slope * (x + right) / 2), Point(right + small * 0.1, axis + slope * right)])
                ink.append(.over(bar, top.ink, low.ink))
                up = max(up, scale * 0.48 + top.up + top.down + above); down = max(down, low.up + low.down + below - scale * 0.48)
                x = right + scale * 0.28
            case .root(let inner):
                let hook = scale * 0.42, r = write(inner, x: x + hook + scale * 0.15, baseline: baseline)
                let top = baseline - r.up - scale * 0.18, low = baseline + r.down * 0.8, y = slope * x
                let sign = [Point(x, baseline - scale * 0.42 + y), Point(x + hook * 0.3, baseline - scale * 0.5 + y), Point(x + hook * 0.55, low + y), Point(x + hook, top + y), Point(r.right + scale * 0.05, top + slope * r.right)]
                var path = [sign[0]]
                for (a, b) in zip(sign, sign.dropFirst()) {
                    for k in 1...10 { let t = Double(k) / 10; path.append(Point(a.x + t * (b.x - a.x), a.y + t * (b.y - a.y))) }
                }
                let id = draw(path)
                ink.append(.root(id, r.ink)); up = max(up, r.up + scale * 0.2); x = r.right + scale * 0.22
            }
        }
        return (ink, x, up, down)
    }
}

/// Reads made-up ink without a mistake, given whatever strokes it is handed. What it says is wrong only if the strokes are.
struct PerfectReader: InkReader {
    var lines: [[Inked]]
    /// How sure it is of each token.
    var confidence = 0.9
    func latex(_ strokes: [InkStroke]) -> [String] {
        let seen = Set(strokes.map(\.id))
        let known = lines.reduce(into: Set<StrokeID>()) { $0.formUnion($1.flatMap(\.strokes)) }
        return lines.flatMap { $0.flatMap { $0.latex(seen) } } + (seen.isSubset(of: known) ? [] : ["?"])
    }
    func read(_ strokes: [InkStroke]) -> [InkReading] {
        let t = latex(strokes).map { InkToken($0, confidence) }
        return [InkReading(t, score: Double(t.count + 1) * log(confidence))]
    }
}
