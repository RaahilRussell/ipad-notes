import Foundation

public enum MathError: Error, Hashable, Sendable {
    case unknownName(String), unreadable(String), reserved(String), unitOrName(String)
    case incomplete, extra, bracket, tooDeep
    case unitsDiffer, unitInPower, needsPlainNumber(String), whichUnit, addBrackets(String)
    case divideByZero, noRealRoot, badFactorial, noAnswer, notExact

    public var message: String {
        switch self {
        case .unknownName(let n): "\(n) has no value yet"
        case .unreadable(let c): "I can't read “\(c)”"
        case .reserved(let n): "\(n) already has a meaning"
        case .unitOrName(let n): "\(n) is also a unit. Write × \(n), or a space for the unit"
        case .incomplete: "Something is missing"
        case .extra: "Something is extra"
        case .bracket: "A bracket is not closed"
        case .tooDeep: "This is too long to work out"
        case .unitsDiffer: "These units do not go together"
        case .unitInPower: "A power cannot have a unit"
        case .needsPlainNumber(let f): "\(f) needs a plain number"
        case .whichUnit: "Which unit?"
        case .addBrackets(let f): "Put brackets after \(f)"
        case .divideByZero: "Cannot divide by zero"
        case .noRealRoot: "No real square root"
        case .badFactorial: "! needs a whole number up to 170"
        case .noAnswer: "This has no answer"
        case .notExact: "This needs more digits than I can work out"
        }
    }
    /// True when only this value is a problem. A graph leaves a gap there and carries on.
    var isGap: Bool {
        switch self {
        case .divideByZero, .noRealRoot, .badFactorial, .noAnswer, .notExact: true
        default: false
        }
    }
}

enum MathFunction: String, CaseIterable, Sendable {
    case sin, cos, tan, asin, acos, atan, sqrt, abs, ln, log, exp, round
}

/// A parsed calculation. Parse once, then work it out for many values.
public struct Expression: Sendable {
    let root: Node
    public let names: Set<String>

    /// `known` holds the names that have values. Anything else is an error, never a guess.
    public init(_ source: String, known: Set<String> = []) throws {
        var parser = Parser(tokens: try Tokenizer.read(source, known: known))
        root = try parser.whole()
        names = parser.names
    }

    public func value(_ values: [String: Quantity] = [:], degrees: Bool = false) throws -> Quantity {
        let r = try root.value(values, degrees)
        guard r.value.isFinite else { throw MathError.noAnswer }
        return r
    }

    static let constants: [String: Double] = ["pi": .pi, "π": .pi, "e": 2.718281828459045]
}

