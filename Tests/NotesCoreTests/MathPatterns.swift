import Foundation
import Testing
@testable import NotesCore

/// Math from `testing/PLAN-library.md` (cases 31, 32, 34 and pattern P7). The expected values are the plan's.
/// If one of these fails, the app is wrong: do not change the value.

private func result(_ lines: [String]) -> LineResult { NotebookMath.solve(lines).last! }
/// Nil when a reason was given instead of a number.
private func answer(_ lines: [String]) -> String? {
    if case .answer(let q, _) = result(lines) { q.text() } else { nil }
}

/// The plan's rule: the exact answer, correctly rounded at the last digit shown, with at least 5 digits unless it is exact.
/// Returns what is wrong, or nil.
/// `strict` also wants the nine or ten digits the app gives when nothing is lost on the way.
private func wrong(_ shown: String, _ expected: String, strict: Bool = true) -> String? {
    let number = shown.split(separator: " ")[0].replacingOccurrences(of: "−", with: "-")
    guard let got = Double(number), let want = Double(expected) else { return "not a number" }
    let parts = number.lowercased().split(separator: "e"), digits = parts[0].filter(\.isNumber).drop { $0 == "0" }
    // Some are too big or small for Decimal.
    guard let g = Decimal(string: number), let w = Decimal(string: expected), want == 0 || (1e-60...1e60).contains(abs(want)) else {
        return want != 0 && abs(got / want - 1) < 6e-7 ? nil : "wrong"
    }
    if g == w { return nil }
    if want == 0 || got == 0 { return "wrong" }
    // Ending zeros are not shown, so a short answer still claims the usual digits.
    let claimed = max(digits.count, parts.count > 1 ? (strict ? 7 : 5) : strict ? 9 : 5), top = Int(floor(log10(abs(want))))
    var half = Decimal(string: "0.500001")!, unit = Decimal()
    _ = NSDecimalMultiplyByPowerOf10(&unit, &half, Int16(top - claimed + 1), .plain)
    half = unit
    return abs(g - w) <= half ? nil : "wrong"
}

