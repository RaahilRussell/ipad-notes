import Foundation

/// What a math line is on a graph.
public enum GraphReading: Equatable, Sendable {
    case graph(GraphEquation)
    case problem(MathError)

    /// Reads lines in page order. Nil for a line that is not an equation with unknowns.
    public static func all(_ lines: [String], degrees: Bool = false) -> [GraphReading?] {
        var known: [String: Quantity] = [:]
        return zip(lines, NotebookMath.solve(lines, degrees: degrees)).map { line, result -> GraphReading? in
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            switch result {
            case .set(let name, let q): known[name] = q; return nil
            case .empty, .text, .answer: return nil
            case .function, .error: break
            }
            guard !line.hasSuffix("="), let equals = line.firstIndex(of: "=") else { return nil }
            let name = line[..<equals].trimmingCharacters(in: .whitespaces)
            // The line itself may use the old value, as in y = y + x. Lines below may not.
            defer { known[name] = nil }
            // The calculator's reason comes first, unless it is only a missing name.
            if case .error(let e) = result { if case .unknownName = e {} else { return .problem(e) } }
            do throws(MathError) { return .graph(try GraphEquation(up: name, line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces), known: known, degrees: degrees)) }
            catch { return .problem(error) }
        }
    }
}

extension GraphFunction {
    /// Its equation as it can be kept in a file, for a line that is not typed on the page. Nil if it uses a name with a unit.
    public var copy: GraphCopy? {
        let used = values.filter { expression.names.contains($0.key) && $0.key != "x" }
        return used.values.allSatisfy(\.isPlain) ? GraphCopy(up: "y", source: source, values: used.mapValues(\.value), doubts: used.mapValues(\.doubt), degrees: degrees) : nil
    }
}
extension GraphCopy {
    public var reading: GraphReading {
        do throws(MathError) {
            // With no doubt in the file, nothing is certain.
            let known = Dictionary(uniqueKeysWithValues: values.map { ($0, Quantity($1, doubt: doubts[$0] ?? .infinity)) })
            return .graph(try GraphEquation(up: up, source, known: known, degrees: degrees))
        } catch { return .problem(error) }
    }
}

/// `y = f(x)` or `z = f(x, y)`, ready to be worked out for many points.
public struct GraphEquation: Sendable {
    /// The letter on the left. It goes on the vertical axis.
    public let up: String
    /// One unknown, or two for a surface.
    public let across: [String]
    public let source: String
    /// The unit of the heights, or nil for plain numbers.
    public let unit: String?
    let degrees: Bool
    private let expression: Expression, values: [String: Quantity]
    private let dimension: Dimension, form: UnitForm?

    public var isSurface: Bool { across.count == 2 }
    public var text: String { "\(up) = \(source)" }

    init(up: String, _ source: String, known: [String: Quantity], degrees: Bool) throws(MathError) {
        let (e, unknown) = try Self.read(source, known: Set(known.keys))
        guard !unknown.contains(up) else { throw .unknownName(up) }
        // Of too many letters, x, y and t are most likely meant to be unknown.
        guard unknown.count < 3 else { throw .unknownName(unknown.last { !["x", "y", "t"].contains($0) } ?? unknown[2]) }
        guard !unknown.isEmpty else { throw .noAnswer }
        let across = unknown.sorted(), values = known.filter { e.names.contains($0.key) }
        // A mistake such as adding kg to a plain number is the same everywhere, but a gap can hide it. So try a few places.
        var first: Quantity?
        for (x, y) in [(0.7391, 0.4217), (-0.7391, 1.3), (2.2, -1.7), (17.3, 11.9), (-31.7, 3.1), (1, 1), (0, 0)] {
            do throws(MathError) {
                let q = try Self.work(e, values, across, x, y, degrees)
                if first == nil { first = q }
            } catch { if !error.isGap { throw error } }
        }
        self.up = up
        self.source = source
        self.degrees = degrees
        self.across = across
        self.values = values
        expression = e
        dimension = first?.dimension ?? Dimension()
        if let q = first, !q.isPlain {
            form = q.form.flatMap { $0.dimension.matches(q.dimension) ? $0 : nil }
            unit = form?.text(isOne: false) ?? String(Quantity(1, q.dimension).text().dropFirst(2))      // after "1 "
        } else {
            form = nil
            unit = nil
        }
    }

