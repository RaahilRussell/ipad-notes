import Foundation

/// A height, how far off it may be, and which side of every jump it is on.
struct GraphSample: Sendable {
    var value: Double, doubt: Double
    /// Changes when a divisor changes sign, tan starts a new branch or round takes a step. A curve is never joined across a change without a closer look.
    var side: UInt64
}

/// The calculator's steps as a flat list, for plain numbers only. The same rules as `Node.value`, to the last bit: a test compares them.
struct QuickMath: Sendable {
    private enum Step {
        case number(Double, Double), x, y, negative, add, subtract, same, multiply, divide(same: Bool), power, call(MathFunction)
    }
    private struct Cell { var v = 0.0, d = 0.0 }
    private var steps: [Step] = []
    private let degrees: Bool

    /// Nil if something needs the full rules, such as a unit.
    init?(_ root: Node, across: [String], values: [String: Quantity], degrees: Bool) {
        self.degrees = degrees
        guard values.values.allSatisfy(\.isPlain), add(root, across, values) else { return nil }
    }

    /// True if the value is the same everywhere. False for anything not known here.
    private static func isFixed(_ n: Node, _ across: [String]) -> Bool {
        switch n {
        case .number: true
        case .name(let s): !across.contains(s)
        case .negative(let a), .factorial(let a), .percent(let a), .call(_, let a): isFixed(a, across)
        case .add(let a, let b), .subtract(let a, let b), .multiply(let a, let b), .divide(let a, let b), .power(let a, let b): isFixed(a, across) && isFixed(b, across)
        default: false
        }
    }
    private mutating func add(_ n: Node, _ across: [String], _ values: [String: Quantity]) -> Bool {
        if Self.isFixed(n, across) {
            guard let q = try? n.value(values, degrees), q.isPlain else { return false }
            steps.append(.number(q.value, q.doubt))
            return true
        }
        let step: Step, parts: [Node]
        switch n {
        case .name(let s): step = s == across[0] ? .x : .y; parts = []
        case .negative(let a): step = .negative; parts = [a]
        case .add(let a, let b): step = .add; parts = [a, b]
        case .subtract(let a, let b): step = a == b ? .same : .subtract; parts = [a, b]
        case .multiply(let a, let b): step = .multiply; parts = [a, b]
        case .divide(let a, let b): step = .divide(same: a == b); parts = [a, b]
        case .power(let a, let b): step = .power; parts = [a, b]
        case .call(let f, let a): step = .call(f); parts = [a]
        default: return false
        }
        for p in parts { guard add(p, across, values) else { return false } }
        steps.append(step)
        return true
    }

    private static func isWhole(_ v: Double) -> Bool { v == v.rounded(.towardZero) }
    private static func rounding(_ r: Double, _ a: Double, _ b: Double) -> Double {
        abs(r) < 9_007_199_254_740_992 && isWhole(r) && isWhole(a) && isWhole(b) ? 0 : abs(r) * NumberText.step
    }

    func value(_ x: Double, _ y: Double) -> GraphSample? {
        withUnsafeTemporaryAllocation(of: Cell.self, capacity: steps.count + 1) { s in
            var n = 0, side: UInt64 = 0
            func turn(_ k: UInt64) { side = (side ^ k) &* 0x100_0000_01B3 }
            for step in steps {
                switch step {
                case .number(let v, let d): s[n] = Cell(v: v, d: d); n += 1; continue
                case .x: s[n] = Cell(v: x); n += 1; continue
                case .y: s[n] = Cell(v: y); n += 1; continue
                case .negative: s[n - 1].v = -s[n - 1].v; continue
                case .call(let f):
                    let a = s[n - 1]
                    guard let q = try? Node.call(f, Quantity(a.v, doubt: a.d), degrees), q.value.isFinite else { return nil }
                    if f == .tan { turn((a.v / (degrees ? 180 : .pi)).rounded().bitPattern) }
                    if f == .round { turn(q.value.bitPattern) }
                    s[n - 1] = Cell(v: q.value, d: q.doubt)
                    continue
                default: break
                }
                let a = s[n - 2], b = s[n - 1]
                n -= 1
                var v = 0.0, d = 0.0
                switch step {
                case .add, .subtract:
                    var c = b.v
                    if case .subtract = step { c = -c }
                    v = a.v + c
                    d = a.d + b.d + Self.rounding(v, a.v, c)
                    if abs(v) <= d { v = 0 }
                case .multiply:
                    v = a.v * b.v
                    if v == 0, a.v != 0, b.v != 0 { return nil }
                    d = abs(a.v) * b.d + abs(b.v) * a.d + a.d * b.d + Self.rounding(v, a.v, b.v)
                case .divide(let same):
                    guard abs(b.v) > b.d else { return nil }
                    v = a.v / b.v
                    if v == 0, a.v != 0 { return nil }
                    d = same ? 0 : (a.d + abs(v) * b.d) / (abs(b.v) - b.d) + Self.rounding(v, a.v, b.v)
                    turn(b.v < 0 ? 1 : 2)
                case .power:
                    if a.v == 0, b.v < 0 { return nil }
                    v = pow(a.v, b.v)
                    if v == 0, a.v != 0 { return nil }
                    let size = abs(a.v)
                    let moves = size == 0 ? 0 : expm1(abs(b.v) * a.d / max(size - a.d, 1e-300) + abs(log(size)) * b.d)
                    d = abs(v) * moves + 2 * Self.rounding(v, a.v, b.v)
                    if b.v < 0 { turn(a.v < 0 ? 1 : 2) }
                default: break      // the same thing taken from itself is 0
                }
                guard v.isFinite else { return nil }
                s[n - 1] = Cell(v: v, d: d)
            }
            return GraphSample(value: s[0].v, doubt: s[0].d, side: side)
        }
    }
}
