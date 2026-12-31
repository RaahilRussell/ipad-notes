import Foundation

/// A finger on a curve: which equation, and where along it.
public struct GraphTouch: Hashable, Sendable {
    public var index: Int, x: Double

    /// The closest curve within reach, measured on the page. Nil equations are hidden.
    public static func nearest(to p: Point, equations: [GraphEquation?], view: GraphViewport, area: Rect, reach: Double) -> GraphTouch? {
        guard view.isUsable, area.width > 0, area.height > 0, p.x.isFinite, p.y.isFinite, reach > 0 else { return nil }
        var best: GraphTouch?, distance = reach
        for (n, e) in equations.enumerated() {
            guard let e, !e.isSurface else { continue }
            var last: Point?
            for i in 0...60 {
                let x = view.onGraph(Point(p.x + reach * (Double(i) / 30 - 1), 0), in: area).x
                guard let y = e.value(x) else { last = nil; continue }
                let q = view.onPage(Point(x, y), in: area), a = last ?? q
                last = q
                let l = pow(q.x - a.x, 2) + pow(q.y - a.y, 2)
                let k = l > 0 && l.isFinite ? min(1, max(0, ((p.x - a.x) * (q.x - a.x) + (p.y - a.y) * (q.y - a.y)) / l)) : 0
                let near = Point(a.x + (q.x - a.x) * k, a.y + (q.y - a.y) * k), d = near.distance(to: p)
                if d < distance { distance = d; best = GraphTouch(index: n, x: view.onGraph(near, in: area).x) }
            }
        }
        return best
    }
}

/// A place on a curve, with its numbers as text.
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
        let places = max(0, 4 - Int(floor(log10(max(abs(y), 1e-300)))))
        let isLong = whole.prefix { $0 != " " }.filter(\.isNumber).count > 7
        let short = isLong ? q.sureText(places: places) ?? whole : whole
        return GraphPlace(x: x, y: y, text: "\(across[0]) = \(NumberText.format(x)), \(self.up) \(short == whole ? "=" : "≈") \(short)")
    }

    /// Whole numbers where there is a value but not beside them, as in x!. No line goes through these.
    public func dots(in view: GraphViewport) -> [Point] {
        guard !isSurface, view.isUsable, view.width <= 200 else { return [] }
        return stride(from: view.left.rounded(.up), through: view.right, by: 1).compactMap { x in
            guard let y = value(x), value(x - 1e-3) == nil, value(x + 1e-3) == nil else { return nil }
            return Point(x, y)
        }
    }

    /// The heights to show for a surface, and whether some places have no value or go off to infinity. Nil if there is nothing here.
    public func heights(in v: GraphViewport) -> (range: ClosedRange<Double>, hasGaps: Bool)? {
        guard isSurface, v.isUsable else { return nil }
        // An odd number, so that no row is right on an asymptote at 0.
        let n = 45, all = (0...n).flatMap { i in (0...n).map { j in value(v.left + v.width * Double(i) / Double(n), v.bottom + v.height * Double(j) / Double(n)) } }
        let values = all.compactMap { $0 }
        // No room below: Apple's plot draws a wall from the edge of a gap to the floor, and most edges are at the lowest place.
        guard let r = GraphHeights.range(values, room: 0) else { return nil }
        return (r, values.count < all.count || values.min()! < r.lowerBound || values.max()! > r.upperBound)
    }
}
