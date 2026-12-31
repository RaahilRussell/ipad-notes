import Foundation
import Testing
@testable import NotesCore

/// Rows 6, 8, 9 and 11 of `testing/MATH-NOTES.md`. The expected values were written before the code: do not change one to make it pass.

private func last(_ lines: String...) -> String { shown(NotebookMath.solve(lines).last!) }
private func shown(_ r: LineResult) -> String {
    switch r {
    case .answer(let q, _): q.text()
    case .error(let e): "error: " + e.message
    case .set(let n, let q): "\(n) = \(q.text())"
    case .function: "function"
    case .text: "text"
    case .empty: "empty"
    }
}
private func refused(_ s: String) -> Bool { s.hasPrefix("error") }

/// Like the check in `MathPatterns`: correctly rounded at the last digit shown, nine digits if `strict`.
private func wrong(_ shown: String, _ expected: String, strict: Bool) -> String? {
    let number = shown.split(separator: " ")[0].replacingOccurrences(of: "−", with: "-")
    guard let got = Double(number), let want = Double(expected) else { return "not a number" }
    // Some are too big or small for Decimal.
    if want != 0, !(1e-60...1e60).contains(abs(want)) { return abs(got / want - 1) < 6e-7 ? nil : "wrong" }
    guard let g = Decimal(string: number), let w = Decimal(string: expected) else { return "not a number" }
    if g == w { return nil }
    if want == 0 || g == 0 { return "wrong" }
    let parts = number.lowercased().split(separator: "e"), digits = parts[0].filter(\.isNumber).drop { $0 == "0" }
    let claimed = max(digits.count, parts.count > 1 ? (strict ? 7 : 5) : strict ? 9 : 5), top = Int(floor(log10(abs(want))))
    var half = Decimal(string: "0.500001")!, unit = Decimal()
    _ = NSDecimalMultiplyByPowerOf10(&unit, &half, Int16(top - claimed + 1), .plain)
    return abs(g - w) <= unit ? nil : "wrong"
}