indirect enum Node: Hashable, Sendable {
    case number(Double), unit(UnitName), name(String)
    case negative(Node), add(Node, Node), subtract(Node, Node)
    case multiply(Node, Node), divide(Node, Node), power(Node, Node)
    case factorial(Node), percent(Node), withUnit(Node, UnitName), convert(Node, UnitName)
    case call(MathFunction, Node)

    /// Every step is checked, so that a value too big to hold cannot turn into an ordinary answer further on.
    func value(_ env: [String: Quantity], _ degrees: Bool) throws -> Quantity {
        let q = try work(env, degrees)
        guard q.value.isFinite else { throw MathError.noAnswer }
        return q
    }

    /// Adds, treating what is only rounding as zero: 0.1 + 0.2 − 0.3 is 0, not 5.6e−17.
    private static func sum(_ a: Quantity, _ b: Double, _ d: Double) -> (Double, doubt: Double) {
        let r = a.value + b, doubt = a.doubt + d + rounding(r, a.value, b)
        // Too small to tell from zero. The doubt stays, so that 0 × 10^16 is not shown as a certain 0 later on.
        return (Swift.abs(r) <= doubt ? 0 : r, doubt)
    }
    /// Whole numbers are exact up to 2^53. Anything else may be off by half a step.
    private static func rounding(_ r: Double, _ parts: Double...) -> Double {
        let isExact = Swift.abs(r) < 9_007_199_254_740_992 && r == r.rounded() && parts.allSatisfy { $0 == $0.rounded() }
        return isExact ? 0 : Swift.abs(r) * NumberText.step
    }
    /// A product or quotient too small to hold is not zero.
    private static func small(_ r: Double, _ a: Double, _ b: Double) throws -> Double {
        if r == 0, a != 0, b != 0 { throw MathError.noAnswer }
        return r
    }

    private func work(_ env: [String: Quantity], _ degrees: Bool) throws -> Quantity {
        switch self {
        case .number(let v): return Quantity(v, doubt: Node.rounding(v))
        case .unit(let u): return Quantity(u.size, u.dimension, shown: u, doubt: Node.rounding(u.size))
        case .name(let n):
            if let v = env[n] { return v }
            if let c = Expression.constants[n] { return Quantity(c, doubt: c * NumberText.step) }
            throw MathError.unknownName(n)
        case .negative(let n):
            var a = try n.value(env, degrees)
            a.value = -a.value
            return a
        case .add(let l, let r), .subtract(let l, let r):
            let a = try l.value(env, degrees), b = try r.value(env, degrees)
            guard a.dimension.matches(b.dimension) else { throw MathError.unitsDiffer }
            var minus = false
            if case .subtract = self { minus = true }
            // The same thing taken from itself is exactly 0.
            if minus, l == r { return Quantity(0, a.dimension, shown: a.shown) }
            let r = Node.sum(a, minus ? -b.value : b.value, b.doubt)
            return Quantity(r.0, a.dimension, shown: a.shown ?? b.shown, doubt: r.doubt)
        case .multiply(let l, let r):
            let a = try l.value(env, degrees), b = try r.value(env, degrees)
            let v = try Node.small(a.value * b.value, a.value, b.value)
            return Quantity(v, a.dimension.adding(b.dimension, times: 1), shown: b.isPlain ? a.shown : a.isPlain ? b.shown : nil,
                            doubt: Swift.abs(a.value) * b.doubt + Swift.abs(b.value) * a.doubt + a.doubt * b.doubt + Node.rounding(v, a.value, b.value))
        case .divide(let l, let r):
            let a = try l.value(env, degrees), b = try r.value(env, degrees)
            guard Swift.abs(b.value) > b.doubt else { throw MathError.divideByZero }
            let v = try Node.small(a.value / b.value, a.value, b.value)
            return Quantity(v, a.dimension.adding(b.dimension, times: -1), shown: b.isPlain ? a.shown : nil,
                            doubt: l == r ? 0 : (a.doubt + Swift.abs(v) * b.doubt) / (Swift.abs(b.value) - b.doubt) + Node.rounding(v, a.value, b.value))
        case .power(let l, let r):
            let a = try l.value(env, degrees), b = try r.value(env, degrees)
            guard b.isPlain else { throw MathError.unitInPower }
            if a.value == 0, b.value < 0 { throw MathError.divideByZero }
            let v = try Node.small(pow(a.value, b.value), a.value, 1), size = Swift.abs(a.value)
            // How much the answer moves if the base or the power is a little off.
            let moves = size == 0 ? 0 : expm1(Swift.abs(b.value) * a.doubt / max(size - a.doubt, 1e-300) + Swift.abs(log(size)) * b.doubt)
            return Quantity(v, a.dimension.scaled(b.value), doubt: Swift.abs(v) * moves + 2 * Node.rounding(v, a.value, b.value))
        case .factorial(let n):
            let a = try n.value(env, degrees)
            guard a.isPlain, a.value >= 0, a.value <= 170, a.value == a.value.rounded() else { throw MathError.badFactorial }
            let v = stride(from: 2.0, through: a.value, by: 1).reduce(1, *)
            return Quantity(v, doubt: a.value * Node.rounding(v))
        case .percent(let n):
            var a = try n.value(env, degrees)
            a.value /= 100
            a.doubt = a.doubt / 100 + Swift.abs(a.value) * NumberText.step
            return a
        case .withUnit(let n, let u):
            let a = try n.value(env, degrees)
            guard a.isPlain else { throw MathError.extra }
            let v = a.value * u.size
            return Quantity(v, u.dimension, shown: u, doubt: a.doubt * u.size + 2 * Node.rounding(v, a.value, u.size))
        case .convert(let n, let u):
            var a = try n.value(env, degrees)
            guard a.dimension.matches(u.dimension) else { throw MathError.unitsDiffer }
            a.shown = u
            return a
        case .call(.round, .number(let v)): return Quantity(v.rounded())
        case .call(let f, let n):
            return try Node.call(f, n.value(env, degrees), degrees)
        }
    }

    private static func call(_ f: MathFunction, _ a: Quantity, _ degrees: Bool) throws -> Quantity {
        let v = a.value, d = a.doubt, turn = degrees ? Double.pi / 180 : 1
        switch f {
        case .abs: return Quantity(Swift.abs(v), a.dimension, shown: a.shown, doubt: d)
        case .round:
            let size = a.shown?.size ?? 1, x = Swift.abs(v / size), slack = d / size + x * NumberText.step
            guard slack < 0.25 else { throw MathError.notExact }
            // 1.005 × 100 is 100.5, even if it is held as 100.49999999999999.
            let r = (x + slack + 0.5).rounded(.down) * (v < 0 ? -size : size)
            return Quantity(r, a.dimension, shown: a.shown, doubt: rounding(r))
        case .sqrt:
            guard v >= -d else { throw MathError.noRealRoot }
            let r = max(v, 0).squareRoot()
            return Quantity(r, a.dimension.scaled(0.5), doubt: (r == 0 ? d.squareRoot() : d / r) + (r * r == v ? rounding(r, v) : r * NumberText.step))
        default: break
        }
        guard a.isPlain else { throw MathError.needsPlainNumber(f.rawValue) }
        func work(_ v: Double) -> Double {
            switch f {
            case .sin: Foundation.sin(v * turn)
            case .cos: Foundation.cos(v * turn)
            case .tan: Foundation.tan(v * turn)
            case .asin: Foundation.asin(min(1, max(-1, v))) / turn
            case .acos: Foundation.acos(min(1, max(-1, v))) / turn
            case .atan: Foundation.atan(v) / turn
            case .ln: Foundation.log(v)
            case .log: Foundation.log10(v)
            case .exp: Foundation.exp(v)
            case .abs, .round, .sqrt: v
            }
        }
        switch f {
        case .asin, .acos: guard Swift.abs(v) <= 1 + d else { throw MathError.noAnswer }
        case .ln, .log: guard v > d else { throw MathError.noAnswer }
        case .sin, .cos, .tan:
            // Turning degrees into radians rounds too.
            let far = d * turn + (degrees ? 2 * Swift.abs(v * turn) * NumberText.step : 0)
            guard far < 0.1 else { throw MathError.notExact }
            if f == .tan, Swift.abs(Foundation.cos(v * turn)) <= max(far, 1e-12) { throw MathError.noAnswer }
            let r = work(v), slope = f == .tan ? 1 + r * r : 1, doubt = 2 * far * slope + Swift.abs(r) * 2 * NumberText.step
            guard r.isFinite else { throw MathError.noAnswer }
            // sin(pi) is 0. The tiny value left over comes from rounding pi.
            if Swift.abs(v) > 1, Swift.abs(r) <= doubt { return Quantity(0, doubt: doubt) }
            return Quantity(r, doubt: doubt)
        default: break
        }
        // The angle between two parallel lines: 0.9999999999999999 is 1 here.
        if f == .acos || f == .asin, Swift.abs(Swift.abs(v) - 1) <= d {
            let r = work(v < 0 ? -1 : 1)
            return Quantity(r, doubt: Swift.abs(r) * NumberText.step)
        }
        var r = work(v)
        if f == .exp { r = try small(r, 1, 1) }
        guard r.isFinite else { throw MathError.noAnswer }
        let moves = max(Swift.abs(work(v + d) - r), Swift.abs(work(v - d) - r))
        return Quantity(r, doubt: moves + (v == 0 ? 0 : Swift.abs(r) * 2 * NumberText.step))
    }
}

