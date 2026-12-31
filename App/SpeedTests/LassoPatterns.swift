import NotesCore
import PencilKit
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import XCTest
@testable import Notes

/// The lasso, for PLAN-writing.md W22, W23, W24 and W41, and generated sequences checked against a simple model.
@MainActor final class LassoPatterns: XCTestCase {
    private var window: UIWindow?, app: AppState!, s: Session!, c: PageCanvas!

    /// A finger's path, in page points.
    final class Loop: LassoGesture {
        var path: [CGPoint] = [], now = UIGestureRecognizer.State.began, zoom: CGFloat = 1
        override var points: [CGPoint] { get { path.map { CGPoint(x: $0.x * zoom, y: $0.y * zoom) } } set {} }
        override var state: UIGestureRecognizer.State { get { now } set { now = newValue } }
    }
    /// A thing on the page: which one it is and where its corner is.
    struct Mark: Hashable { var id: Int, x: Int, y: Int }
    struct Look: Hashable { var ink: [Mark], items: [Mark] }

    override func setUp() async throws {
        setenv("NOTES_TEST_LIBRARY", UUID().uuidString, 1)
        app = AppState()
        await app.start()
        window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        window!.rootViewController = UIHostingController(rootView: RootView().environment(app))
        window!.makeKeyAndVisible()
        try await fresh()
    }
    override func tearDown() async throws { window?.isHidden = true; window = nil }

