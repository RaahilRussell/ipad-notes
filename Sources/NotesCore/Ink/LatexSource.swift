/// Why a reading could not become a line of math. `at` is the place of the token.
public enum InkProblem: Error, Hashable, Sendable {
    /// Not a sum as written, or a token that means nothing here.
    case notUnderstood(at: Int)
    /// Clear, but the engine cannot do it.
    case notSupported(at: Int, String)
    /// It can mean two things, and they give different answers.
    case ambiguous(at: Int)

    public var at: Int {
        switch self { case .notUnderstood(let i), .notSupported(let i, _), .ambiguous(let i): i }
    }
}

/// A reading as text for `NotebookMath`.
public struct InkSource: Hashable, Sendable {
    public enum Form: Hashable, Sendable { case sum, statement(name: String) }
    public var text: String, form: Form
    /// It has a word that is not a name, unit or function, so it is probably not math.
    public var hasWords = false
}

/// Turns LaTeX tokens into the engine's own text. What it does not know is an error. It never leaves a token out.
public enum LatexSource {
    /// `degrees` is what the engine uses, and `known` the names that have values.
    public static func read(_ tokens: [String], known: Set<String> = [], degrees: Bool = false) throws -> InkSource {
        var tokens = Array(tokens.enumerated()).filter { !spaces.contains($0.element) }
        // "1)" or "a)" in front is a list number: a bracket that was never opened.
        if let i = tokens.firstIndex(where: { $0.element == ")" }), (1...2).contains(i), !tokens[..<i].contains(where: { $0.element == "(" }) {
            let front = tokens[..<i].map(\.element)
            if front.allSatisfy(isDigit) || (front.count == 1 && isLetter(front[0])) { tokens.removeFirst(i + 1) }
        }
        let signs = tokens.indices.filter { tokens[$0].element == "=" }
        guard let sign = signs.first else { throw InkProblem.notUnderstood(at: tokens.last?.offset ?? 0) }
        if signs.count > 1 { throw InkProblem.notUnderstood(at: tokens[signs[1]].offset) }
        if sign == tokens.count - 1 {
            var row = RowReader(Array(tokens.dropLast()), end: tokens[sign].offset, known: known, degrees: degrees)
            return InkSource(text: try row.all() + "=", form: .sum, hasWords: row.hasWords)
        }
        let name = try Self.name(Array(tokens[..<sign]), end: tokens[sign].offset)
        // y = 3x + 2 is a graph. Its x needs no value.
        var row = RowReader(Array(tokens[(sign + 1)...]), end: tokens.last!.offset + 1, known: name == "y" ? known.union(["x"]) : known, degrees: degrees)
        return InkSource(text: name + "=" + (try row.all()), form: .statement(name: name), hasWords: row.hasWords)
    }

    /// One row of a column: a number or a name, and the sign left of it.
    public static func columnRow(_ tokens: [String], known: Set<String> = []) throws -> (sign: Character?, value: String) {
        var tokens = Array(tokens.enumerated()).filter { !spaces.contains($0.element) }, sign: Character?
        if let f = tokens.first, let op = operators[f.element] { sign = op; tokens.removeFirst() }
        // The model takes the times sign of "× 3" for an x. Nobody writes x times 3 as x3.
        else if tokens.count > 1, tokens[0].element == "x", tokens.dropFirst().allSatisfy({ isDigit($0.element) || $0.element == "." }) {
            if known.contains(tokens.map(\.element).joined()) { throw InkProblem.ambiguous(at: 0) }
            sign = "*"
            tokens.removeFirst()
        }
        guard let first = tokens.first else { throw InkProblem.notUnderstood(at: 0) }
        // Only a value. A sum in a row is not a column.
        if let odd = tokens.first(where: { !isDigit($0.element) && !isLetter($0.element) && !["_", "{", "}", ".", ","].contains($0.element) && greek[$0.element] == nil }) {
            throw InkProblem.notUnderstood(at: odd.offset)
        }
        var row = RowReader(tokens, end: tokens.last!.offset + 1, known: known, degrees: false)
        let text = try row.all()
        if row.hasWords { throw InkProblem.notUnderstood(at: first.offset) }
        return (sign, text)
    }

