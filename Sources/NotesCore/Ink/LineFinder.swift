import Foundation

/// Where an answer goes: on the line of writing, as tall as its digits.
public struct AnswerPlace: Hashable, Sendable {
    /// The left end, or the right end under a column.
    public var x: Double
    public var baseline, height: Double
    public var endsAtX: Bool
}

/// Strokes that may be one written sum. Only what was read decides whether it is one.
public struct InkLine: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Nothing comes after its `=`.
        case sum
        /// Something comes after its `=`, as in `x = 5`.
        case statement
        /// Numbers above a line, top to bottom, each with the sign left of it.
        case column([[StrokeID]])
    }
    public var kind: Kind
    /// In the order they were written. The rule under a column is not one of them.
    public var strokes: [StrokeID]
    /// The `=`, or the rule under a column.
    public var sign: [StrokeID]
    public var frame: Rect
    public var answer: AnswerPlace
    /// How tall a digit is here.
    public var size: Double
    /// The middle of the writing, where a minus sign would be.
    public var middle: Double
    /// Ink that may be a list number, as in "1. 5 + 5 =", or may be part of the sum.
    public var maybeLabel: [StrokeID] = []
    /// Ink so close that it may belong to the sum, but that did not fit anywhere in it.
    public var loose: [StrokeID] = []
}

/// A stroke with what the grouping asks about it, worked out once.
struct InkMark: Sendable {
    let id: StrokeID, order: Int, box: Rect, points: [Point]

    init?(_ s: InkStroke, order: Int) {
        let p = s.points.map(\.point)
        guard p.allSatisfy({ $0.x.isFinite && $0.y.isFinite && abs($0.x) < 1e7 && abs($0.y) < 1e7 }), let b = Rect(around: p) else { return nil }
        id = s.id; self.order = order; box = b
        // At most about 40 points are enough to tell what is near what.
        let step = max(1, p.count / 40)
        points = p.count <= 40 ? p : stride(from: 0, to: p.count, by: step).map { p[$0] } + [p[p.count - 1]]
    }

    /// One nearly level line, not too bent.
    var isLevel: Bool { isStraight(steep: 0.4, bend: 0.1) }
    /// The lines of a quickly written = often climb. One alone could be anything, but two that climb together are a sign.
    var isSlanted: Bool { isStraight(steep: 0.75, bend: 0.17) }
    var climb: Double { points.isEmpty ? 0 : (points[points.count - 1].y - points[0].y) / (points[points.count - 1].x - points[0].x) }
    private func isStraight(steep: Double, bend: Double) -> Bool {
        guard box.width >= 4, box.height <= box.width * steep, let a = points.first, let b = points.last else { return false }
        return a.distance(to: b) >= box.width * 0.85 && points.allSatisfy { Geometry.distance($0, a, b) <= max(1.5, box.width * bend) }
    }
    /// A tall straight line, such as the side of a table.
    var isUpright: Bool {
        guard box.width <= box.height * 0.2, let a = points.first, let b = points.last else { return false }
        return a.distance(to: b) >= box.height * 0.9
    }
    /// "=" written without lifting the pen: across, back and across again.
    var isJoinedEquals: Bool {
        guard box.width >= 5, box.height >= box.width * 0.12, box.height <= box.width * 0.8 else { return false }
        var ends = [points[0].x], way = 0.0
        for p in points.dropFirst() {
            let d = p.x - ends[ends.count - 1]
            if d * way >= 0, d != 0 { ends[ends.count - 1] = p.x; way = d }
            else if abs(d) > box.width * 0.4 { ends.append(p.x); way = d }
        }
        guard ends.count == 3, let a = points.first, let b = points.last else { return false }
        // The first and last parts are level.
        let q = points.count / 4
        return q > 0 && abs(points[q].y - a.y) < box.height * 0.4 && abs(points[points.count - 1 - q].y - b.y) < box.height * 0.4
            && abs(a.y - b.y) > box.height * 0.35
    }
}

extension InkStroke {
    /// An "=" written in one go, as its two lines. The model takes the whole for a z.
    var asTwoLines: [InkStroke] {
        guard let mark = InkMark(self, order: 0), mark.isJoinedEquals, let a = points.first, let b = points.last else { return [self] }
        // The first line ends furthest from where it began, and the last begins furthest from where it ends.
        let half = points.count / 2, toRight = points[points.count / 4].x > a.x
        let one = points.indices.prefix(half).max { toRight ? points[$0].x < points[$1].x : points[$0].x > points[$1].x }!
        let endsRight = points[points.count - 1 - points.count / 4].x < b.x
        let two = points.indices.suffix(points.count - half).min { endsRight ? points[$0].x < points[$1].x : points[$0].x > points[$1].x }!
        guard one > 0, two < points.count - 1 else { return [self] }
        return [InkStroke(id: id, points: Array(points[...one])), InkStroke(id: id, points: Array(points[two...]))]
    }
}

