import Foundation

/// Makes a person's own writing a little neater: words sit on one line, stand straight and are more alike in size.
/// It only says how each word moves. The letters stay the ones that were written.
public enum Tidy {
    /// x' = scale * (x cos - y sin) + dx, and so on, around no particular point.
    public struct Move: Equatable, Sendable {
        public var a = 1.0, b = 0.0, dx = 0.0, dy = 0.0
        public func apply(_ p: Point) -> Point { Point(a * p.x - b * p.y + dx, b * p.x + a * p.y + dy) }
        public var isNothing: Bool { abs(a - 1) < 0.004 && abs(b) < 0.004 && abs(dx) < 0.3 && abs(dy) < 0.3 }
    }
    /// Where a word stands: the line under its letters and how tall its small letters are.
    struct Body { var x: Double, right: Double, base: Double, slope: Double, small: Double, isSure: Bool; var middle: Double { (x + right) / 2 } }

    /// `words` are the words of one row, each as its strokes. `rule` is the distance between the lines on the paper and where the first one is.
    public static func moves(_ words: [[[Point]]], strength: Double = 1, rule: (first: Double, step: Double)? = nil) -> [Move] {
        let bodies = words.map(body)
        let sure = bodies.compactMap { $0 }.filter(\.isSure)
        guard !sure.isEmpty else { return words.map { _ in Move() } }
        let small = median(sure.map(\.small)), k = min(max(strength, 0), 1)
        // The row's own line. One word alone says little about its slope, so it only counts from two on.
        let slope = sure.count > 1 ? median(pairs(sure).map { ($1.base - $0.base) / max($1.middle - $0.middle, 1) }) : 0
        let at = median(sure.map { $0.base - slope * $0.middle })
        let calm = min(max(slope, -0.12), 0.12) * (1 - k), center = (sure.map(\.x).min()! + sure.map(\.right).max()!) / 2
        var level = at + slope * center
        if let r = rule, r.step > 0 {
            // Writing that is nearly on a line of the paper goes onto it.
            let line = r.first + ((level - r.first) / r.step).rounded() * r.step
            if abs(line - level) < min(small * 0.6, r.step * 0.3) { level += (line - level) * k }
        }
        return zip(words, bodies).map { word, body in
            guard let body else { return Move() }
            let size = body.isSure ? min(max(pow(small / body.small, 0.8 * k), 0.82), 1.2) : 1
            let turn = body.isSure ? -atan(min(max(body.slope - calm, -0.2), 0.2) * k) : 0
            let to = level + calm * (body.middle - center)
            let shift = body.isSure ? min(max((to - body.base) * k, -small), small) : 0
            // Much smaller and off the line: an index or a power.
            if body.small < small * 0.7, abs(to - body.base) > small * 0.3 { return Move() }
            let a = size * cos(turn), b = size * sin(turn)
            // Turned and sized around the middle of the line it stands on.
            return Move(a: a, b: b, dx: body.middle - (a * body.middle - b * body.base), dy: body.base + shift - (b * body.middle + a * body.base))
        }
    }

    static func body(_ strokes: [[Point]]) -> Body? {
        let all = strokes.joined()
        guard let l = all.map(\.x).min(), let r = all.map(\.x).max(), let t = all.map(\.y).min(), let d = all.map(\.y).max(), d - t > 2, r > l else { return nil }
        let tall = d - t
        var low: [Point] = [], high: [Point] = []
        for s in strokes {
            let y = s.map(\.y), x = s.map(\.x)
            // Dots say nothing.
            guard let a = y.min(), let b = y.max(), max(b - a, x.max()! - x.min()!) > tall * 0.18 else { continue }
            // A nearly level stroke is the cross of a t.
            if b - a < tall * 0.15 { continue }
            turns(s, by: tall * 0.12, &low, &high)
        }
        guard !low.isEmpty, !high.isEmpty else { return nil }
        // Tails of g and y are lower than the line, and there are fewer of them than feet.
        let base = lower(low.map(\.y)), feet = low.filter { abs($0.y - base) < tall * 0.22 }
        let tops = high.map(\.y).filter { base - $0 > tall * 0.15 }.sorted()
        guard feet.count > 0, !tops.isEmpty else { return nil }
        // Most tops are of small letters. Tall ones are above.
        let small = base - tops[min(tops.count - 1, tops.count * 2 / 3)]
        var slope = 0.0
        if feet.count > 2, r - l > small * 2 {
            let all = pairs(feet.sorted { $0.x < $1.x }).filter { $1.x - $0.x > small * 0.8 }.map { ($1.y - $0.y) / ($1.x - $0.x) }
            if !all.isEmpty { slope = median(all) }
        }
        let middle = (l + r) / 2, line = median(feet.map { $0.y - slope * ($0.x - middle) })
        return Body(x: l, right: r, base: line, slope: slope, small: small, isSure: feet.count > 1 && tops.count > 1 && small > 3)
    }

    /// The lowest and highest places of a stroke, without small shakes.
    private static func turns(_ s: [Point], by least: Double, _ low: inout [Point], _ high: inout [Point]) {
        guard var top = s.first else { return }
        var bottom = top, way = 0
        for p in s.dropFirst() {
            if p.y > bottom.y { bottom = p }
            if p.y < top.y { top = p }
            if way >= 0, bottom.y - p.y > least { if way > 0 || bottom.y - s[0].y > least { low.append(bottom) }; top = p; way = -1 }
            else if way <= 0, p.y - top.y > least { high.append(top); bottom = p; way = 1 }
        }
        if way > 0 { low.append(bottom) } else if way < 0 { high.append(top) }
    }
    /// The middle of the feet, leaning to the upper half because tails hang below.
    private static func lower(_ y: [Double]) -> Double { let s = y.sorted(); return s[(s.count - 1) * 2 / 5] }
    private static func median(_ v: [Double]) -> Double { let s = v.sorted(); return s.isEmpty ? 0 : s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2 }
    private static func pairs<T>(_ v: [T]) -> [(T, T)] { v.indices.flatMap { i in v.indices.dropFirst(i + 1).map { (v[i], v[$0]) } } }

    /// Takes the small shakes out of a stroke. Both ends and sharp corners stay.
    public static func smooth(_ p: [Point], amount: Double = 0.5) -> [Point] {
        guard p.count > 4 else { return p }
        var out = p
        for i in 1..<(p.count - 1) {
            let a = p[max(i - 2, 0)], b = p[i - 1], c = p[i], d = p[i + 1], e = p[min(i + 2, p.count - 1)]
            let ux = c.x - a.x, uy = c.y - a.y, vx = e.x - c.x, vy = e.y - c.y, u = (ux * ux + uy * uy).squareRoot(), v = (vx * vx + vy * vy).squareRoot()
            guard u > 0, v > 0, (ux * vx + uy * vy) / (u * v) > 0.3 else { continue }
            let mx = (a.x + 4 * b.x + 6 * c.x + 4 * d.x + e.x) / 16, my = (a.y + 4 * b.y + 6 * c.y + 4 * d.y + e.y) / 16
            out[i] = Point(c.x + (mx - c.x) * amount, c.y + (my - c.y) * amount)
        }
        return out
    }
}
