import Foundation
import Testing
@testable import NotesCore

@Suite struct GraphFileTests {
    private let old = #"{"type":"graph","value":{"id":"11111111-2222-3333-4444-555555555555","frame":{"x":1,"y":2,"width":300,"height":200},"line":"99999999-2222-3333-4444-555555555555","left":-2,"right":3,"bottom":-4,"top":6}}"#

    @Test func anOlderFileStillOpens() throws {
        guard case .graph(let g) = try Coding.decode(Item.self, Data(old.utf8)) else { Issue.record("not a graph"); return }
        #expect(g.lines == [GraphLine(line: ItemID("99999999-2222-3333-4444-555555555555")!)])
        #expect(g.view == GraphViewport(left: -2, right: 3, bottom: -4, top: 6))
        #expect(g.turn == nil && g.tilt == nil)
        // Saved again, it is what it was, so an older app can read it too.
        let again = try JSONDecoder().decode(JSONValue.self, from: try Coding.encode(Item.graph(g)))
        #expect(again == (try JSONDecoder().decode(JSONValue.self, from: Data(old.utf8))))
    }

    @Test func everythingNewIsKept() throws {
        let a = ItemID(), b = ItemID()
        var g = Graph(frame: Rect(x: 0, y: 0, width: 300, height: 300), line: a)
        g.lines = [GraphLine(line: b, color: RGBA(hex: 0x2A78D6)), GraphLine(line: a, isHidden: true)]
        g.view = GraphViewport(left: 0, right: 1, bottom: 2, top: 3)
        g.turn = 30
        g.tilt = -10
        #expect(g.line == b)
        #expect(try Coding.decode(Item.self, Coding.encode(Item.graph(g))) == .graph(g))
        g.lines = []
        #expect(g.lines.count == 2)
    }

    /// A handwritten line has no item on the page, so its equation is kept with the graph.
    @Test func aHandwrittenLineIsKept() throws {
        guard case .function(let f) = NotebookMath.solve(["a = 1/3", "y = a x + 2"]).last! else { Issue.record("no function"); return }
        let g = Graph(frame: Rect(x: 0, y: 0, width: 300, height: 300), copy: try #require(f.copy))
        guard case .graph(let back) = try Coding.decode(Item.self, Coding.encode(Item.graph(g))) else { Issue.record("not a graph"); return }
        guard case .graph(let e)? = back.lines[0].copy?.reading else { Issue.record("not read"); return }
        #expect(back == g && e.text == "y = a x + 2" && e.value(3) == 3)
        guard case .function(let u) = NotebookMath.solve(["v = 5 km", "y = v x"]).last! else { Issue.record("no function"); return }
        #expect(u.copy == nil)
    }

    @Test func aDamagedViewportIsReplaced() {
        var g = Graph(frame: Rect(x: 0, y: 0, width: 300, height: 300), line: ItemID())
        for (l, r) in [(3.0, 3.0), (5, -5), (.nan, 1), (0, .infinity)] {
            g.left = l
            g.right = r
            #expect(g.view == GraphViewport())
        }
    }
}

@Suite struct GraphViewportTests {
    private let area = Rect(x: 10, y: 20, width: 400, height: 300)

    @Test func pagePointsAndBack() {
        var r = SeededRandom(seed: 7)
        let v = GraphViewport(left: -2, right: 6, bottom: 1, top: 4)
        #expect(v.onPage(Point(-2, 4), in: area) == Point(10, 20))
        #expect(v.onPage(Point(6, 1), in: area) == Point(410, 320))
        #expect(v.onPage(Point(2, 2.5), in: area) == Point(210, 170))
        for _ in 0..<200 {
            let p = Point(.random(in: 0...500, using: &r), .random(in: 0...500, using: &r))
            #expect(v.onPage(v.onGraph(p, in: area), in: area).distance(to: p) < 1e-9)
        }
    }

    @Test func panMovesWhatIsUnderTheFinger() {
        let v = GraphViewport().panned(40, 30, in: area)
        // The old middle is now 40 right and 30 down.
        #expect(v.onPage(Point(0, 0), in: area).distance(to: Point(250, 200)) < 1e-9)
        #expect(near(v.panned(-40, -30, in: area), GraphViewport()))
    }

    @Test func pinchKeepsThePointUnderTheFingers() {
        var r = SeededRandom(seed: 8)
        for _ in 0..<300 {
            let v = GraphViewport(left: .random(in: -9 ... -1, using: &r), right: .random(in: 0...9, using: &r), bottom: .random(in: -9 ... -1, using: &r), top: .random(in: 0...9, using: &r))
            let p = Point(.random(in: 10...410, using: &r), .random(in: 20...320, using: &r)), under = v.onGraph(p, in: area)
            let k = Double.random(in: 0.2...5, using: &r), n = Double.random(in: 0.2...5, using: &r), z = v.zoomed(k, n, about: p, in: area)
            #expect(z.onPage(under, in: area).distance(to: p) < 1e-6)
            #expect(abs(z.width * k - v.width) < 1e-9 && abs(z.height * n - v.height) < 1e-9)
            #expect(near(z.zoomed(1 / k, 1 / n, about: p, in: area), v))
        }
    }

