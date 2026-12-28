import Foundation
import Testing
@testable import NotesCore

private let area = Rect(x: 0, y: 0, width: 400, height: 400)
private func eq(_ s: String...) -> GraphEquation {
    guard case .graph(let e)? = GraphReading.all(s).last! else { fatalError(s.last!) }
    return e
}
private func curve(_ s: String, _ v: GraphViewport = GraphViewport()) -> [[Point]] { eq(s).curve(in: v, area: area) }
/// The parts that are drawn on both sides of x. Rounding can move a jump by the last digit.
private func crossing(_ parts: [[Point]], _ x: Double) -> Int { parts.filter { $0.first!.x < x - 1e-9 && $0.last!.x > x + 1e-9 }.count }

@Suite struct GraphCurveTests {
    @Test(arguments: ["1/x", "1/(x-0.3)", "0.0001/(x-0.3)", "x^-1", "1/(x-0.3)^3", "tan(x - 0.3 - pi/2)", "x/(x-0.3)", "2^(1/(x-0.3))", "round(x+0.2)", "abs(x-0.3)/(x-0.3)", "-7+1/(x-0.3)"])
    func jumpsAreNotJoined(source: String) {
        let at = ["1/x", "x^-1"].contains(source) ? 0 : 0.3
        for shift in [0, 0.0137, -0.211, 1.0 / 3] {
            let v = GraphViewport(left: -5 + shift, right: 5 + shift, bottom: -5, top: 5)
            #expect(crossing(curve("y = " + source, v), at) == 0, "\(source) \(shift)")
        }
    }

