import Foundation

/// Why a line that was read cannot be worked out.
public enum InkTrouble: Hashable, Sendable {
    case math(MathError), reading(InkProblem)

    public var message: String {
        switch self {
        case .math(let e): e.message
        case .reading(.notUnderstood): "I can't read this as math"
        case .reading(.notSupported(_, let what)): "I can't work out “\(what)” here yet"
        case .reading(.ambiguous): "This can mean two things. Add a sign or brackets"
        }
    }
}

public enum InkVerdict: Sendable {
    case answer(Quantity, exact: String?)
    case set(name: String, Quantity)
    case graph(GraphFunction)
    /// Not sure of these strokes, so no answer.
    case unclear([StrokeID])
    case unsolved(InkTrouble)
    /// Probably not math. Show nothing.
    case silent
}

public struct InkResult: Sendable {
    public var verdict: InkVerdict
    /// What was read, for `NotebookMath`, and as LaTeX. Nil if there is nothing sensible to show.
    public var source: String?, latex: String?
    /// What lines below must know. If `x = …` could not be read, an older x must not be used either.
    public var below: [String] = []

    var isSure: Bool { switch verdict { case .answer, .set, .graph: true; default: false } }
    var isAsking: Bool { if case .unclear = verdict { true } else { false } }
}

/// Decides if a reading is sure enough to answer. When in doubt it says so, or says nothing.
public struct InkJudge: Sendable {
    /// Every token must be at least this sure. The model was trained to be about 0.9 sure at best.
    /// Set without the model at hand, so to be checked against real writing.
    public var leastSure = 0.6
    /// Another reading with a different meaning must be this many times less likely.
    public var margin = 20.0
    public init() {}

    /// `above` holds the lines before this one, written and typed, in page order.
    public func judge(_ line: InkLine, _ readings: [InkReading], strokes: [InkStroke], above: [String] = [], degrees: Bool = false) -> InkResult {
        guard let best = readings.first, best.isFinished, !best.tokens.isEmpty, best.score.isFinite else { return InkResult(verdict: .silent) }
        let known = Self.names(above, degrees: degrees), tokens = Self.plain(best.tokens.map(\.latex), known)
        func translate(_ r: InkReading) -> InkSource? { try? LatexSource.read(Self.plain(r.tokens.map(\.latex), known), known: known, degrees: degrees) }
        var out = InkResult(verdict: .silent, latex: best.latex)
        // Whatever name this may set is no longer safe to use, unless it is set below.
        out.below = readings.filter(\.isFinished).compactMap { Self.nameSet($0.tokens.map(\.latex)) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }.map { $0 + "=?" }
        let endsInSign = tokens.last == "="
        guard endsInSign == (line.kind == .sum) else { return out }

        let mine = Set(line.strokes), marks = strokes.enumerated().filter { mine.contains($1.id) }.compactMap { InkMark($1, order: $0) }
        let places = SymbolOrder.match(tokens, to: marks, size: line.size)
        var doubts = doubts(readings, translate)
        doubts.formUnion(misplaced(tokens, places))
        // 5s with a value for S: seconds, or five times S?
        for (i, t) in best.tokens.map(\.latex).enumerated() where i > 0 && t != tokens[i] && UnitName(rawValue: t) != nil && LatexSource.isDigit(tokens[i - 1]) { doubts.insert(i) }
        var unsure = strokesOf(doubts, tokens.count, places, all: line.strokes)
        if !line.maybeLabel.isEmpty { unsure = doubts.isEmpty ? line.maybeLabel : unsure }
        unsure += line.loose
        // An "=" in one stroke looks like a flat z.
        if line.sign.count == 1, known.contains("z") { unsure += line.sign }
        let isUnsure = !unsure.isEmpty
        // A page of notes has many letters the reader is unsure of. A sum has a few symbols at most.
        let isLetterSum = Self.isLetterSum(tokens, known)
        let mayAsk = doubts.count <= max(2, tokens.count / 3) && (tokens.contains(where: LatexSource.isDigit) || isLetterSum && tokens.allSatisfy { !LatexSource.isLetter($0) || known.contains($0) })

        let source: InkSource
        do { source = try LatexSource.read(tokens, known: known, degrees: degrees) } catch let problem as InkProblem {
            guard endsInSign, Self.looksLikeMath(tokens, known) else { return out }
            if isUnsure { if mayAsk { out.verdict = .unclear(unsure) } } else {
                if case .ambiguous(let at) = problem { out.verdict = .unclear(strokesOf([at], tokens.count, places, all: line.strokes)) }
                else { out.verdict = .unsolved(.reading(problem)) }
            }
            return out
        } catch { return out }
        // Nobody starts a sum with a plus. Its beginning was missed.
        if source.text.hasPrefix("+"), !isUnsure { out.verdict = mayAsk ? .unclear(line.strokes) : .silent; return out }
        guard !source.hasWords, !Self.isBare(source.text) else { return out }
        out.source = source.text

        let hasDigit = source.text.contains(where: \.isNumber)
        let result = NotebookMath.solve(above + [source.text], degrees: degrees).last ?? .empty
        switch result {
        case .answer(let q, let exact): out.verdict = isUnsure ? (mayAsk || !hasDigit ? .unclear(unsure) : .silent) : .answer(q, exact: exact)
        case .set(let name, let q):
            out.verdict = isUnsure ? (mayAsk ? .unclear(unsure) : .silent) : .set(name: name, q)
            if !isUnsure { out.below = [source.text] }
        case .function(let f):
            out.verdict = isUnsure ? (mayAsk ? .unclear(unsure) : .silent) : .graph(f)
            if !isUnsure { out.below = [source.text] }
        case .error(.unknownName) where !endsInSign || !(hasDigit || isLetterSum): out.source = nil
        // x + y = is clearly a sum, so it says which letter has no value yet.
        case .error(let e): if hasDigit || isLetterSum && !isUnsure { out.verdict = isUnsure ? (mayAsk ? .unclear(unsure) : .silent) : .unsolved(.math(e)) }
        case .empty, .text: out.source = nil
        }
        return out
    }