    /// The left side of `name = value`: letters, or a Greek letter, then maybe a number.
    private static func name(_ tokens: [(offset: Int, element: String)], end: Int) throws -> String {
        guard let first = tokens.first else { throw InkProblem.notUnderstood(at: end) }
        var name = "", i = 0
        if let g = greek[first.element] { name = g; i = 1 } else {
            while i < tokens.count, isLetter(tokens[i].element) { name += tokens[i].element; i += 1 }
        }
        guard !name.isEmpty else { throw InkProblem.notUnderstood(at: first.offset) }
        let low = i < tokens.count && tokens[i].element == "_"
        var rest = tokens[(low ? i + 1 : i)...]
        if low, rest.first?.element == "{" {
            guard rest.last?.element == "}", rest.count > 2 else { throw InkProblem.notUnderstood(at: tokens[i].offset) }
            rest = rest.dropFirst().dropLast()
        } else if low, rest.count != 1 { throw InkProblem.notUnderstood(at: tokens[i].offset) }
        if let odd = rest.first(where: { !isDigit($0.element) }) { throw InkProblem.notUnderstood(at: odd.offset) }
        return name + rest.map(\.element).joined()
    }

    static func isDigit(_ t: String) -> Bool { t.count == 1 && t >= "0" && t <= "9" }
    static func isLetter(_ t: String) -> Bool { t.count == 1 && LatexTokens.isLetter(t.first!) }
    /// Only space on the page.
    static let spaces: Set<String> = ["\\,", "\\;", "\\!", "\\:", "\\ ", "~", "\\quad", "\\qquad", "\\displaystyle"]
    static let operators: [String: Character] = [
        "+": "+", "-": "-", "−": "-", "*": "*", "\\ast": "*", "\\times": "*", "×": "*", "\\cdot": "*", "·": "*", "/": "/", "\\div": "/", "÷": "/",
    ]
    static let greek: [String: String] = {
        let names = ["alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta", "iota", "kappa", "lambda", "mu", "nu", "xi", "rho",
                     "sigma", "tau", "upsilon", "phi", "chi", "psi", "omega", "Gamma", "Delta", "Theta", "Lambda", "Xi", "Sigma", "Phi", "Psi", "Omega"]
        var out = Dictionary(uniqueKeysWithValues: names.map { ("\\" + $0, $0) })
        for (other, name) in ["varepsilon": "epsilon", "vartheta": "theta", "varphi": "phi", "varrho": "rho", "varsigma": "sigma"] { out["\\" + other] = name }
        return out
    }()
    /// The names people write, and the engine's.
    static let functions: [String: String] = {
        var out = Dictionary(uniqueKeysWithValues: MathFunction.allCases.filter { !unsupported.contains($0.rawValue) }.map { ($0.rawValue, $0.rawValue) })
        for f in ["sin", "cos", "tan"] { out["arc" + f] = "a" + f }
        return out
    }()
    static let unsupported: Set<String> = ["sinh", "cosh", "tanh", "cot", "sec", "csc", "lg", "lim", "max", "min", "det", "gcd"]
}

/// Reads one row: the whole line, or the inside of a fraction, a root, a power or bars.
private struct RowReader {
    enum Kind { case number, name, function, sign, bracket, value, fraction, after }
    struct Piece {
        var kind: Kind, text: String, at: Int
        /// It has a power already.
        var isRaised = false
        /// A fraction of two plain numbers.
        var isPlain = false
        /// A unit nobody has set as a name.
        var isUnit = false
    }

    private let tokens: [(offset: Int, element: String)], end: Int, known: Set<String>, degrees: Bool
    private var i = 0, depth = 0
    var hasWords = false

