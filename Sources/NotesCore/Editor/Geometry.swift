import Foundation

public enum Geometry {
    /// Distance from a point to a line between two points.
    public static func distance(_ p: Point, _ a: Point, _ b: Point) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y, l = dx * dx + dy * dy
        guard l > 0 else { return p.distance(to: a) }
        let t = min(1, max(0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l))
        return p.distance(to: Point(a.x + t * dx, a.y + t * dy))
    }
    public static func distance(_ p: Point, toPath path: [Point]) -> Double {
        guard let f = path.first else { return .infinity }
        return zip(path, path.dropFirst()).map { distance(p, $0, $1) }.min() ?? p.distance(to: f)
    }
    public static func contains(_ loop: [Point], _ p: Point) -> Bool {
        guard loop.count > 2 else { return false }
        var inside = false, j = loop.count - 1
        for i in loop.indices {
            let a = loop[i], b = loop[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return inside
    }

    /// Fast back and forth, as when scratching something out. Ordinary writing must not match.
    public static func isScribble(_ p: [Point]) -> Bool {
        guard p.count >= 12, let box = Rect(around: p), box.width >= 18 else { return false }
        var length = 0.0, turns = 0, direction = 0.0, last = p[0]
        for (a, b) in zip(p, p.dropFirst()) {
            length += a.distance(to: b)
            let dx = b.x - last.x
            guard abs(dx) > max(6, box.width * 0.2) else { continue }
            let sign = dx < 0 ? -1.0 : 1.0
            if direction != 0, sign != direction { turns += 1 }
            direction = sign
            last = b
        }
        return turns >= 4 && length > 3.5 * box.diagonal
    }

    /// The clean shape a rough stroke looks like, or nil if it is not clear.
    public static func shape(from p: [Point], width: Double, color: RGBA) -> Shape? {
        guard let a = p.first, let z = p.last, let box = Rect(around: p), box.diagonal >= 24 else { return nil }
        let size = box.diagonal
        if p.allSatisfy({ distance($0, a, z) < size * 0.07 }) {
            return Shape(kind: .line, start: a, end: z, width: width, color: color)
        }
        guard a.distance(to: z) <= size * 0.3, box.width > 12, box.height > 12 else { return nil }
        let c = box.center, rx = box.width / 2, ry = box.height / 2
        func error(_ f: (Point) -> Double) -> Double { p.reduce(0) { $0 + f($1) } / Double(p.count) }
        let oval = error { abs(hypot(($0.x - c.x) / rx, ($0.y - c.y) / ry) - 1) }
        let rectangle = error { abs(max(abs($0.x - c.x) / rx, abs($0.y - c.y) / ry) - 1) }
        let corners = [Point(c.x, box.y), Point(box.maxX, box.maxY), Point(box.x, box.maxY), Point(c.x, box.y)]
        let triangle = error { distance($0, toPath: corners) / min(rx, ry) }
        guard let best = [(oval, ShapeKind.oval), (rectangle, .rectangle), (triangle, .triangle)].min(by: { $0.0 < $1.0 }), best.0 <= 0.16 else { return nil }
        return Shape(kind: best.1, start: Point(box.x, box.y), end: Point(box.maxX, box.maxY), width: width, color: color)
    }
}

extension Page {
    /// The front item under a point.
    public func item(at p: Point, slack: Double = 8) -> Item? {
        items.last { item in
            switch item {
            case .unknown: return false
            case .tape(let t): return Geometry.distance(p, toPath: t.points) <= t.width / 2 + slack
            case .shape(let s) where s.kind == .line || s.kind == .arrow: return Geometry.distance(p, s.start, s.end) <= s.width / 2 + slack
            default: return item.frame.grown(by: slack / 2).contains(p)
            }
        }
    }
    /// Items whose middle is inside a lasso.
    public func items(in loop: [Point]) -> [ItemID] {
        items.filter { if case .unknown = $0 { false } else { Geometry.contains(loop, $0.frame.center) } }.map(\.id)
    }

    /// Math lines in reading order: top to bottom, then left to right on the same row.
    public var mathLines: [MathLine] {
        let lines = items.compactMap { if case .math(let m) = $0 { m } else { nil } }.sorted { ($0.frame.y, $0.frame.x) < ($1.frame.y, $1.frame.x) }
        var rows: [[MathLine]] = []
        for l in lines {
            if let first = rows.last?.first, l.frame.y < first.frame.y + first.frame.height / 2 { rows[rows.count - 1].append(l) } else { rows.append([l]) }
        }
        return rows.flatMap { $0.sorted { $0.frame.x < $1.frame.x } }
    }
    public func solved(degrees: Bool = false) -> [ItemID: LineResult] {
        let lines = mathLines
        return Dictionary(zip(lines.map(\.id), NotebookMath.solve(lines.map(\.source), degrees: degrees)), uniquingKeysWith: { a, _ in a })
    }
}

/// Lines and dots for a paper, in page units. The app draws them, so they are sharp at any zoom.
public struct PaperPattern: Hashable, Sendable {
    public struct Line: Hashable, Sendable { public var from: Point, to: Point, strong: Bool }
    public var lines: [Line] = [], dots: [Point] = []

    public init(_ paper: Paper, size: PageSize) {
        let gap = min(max(paper.spacing, 3), 50) * 96 / 25.4
        func across(_ y: Double, strong: Bool = false) -> Line { Line(from: Point(0, y), to: Point(size.width, y), strong: strong) }
        func down(_ x: Double, to bottom: Double? = nil, strong: Bool = false) -> Line { Line(from: Point(x, 0), to: Point(x, bottom ?? size.height), strong: strong) }
        func steps(_ end: Double, from start: Double? = nil) -> [Double] { Array(stride(from: start ?? gap, to: end, by: gap)) }
        switch paper.style {
        case .blank: break
        case .lined: lines = steps(size.height, from: gap * 3).map { across($0) }
        case .grid: lines = steps(size.height).map { across($0) } + steps(size.width).map { down($0) }
        case .dotted: dots = steps(size.height).flatMap { y in steps(size.width).map { Point($0, y) } }
        case .cornell:
            let foot = size.height * 0.8
            lines = steps(foot, from: gap * 3).map { across($0) } + [down(size.width * 0.3, to: foot, strong: true), across(foot, strong: true)]
        case .music:
            let step = gap / 3
            for top in stride(from: gap * 2, to: size.height - 4 * step - gap, by: 4 * step + gap * 2) {
                for i in 0..<5 { lines.append(across(top + Double(i) * step)) }
            }
        }
    }
}