enum Token: Hashable, Sendable {
    case number(Double), name(String), unit(UnitName), function(MathFunction), root, to
    case plus, minus, times, over, power, open, close, factorial, percent
}

enum Tokenizer {
    private static let superscripts: [Character: Character] = [
        "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-",
    ]
    private static let symbols: [Character: Token] = [
        "+": .plus, "-": .minus, "−": .minus, "–": .minus, "*": .times, "×": .times, "·": .times, "∙": .times,
        "/": .over, "÷": .over, "^": .power, "(": .open, ")": .close, "!": .factorial, "%": .percent, "√": .root,
    ]
    private static func isDigit(_ c: Character) -> Bool { c >= "0" && c <= "9" && c.isASCII }
    private static func isLetter(_ c: Character) -> Bool { c == "π" || (c.isASCII && c.isLetter) }

    static func read(_ source: String, known: Set<String>) throws -> [Token] {
        let s = Array(source)
        guard s.count <= 500 else { throw MathError.tooDeep }
        var out: [Token] = [], i = 0
        func digit(_ k: Int) -> Bool { k < s.count && isDigit(s[k]) }

        while i < s.count {
            let c = s[i]
            if c.isWhitespace { i += 1; continue }

            if digit(i) || (c == "." && digit(i + 1)) {
                var text = "", group = 0
                while digit(i) {
                    text.append(s[i]); i += 1; group += 1
                    // 1,200 is one number. 0,125 and 1200,300 are not written this way, so the comma is refused.
                    if i < s.count, s[i] == ",", text.first != "0", text.count == group ? group <= 3 : group == 3,
                       digit(i + 1), digit(i + 2), digit(i + 3), !digit(i + 4) { i += 1; group = 0 }
                }
                if i < s.count, s[i] == "." {
                    text.append("."); i += 1
                    while digit(i) { text.append(s[i]); i += 1 }
                    // 0..5 and 1.2.3 are slips, not two numbers.
                    if i < s.count, s[i] == "." { throw MathError.unreadable("..") }
                    if text.hasSuffix(".") { text.append("0") }
                    if text.hasPrefix(".") { text = "0" + text }
                }
                if i < s.count, s[i] == "e" || s[i] == "E" {
                    let sign = i + 1 < s.count && (s[i + 1] == "-" || s[i + 1] == "+") ? 1 : 0
                    if digit(i + 1 + sign) {
                        text += String(s[i...(i + sign)]); i += 1 + sign
                        while digit(i) { text.append(s[i]); i += 1 }
                    }
                }
                guard let v = Double(text), v.isFinite else { throw MathError.noAnswer }
                out.append(.number(v))
                continue
            }

            if superscripts[c] != nil {
                var text = ""
                while i < s.count, let d = superscripts[s[i]] { text.append(d); i += 1 }
                guard let v = Double(text) else { throw MathError.incomplete }
                out.append(.power)
                if v < 0 { out.append(.minus) }
                out.append(.number(abs(v)))
                continue
            }

            if isLetter(c) {
                var word = ""
                while i < s.count, isLetter(s[i]) { word.append(s[i]); i += 1 }
                let start = i - word.count, spaced = start > 0 && s[start - 1].isWhitespace
                // v2 is a name of its own, never v times 2.
                if digit(i), MathFunction(rawValue: word) == nil {
                    var full = word
                    while digit(i) { full.append(s[i]); i += 1 }
                    guard known.contains(full) else { throw MathError.unknownName(full) }
                    // 5 m2 may be meant as square metres.
                    if case .number? = out.last, UnitName(rawValue: word) != nil { throw MathError.unitOrName(full) }
                    out.append(.name(full))
                    continue
                }
                if let u = UnitName(rawValue: word), known.contains(word), let meant = try unitMeant(u, after: out, spaced: spaced, before: s[i...].first { !$0.isWhitespace }) { out.append(meant); continue }
                // The second unit in 5 kg*m.
                if let u = UnitName(rawValue: word), !spaced, !known.contains(word), out.last == .times, endsInUnit(out.dropLast()) { out.append(.unit(u)); continue }
                out += try read(word: word, after: out.last, known: known)
                continue
            }

            guard let t = symbols[c] else { throw MathError.unreadable(String(c)) }
            out.append(t)
            i += 1
        }
        return out
    }

