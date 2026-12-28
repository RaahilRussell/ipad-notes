import Foundation

extension GraphEquation {
    /// The curve as lines to draw, left to right. Each part is one unbroken line; a part with one point is a dot.
    /// More points are used where it bends. Heights far outside the view are cut off.
    public func curve(in v: GraphViewport, area: Rect) -> [[Point]] {
        guard !isSurface, v.isUsable, area.width > 0, area.height > 0 else { return [] }
        var pen = GraphPen(equation: self, view: v, area: area)
        return pen.draw()
    }

    /// The lowest and highest heights of a surface. Nil if it has none here.
    public func heights(in v: GraphViewport) -> ClosedRange<Double>? {
        guard isSurface, v.isUsable else { return nil }
        // An odd number, so that a grid line does not run along an asymptote at 0.
        let n = 45
        return GraphHeights.range((0...n).flatMap { i in
            (0...n).compactMap { j in value(v.left + v.width * Double(i) / Double(n), v.bottom + v.height * Double(j) / Double(n)) }
        })
    }
}

private struct GraphPen {
    let equation: GraphEquation, view: GraphViewport
    /// One page point, in graph units.
    let dx: Double, dy: Double
    /// Heights beyond these are not drawn.
    let low: Double, high: Double
    private var parts: [[Point]] = [], part: [Point] = [], looks = 0

    struct Spot { var x: Double, y: Double?, side: UInt64 = 0 }

    init(equation: GraphEquation, view v: GraphViewport, area: Rect) {
        self.equation = equation
        view = v
        dx = v.width / area.width
        dy = v.height / area.height
        low = v.bottom - v.height
        high = v.top + v.height
    }

    mutating func draw() -> [[Point]] {
        // Steps of a round number, so the points stay put while the graph is moved, and whole numbers are hit.
        let ticks = GraphTicks(from: view.left, to: view.right, about: 8)
        guard ticks.step > 0 else { return [] }
        var split = 1.0
        while ticks.step / split > 2 * dx { split *= 2 }
        let step = ticks.step / split, first = Int((view.left / step).rounded(.down)), last = Int((view.right / step).rounded(.up))
        var a = look(Double(first) * step)
        if a.y != nil { put(a) }
        for i in (first + 1)...max(last, first + 1) {
            let b = look(Double(i) * step)
            walk(a, b, 0)
            a = b
        }
        cut()
        return parts.flatMap(clipped)
    }

    private mutating func look(_ x: Double) -> Spot {
        looks += 1
        guard let s = equation.sample(x) else { return Spot(x: x, y: nil) }
        // Where rounding is bigger than half a dot, the shape would be made up.
        if s.doubt > dy / 2, s.value - s.doubt < high, s.value + s.doubt > low { return Spot(x: x, y: nil) }
        return Spot(x: x, y: s.value, side: s.side)
    }
    private mutating func put(_ s: Spot) {
        guard let y = s.y else { return }
        let p = Point(s.x, y)
        if part.last != p { part.append(p) }
    }
    private mutating func cut() {
        if !part.isEmpty { parts.append(part) }
        part = []
    }

    /// Draws from `a`, which is already there, to `b`.
    private mutating func walk(_ a: Spot, _ b: Spot, _ depth: Int) {
        let isLast = depth >= 7 || looks > 60_000
        switch (a.y, b.y) {
        case (nil, nil):
            guard depth < 3, let q = inside(a, b).first(where: { $0.y != nil }) else { return }
            walk(a, q, depth + 1)
            walk(q, b, depth + 1)
        case (_?, nil):
            // Goes right up to the edge.
            let edge = border(a, b).0
            walk(a, edge, depth + 1)
            cut()
        case (nil, _?):
            let edge = border(b, a).0
            put(edge)
            walk(edge, b, depth + 1)
        case (let ya?, let yb?):
            guard a.x < b.x else { return }
            if a.side != b.side {
                // A sign or a branch changed in between. Find where, and see whether the curve really jumps there.
                guard !isLast else { cut(); put(b); return }
                let (lo, hi, gap) = change(a, b)
                if let gap {
                    walk(a, gap, depth + 1)
                    walk(gap, b, depth + 1)
                    return
                }
                walk(a, lo, depth + 1)
                if isJump(lo, hi) { cut() }
                put(hi)
                walk(hi, b, depth + 1)
                return
            }
            let q = inside(a, b)
            if !isLast, let odd = q.first(where: { $0.y == nil || $0.side != a.side }) {
                walk(a, odd, depth + 1)
                walk(odd, b, depth + 1)
                return
            }
            let ys = [ya] + q.compactMap(\.y) + [yb]
            if ys.allSatisfy({ $0 > high }) || ys.allSatisfy({ $0 < low }) { put(b); return }
            let slope = (yb - ya) / (b.x - a.x), flat = q.allSatisfy { s in
                abs(s.y.map { $0 - ya - slope * (s.x - a.x) } ?? 0) / dy < 0.2 * (1 + pow(slope * dx / dy, 2)).squareRoot()
            }
            if !isLast, !flat {
                walk(a, q[1], depth + 1)
                walk(q[1], b, depth + 1)
                return
            }
            if abs(yb - ya) > 4 * dy, let (lo, hi) = steepest(a, b) { put(lo); cut(); put(hi) } else if !flat { q.forEach { put($0) } }
            put(b)
        }
    }

