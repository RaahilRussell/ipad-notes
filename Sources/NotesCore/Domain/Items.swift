import Foundation

public struct TextBox: Hashable, Codable, Sendable {
    public var id = ItemID(), frame: Rect, text: String, size = 18.0, color = RGBA(hex: 0x26231F), bold = false
    public init(frame: Rect, text: String) { self.frame = frame; self.text = text }
}
public struct MathLine: Hashable, Codable, Sendable {
    public var id = ItemID(), frame: Rect, source: String, size = 22.0
    public init(frame: Rect, source: String) { self.frame = frame; self.source = source }
}
/// An equation kept with a graph, for a handwritten line. The numbers are the names it uses, and how far off each may be.
public struct GraphCopy: Hashable, Codable, Sendable {
    public var up: String, source: String, values: [String: Double], doubts: [String: Double], degrees: Bool
}
/// One line on a graph.
public struct GraphLine: Hashable, Codable, Sendable {
    /// The math line with the equation.
    public var line: ItemID
    /// Nil takes the next color of the graph's own set.
    public var color: RGBA?
    public var isHidden: Bool?
    /// Used if the page has no such math line.
    public var copy: GraphCopy?
    public init(copy: GraphCopy) { line = ItemID(); self.copy = copy }
    public init(line: ItemID, color: RGBA? = nil, isHidden: Bool? = nil) { self.line = line; self.color = color; self.isHidden = isHidden }
}
/// Draws some of the page's `y = …` lines, or a `z = …` line in 3D.
public struct Graph: Hashable, Codable, Sendable {
    public var id = ItemID(), frame: Rect
    /// The first line. All of them are in `lines`.
    public private(set) var line: ItemID
    public var left = -5.0, right = 5.0, bottom = -5.0, top = 5.0
    // Optional, because older files do not have them.
    private var all: [GraphLine]?
    /// How a 3D graph is turned, in degrees: around, and up or down.
    public var turn: Double?, tilt: Double?
    public init(frame: Rect, line: ItemID) { self.frame = frame; self.line = line }
    public init(frame: Rect, copy: GraphCopy) {
        let l = GraphLine(copy: copy)
        self.init(frame: frame, line: l.line)
        lines = [l]
    }

    /// Never empty: a graph with no line left keeps its last one.
    public var lines: [GraphLine] {
        get { if let all, !all.isEmpty { all } else { [GraphLine(line: line)] } }
        set {
            guard let first = newValue.first else { return }
            line = first.line
            all = newValue == [GraphLine(line: first.line)] ? nil : newValue
        }
    }
}
public struct Picture: Hashable, Codable, Sendable {
    public var id = ItemID(), frame: Rect, file: FileID, rotation = 0.0
    public init(frame: Rect, file: FileID) { self.frame = frame; self.file = file }
}
public enum ShapeKind: String, Codable, Sendable, CaseIterable { case line, arrow, rectangle, oval, triangle }
public struct Shape: Hashable, Codable, Sendable {
    public var id = ItemID(), kind: ShapeKind, start: Point, end: Point, width: Double, color: RGBA, fill: RGBA?
    /// A triangle's corners, as parts of its frame from 0 to 1. Nil points up.
    public var corners: [Point]?
    public init(kind: ShapeKind, start: Point, end: Point, width: Double, color: RGBA, fill: RGBA? = nil) {
        self.kind = kind; self.start = start; self.end = end; self.width = width; self.color = color; self.fill = fill
    }
    public var frame: Rect { Rect(around: [start, end])! }
    /// Where a triangle's corners are on the page.
    public var triangle: [Point] {
        let f = frame, c = corners?.count == 3 ? corners! : [Point(0.5, 0), Point(1, 1), Point(0, 1)]
        return c.map { Point(f.x + $0.x * f.width, f.y + $0.y * f.height) }
    }
    /// Points along the line as drawn, for erasing.
    public func outline(every step: Double) -> [Point] {
        let f = frame, c: [Point]
        switch kind {
        case .line, .arrow: c = [start, end]
        case .rectangle: c = [Point(f.x, f.y), Point(f.maxX, f.y), Point(f.maxX, f.maxY), Point(f.x, f.maxY), Point(f.x, f.y)]
        case .triangle: c = triangle + [triangle[0]]
        case .oval: c = (0...48).map { let a = Double($0) / 24 * .pi; return Point(f.center.x + cos(a) * f.width / 2, f.center.y + sin(a) * f.height / 2) }
        }
        return zip(c, c.dropFirst()).flatMap { a, b -> [Point] in
            let n = max(1, Int(a.distance(to: b) / step))
            return (0..<n).map { Point(a.x + (b.x - a.x) * Double($0) / Double(n), a.y + (b.y - a.y) * Double($0) / Double(n)) }
        } + [c.last!]
    }
    /// True if something moving along `track` came within `reach` of the line.
    public func isTouched(by track: [Point], reach: Double) -> Bool {
        guard let around = Rect(around: track), !track.isEmpty else { return false }
        let near = around.grown(by: reach)
        return outline(every: 3).contains { near.contains($0) && Geometry.distance($0, toPath: track) <= max(reach, 2) }
    }
}
public struct StickyNote: Hashable, Codable, Sendable {
    public var id = ItemID(), frame: Rect, text: String, color = RGBA(hex: 0xFFE9A8)
    public init(frame: Rect, text: String) { self.frame = frame; self.text = text }
}
public struct Tape: Hashable, Codable, Sendable {
    public var id = ItemID(), points: [Point], width: Double, color: RGBA, isOpen = false
    public init(points: [Point], width: Double, color: RGBA) { self.points = points; self.width = width; self.color = color }
}

