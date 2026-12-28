import Foundation

/// The sign left of a number in a column.
public enum ColumnSign: String, Codable, Sendable, CaseIterable {
    case plus = "+", minus = "−", times = "×", over = "÷"

    init?(_ c: Character) {
        switch c {
        case "+": self = .plus
        case "-", "−", "–": self = .minus
        case "×", "*", "·": self = .times
        case "÷", "/": self = .over
        default: return nil
        }
    }
}

public struct ColumnRow: Hashable, Codable, Sendable {
    /// Nil means add.
    public var sign: ColumnSign?
    /// A number, with a unit if it has one, or a name set earlier.
    public var number: String
    public init(_ sign: ColumnSign?, _ number: String) { self.sign = sign; self.number = number }
    /// A row as written: "12", "+ 12" or "× 3".
    public init(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces), sign = t.first.flatMap(ColumnSign.init)
        self.init(sign, sign == nil ? t : String(t.dropFirst()).trimmingCharacters(in: .whitespaces))
    }
}

public enum ColumnMath {
    /// Works out a column from top to bottom: 2, 3, × 4 is 20, not 14.
    /// `names` are the ones set above it. `NotebookMath.names(after:)` gives them.
    public static func solve(_ rows: [ColumnRow], names: [String: Quantity] = [:], degrees: Bool = false) -> LineResult {
        guard let first = rows.first else { return .empty }
        do {
            // Nothing comes before the first row, so there is nothing to multiply or divide.
            guard first.sign != .times, first.sign != .over else { throw MathError.incomplete }
            // The result so far goes by a name that nobody can write.
            var env = names, sum = try read(first, names)
            if first.sign == .minus { sum = .negative(sum) }
            env["#"] = try sum.value(names, degrees)
            for row in rows.dropFirst() {
                let so = Node.name("#"), n = try read(row, names)
                let step: Node = switch row.sign ?? .plus {
                case .plus: .add(so, n)
                case .minus: .subtract(so, n)
                case .times: .multiply(so, n)
                case .over: .divide(so, n)
                }
                env["#"] = try step.value(env, degrees)
            }
            return try NotebookMath.answer(env["#"]!)
        } catch { return .error(error as? MathError ?? .noAnswer) }
    }

    private static func read(_ row: ColumnRow, _ names: [String: Quantity]) throws -> Node {
        let n = try Expression(row.number, known: Set(names.keys)).root
        if case .convert = n { throw MathError.extra }
        return n
    }
}