extension Rect {
    func union(_ o: Rect) -> Rect {
        let l = min(x, o.x), t = min(y, o.y)
        return Rect(x: l, y: t, width: max(maxX, o.maxX) - l, height: max(maxY, o.maxY) - t)
    }
    /// The space between two boxes, side by side and one above the other. 0 where they overlap.
    func gaps(_ o: Rect) -> (across: Double, down: Double) {
        (max(0, o.x - maxX, x - o.maxX), max(0, o.y - maxY, y - o.maxY))
    }
}

/// Finds written sums on a page. It starts from an `=` or from a rule under numbers, so notes and drawings are never looked at closely.
public struct LineFinder: Sendable {
    public init() {}

    public func lines(in strokes: [InkStroke]) -> [InkLine] {
        let marks = strokes.enumerated().compactMap { InkMark($1, order: $0) }
        let level = marks.filter(\.isLevel)
        let signs = equals(marks.filter(\.isSlanted), marks)
        let taken = Set(signs.flatMap { $0.map(\.id) })
        // Growing a line asks for ink at one height, so keep it in order of height.
        let page = Ink(marks)
        var out = signs.compactMap { line(from: $0, page, signs: taken) }
        // Ink can only be in one line. Two that want the same ink are both too close to call.
        var owners: [StrokeID: Int] = [:]
        for l in out { for s in l.strokes { owners[s, default: 0] += 1 } }
        out.removeAll { $0.strokes.contains { owners[$0]! > 1 } }
        let used = Set(out.flatMap(\.strokes)).union(taken)
        for i in out.indices { out[i].loose.removeAll { used.contains($0) } }
        out += level.filter { !used.contains($0.id) }.compactMap { column(over: $0, page, used: used) }
        return out.sorted { ($0.middle, $0.frame.x) < ($1.middle, $1.frame.x) }
    }

    /// Ink sorted by its top, to find what is at some height without looking at the whole page.
    private struct Ink {
        let marks: [InkMark], tallest: Double
        init(_ m: [InkMark]) {
            marks = m.sorted { $0.box.y < $1.box.y }
            tallest = m.map(\.box.height).max() ?? 0
        }
        func between(_ top: Double, _ bottom: Double) -> ArraySlice<InkMark> {
            func first(_ y: Double) -> Int {
                var lo = 0, hi = marks.count
                while lo < hi { let m = (lo + hi) / 2; if marks[m].box.y < y { lo = m + 1 } else { hi = m } }
                return lo
            }
            let a = first(top - tallest), b = max(a, first(bottom))
            return marks[a..<b]
        }
    }

    // MARK: The equals sign

    private func equals(_ level: [InkMark], _ marks: [InkMark]) -> [[InkMark]] {
        var out: [[InkMark]] = marks.filter(\.isJoinedEquals).map { [$0] }
        let sorted = level.sorted { $0.box.y < $1.box.y }
        for (i, a) in sorted.enumerated() {
            for b in sorted[(i + 1)...] {
                if b.box.y - a.box.y > a.box.width * 2.4 { break }
                guard isPair(a, b) else { continue }
                // A third line above or below makes it something else, and so does ink across it, as in ≠.
                let both = a.box.union(b.box), gap = b.box.center.y - a.box.center.y
                let stack = sorted.contains { c in
                    c.id != a.id && c.id != b.id && (isPair(a, c) || isPair(c, b) || isPair(c, a) || isPair(b, c)) && abs(c.box.center.y - both.center.y) < gap * 2.2
                }
                let crossed = stack || marks.contains { c in
                    c.id != a.id && c.id != b.id && c.box.gaps(both) == (0, 0)
                        && c.points.contains { both.contains($0) } && c.box.width < both.width * 4
                }
                if !crossed { out.append([a, b]) }
            }
        }
        return out
    }
    private func isPair(_ a: InkMark, _ b: InkMark) -> Bool {
        let wide = max(a.box.width, b.box.width), narrow = min(a.box.width, b.box.width)
        let gap = b.box.center.y - a.box.center.y
        let shared = min(a.box.maxX, b.box.maxX) - max(a.box.x, b.box.x)
        // A steeper line only goes with one like it.
        guard a.isLevel && b.isLevel || abs(a.climb - b.climb) < 0.35 else { return false }
        return narrow > wide * 0.5 && shared > narrow * 0.55 && gap > wide * 0.08 && gap < wide * 1.15
    }