    /// For a name such as m that the person has set and that is also a unit. Nil means their value.
    /// "9.8 m/s" is the unit, "3 × m" is their m, and "3m" could be either, so it is refused.
    private static func unitMeant(_ u: UnitName, after out: [Token], spaced: Bool, before next: Character?) throws -> Token? {
        switch out.last {
        case .to: return .unit(u)
        case .number:
            // x² m: the number is a power, so a unit cannot follow it.
            if out.count > 1, out[out.count - 2] == .power { if spaced { throw MathError.unitOrName(u.rawValue) }; return nil }
            if spaced, next.map({ isLetter($0) || $0 == "(" }) != true { return .unit(u) }
            throw MathError.unitOrName(u.rawValue)
        case .over: return !spaced && endsInUnit(out.dropLast()) ? .unit(u) : nil
        case .times:
            if !spaced, endsInUnit(out.dropLast()) { throw MathError.unitOrName(u.rawValue) }
            return nil
        default: return nil
        }
    }
    /// True after "9.8 m" and after "9.8 m^2".
    private static func endsInUnit(_ out: ArraySlice<Token>) -> Bool {
        var t = out
        if case .number? = t.last {
            t.removeLast()
            if t.last == .minus { t.removeLast() }
            guard t.last == .power else { return false }
            t.removeLast()
        }
        if case .unit? = t.last { return true }
        return false
    }