    /// Each row was read on its own.
    public func judgeColumn(_ line: InkLine, _ rows: [[InkReading]], above: [String] = [], degrees: Bool = false) -> InkResult {
        guard case .column(let ink) = line.kind, ink.count == rows.count else { return InkResult(verdict: .silent) }
        let known = Self.names(above, degrees: degrees)
        var text = "", isSum = false, unsure: [StrokeID] = [], out = InkResult(verdict: .silent)
        for (k, readings) in rows.enumerated() {
            guard let best = readings.first, best.isFinished, let row = try? LatexSource.columnRow(best.tokens.map(\.latex), known: known),
                  row.value.contains(where: { $0.isNumber || $0 == "." }) || known.contains(row.value) else { return out }
            let isDoubted = !doubts(readings) { r in
                (try? LatexSource.columnRow(r.tokens.map(\.latex), known: known)).map { InkSource(text: String($0.sign ?? "+") + $0.value, form: .sum) }
            }.isEmpty
            if isDoubted { unsure += ink[k] }
            // 6 ÷ 2x is not 6 ÷ 2 × x.
            let value = row.value.allSatisfy { $0.isNumber || $0 == "." || $0 == "," } ? row.value : "(" + row.value + ")"
            if k == 0 {
                guard row.sign == nil || row.sign == "+" || row.sign == "-" else { return out }
                text = (row.sign == "-" ? "-" : "") + value
                isSum = row.sign == "-"
            } else {
                let sign = row.sign ?? "+", isTimes = sign == "*" || sign == "/"
                if isTimes, isSum { text = "(" + text + ")" }
                text += String(sign) + value
                isSum = !isTimes
            }
        }
        out.source = text + "="
        out.latex = rows.compactMap { $0.first?.latex }.joined(separator: " \\\\ ")
        if !unsure.isEmpty { out.verdict = .unclear(unsure); return out }
        switch NotebookMath.solve(above + [text + "="], degrees: degrees).last {
        case .answer(let q, let exact)?: out.verdict = .answer(q, exact: exact)
        case .error(let e)?: out.verdict = .unsolved(.math(e))
        default: out.source = nil
        }
        return out
    }

    // MARK: Doubt

    /// The tokens that are not sure, or that another likely reading has differently.
    private func doubts(_ readings: [InkReading], _ translate: (InkReading) -> InkSource?) -> Set<Int> {
        let best = readings[0], tokens = best.tokens.map(\.latex), meaning = translate(best)?.text
        var same = [best], others: [InkReading] = []
        for r in readings.dropFirst() where r.isFinished {
            if let meaning, translate(r)?.text == meaning { same.append(r) } else { others.append(r) }
        }
        var out: Set<Int> = []
        for (i, t) in best.tokens.enumerated() {
            // \cdot and \times share the chance between them, but mean the same.
            var sure = t.confidence, seen: Set<String> = [t.latex]
            for r in same.dropFirst() where r.tokens.count == tokens.count && !seen.contains(r.tokens[i].latex) && r.tokens[..<i].map(\.latex) == Array(tokens[..<i]) {
                sure += r.tokens[i].confidence
                seen.insert(r.tokens[i].latex)
            }
            // Written so that a value that is not a number counts as unsure.
            if !(sure >= leastSure) { out.insert(i) }
        }
        let total = same.reduce(0) { $0 + exp($1.score - best.score) }
        for r in others where !(exp(r.score - best.score) * margin < total) {
            let o = r.tokens.map(\.latex)
            let front = zip(tokens, o).prefix { $0 == $1 }.count
            let back = min(zip(tokens.reversed(), o.reversed()).prefix { $0 == $1 }.count, min(tokens.count, o.count) - front)
            out.formUnion(front < tokens.count - back ? Set(front..<(tokens.count - back)) : [min(front, tokens.count - 1)])
        }
        return out
    }

