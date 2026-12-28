import Foundation

public enum MathError: Error, Hashable, Sendable {
    case unknownName(String), unreadable(String), reserved(String), unitOrName(String)
    case incomplete, extra, bracket, tooDeep
    case unitsDiffer, unitInPower, needsPlainNumber(String), whichUnit, addBrackets(String)
    case nameAndUnit(String), twoWays(String), rootNeedsTwo, temperature, tooCold, badBase, noSuchRoot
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
        case .nameAndUnit(let n): "\(n) is also a unit. Write × \(n) for yours, or give yours another name"
        case .twoWays(let n): "\(n) can be read in two ways"
        case .rootNeedsTwo: "Write the number, then which root: root(27, 3)"
        case .temperature: "°C and °F are for one temperature at a time. Use K to calculate"
        case .tooCold: "Nothing is that cold"
        case .badBase: "This log has no such base"
        case .noSuchRoot: "No real root"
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
        case .divideByZero, .noRealRoot, .noSuchRoot, .tooCold, .badBase, .badFactorial, .noAnswer, .notExact: true
        default: false
        }
    }
}

enum MathFunction: String, CaseIterable, Sendable {
    case sin, cos, tan, asin, acos, atan, sqrt, abs, ln, log, exp, round
    case sinh, cosh, tanh, asinh, acosh, atanh
    var isHyperbolic: Bool {
        switch self {
        case .sinh, .cosh, .tanh, .asinh, .acosh, .atanh: true
        default: false
        }
    }
}

/// A parsed calculation. Parse once, then work it out for many values.
public struct Expression: Sendable {
    let root: Node
    public let names: Set<String>

