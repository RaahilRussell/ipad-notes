import Foundation


/// Scratching something out with the pen. It is loose about the movement, at any angle, and strict about what is under it.
public enum Scribble {
    public struct Ink: Sendable {
        public var points: [Point], isHighlighter: Bool
        public init(_ p: [Point], isHighlighter: Bool = false) { points = p; self.isHighlighter = isHighlighter }
    }
    /// Quick to answer, because it is asked after every stroke. True for a scribble, and also for an "m".
    public static func mayBe(_ path: [Point]) -> Bool { Geometry.isScribble(path) || passes(path) >= 4 }

    /// An outline as large as the strokes in it is being filled in.
    public static func isFrame(_ b: Rect, of box: Rect) -> Bool { max(b.width, b.height) > 40 && b.width > box.width * 0.8 && b.height > box.height * 0.8 }
    /// Filling in stays inside the outline. Scratching out goes past its edges.
    public static func isShading(_ path: [Point], in b: Rect) -> Bool {
        guard let box = Rect(around: path), isFrame(b, of: box) else { return false }
        return Double(path.filter(b.grown(by: 1).contains).count) >= 0.9 * Double(path.count)
    }

    /// Which strokes the path scratches out, by their place in `under`. Empty if it is writing or shading.
    public static func erased(by path: [Point], over under: [Ink]) -> [Int] {
        let isPlain = Geometry.isScribble(path), passes = passes(path)
        guard isPlain || passes >= 4, let box = Rect(around: path) else { return [] }
        let slack = max(4, min(box.width, box.height) * 0.15), area = box.grown(by: slack), wide = box.grown(by: slack + min(box.width, box.height) * 0.25)
        // The edges of something that is being filled in are at the edge of the strokes, and writing is in the middle.
        let dx = box.width * 0.12, dy = box.height * 0.12, inner = Rect(x: box.x + dx, y: box.y + dy, width: box.width - 2 * dx, height: box.height - 2 * dy)
        var gone: [Int] = [], hits = 0, frames = 0, others = 0, ink: Rect?
        for (n, u) in under.enumerated() {
            guard let b = Rect(around: u.points), let first = u.points.first, let last = u.points.last,
                  b.x <= wide.maxX, b.maxX >= wide.x, b.y <= wide.maxY, b.maxY >= wide.y else { continue }
            guard Double(u.points.filter(area.contains).count) >= 0.45 * Double(u.points.count) else {
                // The dot of an i can be just outside.
                if max(b.width, b.height) < min(box.width, box.height) * 0.25, u.points.allSatisfy(wide.contains) { gone.append(n) }
                continue
            }
            gone.append(n)
            guard !u.isHighlighter else { continue }
            // A ring or box as large as the strokes in it.
            if first.distance(to: last) < 0.25 * max(b.width, b.height), isFrame(b, of: box), !isPlain || isShading(path, in: b) { if isPlain { frames += 1; continue }; return [] }
            // Earlier shading in the same ring.
            if isPlain { if !Geometry.isScribble(u.points) { others += 1 }; continue }
            hits += crossings(path, u.points, in: inner)
            ink = ink.map { $0.union(b) } ?? b
        }
        if isPlain { return frames > 0 && others == 0 ? [] : gone }
        // Over a highlight it may be a word. A low wave through a word only crosses it out.
        guard let ink, hits >= 2, box.height >= ink.height * 0.45 || box.width < ink.width * 0.6 && box.height >= ink.height * 0.3 else { return [] }
        return gone
    }

    /// How often the hand went back and forth, in the direction where that is the most.
    static func passes(_ p: [Point]) -> Int {
        guard p.count >= 6, let box = Rect(around: p), box.diagonal >= 14 else { return 0 }
        var most = 0
        for i in 0..<8 {
            let a = Double(i) * .pi / 8, x = cos(a), y = sin(a), v = p.map { $0.x * x + $0.y * y }
            let long = v.max()! - v.min()!
            // Along a flat path, small shakes across it are not passes.
            guard long >= 8, long >= box.diagonal * 0.12 else { continue }
            // The first and last pass are often much longer than those between.
            let least = max(4, long * 0.2)
            var turns = 0, direction = 0.0, far = v[0]
            for b in v.dropFirst() {
                if direction == 0 { if abs(b - far) > least { direction = b > far ? 1 : -1; far = b } }
                else if (b - far) * direction > 0 { far = b }
                else if (far - b) * direction > least { turns += 1; direction = -direction; far = b }
            }
            most = max(most, turns + 1)
        }
        return most
    }
    private static func crossings(_ a: [Point], _ b: [Point], in area: Rect) -> Int {
        func side(_ p: Point, _ q: Point, _ r: Point) -> Double { (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) }
        var n = 0
        for (p, q) in zip(a, a.dropFirst()) {
            for (r, s) in zip(b, b.dropFirst()) where min(r.x, s.x) <= max(p.x, q.x) && max(r.x, s.x) >= min(p.x, q.x) && min(r.y, s.y) <= max(p.y, q.y) && max(r.y, s.y) >= min(p.y, q.y) {
                if side(p, q, r) * side(p, q, s) < 0, side(r, s, p) * side(r, s, q) < 0, area.contains(r) { n += 1 }
            }
        }
        return n
    }
}
