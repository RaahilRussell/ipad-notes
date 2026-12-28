import Foundation

/// What moves when space is added or taken out at a line across the page, and how far it can go. The idea is from Rnote.
public struct SpaceMove: Hashable, Sendable {
    /// Something on the page. `isBelow` says which side of the line it belongs to.
    public struct Part: Hashable, Sendable {
        public var frame: Rect, isBelow: Bool
        public init(frame: Rect, isBelow: Bool) { self.frame = frame; self.isBelow = isBelow }
        /// Objects go by where they start.
        public init(frame: Rect, line: Double) { self.init(frame: frame, isBelow: frame.y >= line) }
        /// Ink that crosses the line goes with most of its points.
        public init(frame: Rect, points: @autoclosure () -> [Point], line: Double) {
            if frame.y >= line || frame.maxY <= line { self.init(frame: frame, isBelow: frame.y >= line); return }
            let p = points()
            self.init(frame: frame, isBelow: 2 * p.filter { $0.y >= line }.count > p.count)
        }
    }
    /// Which parts move, by their place in the list.
    public let moving: Set<Int>
    /// The furthest up (never above zero) and down (never below zero).
    public let up: Double, down: Double

    public init(_ parts: [Part], pageHeight: Double) {
        moving = Set(parts.indices.filter { parts[$0].isBelow })
        let below = parts.filter(\.isBelow).map(\.frame)
        guard let top = below.map(\.y).min(), let bottom = below.map(\.maxY).max() else { up = 0; down = 0; return }
        // Only the empty band between what stays and what moves can be taken out.
        let stays = parts.filter { !$0.isBelow }.map(\.frame.maxY).max() ?? 0
        up = min(0, max(stays, 0) - top)
        down = max(0, pageHeight - bottom)
    }
    public func distance(_ d: Double) -> Double { min(max(d, up), down) }
}

extension Geometry {
    /// How much bigger a box gets when its lower right corner is dragged. It keeps its shape, and stays on the page and big enough to grab.
    public static func scale(_ f: Rect, corner dx: Double, _ dy: Double, page: PageSize) -> Double {
        let w = max(f.width, 1), h = max(f.height, 1)
        let least = min(1, 20 / max(w, h)), most = max(1, min((page.width - f.x) / w, (page.height - f.y) / h))
        return min(max(1 + max(dx / w, dy / h), least), most)
    }
    /// What a line's width must be multiplied by. Lines stay between 0.5 and 80, but one already outside is not pulled back.
    public static func widthFactor(_ times: Double, from width: Double) -> Double {
        guard width > 0 else { return 1 }
        return min(max(width * times, min(0.5, width)), max(80, width)) / width
    }
}

extension Item {
    /// As much bigger as `k`, with `a` staying where it is.
    public func scaled(_ k: Double, around a: Point) -> Item {
        func at(_ p: Point) -> Point { Point(a.x + (p.x - a.x) * k, a.y + (p.y - a.y) * k) }
        func box(_ f: Rect) -> Rect { let o = at(Point(f.x, f.y)); return Rect(x: o.x, y: o.y, width: f.width * k, height: f.height * k) }
        switch self {
        case .text(var v): v.frame = box(v.frame); v.size *= k; return .text(v)
        case .math(var v): v.frame = box(v.frame); v.size *= k; return .math(v)
        case .graph(var v): v.frame = box(v.frame); return .graph(v)
        case .image(var v): v.frame = box(v.frame); return .image(v)
        case .sticky(var v): v.frame = box(v.frame); return .sticky(v)
        case .shape(var v): v.start = at(v.start); v.end = at(v.end); v.width *= k; return .shape(v)
        case .tape(var v): v.points = v.points.map(at); v.width *= k; return .tape(v)
        case .unknown: return self
        }
    }
    /// Text and shapes in another color. A see-through shape stays see-through.
    public func colored(_ c: RGBA) -> Item {
        switch self {
        case .text(var v): v.color = RGBA(c.red, c.green, c.blue, v.color.alpha); return .text(v)
        case .shape(var v): v.color = RGBA(c.red, c.green, c.blue, v.color.alpha); return .shape(v)
        default: return self
        }
    }
    /// Shapes with a thicker or thinner line.
    public func thickened(_ times: Double) -> Item {
        guard case .shape(var v) = self else { return self }
        v.width *= Geometry.widthFactor(times, from: v.width)
        return .shape(v)
    }
}
