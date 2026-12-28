import Foundation

/// A number in a line that a person can touch and slide.
public struct ScrubNumber: Hashable, Sendable {
    public let range: Range<String.Index>
    public let value: Double
    /// How much one notch changes it. Ask once, when the slide starts, or 1000 − 100 would change the step halfway.
    ///
    /// The last place that the person wrote is how finely they meant it: 0.25 moves by 0.01, 365 by 1.
    /// Zeros at the end of a whole number are not meant so finely: 1500 moves by 100. But never by more than its second digit,
    /// or 10 would jump to 20 and 1000 to 2000. So 10 moves by 1 and 1000 by 100.
    public let step: Double
}

public enum NumberScrub {
    /// Every number in the line, left to right. Digits in a name such as v2, small ² powers and slips such as 1.2.3 are left out.
    public static func numbers(in line: String) -> [ScrubNumber] { read(line).map(\.number) }

    /// The line with the number at `range` changed to `value`. Nil if `range` is not exactly one number, or `value` is not one.
    /// It is written the same way: 2.50 becomes 2.60, 1,500 becomes 1,600 and 1.5E3 becomes 1.6E3.
    public static func replacing(_ range: Range<String.Index>, in line: String, with value: Double) -> String? {
        guard value.isFinite, let old = read(line).first(where: { $0.number.range == range }) else { return nil }
        guard var new = write(value, like: old) else { return nil }
        if new.hasPrefix("-"), needsBrackets(line, range) { new = "(" + new + ")" }
        return line.replacingCharacters(in: range, with: new)
    }

    private struct Found { var number: ScrubNumber, places: Int, hasCommas: Bool, exponent: String }

    private static func read(_ line: String) -> [Found] {
        let s = Array(line), index = Array(line.indices) + [line.endIndex]
        func digit(_ k: Int) -> Bool { k < s.count && s[k].isASCII && s[k].isNumber }
        var out: [Found] = [], i = 0
        while i < s.count {
            // v2, x10 and log_2 hold digits that are not numbers.
            if s[i].isLetter || s[i] == "_" {
                while i < s.count, s[i].isLetter || s[i] == "_" { i += 1 }
                while digit(i) || (i < s.count && s[i] == "." && digit(i + 1)) { i += 1 }
                continue
            }
            guard digit(i) || (s[i] == "." && digit(i + 1)) else { i += 1; continue }
            let start = i
            guard let n = try? Tokenizer.number(s, &i) else {
                while digit(i) || (i < s.count && s[i] == ".") { i += 1 }
                continue
            }
            let body = s[start..<(n.exponent ?? i)], power = n.exponent.map { String(s[$0..<i]) } ?? ""
            let whole = body.prefix { $0 != "." }.filter { $0 != "," }, places = body.count - (body.firstIndex(of: ".").map { $0 - start + 1 } ?? body.count)
            let zeros = whole.reversed().prefix { $0 == "0" }.count
            let place = places > 0 ? -places : max(0, min(zeros, whole.count - 2))
            let step = scale(1, by: place + tens(power))
            guard step > 0, step.isFinite else { continue }
            out.append(Found(number: ScrubNumber(range: index[start]..<index[i], value: n.value, step: step), places: places, hasCommas: body.contains(","), exponent: power))
        }
        return out
    }
    private static func tens(_ exponent: String) -> Int { Int(exponent.dropFirst().replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")) ?? 0 }
    /// Read from text, because 0.1 made by dividing twice is not quite 0.1.
    private static func scale(_ v: Double, by power: Int) -> Double { Double("\(v)e\(power)") ?? v * pow(10, Double(power)) }

    private static func write(_ value: Double, like old: Found) -> String? {
        let v = old.exponent.isEmpty ? value : value / pow(10, Double(tens(old.exponent))), a = abs(v)
        guard v.isFinite, value == 0 || v != 0 else { return nil }
        if a == 0 { return "0" }
        // Too long to write out. The exponent is a small e, because E can be a name.
        if a >= 1e15 || a < 1e-9 { return String(format: "%.15g", value).contains("e") ? String(format: "%.15g", value) : String(format: "%.14e", value) }
        // Fifteen digits are certain. More would show 0.30000000000000004.
        let digits = max(0, min(20, 14 - Int(floor(log10(a)))))
        var t = String(format: "%.\(digits)f", v), places = digits
        while places > old.places, t.hasSuffix("0") { t.removeLast(); places -= 1 }
        if t.hasSuffix(".") { t.removeLast() }
        if old.hasCommas {
            let sign = t.hasPrefix("-") ? "-" : "", rest = t.drop { $0 == "-" }, whole = rest.prefix { $0 != "." }
            var grouped = ""
            for (k, c) in whole.enumerated() {
                if k > 0, (whole.count - k) % 3 == 0 { grouped.append(",") }
                grouped.append(c)
            }
            t = sign + grouped + rest.dropFirst(whole.count)
        }
        return t + old.exponent
    }

    /// −2² is −4, and (1+2)−3 is a subtraction, so −2 needs brackets there.
    private static func needsBrackets(_ line: String, _ range: Range<String.Index>) -> Bool {
        let before = line[..<range.lowerBound].last { !$0.isWhitespace }, after = line[range.upperBound...].first { !$0.isWhitespace }
        if let after, "^!⁰¹²³⁴⁵⁶⁷⁸⁹⁻".contains(after) { return true }
        return before.map { !"=(,+-−–*×·∙/÷^".contains($0) } ?? false
    }
}
