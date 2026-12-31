/// A page's written sums, kept up to date. Only lines whose ink changed are read again.
public struct InkPage: Sendable {
    public struct Line: Sendable {
        public var line: InkLine, result: InkResult
    }
    /// A typed line on the same page. Names pass between typed and written lines, top to bottom.
    public struct Typed: Hashable, Sendable {
        public var frame: Rect, source: String
        public init(frame: Rect, source: String) { self.frame = frame; self.source = source }
    }

    public private(set) var lines: [Line] = []
    /// How many times the reader was asked, in all.
    public private(set) var reads = 0
    /// The reader could not run on some line in the last update. Say so, or missing answers look like bad writing.
    public private(set) var readerFailed = false
    public var judge = InkJudge()
    /// What was read, by the strokes in it.
    private var kept: [[InkStroke]: [InkReading]] = [:]
    private enum Entry { case written(InkLine), typed(Typed) }
    public init() {}

    /// Give it all the page's pen strokes, in the order they were written, and the lines typed on earlier pages.
    /// A line the reader fails on stays silent and is tried again next time. A cancelled task throws.
    public mutating func update(_ strokes: [InkStroke], typed: [Typed] = [], before: [String] = [], degrees: Bool = false, with reader: some InkReader) throws {
        readerFailed = false
        let found = LineFinder().lines(in: strokes)
        let byID = Dictionary(strokes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var used: [[InkStroke]: [InkReading]] = [:]
        func read(_ ids: [StrokeID], sign: [StrokeID] = []) throws -> [InkReading] {
            let ink = ids.compactMap { byID[$0] }.flatMap { sign == [$0.id] ? $0.asTwoLines : [$0] }
            if let r = used[ink] ?? kept[ink] { used[ink] = r; return r }
            reads += 1
            do {
                let r = try reader.read(ink)
                used[ink] = r
                return r
            } catch let stop as CancellationError {
                // Keep what is done, so it is not read twice.
                kept.merge(used) { a, _ in a }
                throw stop
            } catch { readerFailed = true; return [] }
        }

        var entries = found.map { (y: $0.middle, h: $0.size, x: $0.frame.x, entry: Entry.written($0)) }
        entries += typed.map { ($0.frame.center.y, $0.frame.height, $0.frame.x, .typed($0)) }
        // Top to bottom, then left to right where two are on one row.
        entries.sort { ($0.y, $0.x) < ($1.y, $1.x) }
        var rows: [[(y: Double, h: Double, x: Double, entry: Entry)]] = []
        for e in entries {
            if let f = rows.last?.first, e.y - f.y < min(e.h, f.h) / 2 { rows[rows.count - 1].append(e) } else { rows.append([e]) }
        }

        var above = before, out: [Line] = [], starts: [Int: [String]] = [:]
        for e in rows.flatMap({ $0.sorted { $0.x < $1.x } }) {
            switch e.entry {
            case .typed(let t): above.append(t.source)
            case .written(var line):
                var result: InkResult
                if case .column(let parts) = line.kind {
                    result = judge.judgeColumn(line, try parts.map { try read($0) }, above: above, degrees: degrees)
                } else {
                    let first = try read(line.strokes, sign: line.sign)
                    result = judge.judge(line, first, strokes: line.strokes.compactMap { byID[$0] }, above: above, degrees: degrees)
                    if !result.isSure, !line.loose.isEmpty || WordsBefore.mayBe(in: first), let rest = try WordsBefore.removed(from: line, strokes, known: InkJudge.names(above, degrees: degrees), read: { try read($0) }) {
                        let sum = judge.judge(rest, try read(rest.strokes, sign: rest.sign), strokes: rest.strokes.compactMap { byID[$0] }, above: above, degrees: degrees)
                        if sum.isSure || sum.isAsking { line = rest; result = sum }
                    }
                }
                starts[out.count] = above
                above += result.below
                out.append(Line(line: line, result: result))
            }
        }
        // x + y = may be written before x = 5 is, further down. A letter with one value on the page has that value.
        var setBelow: [String: [String]] = [:]
        // One that could not be read counts too, or an older value would be used in its place. So does a typed one, though it only speaks for what is under it.
        for s in out.flatMap(\.result.below) + typed.map(\.source) {
            if let i = s.firstIndex(of: "="), s.index(after: i) < s.endIndex { setBelow[s[..<i].filter { !$0.isWhitespace }, default: []].append(s) }
        }
        let isTyped = Set(typed.map(\.source))
        for i in out.indices {
            guard case .sum = out[i].line.kind, case .unsolved(.math(.unknownName)) = out[i].result.verdict, let before = starts[i] else { continue }
            let known = InkJudge.names(before, degrees: degrees), more = setBelow.filter { $0.value.count == 1 && !$0.value[0].hasSuffix("=?") && !isTyped.contains($0.value[0]) && !known.contains($0.key) }.sorted { $0.key < $1.key }.flatMap(\.value)
            guard !more.isEmpty else { continue }
            let line = out[i].line
            let new = judge.judge(line, try read(line.strokes, sign: line.sign), strokes: line.strokes.compactMap { byID[$0] }, above: before + more, degrees: degrees)
            if new.isSure || new.isAsking { out[i].result = new }
        }
        kept = used
        lines = out
    }
}