    // MARK: A line with an equals sign

    private func line(from sign: [InkMark], _ page: Ink, signs: Set<StrokeID>) -> InkLine? {
        let box = sign.dropFirst().reduce(sign[0].box) { $0.union($1.box) }, wide = box.width, middle = box.center.y
        let mine = Set(sign.map(\.id))
        // How tall the writing is, from the ink around the sign.
        let around = page.between(middle - wide * 3, middle + wide * 3).filter {
            !mine.contains($0.id) && $0.box.maxY > middle - wide * 3 && $0.box.maxX > box.x - wide * 8 && $0.box.x < box.maxX + wide * 5
                && !$0.isLevel && $0.box.height > wide * 0.4 && $0.box.height < wide * 5
        }
        // Ink level with the sign says more than ink above and below, which may be another line.
        let level = around.filter { $0.box.y < middle && $0.box.maxY > middle }
        let heights = (level.isEmpty ? Array(around) : level).map(\.box.height).sorted()
        guard !heights.isEmpty else { return nil }
        let h = min(max(heights[heights.count / 2], wide * 0.7), wide * 3)
        guard wide < h * 2.2 else { return nil }

        // The sums reach up and down for tall fractions, but no further than this.
        let close = page.between(middle - h * 5, middle + h * 5).filter { m in
            // A box or circle drawn around the sum is not part of it.
            !mine.contains(m.id) && !(m.box.x < box.x && m.box.maxX > box.maxX && m.box.y < box.y && m.box.maxY > box.maxY)
        }
        // "x = 5, y = 3" is two lines on one row.
        let row = close.filter { $0.box.y < middle + h * 0.75 && $0.box.maxY > middle - h * 0.9 }
        let others = row.filter { signs.contains($0.id) && abs($0.box.center.y - middle) < h * 0.6 }
        let after = others.filter { $0.box.x > box.maxX }.map(\.box.x).min(), before = others.filter { $0.box.maxX < box.x }.map(\.box.maxX).max()
        let end = after.flatMap { cut(row, signs, from: box.maxX, to: $0, h: h, middle: middle) }?.end ?? .infinity
        let start = before.flatMap { cut(row, signs, from: $0, to: box.x, h: h, middle: middle) }?.start ?? -.infinity
        let near = close.filter { $0.box.x >= start && $0.box.maxX <= end }
        let left = grow(from: box, middle: middle, h: h, near.filter { $0.box.center.x < box.center.x }, toRight: false, signs: signs)
        guard !left.isEmpty else { return nil }
        let right = grow(from: box, middle: middle, h: h, near.filter { $0.box.center.x > box.center.x }, toRight: true, signs: signs)
        // Ink that touches the sign on the right, or overlaps it, such as the tip of an arrow.
        let all = (left + right).sorted { $0.order < $1.order }
        // Two sums on one row, as in "x = 5, y = 6", cannot be told apart here.
        guard !all.contains(where: { signs.contains($0.id) }) else { return nil }

        // Ink further along the row, after a wide space: the sum may have started there.
        let first = all.map(\.box.x).min()!
        // More so if what was taken starts with a minus.
        let reach = h * (all.min { $0.box.x < $1.box.x }!.isLevel ? 5 : 3)
        let ahead = near.filter { $0.box.maxX < first + h * 0.3 && $0.box.maxX > first - reach && $0.box.y < middle + h * 0.4 && $0.box.maxY > middle - h * 0.4 && !all.map(\.id).contains($0.id) && !($0.isUpright && $0.box.height > h * 2.6) }
        // An underline is not part of the sum, unless something hangs from it.
        let taken = Set(all.map(\.id)), whole = all.reduce(box) { $0.union($1.box) }
        let rest = near.filter { !taken.contains($0.id) && !signs.contains($0.id) }
        let loose = rest.filter { m in
            guard (all + sign).contains(where: { let g = $0.box.gaps(m.box); return g.down < h * 0.35 && g.across < h * 0.35 }) || whole.contains(m.box.center) else { return false }
            guard m.isLevel, m.box.width > h * 1.2, m.box.center.y > whole.maxY - h * 0.2 else { return true }
            return rest.contains { $0.id != m.id && !$0.isLevel && $0.box.center.y > m.box.y && $0.box.gaps(m.box).down < h * 0.5 && $0.box.gaps(m.box).across == 0 }
        }

        let digits = left.filter { !$0.isLevel && $0.box.height > h * 0.6 && $0.box.height < h * 1.5 && $0.box.y < middle && $0.box.maxY > middle }
        let bottoms = digits.map(\.box.maxY).sorted(), tall = digits.map(\.box.height).sorted()
        let height = tall.isEmpty ? h : tall[tall.count / 2]
        let baseline = bottoms.isEmpty ? middle + height * 0.5 : bottoms[bottoms.count / 2]
        var strokes = (all + sign).sorted { $0.order < $1.order }
        var line = InkLine(kind: right.isEmpty ? .sum : .statement, strokes: [], sign: sign.map(\.id), frame: whole,
                           answer: AnswerPlace(x: box.maxX + height * 0.35, baseline: baseline, height: height, endsAtX: false), size: height, middle: middle)
        let label = label(left, baseline: baseline, h: height)
        if label.isSure {
            strokes.removeAll { m in label.marks.contains { $0.id == m.id } }
            line.frame = strokes.dropFirst().reduce(strokes[0].box) { $0.union($1.box) }
        } else { line.maybeLabel = label.marks.map(\.id) }
        line.strokes = strokes.map(\.id)
        line.loose = (loose + ahead.filter { m in !loose.contains { $0.id == m.id } }).map(\.id)
        return line
    }