    init(_ tokens: [(offset: Int, element: String)], end: Int, known: Set<String>, degrees: Bool) {
        self.tokens = tokens; self.end = end; self.known = known; self.degrees = degrees
    }
    private var next: String? { i < tokens.count ? tokens[i].element : nil }
    private var at: Int { i < tokens.count ? tokens[i].offset : end }

    mutating func all() throws -> String {
        let p = try row(until: nil, inTrig: false)
        guard !p.isEmpty else { throw InkProblem.notUnderstood(at: end) }
        return try text(p)
    }

    // MARK: Pieces

    /// Reads up to `close` and past it, or to the end.
    private mutating func row(until close: String?, inTrig: Bool) throws -> [Piece] {
        depth += 1
        defer { depth -= 1 }
        guard depth < 40 else { throw InkProblem.notUnderstood(at: at) }
        var out: [Piece] = []
        while let t = next {
            let at = at, needsValue = out.last.map { $0.kind == .sign || $0.kind == .function } ?? true
            if t == close, t != "|" || !needsValue { i += 1; return out }
            i += 1

            if LatexSource.isDigit(t) || t == "." || t == "," {
                var text = t
                while let n = next, LatexSource.isDigit(n) || n == "." || n == "," { text += n; i += 1 }
                // x2 and v2 are names of their own. After anything else a number starts anew.
                if let l = out.last, l.kind == .name, !l.isRaised, !text.contains(where: { $0 == "." || $0 == "," }), !l.isUnit {
                    guard l.text != "π" else { throw InkProblem.ambiguous(at: at) }
                    out[out.count - 1].text += text
                } else {
                    if out.last?.kind == .fraction { throw InkProblem.ambiguous(at: at) }
                    out.append(Piece(kind: .number, text: text, at: at))
                }
            } else if LatexSource.isLetter(t) {
                var word = t
                while let n = next, LatexSource.isLetter(n) { word += n; i += 1 }
                try add(word, at: at, to: &out)
            } else if let c = LatexSource.operators[t] {
                out.append(Piece(kind: .sign, text: String(c), at: at))
            } else if let g = LatexSource.greek[t] {
                out.append(Piece(kind: .name, text: g, at: at))
            } else if let f = LatexSource.functions[String(t.dropFirst())], t.hasPrefix("\\"), f != "sqrt" {
                out.append(Piece(kind: .function, text: f, at: at))
            } else {
                switch t {
                case "\\pi", "π": out.append(Piece(kind: .name, text: "π", at: at))
                case "\\min" where out.last?.kind == .number: out.append(Piece(kind: .name, text: "min", at: at, isUnit: !known.contains("min")))
                case "\\frac", "\\dfrac", "\\tfrac": try fraction(at, &out)
                case "\\sqrt": try root(at, &out)
                case "^": try power(at, &out, inTrig: inTrig)
                case "_": try low(at, &out)
                case "\\degree", "°": try degree(at, &out, inTrig: inTrig)
                case "(", "[", "\\{", "\\lbrack", "\\lbrace":
                    let trig = out.last.map(isTrig) ?? false
                    let inner = try row(until: ["(": ")", "[": "]", "\\{": "\\}", "\\lbrack": "\\rbrack", "\\lbrace": "\\rbrace"][t], inTrig: trig)
                    guard !inner.isEmpty else { throw InkProblem.notUnderstood(at: at) }
                    out.append(Piece(kind: .bracket, text: "(" + (try text(inner)) + ")", at: at))
                case "|", "\\vert", "\\lvert":
                    let inner = try row(until: t == "\\lvert" ? "\\rvert" : t, inTrig: false)
                    guard !inner.isEmpty else { throw InkProblem.notUnderstood(at: at) }
                    out.append(Piece(kind: .value, text: "abs(" + (try text(inner)) + ")", at: at))
                case "!", "\\%", "%":
                    guard let l = out.last, ![.sign, .function].contains(l.kind) else { throw InkProblem.notUnderstood(at: at) }
                    // The engine would take 5^2! as 5^(2!).
                    if l.isRaised { out[out.count - 1] = Piece(kind: .bracket, text: "(" + l.text + ")", at: l.at) }
                    if l.kind == .name, l.isUnit { throw InkProblem.notUnderstood(at: at) }
                    out.append(Piece(kind: .after, text: t == "!" ? "!" : "%", at: at))
                case "\\left", "\\right":
                    // Only a bracket after it. "\left." is an open side, not a decimal point.
                    guard let n = next, ["(", ")", "[", "]", "\\{", "\\}", "|"].contains(n) else { throw InkProblem.notUnderstood(at: at) }
                case "\\mathrm", "\\text", "\\operatorname", "\\mbox", "\\mathit":
                    let word = try letters(at)
                    try add(word, at: at, to: &out)
                case "{" where next == "," && i + 1 < tokens.count && tokens[i + 1].element == "}" && out.last?.kind == .number:
                    // 1{,}200
                    i += 2
                    out[out.count - 1].text += ","
                    guard let n = next, LatexSource.isDigit(n) else { throw InkProblem.notUnderstood(at: at) }
                    while let n = next, LatexSource.isDigit(n) { out[out.count - 1].text += n; i += 1 }
                case ":": throw InkProblem.notSupported(at: at, ":")
                default:
                    let bare = String(t.dropFirst())
                    if t.hasPrefix("\\"), LatexSource.unsupported.contains(bare) { throw InkProblem.notSupported(at: at, bare) }
                    throw InkProblem.notUnderstood(at: at)
                }
            }
        }
        if close != nil { throw InkProblem.notUnderstood(at: end) }
        return out
    }