    /// `known` holds the names that have values. Anything else is an error, never a guess.
    public init(_ source: String, known: Set<String> = []) throws {
        var parser = Parser(tokens: try Tokenizer.read(source, known: known), known: known)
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
    case factorial(Node), percent(Node), withUnit(Node, UnitName), convert(Node, UnitForm)
    case call(MathFunction, Node), root(Node, Node), logarithm(base: Double, Node)

    /// The h in 50 km/h or 50 mph.
    private var unitBelow: UnitName? {
        switch self {
        case .divide(_, .unit(let u)): u
        case .withUnit(_, .mph): .h
        case .negative(let n): n.unitBelow
        default: nil
        }
    }

    /// Every step is checked, so that a value too big to hold cannot turn into an ordinary answer further on.
    func value(_ env: [String: Quantity], _ degrees: Bool) throws -> Quantity {
        let q = try work(env, degrees)
        guard q.value.isFinite else { throw MathError.noAnswer }
        return q
    }
    /// A value to calculate with. 20 °C is not one: twice 20 °C could be 40 °C or 313 °C.
    private func amount(_ env: [String: Quantity], _ degrees: Bool) throws -> Quantity {
        let q = try value(env, degrees)
        guard !q.isReading else { throw MathError.temperature }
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
        case .unit(let u):
            guard u.offset == nil else { throw MathError.temperature }
            return Quantity(u.size, u.dimension, shown: u, doubt: Node.rounding(u.size))
        case .name(let n):
            if let v = env[n] { return v }
            if let c = Expression.constants[n] { return Quantity(c, doubt: c * NumberText.step) }
            throw MathError.unknownName(n)
        case .negative(.withUnit(let n, let u)) where u.offset != nil: return try Node.withUnit(.negative(n), u).value(env, degrees)
        case .negative(let n):
            var a = try n.amount(env, degrees)
            a.value = -a.value
            return a
        case .add(let l, let r), .subtract(let l, let r):
            let a = try l.amount(env, degrees), b = try r.amount(env, degrees)
            guard a.dimension.matches(b.dimension) else { throw MathError.unitsDiffer }
            var minus = false
            if case .subtract = self { minus = true }
            // The same thing taken from itself is exactly 0.
            if minus, l == r { return Quantity(0, a.dimension, form: a.form, doubt: 0) }
            let r = Node.sum(a, minus ? -b.value : b.value, b.doubt)
            var q = Quantity(r.0, a.dimension, form: a.form ?? b.form, doubt: r.doubt)
            q.isChange = !a.dimension.isPlain && a.dimension.heat != 0 && (minus ? !b.isChange || a.isChange : a.isChange && b.isChange)
            return q
        case .multiply(let l, let r):
            let a = try l.amount(env, degrees), b = try r.amount(env, degrees)
            let v = try Node.small(a.value * b.value, a.value, b.value)
            var q = Quantity(v, a.dimension.adding(b.dimension, times: 1), form: b.isPlain ? a.form : a.isPlain ? b.form : nil,
                             doubt: Swift.abs(a.value) * b.doubt + Swift.abs(b.value) * a.doubt + a.doubt * b.doubt + Node.rounding(v, a.value, b.value))
            q.isChange = a.isChange || b.isChange
            return q
        case .divide(let l, let r):
            let a = try l.amount(env, degrees), b = try r.amount(env, degrees)
            guard Swift.abs(b.value) > b.doubt else { throw MathError.divideByZero }
            let v = try Node.small(a.value / b.value, a.value, b.value)
            var q = Quantity(v, a.dimension.adding(b.dimension, times: -1), form: b.isPlain ? a.form : nil,
                             doubt: l == r ? 0 : (a.doubt + Swift.abs(v) * b.doubt) / (Swift.abs(b.value) - b.doubt) + Node.rounding(v, a.value, b.value))
            q.isChange = a.isChange || b.isChange
            // 100 km / 50 km/h is 2 h, not 7200 s.
            if q.form == nil, let u = r.unitBelow, u.dimension.matches(q.dimension) { q.form = UnitForm(u) }
            return q
        case .power(let l, let r):
            let a = try l.amount(env, degrees), b = try r.amount(env, degrees)
            guard b.isPlain else { throw MathError.unitInPower }
            if a.value == 0, b.value < 0 { throw MathError.divideByZero }
            let v = try Node.small(pow(a.value, b.value), a.value, 1), size = Swift.abs(a.value)
            // How much the answer moves if the base or the power is a little off.
            let moves = size == 0 ? 0 : expm1(Swift.abs(b.value) * a.doubt / max(size - a.doubt, 1e-300) + Swift.abs(log(size)) * b.doubt)
            // 5 ft^2 stays in square feet.
            var form: UnitForm?
            if case .unit(let u) = l { form = UnitForm(u, power: b.value) }
            return Quantity(v, a.dimension.scaled(b.value), form: form, doubt: Swift.abs(v) * moves + 2 * Node.rounding(v, a.value, b.value))
        case .factorial(let n):
            let a = try n.amount(env, degrees)
            guard a.isPlain, a.value >= 0, a.value <= 170, a.value == a.value.rounded() else { throw MathError.badFactorial }
            let v = stride(from: 2.0, through: a.value, by: 1).reduce(1, *)
            return Quantity(v, doubt: a.value * Node.rounding(v))
        case .percent(let n):
            var a = try n.amount(env, degrees)
            a.value /= 100
            a.doubt = a.doubt / 100 + Swift.abs(a.value) * NumberText.step
            return a
        case .withUnit(let n, let u):
            let a = try n.amount(env, degrees)
            guard a.isPlain else { throw MathError.extra }
            if let zero = u.offset {
                // So close to zero, the digits would be lost in the 273.15.
                guard a.value == 0 || Swift.abs(a.value) > 1e-6 else { throw MathError.notExact }
                let up = a.value + zero, v = up * u.size
                let doubt = (a.doubt + 2 * zero * NumberText.step + Node.rounding(up)) * u.size + 2 * Swift.abs(v) * NumberText.step
                guard v >= -doubt else { throw MathError.tooCold }
                var q = Quantity(Swift.abs(v) <= doubt ? 0 : v, u.dimension, shown: u, doubt: doubt)
                q.isReading = true
                return q
            }
            let v = a.value * u.size
            return Quantity(v, u.dimension, shown: u, doubt: a.doubt * u.size + 2 * Node.rounding(v, a.value, u.size))
        case .convert(let n, let form):
            var a = try n.value(env, degrees)
            guard a.dimension.matches(form.dimension) else { throw MathError.unitsDiffer }
            if form.parts.contains(where: { $0.unit.offset != nil }) {
                guard form.single != nil, !a.isChange else { throw MathError.temperature }
                guard a.value >= -a.doubt else { throw MathError.tooCold }
                a.isReading = true
            } else { a.isReading = false }
            a.form = form
            return a
        case .call(.round, .number(let v)): return Quantity(v.rounded())
        case .call(let f, let n):
            return try Node.call(f, n.amount(env, degrees), degrees)
        case .root(let l, let r): return try Node.root(l.amount(env, degrees), r.amount(env, degrees))
        case .logarithm(let base, let n):
            let a = try n.amount(env, degrees), v = a.value
            guard a.isPlain else { throw MathError.needsPlainNumber("log") }
            guard base > 0, base != 1 else { throw MathError.badBase }
            guard v > a.doubt else { throw MathError.noAnswer }
            let r = base == 2 ? log2(v) : base == 10 ? log10(v) : log(v) / log(base), whole = r.rounded()
            // log_3(81) is 4, not 4.000000000000001.
            if a.doubt == 0, Swift.abs(r - whole) < 1e-9, Node.isExact(pow(base, whole)), pow(base, whole) == v { return Quantity(whole) }
            // The base may be held half a step off.
            return Quantity(r, doubt: (a.doubt / (v - a.doubt) + Swift.abs(r) * NumberText.step) / Swift.abs(log(base)) + Swift.abs(r) * 4 * NumberText.step)
        }
    }

