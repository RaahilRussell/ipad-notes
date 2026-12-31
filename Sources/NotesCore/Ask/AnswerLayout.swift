import Foundation

extension Answer {
    /// How high some words are when drawn at a size, in a width. The app knows, because it has the fonts.
    public typealias Measure = (_ text: String, _ size: Double, _ bold: Bool, _ width: Double) -> Double

    /// Whole new pages with the answer. Every word is on one of them.
    public func pages(size: PageSize, paper: Paper, label: String, measure: Measure) -> [Page] {
        let side = max(28, min(64, size.width * 0.08)), wide = size.width - 2 * side, bottom = size.height - side
        var all: [Page] = [], page = Page(size: size, paper: paper), y = side
        func turn() { all.append(page); page = Page(size: size, paper: paper); y = side }
        func put(_ s: String, _ points: Double, bold: Bool = false, color: UInt32 = 0x26231F) {
            let h = measure(s, points, bold, wide)
            var t = TextBox(frame: Rect(x: side, y: y, width: wide, height: h), text: s)
            (t.size, t.bold, t.color) = (points, bold, RGBA(hex: color))
            page.items.append(.text(t))
            y += h
        }
        put(label, 12, color: 0x5F5A52)
        y += 6
        // Lines between two headings are one box, so they can be edited and moved together.
        var body: [String] = []
        func flush() {
            var left = body[...]
            body = []
            while !left.isEmpty {
                var n = left.count, text = left.joined(separator: "\n")
                if y + measure(text, 16, false, wide) > bottom {
                    // As many lines as fit. More lines are never less high, so half the way each time is enough.
                    var low = 0, high = n
                    while low < high { let m = (low + high + 1) / 2; if y + measure(left.prefix(m).joined(separator: "\n"), 16, false, wide) <= bottom { low = m } else { high = m - 1 } }
                    n = low
                    if n == 0 {
                        if y > side { turn(); continue }
                        // One line that is longer than a page.
                        let line = Array(left.removeFirst())
                        var a = 1, b = line.count
                        while a < b { let m = (a + b + 1) / 2; if measure(String(line.prefix(m)), 16, false, wide) <= bottom - side { a = m } else { b = m - 1 } }
                        if a < line.count, let space = line.prefix(a).lastIndex(of: " "), space > 0 { a = space + 1 }
                        put(String(line.prefix(a)), 16)
                        if a < line.count { left = [String(line[a...])] + left }
                        continue
                    }
                    text = left.prefix(n).joined(separator: "\n")
                }
                put(text, 16)
                left = left.dropFirst(n)
                if !left.isEmpty { turn() }
            }
            y += 14
        }
        for b in blocks {
            switch b {
            case .title(let s), .heading(let s):
                if !body.isEmpty { flush() }
                let points = if case .title = b { 26.0 } else { 19.0 }
                // A heading stays with the line after it. One as long as a page is only text.
                let h = measure(s, points, true, wide)
                guard h < (bottom - side) / 2 else { body.append(s); continue }
                if y + h + 40 > bottom, y > side { turn() }
                put(s, points, bold: true)
                y += 6
            default: body += Self.line(b)
            }
        }
        if !body.isEmpty { flush() }
        all.append(page)
        return all
    }
    /// As one text, for a box beside the writing.
    public func text(label: String) -> String {
        var out: [String] = []
        for b in blocks {
            switch b {
            case .title(let s), .heading(let s): if !out.isEmpty { out.append("") }; out.append(s)
            default: out += Self.line(b)
            }
        }
        return (out + ["", label]).joined(separator: "\n")
    }
    private static func line(_ b: Block) -> [String] {
        switch b {
        case .title(let s), .heading(let s), .text(let s): [s]
        case .bullet(let s, let level): [String(repeating: "    ", count: level) + "•  " + s]
        case .math(let s): ["        " + s]
        case .code(let s): s.components(separatedBy: "\n")
        }
    }
}

/// Which parts of a page are empty, in small squares.
public struct FreeSpace: Sendable {
    public let columns: Int, rows: Int, cell: Double
    /// How many squares above and to the left of each corner have something in them.
    private var sums: [Int]
    public init?(columns: Int, rows: Int, cell: Double, taken: [Bool]) {
        guard columns > 0, rows > 0, cell > 0, taken.count == columns * rows else { return nil }
        (self.columns, self.rows, self.cell) = (columns, rows, cell)
        sums = Array(repeating: 0, count: (columns + 1) * (rows + 1))
        for r in 0..<rows { for c in 0..<columns {
            sums[(r + 1) * (columns + 1) + c + 1] = sums[r * (columns + 1) + c + 1] + sums[(r + 1) * (columns + 1) + c] - sums[r * (columns + 1) + c] + (taken[r * columns + c] ? 1 : 0)
        } }
    }
    private func isFree(_ c: Int, _ r: Int, _ w: Int, _ h: Int) -> Bool {
        let k = columns + 1
        return sums[(r + h) * k + c + w] - sums[r * k + c + w] - sums[(r + h) * k + c] + sums[r * k + c] == 0
    }
    /// The empty place of this size closest to a point, with a square of room around it. Nil if there is none.
    public func place(width: Double, height: Double, near p: Point) -> Rect? {
        let w = Int((width / cell).rounded(.up)) + 2, h = Int((height / cell).rounded(.up)) + 2
        guard w <= columns, h <= rows else { return nil }
        var best: (Double, Rect)?
        for r in 0...(rows - h) { for c in 0...(columns - w) where isFree(c, r, w, h) {
            let f = Rect(x: Double(c + 1) * cell, y: Double(r + 1) * cell, width: width, height: height)
            // From the point to the nearest edge, and then the middle, so that it lines up with what was circled.
            let dx = max(f.x - p.x, 0, p.x - f.maxX), dy = max(f.y - p.y, 0, p.y - f.maxY), far = hypot(dx, dy) + f.center.distance(to: p) * 0.01
            if best == nil || far < best!.0 { best = (far, f) }
        } }
        return best?.1
    }
}