private let refuse: String? = nil
private let planned: [(Int, [String], String?)] = [
    (1, ["2+3*4="], "14"), (2, ["(2+3)*4="], "20"), (3, ["7-3-2="], "2"), (4, ["100/5/2="], "10"), (5, ["6/2*3="], "9"),
    (6, ["-3^2="], "-9"), (7, ["(-3)^2="], "9"), (8, ["2^3^2="], "512"), (9, ["2^-2="], "0.25"), (10, ["2*-3="], "-6"),
    (11, ["5--3="], "8"), (12, ["2+3*4^2/8-1="], "7"), (13, ["((2+3)*(4-1))^2="], "225"), (14, ["9^0.5="], "3"),
    (15, ["0.1+0.2="], "0.3"), (16, ["1-0.9-0.1="], "0"), (17, ["1/3*3="], "1"), (18, ["1/3="], "0.33333333333333333333"),
    (19, ["2/3="], "0.66666666666666666667"), (20, ["1/8="], "0.125"), (21, ["123456789*987654321="], "121932631112635269"),
    (22, ["2^53+1="], "9007199254740993"), (24, ["1000000*1000000="], "1000000000000"), (25, ["0.000001*0.000001="], "1e-12"),
    (26, ["50%="], "0.5"), (27, ["200*15%="], "30"), (28, ["5!="], "120"), (29, ["0!="], "1"), (30, ["3!^2="], "36"),
    (31, ["2^3!="], "64"), (32, ["-3!="], "-6"), (33, ["10!/(8!*2!)="], "45"), (34, ["20!="], "2432902008176640000"),
    (35, ["(1+2)(3+4)="], "21"), (36, ["2(3+4)="], "14"), (37, ["(3+4)2="], "14"), (38, ["2(3)^2="], "18"),
    (39, ["2pi="], "6.28318530717958647693"), (40, ["2sqrt(9)="], "6"), (41, ["3(2)(4)="], "24"), (42, ["2(3+4)^2-1="], "97"),
    (43, ["sqrt(16)+9="], "13"), (44, ["sqrt(3^2+4^2)="], "5"), (45, ["sqrt(2)^2="], "2"), (46, ["abs(-7.5)="], "7.5"),
    (47, ["abs(3-10)*2="], "14"), (48, ["ln(e^3)="], "3"), (49, ["log(1000)="], "3"), (50, ["exp(0)="], "1"),
    (51, ["exp(1)-e="], "0"), (52, ["round(2.5)="], "3"), (53, ["round(2.4)+round(2.6)="], "5"), (54, ["sin(0)="], "0"),
    (55, ["sin(pi)="], "0"), (56, ["sin(pi/6)="], "0.5"), (57, ["cos(pi/3)="], "0.5"), (58, ["cos(pi)="], "-1"),
    (59, ["tan(pi/4)="], "1"), (60, ["asin(1)="], "1.57079632679489661923"), (61, ["acos(-1)="], "3.14159265358979323846"),
    (62, ["4atan(1)="], "3.14159265358979323846"), (63, ["sin(1)^2+cos(1)^2="], "1"), (64, ["sqrt(abs(-16))+ln(1)="], "4"),
    (65, ["5 km to m ="], "5000"), (66, ["1 mi to km ="], "1.609344"), (67, ["12 in to ft ="], "1"), (68, ["1 yd to in ="], "36"),
    (69, ["1 in to mm ="], "25.4"), (70, ["26.2 mi to km ="], "42.1648128"), (71, ["100 m to yd ="], "109.36132983377077865267"),
    (72, ["1 lb to oz ="], "16"), (73, ["1 kg to lb ="], "2.20462262184877580723"), (74, ["8 oz to g ="], "226.796185"),
    (75, ["90 min to h ="], "1.5"), (76, ["1.5 h to s ="], "5400"), (77, ["5 ft + 6 in to cm ="], "167.64"),
    (78, ["(1 km + 500 m) to m ="], "1500"), (79, ["2*3 km to m ="], "6000"), (80, ["0 km to mi ="], "0"),
    (81, ["x = 5", "2x^2 ="], "50"), (82, ["x = 5", "-x^2 ="], "-25"), (83, ["x = 5", "x(x+1) ="], "30"),
    (84, ["x = 5", "x = x+1", "x ="], "6"), (85, ["a = 3", "b = 4", "sqrt(a^2+b^2) ="], "5"), (86, ["x = -2", "x^2 ="], "4"),
    (87, ["x = 1+2", "2x ="], "6"), (88, ["x = 2", "x = 7", "x ="], "7"), (89, ["rate = 15%", "80rate ="], "12"),
    (90, ["d = 5 km", "d to m ="], "5000"),
    (91, ["1/0="], refuse), (92, ["0/0="], refuse), (93, ["5/(3-3)="], refuse), (94, ["1/(0.1+0.2-0.3)="], refuse),
    (95, ["sqrt(-1)="], refuse), (96, ["ln(0)="], refuse), (97, ["log(-5)="], refuse), (98, ["asin(2)="], refuse),
    (99, ["tan(pi/2)="], refuse), (100, ["(-3)!="], refuse), (101, ["2.5!="], refuse), (102, ["2+*3="], refuse),
    (103, ["2+="], refuse), (104, ["(2+3="], refuse), (105, ["2+3)="], refuse), (106, ["()="], refuse), (107, ["1.2.3="], refuse),
    (108, ["q+1="], refuse), (109, ["z ="], refuse), (110, ["x = x+1", "x ="], refuse), (111, ["a = 1/0", "a+1 ="], refuse),
    (112, ["5 km to kg ="], refuse), (113, ["5 km + 3 kg ="], refuse), (114, ["5 km + 3 ="], refuse), (115, ["5 km to ="], refuse),
    (116, ["5 parsecs to m ="], refuse), (117, ["sqrt()="], refuse), (118, ["foo(3)="], refuse), (119, ["0^-1="], refuse),
    (120, ["10^10^10="], refuse),
]