    /// Between two equals signs on one row: where the first line ends and the second begins. Nil without one clearly wide space.
    private func cut(_ row: [InkMark], _ signs: Set<StrokeID>, from: Double, to: Double, h: Double, middle: Double) -> (end: Double, start: Double)? {
        let marks = row.filter { !signs.contains($0.id) && $0.box.center.x > from && $0.box.center.x < to }.sorted { $0.box.x < $1.box.x }
        var gaps: [(wide: Double, at: Int)] = [], edge = marks.first?.box.maxX ?? 0
        for (i, m) in marks.enumerated().dropFirst() { gaps.append((m.box.x - edge, i)); edge = max(edge, m.box.maxX) }
        gaps.sort { $0.wide > $1.wide }
        guard let g = gaps.first, g.wide > h * 0.4, gaps.count < 2 || g.wide > gaps[1].wide * 1.5 else { return nil }
        var front = marks[..<g.at]
        // The comma between them belongs to neither.
        if front.count > 1, let c = front.last, c.box.height < h * 0.5, c.box.width < h * 0.35, c.box.center.y > middle + h * 0.25 { front.removeLast() }
        return (front.map(\.box.maxX).max()! + h * 0.01, marks[g.at...].map(\.box.x).min()!)
    }

    /// A number and a dot in front, then a wide space, as in "1. 5 + 5 =". Read as part of the sum it would be 1.5.
    private func label(_ marks: [InkMark], baseline: Double, h: Double) -> (marks: [InkMark], isSure: Bool) {
        let sorted = marks.sorted { $0.box.x < $1.box.x }
        // A dash with a wide space after it may be the bullet of a list, or a minus. Only the person knows.
        if sorted.count > 1, sorted[0].isLevel, sorted[0].box.width < h, sorted[1].box.x - sorted[0].box.maxX > h * 0.85 { return ([sorted[0]], false) }
        guard let i = sorted.firstIndex(where: { dot in
            max(dot.box.width, dot.box.height) < h * 0.25 && abs(dot.box.center.y - baseline) < h * 0.3
                // Not the dot of ! or ÷, which has ink above it.
                && !marks.contains { $0.id != dot.id && $0.box.center.y < dot.box.y && $0.box.gaps(dot.box).across < h * 0.12 && $0.box.width < h * 0.9 && ($0.isLevel || $0.box.width < h * 0.3) && $0.box.maxY < dot.box.y - h * 0.1 }
        }),
              i > 0, i < 6, i + 1 < sorted.count else { return ([], false) }
        let front = sorted[...i], rest = sorted[(i + 1)...]
        // Only digits: ink as tall as the writing, close together.
        guard zip(front, front.dropFirst()).allSatisfy({ $1.box.x - $0.box.maxX < h * 0.5 }) else { return ([], false) }
        let gap = rest.map(\.box.x).min()! - front.map(\.box.maxX).max()!
        guard gap > h * 0.45 else { return ([], false) }
        return (Array(front), gap > h * 0.95)
    }