    private static func read(word: String, after last: Token?, known: Set<String>) throws -> [Token] {
        if known.contains(word) { return [.name(word)] }
        if word == "to", last != nil { return [.to] }
        if word == "sqrt" { return [.root] }
        if let f = MathFunction(rawValue: word) { return [.function(f)] }
        if let u = UnitName(rawValue: word) {
            switch last {
            case .number, .unit, .to, .over: return [.unit(u)]
            default: break
            }
        }
        if Expression.constants[word] != nil { return [.name(word)] }
        // "ax" means a times x, but only when every letter is known.
        let letters = word.map(String.init)
        guard letters.count > 1, letters.allSatisfy({ known.contains($0) || Expression.constants[$0] != nil }) else {
            throw MathError.unknownName(word)
        }
        return letters.map { .name($0) }
    }
}

struct Parser {
    private let tokens: [Token]
    private var i = 0, depth = 0
    /// Reading an exponent. A unit after it belongs to the whole power: 10^8 m is 10^8 metres.
    private var inPower = false
    var names: Set<String> = []

    init(tokens: [Token]) { self.tokens = tokens }
    private var next: Token? { i < tokens.count ? tokens[i] : nil }
    private mutating func take(_ t: Token) -> Bool {
        if next == t { i += 1; return true }
        return false
    }

    mutating func whole() throws -> Node {
        var n = try sum()
        if take(.to) {
            guard case .unit(let u)? = next else { throw MathError.whichUnit }
            i += 1
            n = .convert(n, u)
        }
        guard i == tokens.count else { throw MathError.extra }
        return n
    }