@Suite struct MathPatterns {
    /// Case 34: each line alone, then all of them down one page with the names kept apart.
    @Test func everyPlannedLine() {
        func check(_ n: Int, _ r: LineResult, _ want: String?, _ how: String) {
            switch (r, want) {
            case (.answer(let q, _), let w?): #expect(wrong(q.text(), w) == nil, "line \(n) \(how): shows \(q.text()), should be \(w)")
            case (.answer(let q, _), nil): Issue.record("line \(n) \(how): shows \(q.text()), should give a reason")
            case (.error, nil): break
            default: Issue.record("line \(n) \(how): \(r), should be \(want ?? "a reason")")
            }
        }
        var page: [String] = [], places: [(Int, Int, String?)] = []
        for (n, lines, want) in planned {
            check(n, result(lines), want, "alone")
            // Each case gets names of its own, such as xa, so that no other case can set them.
            let end = "z" + String(UnicodeScalar(UInt8(97 + n / 26))) + String(UnicodeScalar(UInt8(97 + n % 26)))
            let names = Set(lines.compactMap { l in l.hasSuffix("=") ? nil : l.split(separator: " ").first.map(String.init) })
            func own(_ l: String) -> String { names.reduce(l) { t, name in t.replacingOccurrences(of: "\\b(\\d*)\(name)\\b", with: "$1\(name)\(end)", options: .regularExpression) } }
            page += lines.map(own)
            places.append((n, page.count - 1, want))
        }
        let all = NotebookMath.solve(page)
        for (n, i, want) in places { check(n, all[i], want, "on one page (\(page[i]))") }
    }