    /// Takes in ink step by step, away from the sign.
    private func grow(from sign: Rect, middle: Double, h: Double, _ near: [InkMark], toRight: Bool, signs: Set<StrokeID>) -> [InkMark] {
        var rest = near, out: [InkMark] = [], edge = toRight ? sign.maxX : sign.x, axis = middle
        var bars: [InkMark] = []
        func gap(_ b: Rect) -> Double { toRight ? b.x - edge : edge - b.maxX }

        /// Moves the ink that fits from `rest` into the line.
        func take(_ fits: (InkMark) -> Bool) -> Bool {
            let found = rest.filter(fits)
            guard !found.isEmpty else { return false }
            let ids = Set(found.map(\.id))
            rest.removeAll { ids.contains($0.id) }
            out += found
            for m in found { edge = toRight ? max(edge, m.box.maxX) : min(edge, m.box.x) }
            return true
        }

        while true {
            // The next ink on the line itself.
            let next = rest.filter { $0.box.y < axis + h * 0.28 && $0.box.maxY > axis - h * 0.28 && gap($0.box) < h * 1.6 }
                .min { gap($0.box) < gap($1.box) }
            if let next {
                // A table's side, or the edge of a drawing, ends the line.
                if next.isUpright, next.box.height > h * 2.6 { return out }
                if next.box.height > h * 7 { return out }
                _ = take { $0.id == next.id }
                // Follow writing that climbs or falls.
                if !next.isLevel, next.box.height > h * 0.6, next.box.height < h * 1.6, next.box.y < axis - h * 0.2, next.box.maxY > axis + h * 0.2 {
                    axis = axis * 0.7 + next.box.center.y * 0.3
                }
                if next.isLevel, next.box.width > h * 0.45 { bars.append(next) }
                // Everything under a root sign or between tall brackets.
                if next.box.height > h * 0.8, next.box.width > h * 0.8 { _ = take { next.box.contains($0.box.center) } }
                continue
            }
            // What is above and below a fraction line.
            if let bar = bars.popLast() {
                let limit = bar.box.width < h * 0.75 ? h * 0.4 : h * 0.75
                func side(_ up: Bool) -> [InkMark] {
                    var found: [InkMark] = [], left = (rest + out).filter {
                        $0.id != bar.id && $0.box.center.x > bar.box.x - h * 0.3 && $0.box.center.x < bar.box.maxX + h * 0.3
                            && (up ? $0.box.center.y < bar.box.center.y : $0.box.center.y > bar.box.center.y)
                    }
                    while true {
                        let more = left.filter { m in
                            (up ? bar.box.y - m.box.maxY : m.box.y - bar.box.maxY) < limit
                                || found.contains { let g = $0.box.gaps(m.box); return g.down < h * 0.45 && g.across < h * 0.8 }
                        }
                        if more.isEmpty { return found }
                        found += more
                        let ids = Set(more.map(\.id))
                        left.removeAll { ids.contains($0.id) }
                    }
                }
                let above = side(true), below = side(false)
                let hasInk = { (m: [InkMark]) in m.contains { max($0.box.width, $0.box.height) > h * 0.3 } }
                if hasInk(above), hasInk(below) {
                    let ids = Set((above + below).map(\.id))
                    _ = take { ids.contains($0.id) }
                }
                continue
            }
            // Parts of a symbol that is here already, such as the foot of a 1.
            let parts = take { m in
                m.box.height < h * 1.6 && m.box.width < h * 1.2 && out.contains { let g = $0.box.gaps(m.box); return g.down < h * 0.12 && g.across < h * 0.12 && !$0.isLevel }
            }
            if parts { continue }
            // Powers, and small numbers low down, next to ink already taken.
            let raised = take { m in
                guard m.box.height < h * 1.2, max(m.box.width, m.box.height) > h * 0.12 || !m.isLevel else { return false }
                let high = m.box.maxY <= axis + h * 0.1 && m.box.maxY > axis - h * 0.95 && m.box.center.y > axis - h * 1.6
                let low = m.box.y >= axis - h * 0.1 && m.box.y < axis + h * 0.55 && m.box.center.y < axis + h * 0.95
                guard high || low else { return false }
                return gap(m.box) < h * 0.9 && (out.contains { let g = $0.box.gaps(m.box); return g.across < h * 0.5 && g.down < h * 0.45 }
                    || (gap(m.box) >= 0 && high))
            }
            if raised { continue }
            // Dots: a decimal point, the dot of an i, of ! and of ÷.
            let dots = take { m in
                max(m.box.width, m.box.height) < h * 0.4 && gap(m.box) < h * 0.7
                    && out.contains { let g = $0.box.gaps(m.box); return g.across < h * 0.6 && g.down < h * 0.45 }
            }
            if !dots { return out }
        }
    }

