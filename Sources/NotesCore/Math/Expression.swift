import Foundation

public enum MathError: Error, Hashable, Sendable {
    case unknownName(String), unreadable(String), reserved(String)
    case incomplete, extra, bracket, tooDeep
    case unitsDiffer, unitInPower, needsPlainNumber(String), whichUnit, addBrackets(String)
    case divideByZero, noRealRoot, badFactorial, noAnswer

    public var message: String {
        switch self {
        case .unknownName(let n): "\(n) has no value yet"
        case .unreadable(let c): "I can't read “\(c)”"
        case .reserved(let n): "\(n) already has a meaning"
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
        }
    }
    /// True when only this value is a problem. A graph leaves a gap there and carries on.
    var isGap: Bool {
        switch self {
        case .divideByZero, .noRealRoot, .badFactorial, .noAnswer: true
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

indirect enum Node: Sendable {
    case number(Double), unit(UnitName), name(String)
    case negative(Node), add(Node, Node), subtract(Node, Node)
    case multiply(Node, Node), divide(Node, Node), power(Node, Node)
    case factorial(Node), percent(Node), withUnit(Node, UnitName), convert(Node, UnitName)
    case call(MathFunction, Node)

    func value(_ env: [String: Quantity], _ degrees: Bool) throws -> Quantity {
        switch self {
        case .number(let v): return Quantity(v)
        case .unit(let u): return Quantity(u.size, u.dimension, shown: u)
        case .name(let n):
            if let v = env[n] { return v }
            if let c = Expression.constants[n] { return Quantity(c) }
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
            return Quantity(minus ? a.value - b.value : a.value + b.value, a.dimension, shown: a.shown ?? b.shown)
        case .multiply(let l, let r):
            let a = try l.value(env, degrees), b = try r.value(env, degrees)
            return Quantity(a.value * b.value, a.dimension.adding(b.dimension, times: 1),
                            shown: b.isPlain ? a.shown : a.isPlain ? b.shown : nil)
        case .divide(let l, let r):
            let a = try l.value(env, degrees), b = try r.value(env, degrees)
            guard b.value != 0 else { throw MathError.divideByZero }
            return Quantity(a.value / b.value, a.dimension.adding(b.dimension, times: -1),
                            shown: b.isPlain ? a.shown : nil)
        case .power(let l, let r):
            let a = try l.value(env, degrees), b = try r.value(env, degrees)
            guard b.isPlain else { throw MathError.unitInPower }
            if a.value == 0, b.value < 0 { throw MathError.divideByZero }
            return Quantity(pow(a.value, b.value), a.dimension.scaled(b.value))
        case .factorial(let n):
            let a = try n.value(env, degrees)
            guard a.isPlain, a.value >= 0, a.value <= 170, a.value == a.value.rounded() else { throw MathError.badFactorial }
            return Quantity(stride(from: 2.0, through: a.value, by: 1).reduce(1, *))
        case .percent(let n):
            var a = try n.value(env, degrees)
            a.value /= 100
            return a
        case .withUnit(let n, let u):
            let a = try n.value(env, degrees)
            guard a.isPlain else { throw MathError.extra }
            return Quantity(a.value * u.size, u.dimension, shown: u)
        case .convert(let n, let u):
            var a = try n.value(env, degrees)
            guard a.dimension.matches(u.dimension) else { throw MathError.unitsDiffer }
            a.shown = u
            return a
        case .call(let f, let n):
            return try Node.call(f, n.value(env, degrees), degrees)
        }
    }

    private static func call(_ f: MathFunction, _ a: Quantity, _ degrees: Bool) throws -> Quantity {
        let v = a.value, turn = degrees ? Double.pi / 180 : 1
        switch f {
        case .abs: return Quantity(Swift.abs(v), a.dimension, shown: a.shown)
        case .round:
            let size = a.shown?.size ?? 1
            return Quantity((v / size).rounded() * size, a.dimension, shown: a.shown)
        case .sqrt:
            guard v >= 0 else { throw MathError.noRealRoot }
            return Quantity(v.squareRoot(), a.dimension.scaled(0.5))
        default: break
        }
        guard a.isPlain else { throw MathError.needsPlainNumber(f.rawValue) }
        let r: Double
        switch f {
        case .sin: r = Foundation.sin(v * turn)
        case .cos: r = Foundation.cos(v * turn)
        case .tan: r = Swift.abs(Foundation.cos(v * turn)) < 1e-12 ? .nan : Foundation.tan(v * turn)
        case .asin: r = Foundation.asin(v) / turn
        case .acos: r = Foundation.acos(v) / turn
        case .atan: r = Foundation.atan(v) / turn
        case .ln: r = Foundation.log(v)
        case .log: r = Foundation.log10(v)
        case .exp: r = Foundation.exp(v)
        case .abs, .round, .sqrt: r = v
        }
        guard r.isFinite else { throw MathError.noAnswer }
        return Quantity(r)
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
                var text = ""
                while digit(i) {
                    text.append(s[i]); i += 1
                    // 1,200 is one number.
                    if i < s.count, s[i] == ",", digit(i + 1), digit(i + 2), digit(i + 3), !digit(i + 4) { i += 1 }
                }
                if i < s.count, s[i] == "." {
                    text.append("."); i += 1
                    while digit(i) { text.append(s[i]); i += 1 }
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
                out += try read(word: word, after: out.last, known: known)
                continue
            }

            guard let t = symbols[c] else { throw MathError.unreadable(String(c)) }
            out.append(t)
            i += 1
        }
        return out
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
                case .number, .name, .function, .root, .open: a = .multiply(a, try signed())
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
        return take(.power) ? .power(a, try signed()) : a
    }

    private mutating func finished() throws -> Node {
        var a = try atom()
        while true {
            if take(.factorial) { a = .factorial(a) }
            else if take(.percent) { a = .percent(a) }
            else if case .unit(let u)? = next { i += 1; a = .withUnit(a, u) }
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
