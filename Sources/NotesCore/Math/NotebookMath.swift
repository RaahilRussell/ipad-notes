import Foundation

public struct GraphFunction: Sendable {
    public let source: String
    let expression: Expression
    let values: [String: Quantity]
    let degrees: Bool

    /// The height at `x`, or nil where the curve has a gap.
    public func callAsFunction(_ x: Double) -> Double? {
        var v = values
        v["x"] = Quantity(x)
        return (try? expression.value(v, degrees: degrees))?.value
    }

    public func samples(from a: Double, to b: Double, count: Int = 300) -> [(x: Double, y: Double?)] {
        guard count > 0, a.isFinite, b.isFinite else { return [] }
        return (0...count).map { i in
            let x = a + (b - a) * Double(i) / Double(count)
            return (x, self(x))
        }
    }

    /// Where the curve crosses zero. A jump such as 1/x is not a crossing.
    public func zeros(from a: Double, to b: Double) -> [Double] {
        let points = samples(from: a, to: b, count: 400)
        var out: [Double] = []
        for (p, n) in zip(points, points.dropFirst()) {
            guard let y0 = p.y else { continue }
            if y0 == 0 { out.append(p.x); continue }
            guard let y1 = n.y, y0 * y1 < 0 else { continue }
            var lo = p.x, hi = n.x, low = y0, gap = false
            for _ in 0..<60 {
                let mid = (lo + hi) / 2
                guard let y = self(mid) else { gap = true; break }
                if low * y <= 0 { hi = mid } else { lo = mid; low = y }
            }
            if !gap, let y = self(hi), abs(y) < 1e-6 { out.append(hi) }
        }
        if let last = points.last, last.y == 0 { out.append(last.x) }
        return out
    }
}

public enum LineResult: Sendable {
    case empty
    case text
    case set(name: String, Quantity)
    case answer(Quantity, exact: String?)
    case function(GraphFunction)
    case error(MathError)
}

public enum NotebookMath {
    /// Works out lines in page order. A name can be used only after the line that sets it.
    public static func solve(_ lines: [String], degrees: Bool = false) -> [LineResult] {
        var env: [String: Quantity] = [:]
        return lines.map { solve($0.trimmingCharacters(in: .whitespacesAndNewlines), &env, degrees) }
    }

    static func answer(_ v: Quantity) throws -> LineResult {
        guard v.sureText() != nil else { throw MathError.notExact }
        return .answer(v, exact: v.isPlain ? NumberText.fraction(v.value) : nil)
    }

    /// The names that have a value after these lines, for a column written below them.
    public static func names(after lines: [String], degrees: Bool = false) -> [String: Quantity] {
        var env: [String: Quantity] = [:]
        for l in lines { _ = solve(l.trimmingCharacters(in: .whitespacesAndNewlines), &env, degrees) }
        return env
    }

    private static func solve(_ line: String, _ env: inout [String: Quantity], _ degrees: Bool) -> LineResult {
        if line.isEmpty { return .empty }
        guard let equals = line.firstIndex(of: "=") else { return .text }
        do {
            if line.hasSuffix("=") {
                let v = try Expression(String(line.dropLast()), known: Set(env.keys)).value(env, degrees: degrees)
                return try answer(v)
            }
            let name = line[..<equals].trimmingCharacters(in: .whitespaces)
            let source = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            // Letters, then maybe a number, as in v2.
            let letters = String(name.prefix { $0.isASCII && $0.isLetter })
            guard !letters.isEmpty, name.dropFirst(letters.count).allSatisfy({ $0.isASCII && $0.isNumber }) else { return .text }
            if letters == "to" || MathFunction(rawValue: letters) != nil || Expression.constants[letters] != nil {
                throw MathError.reserved(name)
            }
            // If this line fails, an older value must not be used below it.
            // The line itself may still use it, as in x = x + 1.
            let old = env.removeValue(forKey: name)
            var above = env
            above[name] = old

            if name == "y", env["x"] == nil {
                let e = try Expression(source, known: Set(above.keys).union(["x"]))
                if e.names.contains("x") {
                    var trial = above
                    trial["x"] = Quantity(0.7391)
                    do { _ = try e.value(trial, degrees: degrees) } catch let error as MathError where error.isGap {}
                    return .function(GraphFunction(source: source, expression: e, values: above, degrees: degrees))
                }
            }
            let v = try Expression(source, known: Set(above.keys)).value(above, degrees: degrees)
            guard v.sureText() != nil else { throw MathError.notExact }
            env[name] = v
            return .set(name: name, v)
        } catch let error as MathError {
            return .error(error)
        } catch {
            return .error(.noAnswer)
        }
    }
}
