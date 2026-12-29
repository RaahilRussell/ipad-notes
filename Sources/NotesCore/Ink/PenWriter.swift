#if canImport(Accelerate)
import Accelerate
import Foundation

/// Writes a word as pen strokes, in the manner of some writing it is shown first.
///
/// The network is the one from "Generating Sequences With Recurrent Neural Networks" by Alex Graves, as trained by
/// X-rayLaser/pytorch-handwriting-synthesis-toolkit (MIT). This only runs it. See App/Notes/PenWriter/README.md.
public final class PenWriter: Sendable {
    public static let letters = Array(" !\"#%'()+,-./0123456789:;?ABCDEFGHIJKLMNOPQRSTUVWXYZ[abcdefghijklmnopqrstuvwxyz")
    /// The average and spread of a step of the pen in the training writing.
    static let mean = (x: 8.217162132263184, y: 0.1212363988161087), spread = (x: 42.34926223754883, y: 37.07347869873047)
    private static let alphabet = letters.count + 1, hidden = 400, looks = 10, blends = 20

    private struct Memory: Sendable { var ci, bi, cf, bf, bc, co, bo, w: [Float] }
    private struct Layer: Sendable { var w, b: [Float] }
    private let one, two, three: Memory
    private let alpha, beta, step, pi, mu, sd, ro, end: Layer

    /// The numbers of the model, one table after another, as `tools/convert-writer.py` leaves them.
    public init?(_ data: Data) {
        let h = Self.hidden, a = Self.alphabet
        var at = 0, isWhole = true
        func take(_ n: Int) -> [Float] {
            guard isWhole, at + n * 4 <= data.count else { isWhole = false; return [] }
            defer { at += n * 4 }
            return data.withUnsafeBytes { d in (0..<n).map { Float(bitPattern: UInt32(littleEndian: d.loadUnaligned(fromByteOffset: at + $0 * 4, as: UInt32.self))) } }
        }
        func memory(_ input: Int) -> Memory { Memory(ci: take(h), bi: take(h), cf: take(h), bf: take(h), bc: take(h), co: take(h), bo: take(h), w: take((input + h) * h * 4)) }
        func layer(_ input: Int, _ output: Int) -> Layer { Layer(w: take(input * output), b: take(output)) }
        one = memory(3 + a)
        alpha = layer(h, Self.looks); beta = layer(h, Self.looks); step = layer(h, Self.looks)
        two = memory(3 + h + a); three = memory(3 + h + a)
        pi = layer(h * 3, Self.blends); mu = layer(h * 3, Self.blends * 2); sd = layer(h * 3, Self.blends * 2); ro = layer(h * 3, Self.blends); end = layer(h * 3, 1)
        guard isWhole, at == data.count else { return nil }
    }

    public static func canWrite(_ s: String) -> Bool { !s.isEmpty && s.allSatisfy(letters.contains) }

    /// A move of the pen, and if it is lifted after it.
    struct Move { var x, y: Float, lifts: Bool }

    private struct State { var h, c: [Float]; init() { h = .init(repeating: 0, count: hidden); c = h } }
    private static func sigmoid(_ x: Float) -> Float { 1 / (1 + exp(-x)) }

    private func run(_ m: Memory, _ input: [Float], _ s: inout State) {
        let n = Self.hidden, x = input + s.h
        var z = [Float](repeating: 0, count: n * 4)
        vDSP_mmul(x, 1, m.w, 1, &z, 1, 1, vDSP_Length(n * 4), vDSP_Length(x.count))
        for j in 0..<n {
            let i = Self.sigmoid(z[j] + s.c[j] * m.ci[j] + m.bi[j]), f = Self.sigmoid(z[n + j] + s.c[j] * m.cf[j] + m.bf[j])
            s.c[j] = f * s.c[j] + i * tanh(z[2 * n + j] + m.bc[j])
            s.h[j] = Self.sigmoid(z[3 * n + j] + s.c[j] * m.co[j] + m.bo[j]) * tanh(s.c[j])
        }
    }
    /// The weights of a layer lie row by row, one row for each output.
    private func run(_ l: Layer, _ x: [Float]) -> [Float] {
        var out = [Float](repeating: 0, count: l.b.count)
        vDSP_mmul(l.w, 1, x, 1, &out, 1, vDSP_Length(l.b.count), 1, vDSP_Length(x.count))
        return zip(out, l.b).map { $0 + $1 }
    }