    @Test func itNeverBreaks() {
        var v = GraphViewport()
        for _ in 0..<500 { v = v.zoomed(3, 3, about: Point(100, 100), in: area) }
        #expect(v.isUsable && v.width > 0)
        for _ in 0..<500 { v = v.zoomed(0.3, 0.3, about: Point(100, 100), in: area).panned(1e4, -1e4, in: area) }
        #expect(v.isUsable)
        #expect(GraphViewport().zoomed(.nan, 1, about: Point(1, 1), in: area) == GraphViewport())
        #expect(GraphViewport().zoomed(0, -1, about: Point(1, 1), in: area) == GraphViewport())
        #expect(GraphViewport().panned(.infinity, 0, in: area) == GraphViewport())
        #expect(GraphViewport().panned(1, 1, in: Rect(x: 0, y: 0, width: 0, height: 0)) == GraphViewport())
    }

    @Test func equalAxesAndOrigin() {
        let v = GraphViewport(left: 1, right: 9, bottom: 10, top: 11), e = v.equalized(in: area)
        #expect(abs(e.width / area.width - e.height / area.height) < 1e-12)
        #expect(e.left == 1 && e.right == 9 && abs((e.top + e.bottom) / 2 - 10.5) < 1e-12)
        #expect(near(v.centered, GraphViewport(left: -4, right: 4, bottom: -0.5, top: 0.5)))
    }

    private func near(_ a: GraphViewport, _ b: GraphViewport) -> Bool {
        zip([a.left, a.right, a.bottom, a.top], [b.left, b.right, b.bottom, b.top]).allSatisfy { abs($0 - $1) < 1e-9 }
    }
    private func eq(_ s: String) -> GraphEquation {
        guard case .graph(let e)? = GraphReading.all([s])[0] else { fatalError(s) }
        return e
    }

    @Test func fitShowsTheCurve() {
        let far = GraphViewport(left: -5, right: 5, bottom: 100, top: 101)
        let p = far.fitting([eq("y = x^2")])
        #expect(p.bottom < 0 && p.bottom > -5 && p.top > 25 && p.top < 32)
        // One asymptote must not flatten everything else.
        let h = far.fitting([eq("y = 1/x")])
        #expect(h.height < 40 && h.bottom < 0 && h.top > 0)
        let two = far.fitting([eq("y = x + 20"), eq("y = x - 20")])
        #expect(two.bottom < -25 && two.top > 25)
        // A flat line still gets some height around it.
        let flat = far.fitting([eq("y = 3 + 0x")])
        #expect(flat.bottom < 3 && flat.top > 3)
        // Nothing to see here: go where the curve is.
        let ln = GraphViewport(left: -20, right: -10, bottom: 0, top: 1).fitting([eq("y = ln(x)")])
        #expect(ln.right > 1)
        #expect(far.fitting([]) == far)
        #expect(far.fitting([eq("y = √(-1 - x^2)")]) == far)
    }
}

@Suite struct GraphTickTests {
    @Test func ticksAreRoundNumbers() {
        #expect(GraphTicks(from: -5, to: 5, about: 5).values == [-4, -2, 0, 2, 4])
        #expect(GraphTicks(from: 0, to: 1, about: 5).values == [0, 0.2, 0.4, 0.6, 0.8, 1])
        #expect(GraphTicks(from: 0, to: 1, about: 5).texts == ["0", "0.2", "0.4", "0.6", "0.8", "1"])
        #expect(GraphTicks(from: 0, to: 0.7, about: 7).texts == ["0", "0.1", "0.2", "0.3", "0.4", "0.5", "0.6", "0.7"])
        #expect(GraphTicks(from: -1200, to: 900, about: 4).texts == ["−1000", "−500", "0", "500"])
    }
    @Test func alwaysAFewAndAllDifferent() {
        var r = SeededRandom(seed: 9)
        for _ in 0..<2000 {
            let span = pow(10, Double.random(in: -8...11, using: &r)), a = Double.random(in: -20...20, using: &r) * span
            let t = GraphTicks(from: a, to: a + span, about: 6)
            #expect((2...14).contains(t.values.count), "\(a) \(span)")
            #expect(Set(t.texts).count == t.texts.count, "\(a) \(span) \(t.texts)")
            #expect(t.values.allSatisfy { $0 >= a - span * 1e-9 && $0 <= a + span * (1 + 1e-9) })
            #expect(zip(t.values, t.values.dropFirst()).allSatisfy { abs($1 - $0 - t.step) < t.step * 1e-6 })
        }
        #expect(GraphTicks(from: 1, to: 1, about: 5).values.isEmpty)
        #expect(GraphTicks(from: .nan, to: 1, about: 5).values.isEmpty)
    }
}
