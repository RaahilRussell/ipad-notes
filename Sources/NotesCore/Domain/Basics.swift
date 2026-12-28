import Foundation

/// An ID that cannot be mixed up with another kind of ID.
public struct ID<Kind>: Hashable, Codable, Sendable, CustomStringConvertible {
    public let raw: UUID
    public init(_ raw: UUID = UUID()) { self.raw = raw }
    public init?(_ text: String) {
        guard let u = UUID(uuidString: text) else { return nil }
        raw = u
    }
    public init(from decoder: Decoder) throws { raw = try decoder.singleValueContainer().decode(UUID.self) }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(raw)
    }
    public var description: String { raw.uuidString }
}
public enum DocumentKind {}
public enum PageKind {}
public enum ItemKind {}
public enum FileKind {}
public enum FolderKind {}
public enum InkKind {}
public typealias DocumentID = ID<DocumentKind>
public typealias PageID = ID<PageKind>
public typealias ItemID = ID<ItemKind>
public typealias FileID = ID<FileKind>
public typealias FolderID = ID<FolderKind>
/// Names one state of a page's ink. The editor keeps the real drawing.
public typealias InkID = ID<InkKind>

/// Page units: 96 to the inch, measured from the top left.
public struct Point: Hashable, Codable, Sendable {
    public var x, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    public func distance(to o: Point) -> Double { hypot(x - o.x, y - o.y) }
}

public struct Rect: Hashable, Codable, Sendable {
    public var x, y, width, height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
    /// The smallest box around some points.
    public init?(around points: [Point]) {
        guard let f = points.first else { return nil }
        var a = f, b = f
        for p in points {
            a.x = min(a.x, p.x); a.y = min(a.y, p.y)
            b.x = max(b.x, p.x); b.y = max(b.y, p.y)
        }
        self.init(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
    }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var center: Point { Point(x + width / 2, y + height / 2) }
    public var diagonal: Double { hypot(width, height) }
    public func contains(_ p: Point) -> Bool { p.x >= x && p.x <= maxX && p.y >= y && p.y <= maxY }
    public func grown(by d: Double) -> Rect { Rect(x: x - d, y: y - d, width: width + 2 * d, height: height + 2 * d) }
    public func moved(_ dx: Double, _ dy: Double) -> Rect { Rect(x: x + dx, y: y + dy, width: width, height: height) }
}

public struct RGBA: Hashable, Codable, Sendable {
    public var red, green, blue, alpha: Double
    public init(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
    /// 0x3B2A45 style.
    public init(hex: UInt32, alpha: Double = 1) {
        self.init(Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255, alpha)
    }
}

/// Any JSON. Holds things made by a newer version, so saving never drops them.
public enum JSONValue: Hashable, Codable, Sendable {
    case null, bool(Bool), whole(Int), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        // First, because a whole number past 2^53 does not fit a Double.
        else if let v = try? c.decode(Int.self) { self = .whole(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .whole(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
}

enum Coding {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .secondsSince1970
        e.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return try e.encode(value)
    }
    /// For a file: with its checksum in front, so a changed letter or number is noticed.
    static func file<T: Encodable>(_ value: T) throws -> Data { Sealed.close(try encode(value)) }
    /// Reads both kinds. Files from before checksums have none.
    static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        var data = data
        if Sealed.isSealed(data) {
            guard let whole = Sealed.open(data) else { throw DiskError.failed("damaged") }
            data = whole
        }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        d.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return try d.decode(type, from: data)
    }
}