    private static func isExact(_ v: Double) -> Bool { Swift.abs(v) < 9_007_199_254_740_992 && v == v.rounded() }

    /// The `n`th root of `a`. A negative number has one only if `n` is odd.
    private static func root(_ a: Quantity, _ n: Quantity) throws -> Quantity {
        guard n.isPlain else { throw MathError.needsPlainNumber("root") }
        let v = a.value, size = Swift.abs(v), k = n.value, isOdd = k == k.rounded() && k.remainder(dividingBy: 2) != 0
        guard Swift.abs(k) > n.doubt else { throw MathError.divideByZero }
        let dimension = a.dimension.scaled(1 / k)
        if size <= a.doubt || v == 0 {
            guard k > 0 else { throw MathError.divideByZero }
            return Quantity(0, dimension, doubt: a.doubt == 0 ? 0 : pow(size + a.doubt, 1 / k))
        }
        guard v > 0 || isOdd else { throw MathError.noSuchRoot }
        let r = pow(size, 1 / k), whole = r.rounded(), sign = v < 0 ? -1.0 : 1
        if a.doubt == 0, k == k.rounded(), k > 0, isExact(v), whole > 0, pow(whole, k) == size { return Quantity(sign * whole, dimension) }
        guard r > 0 else { throw MathError.noAnswer }
        let moves = expm1(a.doubt / (size - a.doubt) / Swift.abs(k) + Swift.abs(log(size)) / Swift.abs(k) * (n.doubt / (Swift.abs(k) - n.doubt) + 2 * NumberText.step))
        return Quantity(sign * r, dimension, doubt: r * (moves + 2 * NumberText.step))
    }

