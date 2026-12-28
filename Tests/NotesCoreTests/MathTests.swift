import Foundation
import Testing
@testable import NotesCore

/// The last line's answer or error, as text.
private func last(_ lines: String...) -> String {
    switch NotebookMath.solve(lines).last! {
    case .answer(let q, _): q.text()
    case .error(let e): "error: " + e.message
    case .set(let n, let q): "\(n) = \(q.text())"
    case .function: "function"
    case .text: "text"
    case .empty: "empty"
    }
}
private func at(_ source: String, x: Double = 2) throws -> Double {
    try Expression(source, known: ["x"]).value(["x": Quantity(x)]).value
}

@Suite struct MathTests {
    @Test(arguments: [
        ("24 × 3 =", "72"), ("2+3*4=", "14"), ("-2^2=", "−4"), ("2^3^2=", "512"), ("2^-1=", "0.5"),
        ("(1+2)(3+4)=", "21"), ("0.1+0.2=", "0.3"), ("1,200+5=", "1205"), ("1,200,000=", "1200000"), ("5!=", "120"),
        ("20%*50=", "10"), ("√16=", "4"), ("√(9)+1=", "4"), ("8/2(2+2)=", "16"), ("3²+4²=", "25"), ("3²4²=", "144"),
        ("2⁻¹=", "0.5"), ("10÷4=", "2.5"), ("2e3=", "2000"), (".5+5.=", "5.5"), ("12345678901=", "12345678900"),
        ("10^15=", "1e15"), ("1/10^9=", "1e−9"), ("5-5=", "0"), ("1/3=", "0.3333333333"),
    ])
    func arithmetic(line: String, expected: String) { #expect(last(line) == expected) }

    @Test func functionsReadTheWayTheyAreWritten() throws {
        for (source, expected) in [
            ("sin(x)^2", pow(sin(2), 2)), ("sin²x", pow(sin(2), 2)), ("sin 2x", sin(4)), ("sin -x", sin(-2)),
            ("√(x)^2", 2), ("√2x", 2 * 2.0.squareRoot()), ("sin x cos x", sin(2) * cos(2)), ("ln(x)^2", pow(log(2), 2)),
        ] { #expect(abs(try at(source) - expected) < 1e-12, "\(source)") }
        #expect(last("log2(8)=").hasPrefix("error"))
        #expect(last("sin⁻¹(1)=").hasPrefix("error"))
    }

    @Test func namesAreReadTopToBottom() {
        #expect(last("x = 5", "x + 10 =") == "15")
        #expect(last("a=2", "b=3", "ab=") == "6")
        #expect(last("price = 12", "price × 3 =") == "36")
        #expect(last("x + 10 =", "x = 5").hasPrefix("x = 5"))
        #expect(last("x + 10 =") == "error: x has no value yet")
        #expect(last("a = 2", "ab =") == "error: ab has no value yet")
        #expect(last("pi = 3").contains("already has a meaning"))
    }

    @Test func aFailedLineDoesNotLeaveAnOldValueBehind() {
        #expect(last("x = 5", "x = 1/0", "x + 1 =") == "error: x has no value yet")
    }

    @Test func units() throws {
        let q = try Expression("42 m + 143 ft").value()
        #expect(abs(q.value - 85.5864) < 1e-9)
        #expect(q.text(places: 2) == "85.59 m")
        #expect(last("5 km to m =") == "5000 m")
        #expect(last("10 m / 2 s =") == "5 m/s")
        #expect(last("2 m * 3 m =") == "6 m^2")
        #expect(last("12 in to ft =") == "1 ft")
        #expect(last("round(5.6 ft) =") == "6 ft")
        #expect(last("3 m + 2 s =").contains("units"))
        #expect(last("5 m to s =").contains("units"))
    }

    @Test(arguments: ["1/0=", "2+=", "(1+2=", "1+2)=", "√(-4)=", "tan(pi/2)=", "3 $ 4=", "0^-1=", "171!=", "2.5!=", "10^999=", "=", "asin(2)="])
    func mistakesNeverGiveAnAnswer(line: String) { #expect(last(line).hasPrefix("error"), "\(last(line))") }

    @Test func veryDeepInputIsRefusedNotACrash() {
        #expect(last(String(repeating: "(", count: 400) + "1=").hasPrefix("error"))
        #expect(last(String(repeating: "-", count: 400) + "1=").hasPrefix("error"))
        #expect(last(String(repeating: "√", count: 400) + "1=").hasPrefix("error"))
        #expect(last(String(repeating: "2^", count: 200) + "1=").hasPrefix("error"))
        #expect(last(String(repeating: "sin ", count: 120) + "1=").hasPrefix("error"))
    }

    @Test func fractions() {
        #expect(NumberText.fraction(1.0 / 3) == "1/3")
        #expect(NumberText.fraction(-0.75) == "−3/4")
        #expect(NumberText.fraction(0.1 + 0.2) == "3/10")
        #expect(NumberText.fraction(2.0.squareRoot()) == nil)
        #expect(NumberText.fraction(123456.123456789) == nil)
        #expect(NumberText.fraction(4) == nil)
    }

    @Test func graphs() throws {
        guard case .function(let f) = NotebookMath.solve(["a = 2", "y = ax² − 3"])[1] else { Issue.record("not a graph"); return }
        let z = f.zeros(from: -5, to: 5)
        #expect(z.count == 2)
        #expect(abs(z[1] - 1.5.squareRoot()) < 1e-9)
        guard case .function(let g) = NotebookMath.solve(["y = 1/x"])[0] else { Issue.record("not a graph"); return }
        #expect(g.zeros(from: -5, to: 5).isEmpty)
        #expect(g(0) == nil)
        // Has no value at the trial point, but is still a graph.
        #expect(last("y = √(x − 5)") == "function")
        #expect(last("y = x + k") == "error: k has no value yet")
        #expect(last("x = 2", "y = x + 1") == "y = 3")
    }

    @Test(arguments: ["cell respiration", "buy milk", "12 March", "3 + 4", "f(x) = 3"])
    func ordinaryNotesStayText(line: String) { #expect(last(line) == "text") }

    /// Random sums, checked against a separate way of working them out.
    @Test func randomArithmetic() throws {
        var rng = SeededRandom(seed: 7)
        func make(_ depth: Int) -> (String, Double) {
            if depth == 0 { let n = Int.random(in: 1...9, using: &rng); return ("\(n)", Double(n)) }
            let (a, x) = make(depth - 1), (b, y) = make(depth - 1)
            switch Int.random(in: 0..<4, using: &rng) {
            case 0: return ("(\(a)+\(b))", x + y)
            case 1: return ("(\(a)-\(b))", x - y)
            case 2: return ("(\(a)×\(b))", x * y)
            default: return y == 0 ? (a, x) : ("(\(a)/\(b))", x / y)
            }
        }
        for _ in 0..<500 {
            let (source, expected) = make(4)
            let got = try Expression(source).value().value
            #expect(abs(got - expected) <= 1e-9 * max(1, abs(expected)), "\(source)")
        }
    }
}