    private func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    private func until(_ ok: () -> Bool) async -> Bool {
        for _ in 0..<200 { if ok() { return true }; await pause(15) }
        return ok()
    }
    /// A new page with 12 short strokes and 4 squares, each in its own cell, and the lasso chosen.
    private func fresh() async throws {
        let old = app.canvas.canvas
        app.isReading = false
        app.tools = ToolState()
        app.tools.pick(.lasso)
        let made = await app.model.create(title: "Lasso")
        s = try XCTUnwrap(made)
        let ready = await until { app.canvas.canvas != nil && app.canvas.canvas !== old && app.canvas.canvas!.lassoGesture.isEnabled }
        XCTAssertTrue(ready)
        c = app.canvas.canvas!
        s.setDrawing(PKDrawing(strokes: (0..<12).map { stroke($0, at: cell($0)) }), on: s.current) { p in
            for i in 12..<16 { p.items.append(.shape(PageShape(kind: .rectangle, start: Point(self.cell(i)), end: Point(self.cell(i).x + 30, self.cell(i).y + 10), width: 2, color: RGBA(hex: Self.colors[i - 12])))) }
        }
        let shown = await until { c.drawing.strokes.count == 12 }
        XCTAssertTrue(shown)
    }
    private static let colors: [UInt32] = [0x111111, 0x222222, 0x333333, 0x444444]
    private func cell(_ i: Int) -> CGPoint { CGPoint(x: 80 + i % 4 * 160, y: 120 + i / 4 * 160) }
    private func stroke(_ id: Int, at o: CGPoint) -> PKStroke {
        var points: [PKStrokePoint] = []
        for n in 0..<8 {
            let at = CGPoint(x: o.x + CGFloat(n) * 30 / 7, y: o.y + CGFloat(n % 2) * 10)
            points.append(PKStrokePoint(location: at, timeOffset: Double(n) / 100, size: CGSize(width: 2, height: 2), opacity: 1, force: 1, azimuth: 0, altitude: 1))
        }
        return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSince1970: Double(id))))
    }
    private func look(_ d: PKDrawing?, _ items: [Item]) -> Look {
        Look(ink: (d?.strokes ?? []).map { k in
            let p = k.path[0].location.applying(k.transform)
            return Mark(id: Int(k.path.creationDate.timeIntervalSince1970), x: Int(p.x.rounded()), y: Int(p.y.rounded()))
        }, items: items.map { i in
            guard case .shape(let q) = i else { return Mark(id: -1, x: 0, y: 0) }
            return Mark(id: 12 + (Self.colors.firstIndex { RGBA(hex: $0) == q.color } ?? 90), x: Int(q.frame.x.rounded()), y: Int(q.frame.y.rounded()))
        })
    }
    private var now: Look { look(s.drawing(s.current), s.editor.page(s.current)!.items) }
    /// What is on the canvas must be what is saved.
    private func same(_ want: Look, _ why: String, line: UInt = #line) async {
        XCTAssertEqual(now, want, why, line: line)
        let ok = await until { look(c.drawing, []).ink == want.ink }
        XCTAssertTrue(ok, "\(why): the canvas shows something else", line: line)
    }
    private func drag(_ path: [CGPoint], end: UIGestureRecognizer.State = .ended) {
        guard c.lassoGesture.isEnabled else { return }
        let g = Loop()
        g.zoom = c.zoomScale
        g.path = Array(path.prefix(1))
        g.now = .began
        c.lasso.dragged(g)
        for n in 1...path.count { g.path = Array(path.prefix(n)); g.now = .changed; c.lasso.dragged(g) }
        g.now = end
        c.lasso.dragged(g)
    }
    private func loop(_ r: CGRect) {
        // Never starts inside what is already picked, which would drag it.
        c.lasso.clear()
        drag([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY + 1)])
    }
    private func shift(_ l: Look, _ ids: Set<Int>, _ dx: Int, _ dy: Int) -> Look {
        func f(_ m: Mark) -> Mark { ids.contains(m.id) ? Mark(id: m.id, x: m.x + dx, y: m.y + dy) : m }
        return Look(ink: l.ink.map(f), items: l.items.map(f))
    }

    /// What was circled is erased in one tap, from the menu and from the palette's button, and comes back with one undo.
    func testErasingWhatWasCircled() async throws {
        let before = now
        loop(CGRect(x: 60, y: 260, width: 340, height: 60))
        XCTAssertTrue(c.lasso.isPicking)
        let menu = try XCTUnwrap(c.lasso.editMenuInteraction(UIEditMenuInteraction(delegate: nil), menuFor: UIEditMenuConfiguration(identifier: nil, sourcePoint: .zero), suggestedActions: []))
        XCTAssertEqual((menu.children.first as? UIAction)?.title, "Erase")
        c.lasso.deletePicked()
        await same(Look(ink: before.ink.filter { ![4, 5].contains($0.id) }, items: before.items), "erased")
        app.undo(s); await same(before, "one undo")
    }

    /// A double tap goes between eraser and pen from any tool, with the same color and thickness. A squeeze brings the tools to the tip, and so does a double tap if the iPad is set to show the palette.
    func testPencilGestures() async throws {
        app.tools.kind = .highlighter; app.tools.style.pickColor(2); app.tools.style.pickWidth(2)
        let style = app.tools.style
        var t = 100.0
        let window = try XCTUnwrap(window)
        func tap(_ a: UIPencilPreferredAction) { t += 1; app.pencilTapped(a, at: t) }
        for a in [UIPencilPreferredAction.switchEraser, .switchPrevious] {
            for start in [Tool.lasso, .text, .writing] {
                app.tools.pick(start)
                tap(a); XCTAssertEqual(app.tools.tool, .eraser)
                tap(a); XCTAssertEqual(app.tools.tool, .writing); XCTAssertEqual(app.tools.kind, .highlighter); XCTAssertEqual(app.tools.style, style)
            }
        }
        app.pencilTapped(.switchEraser, at: t); XCTAssertEqual(app.tools.tool, .writing, "the same tap heard twice counts once")
        tap(.ignore); XCTAssertEqual(app.tools.tool, .writing)
        for a in [UIPencilPreferredAction.showColorPalette, .showInkAttributes, .showContextualPalette] {
            tap(a); XCTAssertNotNil(app.canvas.tip, "it opens without a place too"); XCTAssertEqual(app.tools.tool, .writing)
            tap(a); XCTAssertNil(app.canvas.tip)
        }
        app.pencilSqueezed(.showContextualPalette, at: 500, tip: CGPoint(x: 500, y: 700))
        XCTAssertNotNil(app.canvas.tip)
        await pause(600)
        let shot = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) })
        shot.name = "tip menu"; shot.lifetime = .keepAlways; add(shot)
        app.pencilSqueezed(.showContextualPalette, at: 501, tip: CGPoint(x: 500, y: 700)); XCTAssertNil(app.canvas.tip)
        // For the left hand, and low at the side, where the arc has to move in.
        for (name, left, at) in [("tip menu, left hand", true, CGPoint(x: 400, y: 600)), ("tip menu in the corner", false, CGPoint(x: window.bounds.maxX - 30, y: window.bounds.maxY - 30))] {
            app.canvas.isLeftHanded = left; app.canvas.tip = at
            await pause(600)
            let shot = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) })
            shot.name = name; shot.lifetime = .keepAlways; add(shot)
            app.canvas.tip = nil
        }
        app.canvas.showsStyle = true
        await pause(600)
        let pop = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) })
        pop.name = "pen menu"; pop.lifetime = .keepAlways; add(pop)
        app.canvas.closeMenus()
    }

    /// Ink turns around its middle by the round handle, in one step.
    func testTurningInk() async throws {
        let before = now
        loop(CGRect(x: 60, y: 260, width: 340, height: 60))      // strokes 4 and 5
        XCTAssertTrue(c.lasso.isPicking)
        let d = s.drawing(s.current)!, f = d.strokes[4].renderBounds.union(d.strokes[5].renderBounds), m = CGPoint(x: f.midX, y: f.midY), top = f.minY - 34 / c.zoomScale
        // A quarter turn to the right, a little off, so it clicks into place.
        drag([CGPoint(x: m.x, y: top), CGPoint(x: m.x + 40, y: m.y - 30), CGPoint(x: m.x + 80, y: m.y + 2)])
        let new = s.drawing(s.current)!
        for n in [4, 5] {
            let a = d.strokes[n].path[0].location, b = new.strokes[n].path[0].location.applying(new.strokes[n].transform)
            XCTAssertEqual(b.x, m.x - (a.y - m.y), accuracy: 0.5); XCTAssertEqual(b.y, m.y + (a.x - m.x), accuracy: 0.5)
        }
        XCTAssertEqual(now.items, before.items)
        app.undo(s); await same(before, "one undo")
        // With a square among it there is no handle there, so the same drag draws a loop.
        loop(CGRect(x: 60, y: 420, width: 340, height: 220))
        let g = c.lasso.accessibilityFrame
        XCTAssertFalse(g.isEmpty)
    }
    func testHandwritingBecomesTypedText() async throws {
        let ink = try SpellingPatterns.ink(["the letter you wrote", "is on the table"], seed: 0)
        s.setDrawing(ink, on: s.current) { $0.items = [] }
        let shown = await until { c.drawing.strokes.count == ink.strokes.count }
        XCTAssertTrue(shown)
        loop(ink.bounds.insetBy(dx: -15, dy: -15))
        c.lasso.type(replacing: true)
        for _ in 0..<300 where s.editor.page(s.current)?.items.isEmpty != false { await pause(20) }
        guard case .text(let t)? = s.editor.page(s.current)?.items.first else { return XCTFail("nothing was typed") }
        print("PATTERN | typed: \(t.text.debugDescription), size \(t.size)")
        XCTAssertTrue(t.text.contains("letter you wrote") && t.text.contains("table"))
        XCTAssertTrue(s.drawing(s.current)?.strokes.isEmpty != false)
        app.undo(s)
        XCTAssertEqual(s.drawing(s.current)?.strokes.count, ink.strokes.count); XCTAssertEqual(s.editor.page(s.current)?.items.count, 0)
    }

    func testW22_MoveCopyDeleteInkAndObjects() async throws {
        let before = now
        loop(CGRect(x: 60, y: 420, width: 340, height: 220))      // strokes 8, 9 and squares 12, 13
        XCTAssertTrue(c.lasso.isPicking)
        drag([CGPoint(x: 90, y: 450), CGPoint(x: 120, y: 480), CGPoint(x: 190, y: 500)])
        let moved = shift(before, [8, 9, 12, 13], 100, 50)
        await same(moved, "moved")
        c.lasso.copyPicked()
        await same(moved, "copying changes nothing")
        c.lasso.paste(at: CGPoint(x: 500, y: 800))
        XCTAssertEqual(now.ink.count, 14)
        XCTAssertEqual(now.items.count, 6)
        XCTAssertEqual(Array(now.ink.prefix(12)), moved.ink)
        XCTAssertEqual(Array(now.items.prefix(4)), moved.items)
        let pasted = now
        c.lasso.deletePicked()
        await same(moved, "only the pasted copies are deleted")
        app.undo(s); await same(pasted, "undo delete")
        app.undo(s); await same(moved, "undo paste")
        app.undo(s); await same(before, "undo move")
        for _ in 0..<3 { app.redo(s) }
        await same(moved, "redo all")
    }

    func testW23_ZoomedInAndPastTheEdge() async throws {
        let before = now
        c.setZoomScale(4, animated: false)
        XCTAssertEqual(c.zoomScale, 4, accuracy: 0.01)
        loop(CGRect(x: 70, y: 110, width: 60, height: 40))
        drag([CGPoint(x: 95, y: 125), CGPoint(x: 100, y: 130), CGPoint(x: 120, y: 145)])
        var want = shift(before, [0], 25, 20)
        await same(want, "moved at 400%")
        c.setZoomScale(c.minimumZoomScale, animated: false)
        drag([CGPoint(x: 120, y: 145), CGPoint(x: 60, y: 145), CGPoint(x: -900, y: 145)])
        let x = now.ink[0].x
        XCTAssertTrue(x < 0 && x + 30 > 5, "part of it stays on the page, not \(x)")
        want.ink[0].x = x
        await same(want, "past the edge")
        loop(CGRect(x: -100, y: 100, width: 160, height: 100))
        XCTAssertTrue(c.lasso.isPicking, "it can be picked again")
        app.undo(s); app.undo(s)
        await same(before, "undone exactly")
    }

    func testW24_SomethingElseHappensWithALiveSelection() async throws {
        let before = now, moved = shift(before, [0], 60, 60), first = s.current
        func move() { loop(CGRect(x: 70, y: 110, width: 60, height: 40)); drag([CGPoint(x: 95, y: 125), CGPoint(x: 120, y: 150), CGPoint(x: 155, y: 185)]) }
        move()
        app.undo(s)
        await same(before, "undo")
        let let_go = await until { !c.lasso.isPicking }
        XCTAssertTrue(let_go)
        move()
        app.tools.pick(.writing)
        let off = await until { !c.lassoGesture.isEnabled && !c.lasso.isPicking }
        XCTAssertTrue(off, "writing lets go of the selection")
        await same(moved, "after choosing the pen")
        app.tools.pick(.lasso)
        _ = await until { c.lassoGesture.isEnabled }
        // In the middle of a drag, the page turns.
        loop(CGRect(x: 130, y: 170, width: 60, height: 40))
        let g = Loop()
        g.zoom = c.zoomScale
        g.path = [CGPoint(x: 155, y: 185)]
        c.lasso.dragged(g)
        g.path.append(CGPoint(x: 300, y: 400))
        g.now = .changed
        c.lasso.dragged(g)
        app.addPage(to: s, at: 1)
        _ = await until { s.current != first && c.drawing.strokes.isEmpty }
        g.now = .cancelled
        c.lasso.dragged(g)
        await s.show(first)
        _ = await until { c.drawing.strokes.count == 12 }
        await same(moved, "after turning the page")
        // Saved and opened again.
        let id = s.id
        await app.model.close(id)
        await app.model.open(id)
        s = app.model.session
        _ = await until { app.canvas.canvas !== c && app.canvas.canvas?.drawing.strokes.count == 12 }
        c = app.canvas.canvas
        await same(moved, "after opening again")
    }

    func testTextIsFoundWhereverItIsDrawn() async throws {
        let words = "First line\nsecond line\nthird line"
        s.change { $0.edit(s.current) { $0.items.append(.text(TextBox(frame: Rect(x: 300, y: 700, width: 300, height: 0), text: words))) } }
        let there = await until { c.items.page.items.count == 5 }
        XCTAssertTrue(there)
        let text = c.items.page.items[4], f = c.items.frame(of: text)
        XCTAssertGreaterThan(f.height, 50)
        for z in [c.minimumZoomScale, 1, 4] {
            c.setZoomScale(z, animated: false)
            for y in stride(from: f.minY + 2, to: f.maxY, by: 8) { XCTAssertEqual(c.items.item(at: CGPoint(x: 320, y: y))?.id, text.id, "y \(y - f.minY) of \(f.height)") }
            XCTAssertNil(c.items.item(at: CGPoint(x: 320, y: f.maxY + 20)))
        }
        loop(CGRect(x: 290, y: f.midY - 8, width: 330, height: 200))
        XCTAssertEqual(c.items.selected, text.id, "the lasso goes by the middle of what is drawn")
    }

    func testReadOnlyStopsTheLasso() async throws {
        loop(CGRect(x: 60, y: 420, width: 340, height: 220))
        let before = now
        c.lasso.copyPicked()
        app.isReading = true
        c.lasso.deletePicked()
        c.lasso.duplicatePicked()
        c.lasso.paste(at: CGPoint(x: 100, y: 100))
        await same(before, "Read Only")
        _ = await until { !c.lassoGesture.isEnabled }
        loop(CGRect(x: 60, y: 60, width: 600, height: 600))
        c.lasso.deletePicked()
        await same(before, "Read Only")
    }

    func testAnySequence() async throws {
        for seed in 0..<40 {
            var r = SystemLike(seed: UInt64(seed) &* 0x9E3779B97F4A7C15 &+ 7), log: [String] = []
            try await fresh()
            var states = [now], at = 0, picked: Set<Int> = []
            func then(_ l: Look) { states.removeSubrange((at + 1)...); states.append(l); at += 1 }
            for _ in 0..<14 {
                let w = states[at]
                switch Int.random(in: 0..<8, using: &r) {
                case 0, 1:
                    let a = CGRect(x: .random(in: 0...600, using: &r), y: .random(in: 0...700, using: &r), width: .random(in: 60...500, using: &r), height: .random(in: 60...500, using: &r))
                    // Only loops where each thing is clearly in or out.
                    let all = w.ink + w.items, clear = all.allSatisfy { m in
                        let f = CGRect(x: m.x - 3, y: m.y - 3, width: 36, height: 16)
                        return a.contains(f) || !a.intersects(f)
                    }
                    // Copies share an id with their original, so the model cannot tell them apart.
                    guard clear, Set(all.map(\.id)).count == all.count else { continue }
                    loop(a)
                    let ink = w.ink.filter { a.contains(CGPoint(x: $0.x, y: $0.y)) }, items = w.items.filter { a.contains(CGPoint(x: $0.x, y: $0.y)) }
                    picked = Set((ink + items).map(\.id))
                    log.append("loop \(picked.sorted())")
                    let single = ink.isEmpty && items.count <= 1
                    XCTAssertEqual(c.lasso.isPicking, !single, "seed \(seed): \(log)")
                    if single { picked = [] }
                case 2, 3, 4:
                    guard !picked.isEmpty, c.lasso.isPicking else { continue }
                    let mine = (w.ink + w.items).filter { picked.contains($0.id) }
                    let from = CGPoint(x: mine[0].x + 15, y: mine[0].y + 5), dx = Int.random(in: -200...200, using: &r), dy = Int.random(in: -200...200, using: &r)
                    let to = CGPoint(x: from.x + CGFloat(dx), y: from.y + CGFloat(dy)), stays = Int.random(in: 0..<5, using: &r) == 0
                    log.append("drag \(dx),\(dy)\(stays ? " cancelled" : "")")
                    drag([from, CGPoint(x: from.x + 6, y: from.y), to], end: stays ? .cancelled : .ended)
                    if stays { break }
                    let l = now, one = (l.ink + l.items).first { $0.id == mine[0].id }!, d = (one.x - mine[0].x, one.y - mine[0].y)
                    let size = c.pageSize, inside = mine.allSatisfy { $0.x + dx > 5 && $0.y + dy > 5 && Double($0.x + dx + 35) < size.width && Double($0.y + dy + 15) < size.height }
                    if inside { XCTAssertTrue(d == (dx, dy), "seed \(seed): moved by \(d): \(log)") }
                    if d != (0, 0) { then(shift(w, picked, d.0, d.1)) }
                case 5:
                    guard !picked.isEmpty, c.lasso.isPicking, Int.random(in: 0..<3, using: &r) == 0 else { continue }
                    log.append("delete")
                    c.lasso.deletePicked()
                    then(Look(ink: w.ink.filter { !picked.contains($0.id) }, items: w.items.filter { !picked.contains($0.id) }))
                    picked = []
                case 6:
                    let back = Bool.random(using: &r)
                    log.append(back ? "undo" : "redo")
                    if back { if at > 0 { app.undo(s); at -= 1 } } else if at + 1 < states.count { app.redo(s); at += 1 }
                    picked = []
                    c.lasso.clear()
                    c.items.select(nil)
                default:
                    let z = CGFloat.random(in: c.minimumZoomScale...4, using: &r)
                    log.append("zoom \(z)")
                    c.setZoomScale(z, animated: false)
                }
                await same(states[at], "seed \(seed): \(log)")
                if testRun?.failureCount ?? 0 > 0 { return }
            }
            await app.model.close(s.id)
        }
    }
    struct SystemLike: RandomNumberGenerator {
        var seed: UInt64
        mutating func next() -> UInt64 { seed &+= 0x9E3779B97F4A7C15; var z = seed; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
    }
}