    /// Writes `text` after `sample`, which is what `shown` says. A higher `neatness` strays less from the most likely path.
    /// Nil if it lost its way, or was cancelled.
    func moves(_ text: String, after shown: String = "", _ sample: [Move] = [], neatness: Float, seed: UInt64) -> [Move]? {
        var random = SplitMix(state: seed)
        func uniform() -> Float { Float.random(in: 1e-7..<1, using: &random) }
        // It goes on to a space after the text, and that is how it knows that it is done.
        let all = Array((shown.isEmpty ? "" : shown + " ") + text + "  "), first = shown.isEmpty ? 0 : shown.count + 1
        let codes = all.map { (Self.letters.firstIndex(of: $0) ?? -1) + 1 }
        var s1 = State(), s2 = State(), s3 = State(), window = [Float](repeating: 0, count: Self.alphabet), k = [Float](repeating: 0, count: Self.looks)
        var move = Move(x: 0, y: 0, lifts: false), out: [Move] = [], began = 0, since = 0
        for t in 0..<(sample.count + 60 * (text.count + 2)) {
            if Task.isCancelled { return nil }
            let pen = [move.x, move.y, move.lifts ? 1 : 0]
            run(one, pen + window, &s1)
            let a = run(alpha, s1.h).map(exp), b = run(beta, s1.h).map(exp)
            for (i, d) in run(step, s1.h).enumerated() { k[i] += exp(d) }
            let look = codes.indices.map { u in (0..<Self.looks).reduce(Float(0)) { $0 + a[$1] * exp(-b[$1] * (k[$1] - Float(u)) * (k[$1] - Float(u))) } }
            window = .init(repeating: 0, count: Self.alphabet)
            for (u, c) in codes.enumerated() { window[c] += look[u] }
            run(two, pen + s1.h + window, &s2)
            run(three, pen + s2.h + window, &s3)
            if t < sample.count { move = sample[t]; continue }

            let h = s1.h + s2.h + s3.h, weights = run(pi, h).map { $0 * (1 + neatness) }, top = weights.max()!
            let odds = weights.map { exp($0 - top) }
            var pick = uniform() * odds.reduce(0, +), n = 0
            while n < odds.count - 1, pick > odds[n] { pick -= odds[n]; n += 1 }
            let m = run(mu, h), d = run(sd, h).map { exp($0 - neatness) }, r = tanh(run(ro, h)[n])
            let u = (-2 * log(uniform())).squareRoot(), angle = 2 * Float.pi * uniform(), g1 = u * cos(angle), g2 = u * sin(angle)
            move = Move(x: m[n] + d[n] * g1, y: m[n + Self.blends] + d[n + Self.blends] * (r * g1 + max(0, 1 - r * r).squareRoot() * g2), lifts: Self.sigmoid(run(end, h)[0]) > 0.5)
            guard move.x.isFinite, move.y.isFinite else { return nil }
            // It can look past the end, where there is nothing.
            let far = zip(k, a).max { $0.1 < $1.1 }!.0, now = look.max()! < 0.02 && far > Float(codes.count - 2) ? codes.count - 1 : look.indices.max { look[$0] < look[$1] }!
            // Sometimes it creeps on without ever lifting the pen.
            since = move.lifts ? 0 : since + 1
            if since > 90 { return nil }
            // Still finishing the word before.
            if now < first, out.isEmpty { continue }
            // Before the first strokes it looks everywhere at once.
            let isDone = now >= codes.count - 2 && out.count > text.count * 4
            if isDone, out.last?.lifts == true { return out }
            if out.isEmpty || out.last!.lifts { began = isDone ? now : 0 }
            if isDone, move.lifts || look[codes.count - 1] > 0.8 {
                move.lifts = true
                // A dot after the word is not part of it.
                return began >= codes.count - 2 ? out : out + [move]
            }
            out.append(move)
        }
        return nil
    }

    private struct SplitMix: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
}
#endif

#if canImport(Accelerate)
extension PenWriter {
    /// How tall a small letter is in the training writing, and how far apart its points are.
    static let small = 170.0, stride = 30.0

    /// Points on the page as moves of the pen. `scale` makes them as large as the training writing.
    static func moves(_ strokes: [[Point]], scale: Double) -> [Move] {
        var out: [Move] = [], last: Point?
        for s in strokes {
            var path: [Point] = []
            for p in s { if path.isEmpty || path.last!.distance(to: p) * scale >= stride { path.append(p) } }
            if let end = s.last, path.last != end { path.append(end) }
            for (i, p) in path.enumerated() {
                let from = last ?? p
                out.append(Move(x: Float(((p.x - from.x) * scale - mean.x) / spread.x), y: Float(((p.y - from.y) * scale - mean.y) / spread.y), lifts: i == path.count - 1))
                last = p
            }
        }
        return out
    }
    static func strokes(_ moves: [Move]) -> [[Point]] {
        var at = Point(0, 0), out: [[Point]] = [[]]
        for m in moves {
            at = Point(at.x + Double(m.x) * spread.x + mean.x, at.y + Double(m.y) * spread.y + mean.y)
            out[out.count - 1].append(at)
            if m.lifts { out.append([]) }
        }
        return out.filter { !$0.isEmpty }
    }

    /// A word as strokes, in the model's own size. `like` is some writing by the same person, in the order it was written.
    public func write(_ word: String, like sample: (text: String, strokes: [[Point]])? = nil, neatness: Float, seed: UInt64) -> [[Point]]? {
        guard Self.canWrite(word) else { return nil }
        var shown = "", before: [Move] = []
        if let sample, Self.canWrite(sample.text), let box = Rect(around: sample.strokes.flatMap { $0 }), box.height > 0 {
            shown = sample.text
            before = Self.moves(sample.strokes, scale: Self.small / WordFit.size(of: sample.text, in: box).small)
        }
        for n in 0..<8 where !Task.isCancelled {
            guard let made = moves(word, after: shown, before, neatness: neatness, seed: seed &+ UInt64(n) &* 7919) else { continue }
            let strokes = Self.strokes(made)
            if !strokes.isEmpty { return strokes }
        }
        return nil
    }
}
#endif
