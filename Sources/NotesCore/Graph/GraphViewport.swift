import Foundation

/// The part of the graph that is in view.
public struct GraphViewport: Hashable, Codable, Sendable {
    public var left, right, bottom, top: Double
    public init(left: Double = -5, right: Double = 5, bottom: Double = -5, top: Double = 5) {
        self.left = left; self.right = right; self.bottom = bottom; self.top = top
    }
    public var width: Double { right - left }
    public var height: Double { top - bottom }
    public var isUsable: Bool { Self.isUsable(left, right) && Self.isUsable(bottom, top) }
    /// Not so small, so big or so far out that neighboring dots would get the same number.
    private static func isUsable(_ a: Double, _ b: Double) -> Bool {
        let span = b - a
        return a.isFinite && b.isFinite && span >= 1e-9 && span <= 1e12 && span >= max(abs(a), abs(b)) * 1e-7
    }

    // The area is where the graph is on the page. There, y runs down.
    public func onPage(_ p: Point, in r: Rect) -> Point {
        Point(r.x + (p.x - left) / width * r.width, r.y + (top - p.y) / height * r.height)
    }
    public func onGraph(_ p: Point, in r: Rect) -> Point {
        Point(left + (p.x - r.x) / r.width * width, top - (p.y - r.y) / r.height * height)
    }

    /// Moves the graph with the fingers. The distance is on the page.
    public func panned(_ dx: Double, _ dy: Double, in r: Rect) -> GraphViewport {
        let x = dx / r.width * width, y = dy / r.height * height
        return kept(GraphViewport(left: left - x, right: right - x, bottom: bottom + y, top: top + y))
    }
    /// Makes everything `x` times as wide and `y` times as tall. The point on the page stays where it is.
    public func zoomed(_ x: Double, _ y: Double, about p: Point, in r: Rect) -> GraphViewport {
        guard x > 0, y > 0 else { return self }
        let c = onGraph(p, in: r)
        return kept(GraphViewport(left: c.x + (left - c.x) / x, right: c.x + (right - c.x) / x, bottom: c.y + (bottom - c.y) / y, top: c.y + (top - c.y) / y))
    }
    /// One step across is as long as one step up. A circle looks round.
    public func equalized(in r: Rect) -> GraphViewport {
        let half = width / r.width * r.height / 2, c = (top + bottom) / 2
        return kept(GraphViewport(left: left, right: right, bottom: c - half, top: c + half))
    }
    /// The same scale, with 0, 0 in the middle.
    public var centered: GraphViewport { GraphViewport(left: -width / 2, right: width / 2, bottom: -height / 2, top: height / 2) }

    /// Each axis goes back on its own if it went too far.
    private func kept(_ new: GraphViewport) -> GraphViewport {
        var v = new
        if !Self.isUsable(v.left, v.right) { v.left = left; v.right = right }
        if !Self.isUsable(v.bottom, v.top) { v.bottom = bottom; v.top = top }
        return v
    }

    /// Shows the curves: first with the same left and right, then elsewhere if there is nothing here.
    public func fitting(_ equations: [GraphEquation]) -> GraphViewport {
        var tries = [self, centered]
        for k in [10, 0.1, 100, 0.01, 1000] { tries.append(GraphViewport(left: -width / 2 * k, right: width / 2 * k, bottom: bottom, top: top)) }
        for v in tries where Self.isUsable(v.left, v.right) {
            let sides = equations.filter { !$0.isSurface }.compactMap { e in
                GraphHeights.range((0...400).compactMap { e.value(v.left + v.width * Double($0) / 400) })
            }
            guard let low = sides.map(\.lowerBound).min(), let high = sides.map(\.upperBound).max() else { continue }
            let new = GraphViewport(left: v.left, right: v.right, bottom: low, top: high)
            if new.isUsable { return new }
        }
        return self
    }
}

enum GraphHeights {
    /// From the lowest to the highest, but one asymptote must not flatten the rest. `room` is a part of the height, added above and below.
    static func range(_ values: [Double], room k: Double = 0.1) -> ClosedRange<Double>? {
        let s = values.filter { abs($0) < 1e11 }.sorted()
        guard var low = s.first, var high = s.last else { return nil }
        func part(_ k: Double) -> Double { s[Int((Double(s.count - 1) * k).rounded())] }
        if high - low > 8 * (part(0.9) - part(0.1)), part(0.95) > part(0.05) { low = part(0.05); high = part(0.95) }
        // A flat line gets room above and below.
        if high - low <= max(abs(low), abs(high)) * 1e-6 { let room = max(1, abs(high) / 2); return low - room ... high + room }
        let room = (high - low) * k
        return low - room ... high + room
    }
}

extension Graph {
    /// The usual view if the equation can be seen there, or one that shows it.
    public mutating func fit(_ e: GraphEquation) {
        let v = view
        guard !e.isSurface, !(0...200).contains(where: { i in e.value(v.left + v.width * Double(i) / 200).map { $0 > v.bottom && $0 < v.top } ?? false }) else { return }
        view = v.fitting([e])
    }
    /// The part in view. A damaged one becomes the usual one.
    public var view: GraphViewport {
        get { let v = GraphViewport(left: left, right: right, bottom: bottom, top: top); return v.isUsable ? v : GraphViewport() }
        set { left = newValue.left; right = newValue.right; bottom = newValue.bottom; top = newValue.top }
    }
}

/// Round numbers along an axis: steps of 1, 2 or 5, then 10, 20, 50 and so on.
public struct GraphTicks: Hashable, Sendable {
    public private(set) var step = 0.0, values: [Double] = []
    public var texts: [String] { values.map { NumberText.format($0) } }

    public init(from a: Double, to b: Double, about count: Int) {
        guard a.isFinite, b.isFinite, b > a, count > 0 else { return }
        let rough = (b - a) / Double(count), power = Int(floor(log10(rough))), k = rough / pow(10, Double(power))
        let (lead, p) = k <= 1.5 ? (1.0, power) : k <= 3.5 ? (2, power) : k <= 7.5 ? (5, power) : (1, power + 1)
        // Divided by a whole number, so 0.3 is 0.3 and not 0.30000000000000004.
        let up = pow(10, Double(max(p, 0))), down = pow(10, Double(max(-p, 0)))
        step = lead * up / down
        let first = (a / step - 1e-9).rounded(.up), last = (b / step + 1e-9).rounded(.down)
        guard last >= first, last - first < 1000 else { return }
        values = stride(from: first, through: last, by: 1).map { $0 == 0 ? 0 : $0 * lead * up / down }
    }
}
