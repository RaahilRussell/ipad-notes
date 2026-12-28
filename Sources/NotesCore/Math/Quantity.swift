import Foundation

/// Powers of metre, kilogram and second.
public struct Dimension: Hashable, Codable, Sendable {
    public var length = 0.0, mass = 0.0, time = 0.0
    public init(length: Double = 0, mass: Double = 0, time: Double = 0) {
        self.length = length; self.mass = mass; self.time = time
    }
    var isPlain: Bool { matches(Dimension()) }
    func matches(_ o: Dimension) -> Bool {
        abs(length - o.length) < 1e-9 && abs(mass - o.mass) < 1e-9 && abs(time - o.time) < 1e-9
    }
    func adding(_ o: Dimension, times k: Double) -> Dimension {
        Dimension(length: length + k * o.length, mass: mass + k * o.mass, time: time + k * o.time)
    }
    func scaled(_ k: Double) -> Dimension { Dimension().adding(self, times: k) }
}

public enum UnitName: String, Codable, Sendable, CaseIterable {
    case mm, cm, m, km, `in`, ft, yd, mi, g, kg, oz, lb, s, min, h

    /// Size in metres, kilograms or seconds.
    var size: Double {
        switch self {
        case .mm: 0.001
        case .cm: 0.01
        case .m, .kg, .s: 1
        case .km: 1000
        case .in: 0.0254
        case .ft: 0.3048
        case .yd: 0.9144
        case .mi: 1609.344
        case .g: 0.001
        case .oz: 0.028349523125
        case .lb: 0.45359237
        case .min: 60
        case .h: 3600
        }
    }
    var dimension: Dimension {
        switch self {
        case .mm, .cm, .m, .km, .in, .ft, .yd, .mi: Dimension(length: 1)
        case .g, .kg, .oz, .lb: Dimension(mass: 1)
        case .s, .min, .h: Dimension(time: 1)
        }
    }
}

/// A value in metres, kilograms and seconds, plus the unit to show it in.
public struct Quantity: Hashable, Codable, Sendable {
    public var value: Double
    public var dimension: Dimension
    public var shown: UnitName?
    /// The true value is at most this far from `value`. Digits that depend on it are never shown.
    var doubt = 0.0
    public init(_ value: Double, _ dimension: Dimension = Dimension(), shown: UnitName? = nil) {
        self.value = value; self.dimension = dimension; self.shown = shown
    }
    init(_ value: Double, _ dimension: Dimension = Dimension(), shown: UnitName? = nil, doubt: Double) {
        self.init(value, dimension, shown: shown)
        self.doubt = doubt
    }
    public var isPlain: Bool { dimension.isPlain }

    /// The answer as text, for example "85.59 m" or "−4".
    public func text(places: Int? = nil) -> String { sureText(places: places) ?? NumberText.format(value, places: places) }
    /// Nil if fewer than five digits are certain.
    func sureText(places: Int? = nil) -> String? {
        var v = value, d = doubt, unit = ""
        if !isPlain {
            if let shown, shown.dimension.matches(dimension) {
                v /= shown.size
                if shown.size != 1 { d = d / shown.size + abs(v) * NumberText.step }
                unit = " " + shown.rawValue
            } else {
                unit = " " + baseUnits
            }
        }
        return NumberText.sure(v, doubt: d, places: places).map { $0 + unit }
    }

    private var baseUnits: String {
        let parts = [("m", dimension.length), ("kg", dimension.mass), ("s", dimension.time)]
        func side(_ sign: Double) -> String {
            parts.filter { $0.1 * sign > 1e-9 }
                .map { abs(abs($0.1) - 1) < 1e-9 ? $0.0 : $0.0 + "^" + NumberText.format(abs($0.1)) }
                .joined(separator: "·")
        }
        let top = side(1), bottom = side(-1)
        return (top.isEmpty ? "1" : top) + (bottom.isEmpty ? "" : "/" + bottom)
    }
}

public enum NumberText {
    /// How far one step of arithmetic can be off, for a value of 1.
    static let step = 0x1p-53

    /// The most digits that are the same wherever in its range the true value is. Nil if that is fewer than five.
    static func sure(_ v: Double, doubt: Double, places: Int? = nil) -> String? {
        if doubt == 0 { return format(v, places: places) }
        let a = abs(v)
        guard a > 0 else { return doubt < 1e-7 ? "0" : nil }
        guard a.isFinite, doubt < a * 1e-4 else { return nil }
        let low = v - doubt, high = v + doubt, whole = format(v, places: places)
        if format(low, places: places) == whole, format(high, places: places) == whole { return whole }
        let top = Int(floor(log10(a)))
        for digits in stride(from: 9, through: 5, by: -1) {
            let isLong = a >= 1e12 || a < 1e-6 || top >= digits
            func write(_ x: Double) -> String { isLong ? scientific(x, digits: digits) : signed(trimmed(String(format: "%.\(digits - 1 - top)f", x))) }
            if isLong && digits > 7 { continue }
            let t = write(v)
            if write(low) == t, write(high) == t { return t }
        }
        return nil
    }
    private static func scientific(_ v: Double, digits: Int) -> String {
        let parts = String(format: "%.\(digits - 1)e", v).split(separator: "e")
        return signed(trimmed(String(parts[0])) + "e\(Int(parts[1]) ?? 0)")
    }

    /// Ten significant digits, or every digit of a whole number, no trailing zeros, a real minus sign.
    public static func format(_ v: Double, places: Int? = nil) -> String {
        guard v.isFinite else { return "?" }
        let a = abs(v)
        if a == 0 { return "0" }
        if a >= 1e12 || a < 1e-6 {
            let parts = String(format: "%.6e", v).split(separator: "e")
            let power = Int(parts[1]) ?? 0
            let short = trimmed(String(parts[0])) + "e\(power)"
            // A whole number that would lose digits is written out, as long as every digit is certain.
            if a >= 1e12, a < 9_007_199_254_740_992, v == v.rounded(), Double(short) != v { return signed(String(format: "%.0f", v)) }
            return signed(short)
        }
        // Whole numbers keep every digit. Otherwise noise past ten digits goes, so 0.1 + 0.2 shows as 0.3.
        let digits = max(0, 9 - Int(floor(log10(a))))
        let wanted = min(digits, max(0, min(places ?? digits, 15)))
        let out = trimmed(String(format: "%.\(wanted)f", v))
        return out == "-0" ? "0" : signed(out)
    }

    /// A simple fraction equal to `v`, or nil. Whole numbers return nil.
    public static func fraction(_ v: Double) -> String? {
        let s = abs(v)
        guard v.isFinite, s < 1e4, s != s.rounded() else { return nil }
        for d in 2...999 {
            let n = (s * Double(d)).rounded()
            // 435 held as 434.99999999999994 is a whole number, not 870/2.
            if n > 0, abs(n / Double(d) - s) <= 4 * s.ulp { return Int(n) % d == 0 ? nil : (v < 0 ? "−" : "") + "\(Int(n))/\(d)" }
        }
        return nil
    }

    private static func trimmed(_ s: String) -> String {
        guard s.contains(".") else { return s }
        var s = s
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
    private static func signed(_ s: String) -> String { s.replacingOccurrences(of: "-", with: "−") }
}