@Suite struct MathUnitTests {
    @Test(arguments: [
        ("100 km/h to m/s =", "27.77777778 m/s"), ("50 m in feet =", "164.0419948 ft"), ("100 m/s to km/h =", "360 km/h"), ("60 mph to km/h =", "96.56064 km/h"),
        ("5 feet in inches =", "60 in"), ("12 in in ft =", "1 ft"), ("5 ft in in =", "60 in"), ("5 ft + 6 in in cm =", "167.64 cm"), ("6 in to cm =", "15.24 cm"),
        ("100 kilometers per hour in miles per hour =", "62.13711922 mi/h"), ("1 m^2 to cm^2 =", "10000 cm^2"), ("1 m³ to L =", "1000 L"), ("2 m² in ft² =", "21.5278 ft^2"),
        ("5 square feet to square inches =", "720 in^2"), ("2 cubic meters to liters =", "2000 L"), ("1 gal to cups =", "16 cups"), ("1 cup to mL =", "236.5882365 mL"),
        ("3 L + 250 mL =", "3.25 L"), ("20 cm × 30 cm × 10 cm to L =", "6 L"), ("5 m^2 in cm^2 =", "50000 cm^2"), ("1 acre to ft^2 =", "43560 ft^2"),
        ("1 GB to MB =", "1000 MB"), ("100 MB / 8 to bits =", "100000000 bits"), ("1 byte to bits =", "8 bits"), ("1 bit × 1 =", "1 bit"),
        ("1 kWh to kJ =", "3600 kJ"), ("1 kcal to J =", "4184 J"), ("2 kW × 3 h to kWh =", "6 kWh"), ("60 W * 24 h to kWh =", "1.44 kWh"), ("100 J / 20 s to W =", "5 W"),
        ("1 atm to kPa =", "101.325 kPa"), ("2 bar to Pa =", "200000 Pa"), ("1 week to days =", "7 days"), ("1 day to h =", "24 h"), ("2 days + 12 hours =", "2.5 days"),
        ("180 deg to rad =", "3.141592654 rad"), ("1 rad to deg =", "57.29577951 deg"), ("90° to rad =", "1.570796327 rad"),
        ("sin(30 deg) =", "0.5"), ("sin(30°) =", "0.5"), ("cos(180°) =", "−1"), ("sin(360 deg) =", "0"), ("tan(45°) =", "1"),
    ])
    func units(line: String, expected: String) {
        let got = last(line)
        if line.contains("ft²") { #expect(got.hasPrefix("21.5278") && got.hasSuffix(" ft^2")) } else { #expect(got == expected, "\(line)") }
    }

    @Test(arguments: [
        ["100 km / 50 km/h =", "2 h"], ["100 mi / 50 mph =", "2 h"], ["100 km / 50 km/h to h =", "2 h"], ["100 mi / 50 mph to h =", "2 h"], ["10 m / 2 m/s =", "5 s"], ["20 m/s / 4 m/s^2 =", "5 s"], ["20 m/s / 4 m/s² =", "5 s"],
        ["20 kg / 4 kg*m/s^2 =", "5 s^2/m"], ["d = 100 km", "d / 50 km/h to h =", "2 h"], ["100 km / (50 km/h) to h =", "2 h"], ["100 km / -50 km/h to h =", "−2 h"],
        ["100 km / 2 h / 5 kg =", "2.777777778 m/kg·s"], ["8 J/kg/K × 2 kg × 3 K to J =", "48 J"], ["10 m / 2 s =", "5 m/s"],
        ["1/4 cup =", "0.25 cups"], ["1/4 cup to mL =", "59.1470591 mL"], ["1/2 mile in km =", "0.804672 km"], ["1/2 m/s to km/h =", "1.8 km/h"], ["3 × 1/4 cup =", "0.75 cups"], ["2 cups + 1/2 cup =", "2.5 cups"],
        ["-1/2 km to m =", "−500 m"], ["1/2 m^2 =", "0.5 m^2"], ["1/(4 s) =", "0.25 1/s"], ["6 m / 2 =", "3 m"], ["1/2 C to F =", "32.9 °F"],
    ] as [[String]])
    func unitsAroundASlash(c: [String]) { #expect(shown(NotebookMath.solve(Array(c.dropLast())).last!) == c.last) }
    @Test func unclearSlashesAreRefused() {
        #expect(refused(last("100 km / 1/2 h =")))
        #expect(refused(last("h = 3 m", "100 km / 50 km/h =")))
        #expect(last("h = 3 m", "50 km/h to m/s =") == "13.88888889 m/s")
        #expect(refused(last("1 1/2 cups =")))
        #expect(last("x = 4", "1/2 x =") == "2")
    }

    /// An angle with a unit means the same in both settings.
    @Test func anglesDoNotDependOnTheSetting() {
        for d in [false, true] {
            #expect(shown(NotebookMath.solve(["sin(30°) ="], degrees: d)[0]) == "0.5")
            #expect(shown(NotebookMath.solve(["cos(1 rad) - cos(1 rad) ="], degrees: d)[0]) == "0")
        }
        #expect(shown(NotebookMath.solve(["sin(30) ="], degrees: true)[0]) == "0.5")
        #expect(refused(last("tan(90°) =")))
        #expect(refused(last("30° + 1 =")))
    }

    @Test(arguments: [
        ("20 C to F =", "68 °F"), ("68 F to C =", "20 °C"), ("32 F in C =", "0 °C"), ("-40 C to F =", "−40 °F"), ("0 C to K =", "273.15 K"), ("300 K to C =", "26.85 °C"),
        ("98.6 °F to °C =", "37 °C"), ("20 °C in Fahrenheit =", "68 °F"), ("0 C =", "0 °C"), ("20 C =", "20 °C"), ("(20 C) to F =", "68 °F"), ("-459.67 F to K =", "0 K"),
        ("300 K + 20 K =", "320 K"), ("300 K + 20 K to C =", "46.85 °C"), ("2 × 150 K =", "300 K"), ("300 K − 280 K =", "20 K"),
    ])
    func temperature(line: String, expected: String) { #expect(last(line) == expected) }
    @Test func temperatureKeepsItsScaleInAName() {
        #expect(last("t = 20 C") == "t = 20 °C")
        #expect(last("t = 20 C", "t to F =") == "68 °F")
        #expect(last("t = 20 C to K", "2t =") == "586.3 K")
    }
    /// 20 °C + 5 °C is 25 °C, 571.3 K or 298.15 K, by what is meant.
    @Test(arguments: [
        "20 C + 5 C =", "20 C - 5 C =", "20 C + 5 K =", "300 K - 5 C =", "2 × 20 C =", "20 C / 2 =", "20 C × 1 =", "50% × 20 C =", "abs(-5 C) =", "round(20.6 C) =", "(20 C)^2 =", "√(20 C) =",
        "5 J/C =", "5 J/K to J/C =", "5 C^2 =", "(300 K − 280 K) to C =", "2 × (300 K − 280 K) to F =", "-300 C to K =", "-500 F =", "20 C to m =", "20 to C =", "sin(20 C) =",
    ])
    func unclearTemperaturesAreRefused(line: String) { #expect(refused(last(line)), "\(last(line))") }

    @Test(arguments: [
        ("sinh(0) =", "0"), ("cosh(0) =", "1"), ("tanh(0) =", "0"), ("sinh(ln(2)) =", "0.75"), ("cosh(ln(2)) =", "1.25"), ("tanh(ln(3)) =", "0.8"), ("asinh(0.75) =", "0.6931471806"),
        ("acosh(1.25) =", "0.6931471806"), ("acosh(1) =", "0"), ("atanh(0.8) =", "1.098612289"), ("cosh(2)^2 - sinh(2)^2 =", "1"), ("sinh²(0) =", "0"),
        ("root(27, 3) =", "3"), ("root(-27, 3) =", "−3"), ("root(1,000, 3) =", "10"), ("root(1000,3) =", "10"), ("root(2, 2) =", "1.414213562"), ("root(1024, 5+5) =", "2"), ("root(8, 1.5) =", "4"),
        ("root(8, -3) =", "0.5"), ("root(0, 3) =", "0"), ("root(27 m^3, 3) =", "3 m"), ("root(27,3)^2 =", "9"), ("2root(16,4) =", "4"), ("root(root(256, 2), 4) =", "2"), ("root((1+7), (1+2)) =", "2"),
        ("∛27 =", "3"), ("∛(-8) =", "−2"), ("∜16 =", "2"), ("³√27 =", "3"), ("⁵√(32) =", "2"), ("1 + ³√8 =", "3"), ("(³√8) =", "2"), ("6²√9 =", "108"),
        ("log_2(8) =", "3"), ("log₂(1024) =", "10"), ("log_10(1000) =", "3"), ("log_2 8 =", "3"), ("log_3(1/9) =", "−2"), ("log_0.5(8) =", "−3"), ("log(1000) =", "3"), ("log(1,000) =", "3"), ("ln(e) =", "1"),
        ("1.5E3 =", "1500"), ("1.5E-3 =", "0.0015"), ("1.5E−3 =", "0.0015"), ("2E+2 =", "200"), ("6.02E23 × 0 =", "0"), ("1E3 m to km =", "1 km"), ("3e-2 =", "0.03"),
    ])
    func functions(line: String, expected: String) { #expect(last(line) == expected) }

    @Test(arguments: [
        "acosh(0.5) =", "atanh(1) =", "atanh(-2) =", "sinh(1000) =", "sinh(-1000) =", "cosh(1000) =", "sinh(5 m) =", "sinh(30°) =", "root(-16, 4) =", "root(8, 0) =", "root(0, -2) =", "root(8) =", "root 8 =",
        "root(1,200) =", "root(8, 3 =", "root(8, 3, 2) =", "root(, 3) =", "root(8, ) =", "root(8, 3 m) =", "root(-8, 2.5) =", "√16, 4 =", "log(8, 2) =", "(1, 2) =", "log_1(5) =", "log_0(5) =", "log_2(0) =", "log_2(-4) =",
        "log_2 =", "log_ (8) =", "log_x(8) =", "log2(8) =", "1.5E =", "2e−3 =", "1E400 =", "2 E3 =", "ln_2(8) =",
    ])
    func functionsRefuse(line: String) { #expect(refused(last(line)), "\(last(line))") }

    @Test(arguments: [
        "5 Mb =", "5 mb =", "5 Calories to J =", "5 square =", "5 square s4 =", "5 square kg^2 =", "100 km per =", "5 km per 2 =", "100 km/h to km =", "5 km to 2 m =", "5 km to m/ =", "5 km to m m =", "5 km to m^x =", "5 km to m to cm =",
        "12 in ft =", "5 in feet =", "5 km in kg =", "5 L to m^2 =", "1 J to W =", "5 ft 6 in to cm =", "5 km to m2 =", "5 km to to =",
    ])
    func unitsRefuse(line: String) { #expect(refused(last(line)), "\(last(line))") }

    /// What a page meant before there were these units, it still means, or it says why not.
    @Test func aNameThatIsAlsoANewUnitKeepsItsMeaning() {
        #expect(last("L = 5", "W = 3", "2L + 2W =") == "16")
        #expect(last("L = 5", "W = 3", "L × W =") == "15")
        #expect(last("F = 3", "2 × F =") == "6")
        #expect(last("F = 3", "F/2 =") == "1.5")
        #expect(refused(last("F = 3", "5 F =")))
        #expect(refused(last("L = 3", "5 kg/L =")))
        #expect(last("L = 3", "5 kg / L =") == "1.666666667 kg")
        #expect(last("L = 3", "5000 mL to L =") == "5 L")
        #expect(last("cups = 3", "2cups =") == "6")
        #expect(refused(last("cups = 3", "2 cups =")))
        #expect(last("day = 5", "day + 1 =") == "6")
        #expect(last("k = 2", "W = 10", "3kW =") == "60")
        #expect(refused(last("k = 2", "W = 10", "3 kW =")))
        #expect(last("k = 2", "W = 10", "3 × kW =") == "60")
        #expect(refused(last("s = 1", "i = 1", "n = 1", "h = 1", "sinh(2) =")))
        #expect(last("root = 5", "root + 1 =") == "6")
        #expect(last("root = 5", "root(9) =") == "45")
        #expect(refused(last("root = 5", "root(27, 3) =")))
        #expect(last("root2 = 5", "root2 + 1 =") == "6")
        #expect(refused(last("sinh = 5")))
        #expect(refused(last("E = 5", "2E3 =")))
        #expect(refused(last("E3 = 5", "2E3 =")))
        #expect(last("E = 5", "2E =") == "10")
        #expect(last("L1 = 5", "2 L1 =") == "10")
        #expect(refused(last("in = 5", "50 m in feet =")))
        #expect(last("d = 10 m", "d in cm =") == "1000 cm")
        #expect(last("s = 3", "10 m per s =") == "10 m/s")
        #expect(last("m = 3", "50 ft in m =") == "15.24 m")
        #expect(last("v = 90 km/h to m/s", "2v =") == "50 m/s")
        #expect(last("v = 25 m/s to km/h", "v × 2 h to km =") == "180 km")
    }

    private func column(_ rows: [String], _ above: [String] = []) -> String { shown(ColumnMath.solve(rows.map(ColumnRow.init), names: NotebookMath.names(after: above))) }
    @Test func columns() {
        #expect(column(["12", "30", "8"]) == "50")
        #expect(column(["12", "+30", "- 8"]) == "34")
        #expect(column(["2", "3", "× 4"]) == "20")               // top to bottom, not × first
        #expect(column(["100", "÷ 4", "- 5"]) == "20")
        #expect(column(["-5", "3"]) == "−2")
        #expect(column(["− 5", "3"]) == "−2")
        #expect(column(["0.1", "0.2", "- 0.3"]) == "0")
        #expect(column(["1,200", "300"]) == "1500")
        #expect(column(["7"]) == "7")
        #expect(column(["2 m", "50 cm"]) == "2.5 m")
        #expect(column(["price", "× 3"], ["price = 12"]) == "36")
        #expect(column(["8", "÷ 1/2"]) == "16")                  // a row is one thing
        #expect(shown(ColumnMath.solve([ColumnRow(nil, "4"), ColumnRow(.times, "5")])) == "20")
        #expect(column([]) == "empty")
        #expect(column(Array(repeating: "1", count: 5000)) == "5000")
        guard case .answer(_, let exact) = ColumnMath.solve([ColumnRow("1"), ColumnRow("÷ 3")]) else { Issue.record("no answer"); return }
        #expect(exact == "1/3")
    }
    @Test(arguments: [["5", "÷ 0"], ["× 5", "2"], ["÷ 5"], ["5", ""], ["5", "+"], ["5", "abc"], ["5", "+ × 3"], ["2 m", "3"], ["2 m", "3 kg"], ["5 km to m"], ["5", "3 ="], ["20 C", "5 C"], ["1.2.3"], ["1", "÷ 3", "- x"], ["1e300", "× 1e300"],
                      ["10000000000000000", "1", "- 10000000000000000"]])
    func columnsRefuse(rows: [String]) { #expect(refused(column(rows)), "\(column(rows))") }
    @Test func aColumnUsesOnlyNamesThatStillHaveAValue() {
        #expect(refused(column(["x", "1"], ["x = 5", "x = 1/0"])))
        #expect(column(["x", "1"], ["x = 5", "x = 6"]) == "7")
        #expect(refused(column(["1", "÷ x"], ["x = 0.1 + 0.2 - 0.3"])))
    }

    /// About 4,000 lines and columns. The answers come from `testing/oracle/units_oracle.py`, which shares no code with the app.
    @Test func madeUpLinesAreRightOrRefused() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("unit-cases.tsv")
        let all = try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
        let seed = all[0][1], cases = all.dropFirst()
        #expect(cases.count > 4000)
        var bad: [String] = []
        for c in cases {
            let lines = c[3].components(separatedBy: " ; "), r: LineResult
            if lines.last!.hasPrefix("column ") {
                r = ColumnMath.solve(lines.last!.dropFirst(7).components(separatedBy: " | ").map(ColumnRow.init), names: NotebookMath.names(after: Array(lines.dropLast())))
            } else { r = NotebookMath.solve(lines).last! }
            let a = shown(r)
            guard case .answer = r else { if c[0] == "must" { bad.append("\(c[3])  gives \(a), should be \(c[1])") }; continue }
            if c[0] == "refuse" { bad.append("\(c[3])  shows \(a), should give a reason"); continue }
            let unit = a.split(separator: " ").dropFirst().joined(separator: " ").replacingOccurrences(of: "mi/h", with: "mph"), want = c[2] == "mi/h" ? "mph" : c[2]
            if wrong(a, c[1], strict: c[0] == "must") != nil || ![want, want + "s"].contains(unit) { bad.append("\(c[3])  shows \(a), should be \(c[1]) \(c[2])") }
        }
        bad.sort { $0.count < $1.count }
        #expect(bad.isEmpty, "seed \(seed): \(bad.count) wrong. Shortest: \(bad.prefix(15).joined(separator: "\n"))")
    }
}
