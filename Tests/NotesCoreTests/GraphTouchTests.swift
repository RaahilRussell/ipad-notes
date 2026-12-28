import Foundation
import Testing
@testable import NotesCore

private let area = Rect(x: 0, y: 0, width: 400, height: 400)
private func eq(_ s: String...) -> GraphEquation {
    guard case .graph(let e)? = GraphReading.all(s).last! else { fatalError(s.last!) }
    return e
}
@Suite struct GraphTouchTests {
    @Test func theNearestLineIsTaken() {
        let v = GraphViewport(), list: [GraphEquation?] = [eq("y = x"), eq("y = x + 2"), eq("y = 1/x"), nil, eq("y = 1000(x - 4)")]
        func near(_ x: Double, _ y: Double) -> GraphTouch? { GraphTouch.nearest(to: v.onPage(Point(x, y), in: area), equations: list, view: v, area: area, reach: 30) }
        #expect(near(3, 3.1)?.index == 0)
        #expect(near(-3, -0.9)?.index == 1)
        #expect(near(-4, -0.2)?.index == 2)
        #expect(near(2, -4) == nil)
        // The place on the line, not the place of the finger.
        #expect(abs(near(3, 3.1)!.x - 3.05) < 0.02)
        // A line that is almost upright can be touched too.
        #expect(near(4.1, -3)?.index == 4 && abs(near(4.1, -3)!.x - 3.997) < 0.01)
        #expect(GraphTouch.nearest(to: Point(1, 1), equations: list, view: v, area: Rect(x: 0, y: 0, width: 0, height: 0), reach: 30) == nil)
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

    @Test func gapsAndNoiseAreNotDrawn() {
        #expect(eq("y = 1/x").drawn(0, in: -5...5).isNaN)
        #expect(eq("y = √(x)").drawn(-1, in: -5...5).isNaN)
        #expect(eq("y = x^2").drawn(3, in: -5...5) == 9)
        #expect(eq("y = 1/x").drawn(0.5, in: -5...5) == 2)
        #expect(eq("y = 10^9 x").drawn(3, in: -5...5) == 3e9)
        // At this size a step of the arithmetic is 2, so the shape would be made up.
        #expect(eq("y = (x + 10^16) - 10^16").drawn(1.5, in: -5...5).isNaN)
    }

    @Test func factorialsAreDots() {
        let v = GraphViewport(left: -1.5, right: 5.5, bottom: 0, top: 30)
        #expect(eq("y = x!").dots(in: v) == [Point(0, 1), Point(1, 1), Point(2, 2), Point(3, 6), Point(4, 24), Point(5, 120)])
        for s in ["y = x^2", "y = 1/x", "y = √(x)", "y = tan(x)"] { #expect(eq(s).dots(in: v).isEmpty) }
    }
}

@Suite struct GraphSurfaceTests {
    @Test func heightsAreFitted() throws {
        let v = GraphViewport(left: -2, right: 2, bottom: -2, top: 2)
        let bowl = try #require(eq("z = x^2 + y^2").heights(in: v))
        #expect(bowl.range.lowerBound >= 0 && bowl.range.lowerBound < 0.05 && abs(bowl.range.upperBound - 8) < 1e-9 && !bowl.hasGaps)
        let pole = try #require(eq("z = 1/(x y)").heights(in: v))
        #expect(pole.range.upperBound < 100 && pole.range.lowerBound > -100 && pole.hasGaps)
        let dome = try #require(eq("z = √(4 - x^2 - y^2)").heights(in: v))
        #expect(dome.range.lowerBound < 0.3 && dome.range.upperBound > 1.9 && dome.range.upperBound <= 2 && dome.hasGaps)
        let flat = try #require(eq("z = 3 + 0x + 0y").heights(in: v))
        #expect(flat.range.lowerBound < 3 && flat.range.upperBound > 3 && !flat.hasGaps)
        #expect(eq("z = √(-1 - x^2 - y^2)").heights(in: v) == nil)
        #expect(eq("y = x").heights(in: v) == nil)
        #expect(eq("z = x y").drawn(3, 4, in: 0...20) == 12)
        #expect(eq("z = 1/(x y)").drawn(0, 4, in: 0...20).isNaN)
        #expect(eq("z = (x y + 10^16) - 10^16").drawn(3, 4.5, in: 0...20).isNaN)
    }
}
