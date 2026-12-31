import Foundation

public enum StrokeKind {}
public typealias StrokeID = ID<StrokeKind>

/// Where the pen was, in page units, and when, in seconds.
public struct InkPoint: Hashable, Codable, Sendable {
    public var x, y, time: Double
    public init(_ x: Double, _ y: Double, time: Double = 0) { self.x = x; self.y = y; self.time = time }
    public var point: Point { Point(x, y) }
}

/// One touch of the pen. The app leaves out highlighter and erased ink.
public struct InkStroke: Hashable, Codable, Sendable, Identifiable {
    public var id: StrokeID
    public var points: [InkPoint]
    public init(id: StrokeID = StrokeID(), points: [InkPoint]) { self.id = id; self.points = points }
}
