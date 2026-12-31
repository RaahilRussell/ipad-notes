import Foundation

/// Powers of metre, kilogram, second, kelvin, byte and radian.
public struct Dimension: Hashable, Codable, Sendable {
    public var length = 0.0, mass = 0.0, time = 0.0, heat = 0.0, data = 0.0, angle = 0.0
    public init(length: Double = 0, mass: Double = 0, time: Double = 0) {
        self.length = length; self.mass = mass; self.time = time
    }
    init(length: Double = 0, mass: Double = 0, time: Double = 0, heat: Double = 0, data: Double = 0, angle: Double = 0) {
        self.init(length: length, mass: mass, time: time)
        self.heat = heat; self.data = data; self.angle = angle
    }
    var isPlain: Bool { matches(Dimension()) }
    var isAngle: Bool { matches(Dimension(angle: 1)) }
    func matches(_ o: Dimension) -> Bool {
        abs(length - o.length) < 1e-9 && abs(mass - o.mass) < 1e-9 && abs(time - o.time) < 1e-9
            && abs(heat - o.heat) < 1e-9 && abs(data - o.data) < 1e-9 && abs(angle - o.angle) < 1e-9
    }
    func adding(_ o: Dimension, times k: Double) -> Dimension {
        Dimension(length: length + k * o.length, mass: mass + k * o.mass, time: time + k * o.time,
                  heat: heat + k * o.heat, data: data + k * o.data, angle: angle + k * o.angle)
    }
    func scaled(_ k: Double) -> Dimension { Dimension().adding(self, times: k) }
}

public enum UnitName: String, Codable, Sendable, CaseIterable {
    case mm, cm, m, km, `in`, ft, yd, mi, g, kg, oz, lb, s, min, h
    case day, week, mph, acre, ha, L, mL, gal, cup, C, F, K
    case bit, B, KB, MB, GB, TB, J, kJ, cal, kcal, kWh, W, kW, hp, Pa, kPa, bar, psi, atm, deg, rad

    /// Size in metres, kilograms, seconds, kelvins, bytes or radians. US gallon and cup, mechanical horsepower. A KB is 1000 bytes, as on the iPad.
    var size: Double {
        switch self {
        case .mm: 0.001
        case .cm: 0.01
        case .m, .kg, .s, .C, .K, .B, .J, .W, .Pa, .rad: 1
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
        case .day: 86400
        case .week: 604800
        case .mph: 0.44704
        case .acre: 4046.8564224
        case .ha: 10000
        case .L: 0.001
        case .mL: 0.000001
        case .gal: 0.003785411784
        case .cup: 0.0002365882365
        case .F: 5.0 / 9
        case .bit: 0.125
        case .KB, .kJ, .kW, .kPa: 1000
        case .MB: 1e6
        case .GB: 1e9
        case .TB: 1e12
        case .cal: 4.184
        case .kcal: 4184
        case .kWh: 3_600_000
        case .hp: 745.69987158227022
        case .bar: 100_000
        case .psi: 6894.7572931683613
        case .atm: 101_325
        case .deg: .pi / 180
        }
    }
    var dimension: Dimension {
        switch self {
        case .mm, .cm, .m, .km, .in, .ft, .yd, .mi: Dimension(length: 1)
        case .g, .kg, .oz, .lb: Dimension(mass: 1)
        case .s, .min, .h, .day, .week: Dimension(time: 1)
        case .mph: Dimension(length: 1, time: -1)
        case .acre, .ha: Dimension(length: 2)
        case .L, .mL, .gal, .cup: Dimension(length: 3)
        case .C, .F, .K: Dimension(heat: 1)
        case .bit, .B, .KB, .MB, .GB, .TB: Dimension(data: 1)
        case .J, .kJ, .cal, .kcal, .kWh: Dimension(length: 2, mass: 1, time: -2)
        case .W, .kW, .hp: Dimension(length: 2, mass: 1, time: -3)
        case .Pa, .kPa, .bar, .psi, .atm: Dimension(length: -1, mass: 1, time: -2)
        case .deg, .rad: Dimension(angle: 1)
        }
    }
    /// Degrees from absolute zero to this scale's zero. Nil for units that start at zero.
    var offset: Double? {
        switch self {
        case .C: 273.15
        case .F: 459.67
        default: nil
        }
    }
    /// The first 15. A name such as m has its own rules, which must not change.
    var isFirst: Bool {
        switch self {
        case .mm, .cm, .m, .km, .in, .ft, .yd, .mi, .g, .kg, .oz, .lb, .s, .min, .h: true
        default: false
        }
    }
    func text(isOne: Bool) -> String {
        switch self {
        case .C, .F: "°" + rawValue
        case .day, .week, .cup, .acre, .bit: isOne ? rawValue : rawValue + "s"
        default: rawValue
        }
    }