    /// Line 23, and the skeptic's extra cases. Each allows a reason or exactly these answers.
    @Test(arguments: [
        ("10^16+1-10^16=", ["1"]), ("1 km / 1 m =", ["1000"]), ("100 cm + 1 m to m =", ["2 m"]), ("5 km^2 to m^2 =", ["5000000 m^2"]),
        ("sqrt(5 km) =", ["70.71067812 m^0.5"]), ("sin(5 km) =", []), ("2 h 30 min to min =", ["150 min"]), ("exp(-1000)=", ["5.075959e−435"]),
        ("1/(sqrt(2)^2-2)=", []), ("round(1.005*100)=", ["101"]), ("1,000+1=", ["1001"]), ("1,5+1=", ["2.5"]),
        ("2 3 =", ["6"]), ("1.5e3=", ["1500", "12.23226823"]), ("2 m * 3 m =", ["6 m^2"]), ("0^0=", ["1"]), ("(-8)^(1/3)=", ["−2"]),
        ("200+10%=", ["220", "200.1"]), ("8/2(2+2)=", ["16", "1"]),
    ] as [(String, [String])])
    func rightOrRefused(line: String, allowed: [String]) {
        if let a = answer([line]) { #expect(allowed.contains(a), "\(line) shows \(a)") }
    }
    /// Found by a skeptic. An answer lost in rounding must not come back as a certain one further on.
    @Test(arguments: [
        ("c = 299792458 ; v = 3 ; m = 1 ; (1/sqrt(1-v^2/c^2)-1)*m*c^2 =", []), ("h = 1e-8 ; (1-cos(h))/h^2 =", ["0.5"]), ("(1+1e-16-1)*1e16 =", ["1"]),
        ("1/(1.0000001-1)=", ["10000000"]), ("10^((1000000.1-1000000)*100)=", ["10000000000", "1e10"]), ("100000000000.1-100000000000=", ["0.1"]),
        ("round(2.4999999999999996)=", ["2"]), ("sin(100000*pi)=", ["0"]),
    ] as [(String, [String])]) func lostDigitsStayLost(line: String, allowed: [String]) {
        if let a = answer(line.components(separatedBy: " ; ")) { #expect(allowed.contains(a), "\(line) shows \(a)") }
    }
    @Test func ordinaryLinesAreNotRefused() {
        for (l, a) in [("acos((1*2+2*4)/(sqrt(5)*sqrt(20)))=", "0"), ("acos(0.1*10)=", "0"), ("acos(cos(0))=", "0"), ("100000000000.1-100000000000.1=", "0"), ("sqrt(0.3-0.1-0.2)=", "0")] { #expect(answer([l]) == a, "\(l)") }
        for l in ["4.35*100=", "0.07*100=", "sqrt(2)*sqrt(8)="] { if case .answer(_, let exact) = result([l]) { #expect(exact == nil, "\(l) also shows \(exact!)") } }
        guard case .function(let f) = result(["y = 500000-83333.7x^2"]) else { Issue.record("not a graph"); return }
        #expect(f.zeros(from: -5, to: 5).count == 2)
    }
    @Test func aFailedLineTakesTheOldValueAway() {
        for broken in ["1/0", "2+*3", "y+1", "5 km + 3"] { #expect(answer(["x = 5", "x = \(broken)", "x ="]) == nil, "\(broken)") }
        #expect(answer(["x = 4", "8/2x ="]) == answer(["8/2(4) ="]))
        #expect(answer(["pi = 3", "2pi ="]) != nil)
        if case .error = NotebookMath.solve(["pi = 3"])[0] {} else { Issue.record("pi was taken with no reason") }
        if let a = answer(["m = 3", "2m ="]) { #expect(a != "2") }
    }

    /// Case 31.
    @Test func aChainRecalculates() {
        func three(_ first: [String]) -> [String?] {
            let r = NotebookMath.solve(first + ["y = 2x+1", "y^2 =", "x = 10", "y =", "2x+1 ="])
            return [2, 4, 5].map { if case .answer(let q, _) = r[$0 + first.count - 1] { q.text() } else { nil } }
        }
        #expect(three(["x = 5"]) == ["121", "11", "21"])
        #expect(three(["x = 3"]) == ["49", "7", "21"])
        #expect(three([]) == [nil, nil, "21"])
    }
    /// Case 32.
    @Test func halfTypedLinesNeverFlashALie() {
        let full = "(1+2)(3+4)/7", good = [5: "3", 10: "21", 12: "3"]
        for n in 1...full.count { #expect(answer([full.prefix(n) + "="]) == good[n], "\(full.prefix(n))") }
    }

    /// P7: about 14,000 made-up lines. The answers come from `testing/oracle/math_oracle.py`, which shares no code with the app.
    @Test func madeUpLinesAreRightOrRefused() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("math-cases.tsv")
        let cases = try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
        #expect(cases.count > 14_000)
        var bad: [(String, String)] = [], refused = 0
        for c in cases {
            let lines = c[2].components(separatedBy: " ; ")
            switch (c[0], answer(lines)) {
            case ("refuse", let a?): bad.append((c[2], "shows \(a), should give a reason"))
            case ("refuse", nil): break
            case ("must", nil): bad.append((c[2], "gives a reason, should be \(c[1])"))
            case (_, nil): refused += 1
            case (_, let a?): if wrong(a, c[1], strict: c[0] == "must") != nil { bad.append((c[2], "shows \(a), should be \(c[1])")) }
            }
        }
        // Shortest first: those are the easiest to understand.
        bad.sort { $0.0.count < $1.0.count }
        if let out = ProcessInfo.processInfo.environment["MATH_REPORT"] { try bad.map { "\($0.0)\t\($0.1)" }.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8) }
        #expect(bad.isEmpty, "\(bad.count) wrong. Shortest: \(bad.prefix(12).map { "\($0.0)  \($0.1)" }.joined(separator: "\n"))")
        #expect(refused < 600, "\(refused) hard lines refused")
    }

    /// P7: spaces, extra brackets and a written-out × change nothing.
    @Test func writingItAnotherWayChangesNothing() {
        var rng = SeededRandom(seed: 71)
        func make(_ d: Int) -> [[String]] {      // the same thing written three ways
            func lift(_ parts: [[String]], _ f: ([String]) -> String) -> [String] { (0..<3).map { k in f(parts.map { $0[k] }) } }
            if d == 0 { let n = "\(Int.random(in: 1...99, using: &rng))"; return [[n, "(\(n))", " \(n) "]] }
            let a = make(d - 1)[0], b = make(d - 1)[0]
            switch Int.random(in: 0..<5, using: &rng) {
            case 0: return [lift([a, b]) { "(\($0[0])+\($0[1]))" }]
            case 1: return [lift([a, b]) { "(\($0[0]) - \($0[1]))" }]
            case 2: return [["(\(a[0]))(\(b[0]))", "((\(a[1]))*(\(b[1])))", "(\(a[2])) × (\(b[2]))"].map { "(\($0))" }]
            case 3: return [lift([a, b]) { "((\($0[0]))/(\($0[1])))" }]
            default: return [lift([a]) { "sqrt(abs(\($0[0])))" }]
            }
        }
        for _ in 0..<1500 {
            let w = make(Int.random(in: 1...4, using: &rng))[0], got = w.map { answer([$0 + "="]) }
            #expect(got[0] == got[1] && got[1] == got[2], "\(w) \(got)")
        }
    }
}