    // MARK: A column

    private func column(over rule: InkMark, _ page: Ink, used: Set<StrokeID>) -> InkLine? {
        let r = rule.box
        guard r.width >= 12 else { return nil }
        func isOver(_ m: InkMark) -> Bool { m.id != rule.id && m.box.center.x > r.x - r.width * 0.25 && m.box.center.x < r.maxX + r.width * 0.15 }
        // The nearest row says how tall the writing is.
        let close = page.between(r.y - r.width * 3, r.y).filter { isOver($0) && !$0.isLevel && $0.box.maxY < r.maxY + 3 && $0.box.maxY > r.y - r.width * 3 && $0.box.height > 5 }
        guard let last = close.max(by: { $0.box.maxY < $1.box.maxY }) else { return nil }
        let bottom = close.filter { $0.box.maxY > last.box.maxY - last.box.height * 0.6 }.map(\.box.height).sorted()
        let h = bottom[bottom.count - 1]
        guard r.y - last.box.maxY < h, r.width > h * 0.8 else { return nil }

        // Tall ink makes the rows. Signs and dots join the row they are level with.
        let area = page.between(r.y - h * 16, r.maxY + h * 2)
        let over = area.filter { isOver($0) && $0.box.center.y < r.center.y }
        var rows: [[InkMark]] = []
        for m in over.filter({ !$0.isLevel && $0.box.height > h * 0.55 }).sorted(by: { $0.box.center.y > $1.box.center.y }) {
            func y(_ row: [InkMark]) -> Double { row.map(\.box.center.y).reduce(0, +) / Double(row.count) }
            if let row = rows.last, y(row) - m.box.center.y < h * 0.6 { rows[rows.count - 1].append(m); continue }
            if let row = rows.last {
                let top = row.map(\.box.y).min()!
                // A wide space ends the column.
                if top - m.box.maxY > h * 1.1 { break }
            }
            rows.append([m])
        }
        guard rows.count >= 2, rows.count <= 12 else { return nil }
        let boxes = rows.map { $0.dropFirst().reduce($0[0].box) { $0.union($1.box) } }
        for m in over where m.isLevel || m.box.height <= h * 0.55 {
            guard let i = boxes.indices.first(where: { m.box.center.y > boxes[$0].y - h * 0.15 && m.box.center.y < boxes[$0].maxY + h * 0.3 }) else {
                // Loose ink among the rows, such as another rule or a carried 1.
                if m.box.center.y > boxes.last!.y - h * 1.1 { return nil }
                continue
            }
            // A line wider than a minus sign is another rule.
            if m.isLevel, m.box.width > h * 1.2 { return nil }
            rows[i].append(m)
        }
        let taken = Set(rows.flatMap { $0.map(\.id) }), frames = rows.map { $0.dropFirst().reduce($0[0].box) { $0.union($1.box) } }
        guard taken.isDisjoint(with: used) else { return nil }
        let whole = frames.dropFirst().reduce(frames[0]) { $0.union($1) }
        // Numbers line up on the right, over the rule.
        let ends = frames.map(\.maxX)
        guard ends.max()! - ends.min()! < h * 1.1, whole.width < r.width + h * 1.6, r.width < whole.width + h * 3 else { return nil }
        for m in area where m.id != rule.id && !taken.contains(m.id) {
            // More writing beside a row: these are words with a line under them. A side line: this is a table.
            if frames.contains(where: { let g = $0.gaps(m.box); return g.down == 0 && g.across < h * 0.9 }) { return nil }
            // Already answered.
            let g = r.gaps(m.box)
            if m.box.center.y > r.center.y, g.across < h * 0.3, g.down < h * 1.3 { return nil }
        }
        let order = rows.map { $0.sorted { $0.order < $1.order } }.reversed()
        let size = whole.union(r)
        return InkLine(kind: .column(order.map { $0.map(\.id) }), strokes: order.flatMap { $0 }.sorted { $0.order < $1.order }.map(\.id),
                       sign: [rule.id], frame: size,
                       answer: AnswerPlace(x: ends.sorted()[ends.count / 2], baseline: r.maxY + h * 1.35, height: h, endsAtX: true), size: h, middle: size.center.y)
    }
}