    @Test func everyBranchOfTanIsThere() {
        let parts = curve("y = tan(x)", GraphViewport(left: -10, right: 10, bottom: -5, top: 5))
        for n in -3...2 { #expect(crossing(parts, (Double(n) + 0.5) * .pi) == 0) }
        for n in -2...2 {
            let mid = Double(n) * .pi, part = parts.first { $0.first!.x < mid && $0.last!.x > mid }
            // Each one runs off the top and the bottom.
            #expect(part != nil && part!.first!.y < -5 && part!.last!.y > 5, "\(n)")
        }
    }

    @Test(arguments: ["x^2", "sin(x)", "1000x", "abs(x)", "atan(1000000(x-0.3))", "x^3 - x", "100x^2 - 3", "e^x", "cos(20x)", "(x-0.3)/(abs(x-0.3)+0.000001)"])
    func smoothCurvesAreInOnePiece(source: String) {
        let v = GraphViewport(left: -2.5, right: 2.5, bottom: -5, top: 5), parts = curve("y = " + source, v)
        if ["abs(x)", "sin(x)", "cos(20x)", "atan(1000000(x-0.3))", "(x-0.3)/(abs(x-0.3)+0.000001)"].contains(source) {
            #expect(parts.count == 1, "\(source): \(parts.count)")
            #expect((parts.first?.first?.x ?? 9) <= -2.5 && (parts.first?.last?.x ?? -9) >= 2.5)
        } else { #expect(!parts.isEmpty && parts.count <= 2) }
    }

    @Test func undefinedPartsAreGaps() {
        let root = curve("y = √(x)")
        #expect(root.count == 1 && abs(root[0][0].x) < 1e-6 && abs(root[0][0].y) < 1e-3)
        let hole = curve("y = √(x^2 - 1)")
        #expect(hole.count == 2)
        #expect(abs(hole[0].last!.x + 1) < 1e-6 && abs(hole[1].first!.x - 1) < 1e-6)
        let ln = curve("y = ln(x)")
        #expect(ln.count == 1 && ln[0][0].x > 0 && ln[0][0].y < -5)
        // Narrower than the first look, but still found.
        let thin = curve("y = √(0.0004 - (x-0.3)^2)")
        #expect(thin.count == 1 && abs(thin[0].last!.x - 0.32) < 1e-6)
        #expect(curve("y = √(-1 - x^2)").isEmpty)
        // Only whole numbers have a factorial.
        let dots = curve("y = x!", GraphViewport(left: -1, right: 5, bottom: 0, top: 30))
        #expect(dots.flatMap { $0 }.map(\.y) == [1, 1, 2, 6, 24])
        #expect(dots.allSatisfy { $0.count == 1 })
    }

    /// Between any two points that are joined, the real curve is where the line is.
    @Test func linesFollowTheFunction() {
        var r = SeededRandom(seed: 77)
        let shapes = ["a sin(bx + c)", "ax^3 + bx + c", "a/(x - c)", "a e^(b x)", "a ln(x + c)", "a √(x - c)", "a tan(b x)", "abs(ax + b) - c", "a/(x^2 + 0.01)", "a sin(x)/x + c"]
        for n in 0..<200 {
            func pick() -> Double { (Double.random(in: 0.2...4, using: &r) * 1000).rounded() / 1000 }
            let e = eq("a = \(pick())", "b = \(pick())", "c = \(pick())", "y = " + shapes[n % shapes.count])
            let x = Double.random(in: -8...4, using: &r), y = Double.random(in: -8...4, using: &r)
            let v = GraphViewport(left: x, right: x + .random(in: 1...12, using: &r), bottom: y, top: y + .random(in: 1...12, using: &r))
            for part in e.curve(in: v, area: area) {
                for p in part { #expect(p.y >= v.bottom - 2 * v.height && p.y <= v.top + 2 * v.height) }
                for (p, q) in zip(part, part.dropFirst()) {
                    #expect(q.x >= p.x)
                    let k = Double.random(in: 0...1, using: &r), x = p.x + (q.x - p.x) * k
                    guard let real = e.value(x) else { Issue.record("\(e.text) joined over a gap at \(x)"); continue }
                    // Distance in page points from the true point to the drawn line.
                    let t = v.onPage(Point(x, real), in: area), a = v.onPage(p, in: area), b = v.onPage(q, in: area)
                    if a.y < 0 && b.y < 0 || a.y > 400 && b.y > 400 { continue }
                    #expect(Geometry.distance(t, a, b) < 0.75, "\(e.text) at \(x)")
                }
            }
        }
    }

    /// Whatever has a value and is in view is drawn.
    @Test func nothingIsLeftOut() {
        var r = SeededRandom(seed: 78)
        for s in ["x^2 - 3", "1/x", "tan(x)", "√(9 - x^2)", "ln(x)", "round(x)", "sin(1/x)", "x^x", "1/(x^2-1)"] {
            let e = eq("y = " + s), parts = curve("y = " + s), v = GraphViewport()
            for _ in 0..<300 {
                let x = Double.random(in: -5...5, using: &r)
                guard let y = e.value(x), abs(y) < 5 else { continue }
                let p = v.onPage(Point(x, y), in: area)
                let near = parts.contains { Geometry.distance(p, toPath: $0.map { v.onPage($0, in: area) }) < 1.5 }
                #expect(near, "\(s) at \(x)")
            }
        }
    }

    /// A wave with a peak in every gap between looks must not come out as a flat line.
    @Test func fastWavesAreNotFlat() {
        for k in [20, 40, 50, 80, 100, 160, 200] {
            let ys = curve("y = sin(\(k) pi x)").flatMap { $0 }.map(\.y)
            #expect(ys.max()! > 0.9 && ys.min()! < -0.9, "\(k)")
        }
    }

    @Test func noiseIsNotDrawn() {
        // At this size a step of the arithmetic is 2, so the shape would be made up.
        #expect(curve("y = (x + 10^16) - 10^16").isEmpty)
    }

    @Test func panningDoesNotMoveThePoints() {
        let e = eq("y = sin(3x)"), v = GraphViewport()
        let a = Set(e.curve(in: v, area: area).flatMap { $0 }), b = e.curve(in: v.panned(37, 0, in: area), area: area).flatMap { $0 }
        #expect(b.filter { $0.x > -5 && $0.x < 4 }.allSatisfy(a.contains))
    }
}

@Suite struct GraphTouchTests {
    @Test func theNearestLineIsTaken() {
        let v = GraphViewport(), list = [eq("y = x"), eq("y = x + 2"), eq("y = 1/x")]
        let curves = list.map { $0.curve(in: v, area: area) }
        func near(_ x: Double, _ y: Double) -> GraphTouch? { GraphTouch.nearest(to: v.onPage(Point(x, y), in: area), curves: curves, view: v, area: area, reach: 30) }
        #expect(near(3, 3.1)?.index == 0)
        #expect(near(-3, -0.9)?.index == 1)
        #expect(near(-4, -0.2)?.index == 2)
        #expect(near(4, -4) == nil)
    }

    @Test func theNumbersAreTrue() throws {
        let v = GraphViewport()
        let a = try #require(eq("y = x^2").reading(near: 1.5003, view: v, area: area))
        // Across moves in round steps, and the height is for exactly the x that is shown.
        #expect(a.x == 1.5 && a.y == 2.25 && a.text == "x = 1.5, y = 2.25")
        #expect(eq("h = 20t").reading(near: 2, view: v, area: area)?.text == "t = 2, h = 40")
        #expect(eq("y = x/3").reading(near: 1, view: v, area: area)?.text == "x = 1, y ≈ 0.33333")
        #expect(eq("v = 5 km", "d = v t").reading(near: 2, view: v, area: area)?.text == "t = 2, d = 10 km")
        #expect(eq("y = ln(x)").reading(near: -1, view: v, area: area) == nil)
        #expect(eq("y = (x + 10^16) - 10^16").reading(near: 1, view: v, area: area) == nil)
        #expect(eq("y = sin(x)").reading(near: 0, view: v, area: area)?.text == "x = 0, y = 0")
    }

    @Test func shownDigitsAreRight() {
        var r = SeededRandom(seed: 5)
        let v = GraphViewport(left: -3, right: 3, bottom: -3, top: 3)
        // Worked out here in another way.
        let list: [(String, (Double) -> Double)] = [("x^3/7", { $0 * $0 * $0 / 7 }), ("sin(x)", { sin($0) }), ("e^x", { exp($0) }), ("√(x+4)", { ($0 + 4).squareRoot() })]
        for (s, f) in list {
            for _ in 0..<200 {
                guard let p = eq("y = " + s).reading(near: .random(in: -3...3, using: &r), view: v, area: area) else { Issue.record("\(s)"); continue }
                let parts = p.text.replacingOccurrences(of: "−", with: "-").components(separatedBy: ", y ")
                let x = Double(parts[0].dropFirst(4))!, y = Double(parts[1].dropFirst(2))!
                #expect(abs(y - f(x)) <= max(abs(f(x)), 1e-3) * 1e-4, "\(s): \(p.text)")
                if parts[1].hasPrefix("=") { #expect(abs(y - f(x)) < 1e-9, "\(s): \(p.text)") }
            }
        }
    }
}

@Suite struct GraphSurfaceTests {
    @Test func heightsAreFitted() {
        let v = GraphViewport(left: -2, right: 2, bottom: -2, top: 2)
        let r = eq("z = x^2 + y^2").heights(in: v)!
        #expect(r.lowerBound < 0 && r.lowerBound > -1.5 && r.upperBound > 8 && r.upperBound < 9.5)
        let pole = eq("z = 1/(x y)").heights(in: v)!
        #expect(pole.upperBound < 100 && pole.lowerBound > -100)
        #expect(eq("z = √(-1 - x^2 - y^2)").heights(in: v) == nil)
        #expect(eq("y = x").heights(in: v) == nil)
    }
}
