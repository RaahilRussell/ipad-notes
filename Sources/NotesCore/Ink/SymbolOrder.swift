/// The model says what it read, not where. This works out which strokes belong to which token,
/// by splitting the ink into symbols in the order LaTeX has them. No answer unless the two agree.
enum SymbolOrder {
    struct Symbol {
        var marks: [InkMark]
        var box: Rect { marks.dropFirst().reduce(marks[0].box) { $0.union($1.box) } }
    }

    /// The strokes of each token. Tokens with no ink, such as braces, are left out.
    static func match(_ tokens: [String], to marks: [InkMark], size h: Double) -> [Int: Symbol]? {
        var places: [Int] = [], i = 0
        while i < tokens.count {
            let t = tokens[i]
            if ["{", "}", "^", "_", "\\left", "\\right"].contains(t) || LatexSource.spaces.contains(t) { i += 1; continue }
            // The small number of a root is written before the sign and read after it.
            if t == "\\sqrt", i + 1 < tokens.count, tokens[i + 1] == "[" { return nil }
            let word = LatexSource.functions[String(t.dropFirst())] != nil && t.hasPrefix("\\") && t != "\\sqrt"
            places += Array(repeating: i, count: word ? t.count - 1 : 1)
            i += 1
        }
        let symbols = split(marks, h, depth: 0)
        guard places.count == symbols.count else { return nil }
        var out: [Int: Symbol] = [:]
        for (p, s) in zip(places, symbols) {
            let small = max(s.box.width, s.box.height) < h * 0.45, isLevel = s.marks.count == 1 && s.marks[0].isLevel
            switch tokens[p] {
            case ".", ",", "\\cdot": guard small else { return nil }
            case "-", "\\frac": guard isLevel else { return nil }
            case "=": guard s.marks.count == 2 || s.marks[0].isJoinedEquals else { return nil }
            case let t where LatexSource.isDigit(t): guard !small, !isLevel else { return nil }
            default: break
            }
            out[p] = Symbol(marks: (out[p]?.marks ?? []) + s.marks)
        }
        return out
    }

    private static func split(_ marks: [InkMark], _ h: Double, depth: Int) -> [Symbol] {
        guard !marks.isEmpty else { return [] }
        guard depth < 12 else { return [Symbol(marks: marks)] }
        var rest = marks, parts: [(x: Double, symbols: [Symbol])] = []
        // The widest first, so a fraction inside a fraction stays inside.
        for m in marks.sorted(by: { $0.box.width > $1.box.width }) where rest.contains(where: { $0.id == m.id }) {
            let others = rest.filter { $0.id != m.id }
            if m.isLevel {
                let over = others.filter { $0.box.center.x > m.box.x - h * 0.3 && $0.box.center.x < m.box.maxX + h * 0.3 }
                let up = over.filter { $0.box.maxY < m.box.center.y + h * 0.12 && $0.box.center.y < m.box.y }
                let down = over.filter { $0.box.y > m.box.center.y - h * 0.12 && $0.box.center.y > m.box.maxY }
                func isTall(_ g: [InkMark]) -> Bool { g.contains { max($0.box.width, $0.box.height) > h * 0.35 } }
                guard isTall(up), isTall(down) else { continue }
                parts.append((m.box.x, [Symbol(marks: [m])] + split(up, h, depth: depth + 1) + split(down, h, depth: depth + 1)))
                let ids = Set((up + down).map(\.id) + [m.id])
                rest.removeAll { ids.contains($0.id) }
            } else if m.box.width > h * 0.8, m.box.height > h * 0.7 {
                let inside = others.filter { m.box.contains($0.box.center) && $0.box.x > m.box.x + h * 0.15 }
                guard !inside.isEmpty else { continue }
                parts.append((m.box.x, [Symbol(marks: [m])] + split(inside, h, depth: depth + 1)))
                let ids = Set(inside.map(\.id) + [m.id])
                rest.removeAll { ids.contains($0.id) }
            }
        }
        var symbols: [Symbol] = []
        for m in rest.sorted(by: { $0.box.x < $1.box.x }) {
            if let l = symbols.last, isOne(l, m, h) { symbols[symbols.count - 1].marks.append(m) } else { symbols.append(Symbol(marks: [m])) }
        }
        return (parts + symbols.map { ($0.box.x, [$0]) }).sorted { $0.x < $1.x }.flatMap(\.symbols)
    }

    /// Strokes above each other or touching are one symbol.
    private static func isOne(_ s: Symbol, _ m: InkMark, _ h: Double) -> Bool {
        let a = s.box, shared = min(a.maxX, m.box.maxX) - max(a.x, m.box.x)
        if shared > min(max(a.width, 1), max(m.box.width, 1)) * 0.4 { return true }
        // The dot of ! or i, beside the end of a slanted line.
        for (dot, line) in [(m, s.marks[0]), (s.marks[0], m)] where s.marks.count == 1 {
            guard max(dot.box.width, dot.box.height) < h * 0.25, line.box.height > h * 0.35, line.box.width < line.box.height * 0.6 else { continue }
            guard dot.box.y > line.box.maxY - h * 0.05 || dot.box.maxY < line.box.y + h * 0.05 else { continue }
            let end = line.points.min { $0.distance(to: dot.box.center) < $1.distance(to: dot.box.center) }!
            if abs(end.x - dot.box.center.x) < h * 0.2 { return true }
        }
        guard shared > -h * 0.08 else { return false }
        return s.marks.contains { l in m.points.contains { Geometry.distance($0, toPath: l.points) < h * 0.05 } }
    }
}