    private func isTrig(_ p: Piece) -> Bool { p.kind == .function && ["sin", "cos", "tan"].contains(p.text.prefix(3)) }

    /// `{ … }`, or one token without them.
    private mutating func group(_ start: Int) throws -> [Piece] {
        if next == "{" {
            i += 1
            let r = try row(until: "}", inTrig: false)
            guard !r.isEmpty else { throw InkProblem.notUnderstood(at: start) }
            return r
        }
        guard let t = next, LatexSource.isDigit(t) || LatexSource.isLetter(t) else { throw InkProblem.notUnderstood(at: at) }
        i += 1
        if LatexSource.isDigit(t) { return [Piece(kind: .number, text: t, at: at)] }
        var out: [Piece] = []
        try add(t, at: at, to: &out)
        return out
    }
    private mutating func letters(_ start: Int) throws -> String {
        guard next == "{" else { throw InkProblem.notUnderstood(at: at) }
        i += 1
        var word = ""
        while let t = next, LatexSource.isLetter(t) { word += t; i += 1 }
        guard next == "}", !word.isEmpty else { throw InkProblem.notUnderstood(at: at) }
        i += 1
        return word
    }

    // MARK: Letters

    /// The reader gives letters with no spaces, so "sinx" is sin and x.
    private mutating func add(_ word: String, at: Int, to out: inout [Piece]) throws {
        let known = known
        func piece(_ w: String) -> Piece {
            if let f = LatexSource.functions[w], w != "sqrt", !known.contains(w) { return Piece(kind: .function, text: f, at: at) }
            return Piece(kind: .name, text: w == "pi" && !known.contains(w) ? "π" : w, at: at, isUnit: UnitName(rawValue: w) != nil && !known.contains(w))
        }
        func isKnown(_ w: String) -> Bool { known.contains(w) || w == "e" || w == "pi" || LatexSource.functions[w] != nil && w != "sqrt" }
        let afterValue = out.last.map { ![.sign, .function].contains($0.kind) } ?? false, afterOver = out.last?.text == "/"

        if word == "x", out.last?.kind == .number, let n = next, LatexSource.isDigit(n) {
            // 3 x 4 is a times sign. With a name x it could be either.
            if known.contains("x") { throw InkProblem.ambiguous(at: at) }
            out.append(Piece(kind: .sign, text: "*", at: at))
            return
        }
        if isKnown(word) || UnitName(rawValue: word) != nil && (afterValue || afterOver) { out.append(piece(word)); return }
        if LatexSource.unsupported.contains(word) { throw InkProblem.notSupported(at: at, word) }
        // "5 m to ft"
        for u in UnitName.allCases where afterValue {
            for (front, isFirst) in [("to", false)] + UnitName.allCases.map({ ($0.rawValue + "to", true) }) where word == front + u.rawValue {
                if known.contains(u.rawValue) { throw InkProblem.ambiguous(at: at) }
                if isFirst { out.append(piece(String(front.dropLast(2)))) }
                out.append(Piece(kind: .name, text: " to " + u.rawValue, at: at, isUnit: true))
                return
            }
        }
        // Every way to cut it into things that are known. More than one is a guess.
        let w = Array(word)
        guard w.count <= 24 else { hasWords = true; out.append(piece(word)); return }
        func cuts(_ from: Int, _ limit: inout Int) -> [[String]] {
            if from == w.count { limit -= 1; return [[]] }
            var all: [[String]] = []
            for to in (from + 1)...w.count where limit > 0 {
                let part = String(w[from..<to])
                if isKnown(part) { all += cuts(to, &limit).map { [part] + $0 } }
            }
            return all
        }
        var limit = 2
        let ways = cuts(0, &limit)
        if ways.count > 1 { throw InkProblem.ambiguous(at: at) }
        if let way = ways.first { out += way.map(piece); return }
        // "sinx" where x has no value: say so about x.
        for f in LatexSource.functions.keys where word.hasPrefix(f) && word.count == f.count + 1 && f != "sqrt" {
            out += [piece(f), piece(String(word.last!))]
            return
        }
        if word.count > 1 { hasWords = true }
        out.append(piece(word))
    }

