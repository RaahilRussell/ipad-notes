import Foundation
import Testing
@testable import NotesCore

@Suite struct TipArcTests {
    private func far(_ a: Point, _ b: Point) -> Double { hypot(a.x - b.x, a.y - b.y) }

    @Test func itOpensBesideTheTipAwayFromTheHand() {
        let tip = Point(500, 600)
        let right = TipArc(tip: tip, width: 1032, height: 1300, count: 8), left = TipArc(tip: tip, width: 1032, height: 1300, count: 8, isLeftHanded: true)
        #expect(right.isOnLeft && !left.isOnLeft && right.scale == 1)
        for i in 0..<8 { #expect(right.place(i).x < tip.x + 60); #expect(left.place(i).x > tip.x - 60) }
        // From the top down on both sides, evenly.
        for a in [right, left] {
            for i in 1..<8 { #expect(a.place(i).y > a.place(i - 1).y); #expect(abs(far(a.place(i), a.place(i - 1)) - 46) < 0.5) }
            // Close to the tip, but not under it.
            let nearest = (0..<8).map { far(a.place($0), tip) }.min()!
            #expect(nearest > TipArc.thickness / 2 + 20 && nearest < 110)
        }
    }
    @Test func nearAnyEdgeEveryButtonStaysOnThePage() {
        for (w, h) in [(1032.0, 1300.0), (1376, 950), (1032, 420), (500, 1300), (320, 300)] {
            for x in stride(from: 0.0, through: w, by: w / 20) { for y in stride(from: 0.0, through: h, by: h / 20) { for hand in [true, false] { for n in [1, 2, 6, 8] {
                let a = TipArc(tip: Point(x, y), width: w, height: h, count: n, isLeftHanded: hand)
                for i in 0..<n { for out in [-TipArc.thickness / 2, 0, TipArc.thickness / 2 + TipArc.reach] {
                    let p = a.place(i, out: out)
                    #expect(p.x >= 0 && p.x <= w && p.y >= 0 && p.y <= h, "\(p) in \(w) x \(h)")
                } }
            } } } }
        }
    }
    @Test func atTheSideItOpensTheOtherWay() {
        #expect(!TipArc(tip: Point(40, 600), width: 1032, height: 1300, count: 8).isOnLeft)
        #expect(TipArc(tip: Point(1000, 600), width: 1032, height: 1300, count: 8, isLeftHanded: true).isOnLeft)
    }
}
