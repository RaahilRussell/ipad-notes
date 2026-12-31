import Foundation

/// The curved row of tools around the tip of the Pencil, as iPadOS has it: beside the tip, on the side away from the hand.
/// Angles are in radians, clockwise from the right, because y goes down on screen.
public struct TipArc: Hashable, Sendable {
    /// To the middle of the band, across the band, and from one button to the next.
    public static let radius = 190.0, thickness = 62.0, step = 46.0
    /// How far the chosen tool sticks out, and what stays free around everything.
    public static let reach = 12.0, margin = 8.0
    static let gap = 40.0, tilt = 0.18

    public let count: Int, isOnLeft: Bool, scale: Double, center: Point
    public var radius: Double { Self.radius * scale }
    public var thickness: Double { Self.thickness * scale }

    /// `width` and `height` are of the page area, and `tip` is in it. Near an edge, the arc changes sides or moves in, so that every button can be reached.
    public init(tip: Point, width: Double, height: Double, count: Int, isLeftHanded: Bool = false) {
        let n = max(count, 1)
        let tall = Self.box(n, onLeft: true), room = Self.margin * 2
        let k = max(0.5, min(1, (height - room) / (tall.high.y - tall.low.y), (width - room) / (tall.high.x - tall.low.x)))
        /// The center there, and how far it would stick out at the sides.
        func place(_ left: Bool) -> (Point, Double) {
            let a = Self.middle(left), back = (Self.radius - Self.thickness / 2) * k - Self.gap
            let c = Point(tip.x - cos(a) * back, tip.y - sin(a) * back), b = Self.box(n, onLeft: left)
            return (c, max(0, Self.margin - c.x - b.low.x * k) + max(0, c.x + b.high.x * k - width + Self.margin))
        }
        let wanted = !isLeftHanded, first = place(wanted), other = place(!wanted)
        let left = first.1 <= other.1 ? wanted : !wanted
        let c = left == wanted ? first.0 : other.0, b = Self.box(n, onLeft: left)
        func inside(_ v: Double, _ low: Double, _ high: Double, _ size: Double) -> Double {
            max(Self.margin - low * k, min(v, size - Self.margin - high * k))
        }
        self.count = n
        isOnLeft = left
        scale = k
        center = Point(inside(c.x, b.low.x, b.high.x, width), inside(c.y, b.low.y, b.high.y, height))
    }

    /// The first button is at the top, on either side.
    public func angle(_ i: Int) -> Double { Self.angle(i, count, isOnLeft) }
    public func place(_ i: Int, out: Double = 0) -> Point {
        let a = angle(i), r = radius + out * scale
        return Point(center.x + cos(a) * r, center.y + sin(a) * r)
    }

    private static func middle(_ left: Bool) -> Double { left ? .pi - tilt : tilt }
    private static func angle(_ i: Int, _ n: Int, _ left: Bool) -> Double {
        let from = (Double(i) - Double(n - 1) / 2) * step / radius
        return left ? middle(left) - from : middle(left) + from
    }
    /// Everything that is drawn, around a center at 0.
    private static func box(_ n: Int, onLeft left: Bool) -> (low: Point, high: Point) {
        var low = Point(.infinity, .infinity), high = Point(-.infinity, -.infinity)
        let half = thickness / 2
        for q in 0...((n - 1) * 4) {
            let a = angle(0, n, left) + (angle(n - 1, n, left) - angle(0, n, left)) * (n == 1 ? 0 : Double(q) / Double((n - 1) * 4))
            // The ends are round. The chosen tool sticks out on the outer side only.
            for (r, room) in [(radius, half), (radius + half + reach, 0)] {
                let x = cos(a) * r, y = sin(a) * r
                low = Point(min(low.x, x - room), min(low.y, y - room)); high = Point(max(high.x, x + room), max(high.y, y + room))
            }
        }
        return (low, high)
    }
}
