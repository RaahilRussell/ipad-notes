import Foundation
import Testing
@testable import NotesCore

/// What the last line graphs, or its problem.
private func read(_ lines: String..., degrees: Bool = false) -> GraphReading? { GraphReading.all(lines, degrees: degrees).last! }
private func graph(_ lines: String..., degrees: Bool = false) throws -> GraphEquation {
    guard case .graph(let e)? = GraphReading.all(lines, degrees: degrees).last! else { throw MathError.noAnswer }
    return e
}
private func problem(_ r: GraphReading?) -> String {
    switch r {
    case .graph: "graph"
    case .problem(let e): e.message
    case nil: "nothing"
    }
}

@Suite struct GraphEquationTests {
    @Test func theLeftLetterIsTheVerticalAxis() throws {
        let y = try graph("y = x^2")
        #expect(y.up == "y" && y.across == ["x"] && !y.isSurface)
        let h = try graph("h = 20t - 5t^2")
        #expect(h.up == "h" && h.across == ["t"])
        #expect(h.value(1) == 15)
        let z = try graph("z = x^2 + y^2")
        #expect(z.up == "z" && z.across == ["x", "y"] && z.isSurface)
        #expect(z.value(1, 2) == 5)
        // x runs across and y away, whichever is written first.
        let w = try graph("z = y - 3x")
        #expect(w.across == ["x", "y"] && w.value(1, 10) == 7)
        #expect(try graph("z = xy").value(3, 4) == 12)
        #expect(try graph("z = x^2").isSurface == false)
    }

    @Test func namesSetAboveAreUsed() throws {
        #expect(try graph("a = 2", "b = 1", "y = ax + b").value(3) == 7)
        #expect(try graph("a = 2", "a = 5", "y = a x").value(3) == 15)
        #expect(try graph("speed = 4", "d = speed × t").value(2.5) == 10)
        // Below the line is too late, so a is still unknown there.
        guard case .graph(let e)? = GraphReading.all(["y = a x", "a = 2"])[0] else { Issue.record("no graph"); return }
        #expect(e.across == ["a", "x"])
        // A line that fails leaves no old value behind.
        guard case .graph(let f)? = read("a = 5", "a = 1/0", "y = a + x") else { Issue.record("no graph"); return }
        #expect(f.across == ["a", "x"])
    }

    @Test func onlyEquationsWithUnknownsAreGraphed() {
        #expect(read("x = 5", "y = x^2") == nil)
        #expect(read("2 + 3 =") == nil)
        #expect(read("y = x + 1 =") == nil)
        #expect(read("hello") == nil)
        #expect(read("") == nil)
        #expect(read("y = 4") == nil)
        #expect(problem(read("y = a + b + c")) == "c has no value yet")
        #expect(problem(read("total = prise × 3")) == "prise has no value yet")
        #expect(problem(read("y = x + y")) == "y has no value yet")
        #expect(problem(read("sin = x")) == "sin already has a meaning")
        #expect(problem(read("y = x +")) == "Something is missing")
        #expect(problem(read("y = x + 3 kg")) == "These units do not go together")
        #expect(problem(read("y = (x")) == "A bracket is not closed")
    }

    @Test func unitsAreKept() throws {
        let d = try graph("v = 5 km", "d = v t")
        #expect(d.unit == "km" && d.value(2) == 10)
        #expect(try graph("y = 2x").unit == nil)
        #expect(try graph("v = 3 m/s", "d = v t").unit == "m/s")
    }

    @Test func degrees() throws {
        #expect(abs(try graph("y = sin(x)", degrees: true).value(30)! - 0.5) < 1e-15)
    }