    /// Three places in between, not evenly spaced, so a wave cannot hide by being in step with them.
    private mutating func inside(_ a: Spot, _ b: Spot) -> [Spot] {
        [0.2764, 0.5, 0.6421].map { look(a.x + (b.x - a.x) * $0) }
    }
    /// The last place with a value and the first without, going from one to the other.
    private mutating func border(_ from: Spot, _ to: Spot) -> (Spot, Spot) {
        var a = from, b = to
        for _ in 0..<50 {
            let m = look((a.x + b.x) / 2)
            if m.x == a.x || m.x == b.x { break }
            if m.y != nil { a = m } else { b = m }
        }
        return (a, b)
    }
    /// The two sides of a change, as close as numbers can be. The last is a gap that was met on the way.
    private mutating func change(_ a: Spot, _ b: Spot) -> (Spot, Spot, Spot?) {
        var a = a, b = b
        let side = a.side
        while true {
            let m = look((a.x + b.x) / 2)
            if m.x <= a.x || m.x >= b.x { return (a, b, nil) }
            if m.y == nil { return (a, b, m) }
            if m.side == side { a = m } else { b = m }
        }
    }
    private func isJump(_ a: Spot, _ b: Spot) -> Bool { abs((a.y ?? 0) - (b.y ?? 0)) > dy / 2 }

    /// Follows the steepest half down. A steep curve gets flat close up, and a jump does not.
    private mutating func steepest(_ a: Spot, _ b: Spot) -> (Spot, Spot)? {
        var a = a, b = b
        while true {
            let m = look((a.x + b.x) / 2)
            if m.x <= a.x || m.x >= b.x { return (a, b) }
            guard let y = m.y, let ya = a.y, let yb = b.y else { return (a, b) }
            if abs(y - ya) > abs(yb - y) { b = m } else { a = m }
            if !isJump(a, b) { return nil }
        }
    }

    /// Cuts off what is far above and below. Drawing code does not like huge numbers.
    private func clipped(_ p: [Point]) -> [[Point]] {
        if p.count == 1 { return p[0].y >= low && p[0].y <= high ? [p] : [] }
        var out: [[Point]] = [], now: [Point] = []
        for (a, b) in zip(p, p.dropFirst()) {
            func at(_ y: Double) -> Point { Point(a.x + (b.x - a.x) * ((y - a.y) / (b.y - a.y)), y) }
            func kept(_ q: Point) -> Point { q.y < low ? at(low) : q.y > high ? at(high) : q }
            if max(a.y, b.y) < low || min(a.y, b.y) > high { continue }
            let from = kept(a), to = kept(b)
            if now.last != from {
                if now.count > 1 { out.append(now) }
                now = [from]
            }
            now.append(to)
            if to != b { out.append(now); now = [] }
        }
        if now.count > 1 { out.append(now) }
        return out
    }
}

/// A finger on a line.
public struct GraphTouch: Hashable, Sendable {
    /// Which of the curves, and where along it.
    public var index: Int, x: Double

    /// The closest curve within reach, measured on the page.
    public static func nearest(to p: Point, curves: [[[Point]]], view: GraphViewport, area: Rect, reach: Double) -> GraphTouch? {
        var best: GraphTouch?, distance = reach
        for (n, parts) in curves.enumerated() {
            for part in parts {
                let line = part.map { view.onPage($0, in: area) }
                for (a, b) in zip(line, line.count == 1 ? line[...] : line.dropFirst()) {
                    let d = Geometry.distance(p, a, b)
                    guard d < distance else { continue }
                    distance = d
                    let l = pow(b.x - a.x, 2) + pow(b.y - a.y, 2)
                    let k = l == 0 ? 0 : min(1, max(0, ((p.x - a.x) * (b.x - a.x) + (p.y - a.y) * (b.y - a.y)) / l))
                    best = GraphTouch(index: n, x: view.onGraph(Point(a.x + (b.x - a.x) * k, 0), in: area).x)
                }
            }
        }
        return best
    }
}

/// A place on a curve, with numbers to show.
public struct GraphPlace: Hashable, Sendable { public var x: Double, y: Double, text: String }

extension GraphEquation {
    /// The curve's height near `x`. Nil in a gap, or if the digits are not certain.
    public func reading(near x: Double, view: GraphViewport, area: Rect) -> GraphPlace? {
        guard !isSurface, x.isFinite, view.isUsable, area.width > 0 else { return nil }
        // Steps no wider than a dot. The height is worked out for the x that is shown, not for the finger's.
        let power = Int(floor(log10(view.width / area.width))), up = pow(10, Double(max(power, 0))), down = pow(10, Double(max(-power, 0)))
        let n = (x / up * down).rounded(), x = n == 0 ? 0 : n * up / down
        guard let q = quantity(x), let y = value(x), let whole = q.sureText() else { return nil }
        // Five digits are enough for a finger. ≈ says that there are more.
        let isLong = whole.prefix { $0 != " " }.filter(\.isNumber).count > 7
        let short = isLong ? q.sureText(places: max(0, 4 - Int(floor(log10(max(abs(y), 1e-300))))))! : whole
        return GraphPlace(x: x, y: y, text: "\(across[0]) = \(NumberText.format(x)), \(self.up) \(short == whole ? "=" : "≈") \(short)")
    }
}
