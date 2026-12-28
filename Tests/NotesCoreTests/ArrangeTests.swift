import Foundation
import Testing
@testable import NotesCore

/// Insert Space, and changing what the lasso picked. Expected results are worked out by hand.
struct ArrangeTests {
    private func part(_ y: Double, _ height: Double, line: Double = 100) -> SpaceMove.Part { .init(frame: Rect(x: 0, y: y, width: 50, height: height), line: line) }

    @Test func movesOnlyWhatStartsBelowAndStaysOnThePage() {
        // Stays: 10 to 60, and 90 to 120, which starts above the line. Moves: 150 to 200, and 300 to 400.
        let m = SpaceMove([part(10, 50), part(150, 50), part(90, 30), part(300, 100)], pageHeight: 1000)
        #expect(m.moving == [1, 3])
        #expect(m.up == -30)        // 150 up to 120
        #expect(m.down == 600)      // 400 down to 1000
        #expect(m.distance(50) == 50 && m.distance(700) == 600 && m.distance(-500) == -30)
    }
    @Test func neverMovesThingsThatOverlapOrAreAlreadyAtTheEnd() {
        let m = SpaceMove([part(50, 100), part(120, 900)], pageHeight: 1000)
        #expect(m.moving == [1] && m.up == 0 && m.down == 0)
        #expect(SpaceMove([part(10, 20)], pageHeight: 1000).distance(80) == 0)
        #expect(SpaceMove([part(130, 20)], pageHeight: 1000).up == -130)
    }
    @Test func aCrossingStrokeGoesWithMostOfIt() {
        let f = Rect(x: 0, y: 80, width: 10, height: 50)
        #expect(SpaceMove.Part(frame: f, points: [80, 110, 130].map { Point(0, $0) }, line: 100).isBelow)
        #expect(!SpaceMove.Part(frame: f, points: [80, 90, 130].map { Point(0, $0) }, line: 100).isBelow)
    }
    @Test func resizingKeepsTheShapeAndThePage() {
        let f = Rect(x: 100, y: 100, width: 200, height: 100), page = PageSize(width: 800, height: 1000)
        #expect(Geometry.scale(f, corner: 100, 0, page: page) == 1.5)
        #expect(Geometry.scale(f, corner: 5000, 0, page: page) == 3.5)       // 700 of room over 200
        #expect(Geometry.scale(f, corner: -5000, -5000, page: page) == 0.1)  // 20 wide
        guard case .shape(let s) = Item.shape(Shape(kind: .oval, start: Point(110, 120), end: Point(210, 170), width: 3, color: RGBA(hex: 0))).scaled(2, around: Point(100, 100)) else { Issue.record(); return }
        #expect(s.start == Point(120, 140) && s.end == Point(320, 240) && s.width == 6)
        guard case .text(let t) = Item.text(TextBox(frame: Rect(x: 100, y: 110, width: 50, height: 20), text: "a")).scaled(2, around: Point(100, 100)) else { Issue.record(); return }
        #expect(t.frame == Rect(x: 100, y: 120, width: 100, height: 40) && t.size == 36)
    }
    @Test func colorAndThickness() {
        let line = Shape(kind: .line, start: Point(0, 0), end: Point(9, 0), width: 4, color: RGBA(1, 1, 0, 0.4))
        guard case .shape(let s) = Item.shape(line).colored(RGBA(0, 0, 1)).thickened(1.5) else { Issue.record(); return }
        #expect(s.color == RGBA(0, 0, 1, 0.4) && s.width == 6 && s.id == line.id)
        #expect(Geometry.widthFactor(0.1, from: 1) == 0.5 && Geometry.widthFactor(2, from: 80) == 1 && Geometry.widthFactor(2, from: 0) == 1)
    }
    @Test func inkAndObjectsMoveAsOneStep() {
        var m = Manifest(title: "t", date: Date(timeIntervalSince1970: 0))
        let page = Page()
        m.pages = [PageRef(id: page.id)]
        var e = DocumentEditor(m)
        let old = InkID(), new = InkID(), text = Item.text(TextBox(frame: Rect(x: 0, y: 200, width: 50, height: 20), text: "a"))
        var full = page
        full.items = [text]
        e.loaded(full, ink: old)
        e.editWithInk(page.id, ink: new) { $0.items = $0.items.map { $0.moved(0, 80) } }
        #expect(e.page(page.id)?.items[0].frame.y == 280)
        e.undo()
        #expect(e.page(page.id)?.items == [text] && e.ink(page.id) == old && !e.canUndo)
    }
}