    /// A unit as people write it: mL, feet, Kilometres. "Calories" on food are kcal, so a capital C there is not read.
    init?(word: String) {
        if let u = UnitName(rawValue: word) { self = u; return }
        if let u = UnitName.short[word] { self = u; return }
        guard word.count > 2, !word.hasPrefix("Cal"), word.dropFirst().allSatisfy(\.isLowercase), let u = UnitName.words[word.lowercased()] else { return nil }
        self = u
    }
    private static let short: [String: UnitName] = ["l": .L, "ml": .mL, "kB": .KB, "hr": .h, "hrs": .h, "mins": .min, "sec": .s, "secs": .s, "lbs": .lb]
    private static let words: [String: UnitName] = {
        var w: [String: UnitName] = ["foot": .ft, "feet": .ft, "inch": .in, "inches": .in, "horsepower": .hp, "celsius": .C, "fahrenheit": .F]
        let each: [(String, UnitName)] = [
            ("millimeter", .mm), ("centimeter", .cm), ("meter", .m), ("kilometer", .km), ("yard", .yd), ("mile", .mi),
            ("gram", .g), ("kilogram", .kg), ("ounce", .oz), ("pound", .lb), ("second", .s), ("minute", .min), ("hour", .h), ("day", .day), ("week", .week),
            ("acre", .acre), ("hectare", .ha), ("liter", .L), ("milliliter", .mL), ("gallon", .gal), ("cup", .cup), ("kelvin", .K),
            ("bit", .bit), ("byte", .B), ("kilobyte", .KB), ("megabyte", .MB), ("gigabyte", .GB), ("terabyte", .TB),
            ("joule", .J), ("kilojoule", .kJ), ("calorie", .cal), ("kilocalorie", .kcal), ("watt", .W), ("kilowatt", .kW),
            ("pascal", .Pa), ("kilopascal", .kPa), ("bar", .bar), ("atmosphere", .atm), ("degree", .deg), ("radian", .rad),
        ]
        for (one, u) in each {
            for t in one.hasSuffix("ter") ? [one, one.dropLast(2) + "re"] : [one] { w[t] = u; w[t + "s"] = u }
        }
        return w
    }()
}

/// Units multiplied and divided, such as km/h or m^2.
struct UnitForm: Hashable, Codable, Sendable {
    struct Part: Hashable, Codable, Sendable { var unit: UnitName, power: Double }
    var parts: [Part]
    init(_ u: UnitName, power: Double = 1) { parts = [Part(unit: u, power: power)] }

    /// The unit, if it is just one.
    var single: UnitName? { parts.count == 1 && parts[0].power == 1 ? parts[0].unit : nil }
    /// Top and bottom apart, because 1000 and 3600 are exact and 1/3600 is not.
    var size: Double { product { $0 > 0 } / product { $0 < 0 } }
    private func product(_ side: (Double) -> Bool) -> Double { parts.filter { side($0.power) }.reduce(1) { $0 * pow($1.unit.size, abs($1.power)) } }
    var dimension: Dimension { parts.reduce(Dimension()) { $0.adding($1.unit.dimension, times: $1.power) } }
    /// How many steps of rounding `size` can hold, and one for using it.
    var steps: Double { single != nil ? 2 : parts.reduce(3) { $0 + 3 * max(1, abs($1.power)) } }

    func text(isOne: Bool) -> String {
        if let single { return single.text(isOne: isOne) }
        return UnitForm.text(parts.map { ($0.unit.text(isOne: true), $0.power) })
    }
    static func text(_ parts: [(String, Double)]) -> String {
        func side(_ sign: Double) -> String {
            parts.filter { $0.1 * sign > 1e-9 }
                .map { abs(abs($0.1) - 1) < 1e-9 ? $0.0 : $0.0 + "^" + NumberText.format(abs($0.1)) }
                .joined(separator: "·")
        }
        let top = side(1), bottom = side(-1)
        return (top.isEmpty ? "1" : top) + (bottom.isEmpty ? "" : "/" + bottom)
    }
}

/// A value in metres, kilograms and seconds, plus the unit to show it in.
public struct Quantity: Hashable, Codable, Sendable {
    public var value: Double
    public var dimension: Dimension
    public var shown: UnitName? {
        get { form?.single }
        set { form = newValue.map { UnitForm($0) } }
    }
    /// What to show it in. Nil means metres, kilograms and so on.
    var form: UnitForm?
    /// A temperature read off a scale, such as 20 °C. It can be converted, but not added to or doubled.
    var isReading = false
    /// The difference of two temperatures. 20 K more is not −253.15 °C.
    var isChange = false
    /// The true value is at most this far from `value`. Digits that depend on it are never shown.
    var doubt = 0.0
    public init(_ value: Double, _ dimension: Dimension = Dimension(), shown: UnitName? = nil) {
        self.value = value; self.dimension = dimension; form = shown.map { UnitForm($0) }
    }
    init(_ value: Double, _ dimension: Dimension = Dimension(), shown: UnitName? = nil, doubt: Double) {
        self.init(value, dimension, shown: shown)
        self.doubt = doubt
    }
    init(_ value: Double, _ dimension: Dimension, form: UnitForm?, doubt: Double) {
        self.init(value, dimension)
        self.form = form; self.doubt = doubt
    }
    public var isPlain: Bool { dimension.isPlain }

    /// The answer as text, for example "85.59 m" or "−4".
    public func text(places: Int? = nil) -> String { sureText(places: places) ?? NumberText.format(value, places: places) }
    /// Nil if fewer than five digits are certain.
    func sureText(places: Int? = nil) -> String? {
        if isPlain { return NumberText.sure(value, doubt: doubt, places: places) }
        guard let form, form.dimension.matches(dimension) else { return NumberText.sure(value, doubt: doubt, places: places).map { $0 + " " + baseUnits } }
        var v = value, d = doubt
        let size = form.size
        if size != 1 { v /= size; d = d / size + abs(v) * form.steps * NumberText.step }
        if let zero = form.single?.offset {
            d += zero * 2 * NumberText.step
            v -= zero
            if abs(v) <= d { v = 0 }
        }
        return NumberText.sure(v, doubt: d, places: places).map { $0 + " " + form.text(isOne: $0 == "1") }
    }

    private var baseUnits: String {
        UnitForm.text([("m", dimension.length), ("kg", dimension.mass), ("s", dimension.time), ("K", dimension.heat), ("B", dimension.data), ("rad", dimension.angle)])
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