    // From mpmath, with 40 digits.
    static let points: [(String, Double, Double)] = [
        ("sin(x)/x", 0.001, 0.99999983333334167),
        ("sin(x)/x", 2.5, 0.2393888576415826),
        ("sin(x)/x", -7, 0.093855228388398441),
        ("x^3-2x+1", -1.5, 0.625),
        ("x^3-2x+1", 0.25, 0.515625),
        ("x^3-2x+1", 3, 22.0),
        ("ln(x^2+1)", 0, 0.0),
        ("ln(x^2+1)", -3, 2.3025850929940457),
        ("ln(x^2+1)", 12.5, 5.0578368955805499),
        ("e^(-x^2/2)", 0, 1.0),
        ("e^(-x^2/2)", 1, 0.60653065971263342),
        ("e^(-x^2/2)", -2.25, 0.079559508718227682),
        ("tan x", 1.5, 14.101419947171719),
        ("tan x", -1, -1.5574077246549022),
        ("tan x", 4, 1.1578212823495776),
        ("√(9-x^2)", 0, 3.0),
        ("√(9-x^2)", 2, 2.2360679774997897),
        ("√(9-x^2)", -2.75, 1.1989578808281799),
        ("1/(x-0.3)", 0.25, -20.0),
        ("1/(x-0.3)", 1, 1.4285714285714286),
        ("1/(x-0.3)", -4, -0.23255813953488372),
        ("atan(5x)", 0.125, 0.55859931534356244),
        ("atan(5x)", -2, -1.4711276743037346),
        ("atan(5x)", 8, 1.5458015331759765),
        ("log(x)", 0.5, -0.3010299956639812),
        ("log(x)", 2, 0.3010299956639812),
        ("log(x)", 1000, 3.0),
        ("abs(x-1)+2^x", -2, 3.25),
        ("abs(x-1)+2^x", 0.5, 1.914213562373095),
        ("abs(x-1)+2^x", 6, 69.0),
    ]
    static let surfacePoints: [(String, Double, Double, Double)] = [
        ("x^2-y^2", 1.5, 2.25, -2.8125),
        ("sin(x)cos(y)", 0.75, -1.5, 0.048217218432293537),
        ("√(16-x^2-y^2)", 1, -2.5, 2.958039891549808),
        ("xy/(x^2+y^2)", 3, 0.5, 0.16216216216216216),
    ]
    @Test func knownPoints() throws {
        for (source, x, y) in Self.points {
            let v = try #require(try graph("y = " + source).value(x), "\(source) at \(x)")
            #expect(abs(v - y) <= 1e-13 * max(1, abs(y)), "\(source) at \(x)")
        }
        for (source, x, y, z) in Self.surfacePoints {
            let v = try #require(try graph("z = " + source).value(x, y), "\(source)")
            #expect(abs(v - z) <= 1e-13 * max(1, abs(z)), "\(source)")
        }
    }

    @Test func undefinedPlacesHaveNoValue() throws {
        for (source, x) in [("√x", -1.0), ("ln x", 0), ("ln x", -2), ("1/x", 0), ("1/(x-0.3)", 0.3), ("asin x", 1.5), ("x!", 2.5), ("x^0.5", -4), ("x^-1", 0)] {
            #expect(try graph("y = " + source).value(x) == nil, "\(source) at \(x)")
        }
        #expect(try graph("y = x!").value(5) == 120)
    }

    /// The quick way and the careful way must agree to the last bit, gaps included.
    @Test func quickIsTheSameAsCareful() throws {
        var r = SeededRandom(seed: 41)
        func made(_ depth: Int) -> String {
            if depth == 0 { return ["x", "y", "a", "2", "0.3", "pi", "7", "10%"].randomElement(using: &r)! }
            let a = made(depth - 1), b = made(Int.random(in: 0..<depth, using: &r))
            switch Int.random(in: 0..<9, using: &r) {
            case 0: return "(\(a))+(\(b))"
            case 1: return "(\(a))-(\(b))"
            case 2, 3: return "(\(a))*(\(b))"
            case 4: return "(\(a))/(\(b))"
            case 5: return "(\(a))^(\(["2", "3", "-1", "0.5", "x"].randomElement(using: &r)!))"
            case 6: return "-(\(a))"
            default: return "\(["sin", "cos", "tan", "sqrt", "ln", "exp", "abs", "atan", "acos", "round"].randomElement(using: &r)!)(\(a))"
            }
        }
        var quick = 0, gaps = 0, bad = 0
        for n in 0..<3000 {
            let source = made(Int.random(in: 1...4, using: &r))
            guard case .graph(let e)? = read("a = 1/3", "z = " + source, degrees: n % 5 == 0) else { continue }
            if e.isQuick { quick += 1 }
            for _ in 0..<12 {
                let whole = Bool.random(using: &r)
                let x = whole ? Double(Int.random(in: -4...4, using: &r)) : Double.random(in: -6...6, using: &r)
                let y = whole ? Double(Int.random(in: -4...4, using: &r)) : Double.random(in: -6...6, using: &r)
                let q = e.sample(x, y), c = e.quantity(x, y)
                if c == nil { gaps += 1 }
                if q?.value != c?.value || q?.doubt != c?.doubt, bad < 5 {
                    bad += 1
                    Issue.record("\(source) at \(x), \(y): \(q as Any), \(c as Any)")
                }
            }
        }
        #expect(quick > 1000 && gaps > 1000, "\(quick) \(gaps)")
    }
}