    private mutating func sum() throws -> Node {
        depth += 1
        defer { depth -= 1 }
        guard depth < 100 else { throw MathError.tooDeep }
        var a = try product()
        while true {
            if take(.plus) { a = .add(a, try product()) }
            else if take(.minus) { a = .subtract(a, try product()) }
            else { return a }
        }
    }

    private mutating func product() throws -> Node {
        var a = try signed()
        while true {
            if take(.times) { a = .multiply(a, try signed()) }
            else if take(.over) { a = .divide(a, try signed()) }
            else {
                switch next {
                case .number:
                    // 3 1/2, 10 000 and 5 ft 6 in are not products. 3²4² is.
                    switch tokens[i - 1] {
                    case .unit, .percent: throw MathError.extra
                    case .number where i < 2 || tokens[i - 2] != .power: throw MathError.extra
                    default: a = .multiply(a, try signed())
                    }
                case .name, .function, .root, .open: a = .multiply(a, try signed())
                default: return a
                }
            }
        }
    }

    private mutating func signed() throws -> Node {
        depth += 1
        defer { depth -= 1 }
        guard depth < 100 else { throw MathError.tooDeep }
        if take(.minus) { return .negative(try signed()) }
        if take(.plus) { return try signed() }
        return try raised()
    }

    private mutating func raised() throws -> Node {
        let a = try finished()
        guard take(.power) else { return a }
        var b = Node.power(a, try exponent())
        while !inPower, case .unit(let u)? = next { b = try with(u, b) }
        return b
    }
    private mutating func exponent() throws -> Node {
        let before = inPower
        inPower = true
        defer { inPower = before }
        return try signed()
    }
    /// 5 m^2 is five square metres: the power belongs to the unit.
    private mutating func with(_ u: UnitName, _ a: Node) throws -> Node {
        i += 1
        return take(.power) ? .multiply(a, .power(.unit(u), try exponent())) : .withUnit(a, u)
    }

    private mutating func finished() throws -> Node {
        var a = try atom()
        while true {
            if take(.factorial) { a = .factorial(a) }
            else if take(.percent) { a = .percent(a) }
            else if !inPower, case .unit(let u)? = next { a = try with(u, a) }
            else { return a }
        }
    }

    private mutating func atom() throws -> Node {
        depth += 1
        defer { depth -= 1 }
        guard depth < 100 else { throw MathError.tooDeep }
        guard let t = next else { throw MathError.incomplete }
        i += 1
        switch t {
        case .number(let v): return .number(v)
        case .unit(let u): return .unit(u)
        case .name(let n):
            names.insert(n)
            return .name(n)
        case .open:
            let before = inPower
            inPower = false
            defer { inPower = before }
            let a = try sum()
            guard take(.close) else { throw MathError.bracket }
            return a
        case .root:
            // √2x is √2 times x. √(9)² is the square of √9.
            return .call(.sqrt, next == .open ? try atom() : try raised())
        case .function(let f): return try call(f)
        default: throw MathError.incomplete
        }
    }

    private mutating func call(_ f: MathFunction) throws -> Node {
        // sin²x is (sin x)². sin⁻¹ has two meanings, so it is refused.
        var exponent: Double?
        if take(.power) {
            guard case .number(let v)? = next else { throw MathError.addBrackets(f.rawValue) }
            i += 1
            exponent = v
        }
        let argument = next == .open ? try atom() : try bareArgument(f)
        let result = Node.call(f, argument)
        return exponent.map { .power(result, .number($0)) } ?? result
    }

    /// sin 2x means sin(2x).
    private mutating func bareArgument(_ f: MathFunction) throws -> Node {
        var a = try signed()
        while true {
            switch next {
            case .number, .name: a = .multiply(a, try raised())
            case .open: throw MathError.addBrackets(f.rawValue)
            default: return a
            }
        }
    }
}