    private static func call(_ f: MathFunction, _ a: Quantity, _ degrees: Bool) throws -> Quantity {
        // 30 deg is held in radians, whatever the setting.
        let isAngle = a.dimension.isAngle && [.sin, .cos, .tan].contains(f), degrees = degrees && !isAngle
        let v = a.value, d = a.doubt, turn = degrees ? Double.pi / 180 : 1
        switch f {
        case .abs:
            var a = a
            a.value = Swift.abs(v)
            return a
        case .round:
            let size = a.form?.size ?? 1, x = Swift.abs(v / size), slack = d / size + x * NumberText.step
            guard slack < 0.25 else { throw MathError.notExact }
            // 1.005 × 100 is 100.5, even if it is held as 100.49999999999999.
            let r = (x + slack + 0.5).rounded(.down) * (v < 0 ? -size : size)
            var a = a
            a.value = r; a.doubt = size == 1 ? rounding(r) : Swift.abs(r) * (a.form?.steps ?? 1) * NumberText.step
            return a
        case .sqrt:
            guard v >= -d else { throw MathError.noRealRoot }
            let r = max(v, 0).squareRoot()
            return Quantity(r, a.dimension.scaled(0.5), doubt: (r == 0 ? d.squareRoot() : d / r) + (r * r == v ? rounding(r, v) : r * NumberText.step))
        default: break
        }
        guard a.isPlain || isAngle else { throw MathError.needsPlainNumber(f.rawValue) }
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
            case .sinh: Foundation.sinh(v)
            case .cosh: Foundation.cosh(v)
            case .tanh: Foundation.tanh(v)
            case .asinh: Foundation.asinh(v)
            case .acosh: Foundation.acosh(max(1, v))
            case .atanh: Foundation.atanh(v)
            case .abs, .round, .sqrt: v
            }
        }
        switch f {
        case .asin, .acos: guard Swift.abs(v) <= 1 + d else { throw MathError.noAnswer }
        case .acosh: guard v >= 1 - d else { throw MathError.noAnswer }
        case .atanh: guard Swift.abs(v) + d < 1 else { throw MathError.noAnswer }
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
        return Quantity(r, doubt: moves + (v == 0 ? 0 : Swift.abs(r) * (f.isHyperbolic ? 4 : 2) * NumberText.step))
    }
}

enum Token: Hashable, Sendable {
    case number(Double), name(String), unit(UnitName), function(MathFunction), root, to
    /// `root(27, 3)`, ³√27 and log_2(8).
    case anyRoot, comma, nthRoot(Double), logBase(Double)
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
        // After "to", every unit word is a unit, even if it is also a name. After "per", just the next one is.
        var isTarget = false, isUnitNext = false, power: Double?
        func digit(_ k: Int) -> Bool { k < s.count && isDigit(s[k]) }