    /// Dots at the wrong height for what was read, and wide gaps inside a number.
    private func misplaced(_ tokens: [String], _ places: [Int: SymbolOrder.Symbol]?) -> Set<Int> {
        guard let places else { return [] }
        var out: Set<Int> = []
        for i in tokens.indices {
            guard let me = places[i]?.box else { continue }
            let l = i > 0 && LatexSource.isDigit(tokens[i - 1]) ? places[i - 1]?.box : nil
            let r = i + 1 < tokens.count && LatexSource.isDigit(tokens[i + 1]) ? places[i + 1]?.box : nil
            if tokens[i] == "." || tokens[i] == "\\cdot", let digit = l ?? r {
                let up = (digit.maxY - me.center.y) / digit.height
                if tokens[i] == "." ? up > 0.33 : up < 0.2 { out.insert(i) }
            }
            if LatexSource.isDigit(tokens[i]) || tokens[i] == ".", let r, r.x - me.maxX > r.height * 1.1 { out.formUnion([i, i + 1]) }
        }
        return out
    }

    private func strokesOf(_ doubts: Set<Int>, _ count: Int, _ places: [Int: SymbolOrder.Symbol]?, all: [StrokeID]) -> [StrokeID] {
        guard !doubts.isEmpty else { return [] }
        guard let places else { return all }
        var out: [StrokeID] = []
        for i in doubts.sorted() {
            // A brace has no ink. The nearest symbol after it does, or else the one before.
            let near = (i..<max(count, i + 1)).first { places[$0] != nil } ?? (0..<i).last { places[$0] != nil }
            for m in near.flatMap({ places[$0]?.marks }) ?? [] where !out.contains(m.id) { out.append(m.id) }
        }
        return out.isEmpty ? all : out
    }

    // MARK: Is it math?

    /// Letters that look the same big and small, or in Greek, are the one that has a value.
    static func plain(_ tokens: [String], _ known: Set<String>) -> [String] {
        let isSum = tokens.last == "="
        return tokens.map { t in
            let t = t == "\\chi" ? "x" : t
            guard isSum, t.count == 1, "ckopsuvwxyz".contains(t.lowercased()), !known.contains(t) else { return t }
            let other = t == t.lowercased() ? t.uppercased() : t.lowercased()
            return known.contains(other) ? other : t
        }
    }
    /// Single letters with signs between them, such as x + y = or a × b =. Words have letters beside each other.
    static func isLetterSum(_ tokens: [String], _ known: Set<String>) -> Bool {
        let signs: Set<String> = ["+", "-", "\\times", "\\cdot", "\\div", "/", "\\frac"], rest: Set<String> = ["(", ")", "{", "}", "^", "="]
        guard tokens.last == "=", tokens.contains(where: signs.contains) else { return false }
        for (i, t) in tokens.enumerated() {
            if LatexSource.isLetter(t) {
                if i > 0, LatexSource.isLetter(tokens[i - 1]), !(known.contains(t) && known.contains(tokens[i - 1])) { return false }
            } else if !signs.contains(t), !rest.contains(t), !LatexSource.isDigit(t) { return false }
        }
        return tokens.contains(where: LatexSource.isLetter)
    }

    /// The names that have a value after some lines.
    static func names(_ lines: [String], degrees: Bool) -> Set<String> {
        var out: Set<String> = []
        for (line, result) in zip(lines, NotebookMath.solve(lines, degrees: degrees)) {
            if case .set(let n, _) = result { out.insert(n); continue }
            if let i = line.firstIndex(of: "="), i != line.lastIndex(where: { !$0.isWhitespace }) { out.remove(line[..<i].trimmingCharacters(in: .whitespaces)) }
        }
        return out
    }
    /// The name in front of a sign with something after it.
    static func nameSet(_ tokens: [String]) -> String? {
        guard let i = tokens.firstIndex(of: "="), i > 0, i < tokens.count - 1,
              let s = try? LatexSource.read(Array(tokens[...i]) + ["1"]), case .statement(let name) = s.form else { return nil }
        return name
    }
    /// Only a number: nothing to work out.
    private static func isBare(_ text: String) -> Bool {
        text.allSatisfy { $0.isNumber || ".,()=-".contains($0) } && !text.dropFirst().contains("-")
    }
    /// For a reading that failed: digits, and no words.
    private static func looksLikeMath(_ tokens: [String], _ known: Set<String>) -> Bool {
        var run = "", longest = 0
        for t in tokens + ["="] {
            if LatexSource.isLetter(t) { run += t; continue }
            if !known.contains(run), UnitName(rawValue: run) == nil, LatexSource.functions[run] == nil, !LatexSource.unsupported.contains(run) { longest = max(longest, run.count) }
            run = ""
        }
        return tokens.count > 2 && tokens.contains(where: LatexSource.isDigit) && longest < 2
    }
}