    /// Finds the unknowns. Only a single letter, maybe with a number (x1), can be one: a longer word is more likely a slip.
    private static func read(_ source: String, known: Set<String>) throws(MathError) -> (Expression, [String]) {
        var unknown: [String] = []
        while true {
            do {
                let e = try Expression(source, known: known.union(unknown))
                return (e, unknown.filter(e.names.contains))
            } catch MathError.unknownName(let word) {
                guard unknown.count < 5, !unknown.contains(word) else { throw .unknownName(word) }
                if word.prefix(while: \.isLetter).count == 1 { unknown.append(word); continue }
                // xy is x times y. ab is not taken apart unless a and b are known.
                let letters = word.map(String.init)
                let new = letters.filter { !known.contains($0) && !unknown.contains($0) && Expression.constants[$0] == nil }
                guard !new.isEmpty, new.allSatisfy(["x", "y", "z", "t"].contains) else { throw .unknownName(word) }
                for n in new where !unknown.contains(n) { unknown.append(n) }
            } catch { throw error as? MathError ?? .noAnswer }
        }
    }

    private static func work(_ e: Expression, _ values: [String: Quantity], _ across: [String], _ x: Double, _ y: Double, _ degrees: Bool) throws(MathError) -> Quantity {
        var v = values
        v[across[0]] = Quantity(x)
        if across.count > 1 { v[across[1]] = Quantity(y) }
        do { return try e.value(v, degrees: degrees) } catch { throw error as? MathError ?? .noAnswer }
    }

    /// The answer with its unit, or nil where there is none.
    func quantity(_ x: Double, _ y: Double = 0) -> Quantity? {
        guard x.isFinite, y.isFinite, let q = try? Self.work(expression, values, across, x, y, degrees), q.dimension.matches(dimension) else { return nil }
        return q
    }
    /// The height in the unit of the axis, or nil where the graph has a gap.
    public func value(_ x: Double, _ y: Double = 0) -> Double? { quantity(x, y).map(inUnit) }
    private func inUnit(_ q: Quantity) -> Double { form.map { q.value / $0.size - ($0.single?.offset ?? 0) } ?? q.value }
    /// The height to draw, for a plot that shows these heights. Not a number in a gap, and where rounding could be seen: the shape would be made up.
    /// Heights far out of view are left as they are. Swift Charts needs them to see where a curve jumps.
    public func drawn(_ x: Double, _ y: Double = 0, in shown: ClosedRange<Double>) -> Double {
        guard let q = quantity(x, y) else { return .nan }
        let v = inUnit(q)
        return q.doubt / (form?.size ?? 1) <= max((shown.upperBound - shown.lowerBound) / 800, abs(v) * 1e-3) ? v : .nan
    }
}

extension GraphEquation: Equatable {
    /// True if both draw the same line, so nothing needs drawing again.
    public static func == (a: GraphEquation, b: GraphEquation) -> Bool {
        a.up == b.up && a.source == b.source && a.degrees == b.degrees && a.across == b.across && a.values == b.values
    }
}

extension Page {
    /// Every math line that can be graphed, or why it cannot.
    public func graphReadings(degrees: Bool = false) -> [ItemID: GraphReading] {
        let lines = mathLines
        var out: [ItemID: GraphReading] = [:]
        for (l, r) in zip(lines, GraphReading.all(lines.map(\.source), degrees: degrees)) { out[l.id] = r }
        return out
    }
}