/// Something on a page other than ink. Later items are in front.
public enum Item: Hashable, Sendable, Identifiable {
    case text(TextBox), math(MathLine), graph(Graph), image(Picture), shape(Shape), sticky(StickyNote), tape(Tape)
    /// Made by a newer version. Kept exactly as it was, and not drawn.
    case unknown(JSONValue)

    public var id: ItemID {
        switch self {
        case .text(let v): v.id
        case .math(let v): v.id
        case .graph(let v): v.id
        case .image(let v): v.id
        case .shape(let v): v.id
        case .sticky(let v): v.id
        case .tape(let v): v.id
        case .unknown(let v): Item.id(in: v)
        }
    }
    public var frame: Rect {
        switch self {
        case .text(let v): v.frame
        case .math(let v): v.frame
        case .graph(let v): v.frame
        case .image(let v): v.frame
        case .shape(let v): v.frame
        case .sticky(let v): v.frame
        case .tape(let v): (Rect(around: v.points) ?? Rect(x: 0, y: 0, width: 0, height: 0)).grown(by: v.width / 2)
        case .unknown: Rect(x: 0, y: 0, width: 0, height: 0)
        }
    }

    public func moved(_ dx: Double, _ dy: Double) -> Item {
        func shift(_ p: Point) -> Point { Point(p.x + dx, p.y + dy) }
        switch self {
        case .text(var v): v.frame = v.frame.moved(dx, dy); return .text(v)
        case .math(var v): v.frame = v.frame.moved(dx, dy); return .math(v)
        case .graph(var v): v.frame = v.frame.moved(dx, dy); return .graph(v)
        case .image(var v): v.frame = v.frame.moved(dx, dy); return .image(v)
        case .sticky(var v): v.frame = v.frame.moved(dx, dy); return .sticky(v)
        case .shape(var v): v.start = shift(v.start); v.end = shift(v.end); return .shape(v)
        case .tape(var v): v.points = v.points.map(shift); return .tape(v)
        case .unknown: return self
        }
    }

    private static func id(in value: JSONValue) -> ItemID {
        if case .object(let o) = value, case .object(let body)? = o["value"], case .string(let s)? = body["id"], let id = ItemID(s) { return id }
        return ItemID(UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)))
    }
}

extension Item: Codable {
    private enum Key: String, CodingKey { case type, value }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        switch try c.decode(String.self, forKey: .type) {
        case "text": self = .text(try c.decode(TextBox.self, forKey: .value))
        case "math": self = .math(try c.decode(MathLine.self, forKey: .value))
        case "graph": self = .graph(try c.decode(Graph.self, forKey: .value))
        case "image": self = .image(try c.decode(Picture.self, forKey: .value))
        case "shape": self = .shape(try c.decode(Shape.self, forKey: .value))
        case "sticky": self = .sticky(try c.decode(StickyNote.self, forKey: .value))
        case "tape": self = .tape(try c.decode(Tape.self, forKey: .value))
        default: self = .unknown(try JSONValue(from: decoder))
        }
    }

    public func encode(to encoder: Encoder) throws {
        if case .unknown(let raw) = self { return try raw.encode(to: encoder) }
        var c = encoder.container(keyedBy: Key.self)
        func put(_ type: String, _ value: some Encodable) throws {
            try c.encode(type, forKey: .type)
            try c.encode(value, forKey: .value)
        }
        switch self {
        case .text(let v): try put("text", v)
        case .math(let v): try put("math", v)
        case .graph(let v): try put("graph", v)
        case .image(let v): try put("image", v)
        case .shape(let v): try put("shape", v)
        case .sticky(let v): try put("sticky", v)
        case .tape(let v): try put("tape", v)
        case .unknown: break
        }
    }
}