    // MARK: Fractions, roots, powers

    private mutating func fraction(_ at: Int, _ out: inout [Piece]) throws {
        let top = try group(at), bottom = try group(at)
        func isUnit(_ p: [Piece]) -> Bool { p.count == 1 && p[0].isUnit }
        // 9.8 m/s with the unit as a fraction.
        if let l = out.last, l.kind == .number, isUnit(top), isUnit(bottom) {
            out[out.count - 1] = Piece(kind: .value, text: "(" + l.text + top[0].text + "/" + bottom[0].text + ")", at: l.at)
            return
        }
        let isPlain = top.count == 1 && bottom.count == 1 && top[0].kind == .number && bottom[0].kind == .number && !top[0].isRaised && !bottom[0].isRaised
        // 2½ is a sum to some and a product to others.
        if isPlain, out.last?.kind == .number { throw InkProblem.ambiguous(at: at) }
        func side(_ p: [Piece]) throws -> String {
            let t = try text(p)
            return p.count == 1 && !p[0].isRaised && [.number, .name, .value, .bracket].contains(p[0].kind) ? t : "(" + t + ")"
        }
        out.append(Piece(kind: .fraction, text: try side(top) + "/" + side(bottom), at: at, isPlain: isPlain))
    }

    private mutating func root(_ at: Int, _ out: inout [Piece]) throws {
        var index = "2"
        if next == "[" {
            i += 1
            index = ""
            while let t = next, LatexSource.isDigit(t) { index += t; i += 1 }
            guard next == "]", let n = Int(index), n >= 2 else { throw InkProblem.notUnderstood(at: self.at) }
            i += 1
        }
        let inside = try text(try group(at))
        out.append(index == "2" ? Piece(kind: .value, text: "sqrt(" + inside + ")", at: at)
                                : Piece(kind: .bracket, text: "((" + inside + ")^(1/" + index + "))", at: at))
    }