        while i < s.count {
            let c = s[i]
            if c.isWhitespace { i += 1; continue }

            if digit(i) || (c == "." && digit(i + 1)) {
                let v = try number(s, &i)
                if let e = v.exponent {
                    // With a name E or E3 on the page, 2E3 could be 2 × E3.
                    let full = String(s[e..<i])
                    if known.contains(full) || (s[e] == "E" && known.contains("E")) { throw MathError.twoWays(full) }
                }
                out.append(.number(v.value))
                continue
            }

            // Only between the two parts of root(27, 3).
            if c == ",", out.contains(.anyRoot) { out.append(.comma); i += 1; continue }
            if c == "°" {
                i += 1
                var scale = UnitName.deg
                if i < s.count, s[i] == "C" || s[i] == "F", i + 1 == s.count || !isLetter(s[i + 1]) { scale = s[i] == "C" ? .C : .F; i += 1 }
                out.append(.unit(scale))
                isUnitNext = false
                continue
            }
            if c == "∛" || c == "∜" { out.append(.nthRoot(c == "∛" ? 3 : 4)); i += 1; continue }

            if superscripts[c] != nil {
                var text = ""
                while i < s.count, let d = superscripts[s[i]] { text.append(d); i += 1 }
                guard let v = Double(text) else { throw MathError.incomplete }
                // ³√27 is a root, but 6²√3 is 36 × √3.
                if i < s.count, s[i] == "√", startsAtom(out.last) { out.append(.nthRoot(v)); i += 1; continue }
                out.append(.power)
                if v < 0 { out.append(.minus) }
                out.append(.number(abs(v)))
                continue
            }

            if isLetter(c) {
                var word = ""
                while i < s.count, isLetter(s[i]) { word.append(s[i]); i += 1 }
                let start = i - word.count, spaced = start > 0 && s[start - 1].isWhitespace
                let isSplit = splits(word, known)
                // "square feet" is ft^2.
                if !known.contains(word), !isSplit, let p = ["square": 2.0, "sq": 2, "cubic": 3][word] {
                    guard power == nil else { throw MathError.whichUnit }
                    power = p; isUnitNext = true
                    continue
                }
                if isTarget || isUnitNext, !digit(i), let u = UnitName(word: word) {
                    out.append(.unit(u))
                    if let p = power {
                        out += [.power, .number(p)]
                        // Square feet squared is a slip.
                        if let n = s[i...].first(where: { !$0.isWhitespace }), n == "^" || superscripts[n] != nil { throw MathError.extra }
                    }
                    power = nil; isUnitNext = false
                    continue
                }
                if isUnitNext { throw MathError.whichUnit }
                if word == "per", !known.contains(word), !isSplit, endsInUnit(out[...]) { out.append(.over); isUnitNext = true; continue }
                if word == "in", !known.contains(word), !isTarget, let before = out.last, isWhole(before, out), startsUnit(s[i...]) { out.append(.to); isTarget = true; continue }
                if word == "log", i < s.count, let base = try logBase(s, &i) { out.append(.logBase(base)); continue }
                // v2 is a name of its own, never v times 2.
                if digit(i), MathFunction(rawValue: word) == nil {
                    var full = word
                    while digit(i) { full.append(s[i]); i += 1 }
                    guard known.contains(full) else { throw MathError.unknownName(full) }
                    // 5 m2 may be meant as square metres.
                    if case .number? = out.last, UnitName(rawValue: word)?.isFirst == true { throw MathError.unitOrName(full) }
                    out.append(.name(full))
                    continue
                }
                let unit = UnitName(word: word), isFirst = unit?.isFirst == true && unit?.rawValue == word
                if let unit, !isFirst, known.contains(word) || isSplit { try checkMeaning(unit, word, after: out, spaced: spaced) }
                if isFirst, let u = unit, known.contains(word), let meant = try unitMeant(u, after: out, spaced: spaced, before: s[i...].first { !$0.isWhitespace }) { out.append(meant); continue }
                // The second unit in 5 kg*m.
                if let u = unit, !spaced, !known.contains(word), isFirst || !isSplit, out.last == .times, endsInUnit(out.dropLast()) { out.append(.unit(u)); continue }
                let read = try read(word: word, after: out.last, known: known, isSplit: isSplit)
                if read == [.to] { isTarget = true }
                out += read
                continue
            }

            guard let t = symbols[c] else { throw MathError.unreadable(String(c)) }
            if isUnitNext { throw MathError.whichUnit }
            out.append(t)
            i += 1
        }
        if isUnitNext { throw MathError.whichUnit }
        return out
    }

    /// Reads one number from `s[i]`, and where its exponent starts, if it has one.
    static func number(_ s: [Character], _ i: inout Int) throws -> (value: Double, exponent: Int?) {
        func digit(_ k: Int) -> Bool { k < s.count && isDigit(s[k]) }
        var text = "", group = 0, exponent: Int?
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
            let sign = i + 1 < s.count && "+-−–".contains(s[i + 1]) ? 1 : 0
            if digit(i + 1 + sign) {
                // 2e-3 is 0.002, but with a real minus sign it has always been 2 × e − 3. It looks the same, so it is refused.
                if s[i] == "e", sign == 1, s[i + 1] == "−" || s[i + 1] == "–" { throw MathError.twoWays("e−") }
                exponent = i
                text += sign == 1 && s[i + 1] != "+" ? "e-" : "e"; i += 1 + sign
                while digit(i) { text.append(s[i]); i += 1 }
            }
        }
        guard let v = Double(text), v.isFinite else { throw MathError.noAnswer }
        return (v, exponent)
    }

    /// log_2 and log₂. Nil if there is no base.
    private static func logBase(_ s: [Character], _ i: inout Int) throws -> Double? {
        let small = Array("₀₁₂₃₄₅₆₇₈₉")
        var text = ""
        if s[i] == "_" {
            i += 1
            while i < s.count, isDigit(s[i]) || s[i] == "." { text.append(s[i]); i += 1 }
        } else {
            while i < s.count, let d = small.firstIndex(of: s[i]) { text += "\(d)"; i += 1 }
            if text.isEmpty { return nil }
        }
        guard let v = Double(text) else { throw MathError.badBase }
        return v
    }

    /// True where a new number or bracket can start, so a small ³ there is not a power.
    private static func startsAtom(_ last: Token?) -> Bool {
        switch last {
        case nil, .plus, .minus, .times, .over, .open, .comma: true
        default: false
        }
    }
    /// True if every letter has a value, so the word already means a product.
    private static func splits(_ word: String, _ known: Set<String>) -> Bool {
        word.count > 1 && word.allSatisfy { known.contains(String($0)) || Expression.constants[String($0)] != nil }
    }
    /// True if a value that is not a bare number ends here. After "50 m", "in" means "to". After "12" it is inches.
    private static func isWhole(_ last: Token, _ out: [Token]) -> Bool {
        switch last {
        case .unit, .name, .close, .percent, .factorial: return true
        case .number:
            guard let p = out.lastIndex(of: .power), p > 0, out[(p + 1)...].dropLast().allSatisfy({ $0 == .minus }) else { return false }
            if case .number = out[p - 1] { return false }
            return true
        default: return false
        }
    }
    private static func startsUnit(_ rest: ArraySlice<Character>) -> Bool {
        let rest = rest.drop(while: \.isWhitespace), word = String(rest.prefix(while: isLetter))
        return rest.first == "°" || ["square", "sq", "cubic"].contains(word) || UnitName(word: word) != nil
    }
    /// For a newer unit that is also the person's name, or a product of their names. "2L" and "2 × L" stay theirs, as they were
    /// before there was a litre. "2 L" now looks like litres, so it is refused.
    private static func checkMeaning(_ u: UnitName, _ word: String, after out: [Token], spaced: Bool) throws {
        switch out.last {
        case .number: if spaced { throw MathError.nameAndUnit(word) }
        case .over, .times: if !spaced, endsInUnit(out.dropLast()) { throw MathError.nameAndUnit(word) }
        default: break
        }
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
    static func endsInUnit(_ out: ArraySlice<Token>) -> Bool {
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

    private static func read(word: String, after last: Token?, known: Set<String>, isSplit: Bool) throws -> [Token] {
        if known.contains(word) { return [.name(word)] }
        if word == "to", last != nil { return [.to] }
        if word == "sqrt" { return [.root] }
        if let f = MathFunction(rawValue: word) {
            // s, i, n and h may all have values.
            if f.isHyperbolic, isSplit { throw MathError.twoWays(word) }
            return [.function(f)]
        }
        if word == "root" {
            if isSplit { throw MathError.twoWays(word) }
            return [.anyRoot]
        }
        if let u = UnitName(word: word), !isSplit || u.isFirst && u.rawValue == word {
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

    private let known: Set<String>

    init(tokens: [Token], known: Set<String>) { self.tokens = tokens; self.known = known }
    private var next: Token? { i < tokens.count ? tokens[i] : nil }
    private mutating func take(_ t: Token) -> Bool {
        if next == t { i += 1; return true }
        return false
    }

    mutating func whole() throws -> Node {
        var n = try sum()
        if take(.to) {
            n = .convert(n, try target())
        }
        guard i == tokens.count else { throw MathError.extra }
        return n
    }

    /// The unit after "to": m, m^2, km/h.
    private mutating func target() throws -> UnitForm {
        var form: UnitForm?, sign = 1.0
        repeat {
            guard case .unit(let u)? = next else { throw MathError.whichUnit }
            i += 1
            var power = sign
            if take(.power) {
                if take(.minus) { power = -power }
                guard case .number(let v)? = next, v != 0 else { throw MathError.whichUnit }
                i += 1
                power *= v
            }
            let part = UnitForm(u, power: power)
            if form == nil { form = part } else { form!.parts += part.parts }
            if take(.over) { sign = -1 } else if take(.times) { sign = 1 } else { return form! }
        } while true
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
        var a = try factor()
        while true {
            if take(.times) { a = .multiply(a, try factor()) }
            else if take(.over) { a = .divide(a, try divisor()) }
            else {
                switch next {
                case .number:
                    // 3 1/2, 10 000 and 5 ft 6 in are not products. 3²4² is.
                    switch tokens[i - 1] {
                    case .unit, .percent: throw MathError.extra
                    case .number where i < 2 || tokens[i - 2] != .power: throw MathError.extra
                    default: a = .multiply(a, try factor())
                    }
                case .name, .function, .root, .open, .anyRoot, .nthRoot, .logBase: a = .multiply(a, try signed())
                default: return a
                }
            }
        }
    }

    /// 1/4 cup is a quarter of a cup. 1/(4 cup) has to be written with brackets.
    private mutating func factor() throws -> Node {
        guard let (top, bottom) = amount() else { return try signed() }
        var a = Node.divide(top, bottom)
        i += next == .minus ? 4 : 3
        while case .unit(let u)? = next { a = try with(u, a) }
        return a
    }
    /// The two numbers, if a fraction with a unit after it comes next.
    private func amount() -> (Node, Node)? {
        let isMinus = next == .minus, k = i + (isMinus ? 1 : 0)
        guard k + 3 < tokens.count, case .number(let a) = tokens[k], tokens[k + 1] == .over,
              case .number(let b) = tokens[k + 2], case .unit = tokens[k + 3] else { return nil }
        return (isMinus ? .negative(.number(a)) : .number(a), .number(b))
    }

    /// In 100 km / 50 km/h, all of 50 km/h is below the line. In 4 J/kg/K, each unit stands alone.
    private mutating func divisor() throws -> Node {
        // 100 km / 1/2 h could be divided by half an hour, or by 1 and then by 2 h.
        if amount() != nil { throw MathError.twoWays("This fraction") }
        let start = next == .minus ? i + 1 : i
        var a = try signed()
        guard start < tokens.count, case .number = tokens[start], endsInUnit else { return a }
        while next == .over || next == .times, i + 1 < tokens.count, case .unit(let u) = tokens[i + 1] {
            // Their h, or hours?
            if known.contains(u.rawValue) { throw MathError.nameAndUnit(u.rawValue) }
            let isOver = next == .over
            i += 2
            let b = take(.power) ? Node.power(.unit(u), try exponent()) : .unit(u)
            a = isOver ? .divide(a, b) : .multiply(a, b)
        }
        return a
    }
    /// True just after 50 km or 50 km^2.
    private var endsInUnit: Bool { Tokenizer.endsInUnit(tokens[..<i]) }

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
        case .nthRoot(let n): return .root(next == .open ? try atom() : try raised(), .number(n))
        case .anyRoot:
            guard take(.open) else { throw MathError.rootNeedsTwo }
            let before = inPower
            inPower = false
            defer { inPower = before }
            let a = try sum()
            guard take(.comma) else { throw MathError.rootNeedsTwo }
            let n = try sum()
            guard take(.close) else { throw next == .comma ? MathError.rootNeedsTwo : MathError.bracket }
            return .root(a, n)
        case .logBase(let b): return .logarithm(base: b, next == .open ? try atom() : try bareArgument(.log))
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