    private mutating func power(_ at: Int, _ out: inout [Piece], inTrig: Bool) throws {
        if let t = next, ["\\circ", "\\degree", "°"].contains(t) { i += 1; return try degree(at, &out, inTrig: inTrig) }
        if next == "{", i + 2 < tokens.count, ["\\circ", "\\degree", "°"].contains(tokens[i + 1].element), tokens[i + 2].element == "}" {
            i += 3
            return try degree(at, &out, inTrig: inTrig)
        }
        guard let l = out.last, l.kind != .sign, !l.isRaised else { throw InkProblem.notUnderstood(at: at) }
        let p = try group(at)
        let isNumber = p.count == 1 && p[0].kind == .number && !p[0].isRaised
        let raised = "^" + (isNumber ? p[0].text : "(" + (try text(p)) + ")")
        switch l.kind {
        case .function:
            // sin⁻¹ has two meanings.
            guard isNumber else { throw InkProblem.ambiguous(at: at) }
            out[out.count - 1].text += raised
        case .after:
            out[out.count - 1].text += raised
        case .fraction:
            out[out.count - 1] = Piece(kind: .bracket, text: "(" + l.text + ")" + raised, at: l.at)
        default:
            // 5 to ft^2
            if l.text.hasPrefix(" to ") { throw InkProblem.notUnderstood(at: at) }
            out[out.count - 1].text += raised
        }
        out[out.count - 1].isRaised = true
    }

    private mutating func low(_ at: Int, _ out: inout [Piece]) throws {
        guard let l = out.last, !l.isRaised, l.kind == .name || l.text == "log" else { throw InkProblem.notUnderstood(at: at) }
        let p = try group(at)
        let digits = p.count == 1 && p[0].kind == .number && p[0].text.allSatisfy { $0 >= "0" && $0 <= "9" } ? p[0].text : nil
        if l.text == "log" {
            guard digits == "10" else { throw InkProblem.notSupported(at: at, "log") }
            return
        }
        guard let digits, l.text != "π", !l.text.last!.isNumber else { throw InkProblem.notUnderstood(at: at) }
        out[out.count - 1].text += digits
        out[out.count - 1].isUnit = false
    }

    /// Degrees mean something only inside sin, cos and tan.
    private func degree(_ at: Int, _ out: inout [Piece], inTrig: Bool) throws {
        guard let l = out.last, l.kind == .number || l.kind == .bracket || l.kind == .name, !l.isRaised else { throw InkProblem.notUnderstood(at: at) }
        guard inTrig || out.count > 1 && isTrig(out[out.count - 2]) else { throw InkProblem.notSupported(at: at, "°") }
        out[out.count - 1] = Piece(kind: .bracket, text: degrees ? "(" + l.text + ")" : "(" + l.text + "*π/180)", at: l.at)
    }

    // MARK: Text

    private func text(_ p: [Piece]) throws -> String {
        var out = ""
        for (k, x) in p.enumerated() {
            let l = k > 0 ? p[k - 1] : nil, r = k + 1 < p.count ? p[k + 1] : nil
            var t = x.text
            if x.kind == .fraction {
                func isLoose(_ q: Piece?) -> Bool { q == nil || q!.text == "+" || q!.text == "-" }
                if !isLoose(l) || !isLoose(r) { t = "(" + t + ")" }
                // Is x inside the sine or after it?
                if l?.kind == .function, let r, r.kind != .sign { throw InkProblem.ambiguous(at: r.at) }
            }
            if let l {
                let isWord = x.kind == .name || x.kind == .function || x.kind == .value && t.first != "("
                switch l.kind {
                case .function: if t.first != "(" { out += " " }
                case .number where x.kind == .name && (t == "e" || t.hasPrefix("e^")): out += " "
                case .name where isWord && !t.hasPrefix(" to "): out += x.isUnit ? "*1" : " "
                case .bracket, .value, .fraction, .after: if x.isUnit, !t.hasPrefix(" to ") { out += "*1" }
                case .number where l.isRaised && x.kind == .number, .name where l.isRaised && x.kind == .number: out += " "
                default: break
                }
            }
            out += t
        }
        return out
    }
}
