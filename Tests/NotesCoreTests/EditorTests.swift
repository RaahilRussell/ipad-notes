import Foundation
import Testing
@testable import NotesCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func document(pages n: Int = 2) -> (DocumentEditor, [PageID]) {
    let list = (0..<n).map { _ in Page() }
    var m = Manifest(title: "Test", date: t0)
    m.pages = list.map { PageRef(id: $0.id, revision: 1) }
    var e = DocumentEditor(m)
    list.forEach { e.loaded($0, ink: nil) }
    return (e, list.map(\.id))
}
private func note(_ s: String) -> Item { .sticky(StickyNote(frame: Rect(x: 0, y: 0, width: 10, height: 10), text: s)) }

@Suite struct EditorTests {
    @Test func oneUndoListForEverything() {
        var (e, p) = document()
        let ink = InkID()
        e.edit(p[0]) { $0.items.append(note("a")) }
        e.setInk(p[1], to: ink)
        e.trash(p[0], date: t0)
        #expect(e.order == [p[1]] && e.trashed == [p[0]])
        e.undo()
        #expect(e.order == p && e.trashed.isEmpty)
        let shown = e.undo()
        #expect(shown == p[1] && e.ink(p[1]) == nil && e.inksInUse == [ink])
        e.undo()
        #expect(e.page(p[0])!.items.isEmpty && !e.canUndo)
        e.redo(); e.redo(); e.redo()
        #expect(e.order == [p[1]] && e.ink(p[1]) == ink && !e.canRedo)
        #expect(e.page(p[0])!.items.count == 1)
    }

    @Test func typingIsOneStep() {
        var (e, p) = document()
        for i in 1...5 { e.edit(p[0], group: "box") { $0.items = [note(String(repeating: "x", count: i))] } }
        e.endGroup()
        e.edit(p[0], group: "box") { $0.items = [note("new")] }
        e.undo()
        guard case .sticky(let s)? = e.page(p[0])!.items.first else { Issue.record("missing"); return }
        #expect(s.text == "xxxxx")
        e.undo()
        #expect(e.page(p[0])!.items.isEmpty && !e.canUndo)
    }

    @Test func nothingChangedMeansNoStep() {
        var (e, p) = document()
        e.edit(p[0]) { _ in }
        e.move(p[0], to: 0)
        e.trash(PageID(), date: t0)
        #expect(!e.canUndo && !e.hasUnsaved)
        var (one, q) = document(pages: 1)
        one.trash(q[0], date: t0)
        #expect(one.order == q)
        #expect(one.isUntouched)
        one.setInk(q[0], to: InkID())
        #expect(!one.isUntouched)
    }

    @Test func aLongFlatWordIsNotALine() {
        for (w, h) in [(300.0, 20.0), (420, 24)] {
            let word = (0...200).map { i -> Point in let t = Double(i) / 200; return Point(50 + t * w, 100 + sin(t * 40) * h / 2) }
            #expect(Geometry.shape(from: word, width: 2, color: RGBA(hex: 0)) == nil)
        }
        let line = (0...100).map { Point(50 + Double($0) * 3, 100 + sin(Double($0) / 30) * 8) }
        #expect(Geometry.shape(from: line, width: 2, color: RGBA(hex: 0))?.kind == .line)
    }

    @Test func theEraserTouchesOnlyTheLineOfAShape() {
        let oval = Shape(kind: .oval, start: Point(0, 0), end: Point(200, 100), width: 2, color: RGBA(hex: 0))
        #expect(oval.isTouched(by: [Point(100, -30), Point(100, 30)], reach: 4))
        #expect(!oval.isTouched(by: [Point(80, 50), Point(120, 50)], reach: 4))
        #expect(!oval.isTouched(by: [Point(300, 50), Point(320, 50)], reach: 4))
        let line = Shape(kind: .line, start: Point(0, 0), end: Point(200, 0), width: 2, color: RGBA(hex: 0))
        // A fast eraser leaves points far apart, on both sides of the line.
        #expect(line.isTouched(by: [Point(100, -80), Point(103, 80)], reach: 4))
    }

    @Test func undoAfterASaveKeepsNewFileNumbers() throws {
        var (e, p) = document()
        e.move(p[0], to: 1)
        let taken1 = e.takeUnsaved()
        let pending = try #require(taken1)
        #expect(!e.hasUnsaved)
        var m = pending.manifest
        for i in m.pages.indices { m.pages[i].revision = 9; m.pages[i].ink = 9 }
        e.saved(m)
        e.undo()
        #expect(e.currentManifest.pages.map(\.id) == p && e.currentManifest.pages.allSatisfy { $0.revision == 9 && $0.ink == 9 })
        #expect(e.hasUnsaved)
    }

    @Test func aFailedSaveLosesNothing() throws {
        var (e, p) = document()
        e.edit(p[0]) { $0.items = [note("a")] }
        let taken2 = e.takeUnsaved()
        let first = try #require(taken2)
        e.setInk(p[1], to: InkID())
        e.saveFailed(first)
        let taken3 = e.takeUnsaved()
        let again = try #require(taken3)
        #expect(Set(again.pages.keys) == Set(p) && again.inkChanged == [p[1]])
    }

    /// Random edits, all undone, must give the start again. All redone, the end.
    @Test func randomEditsUndoExactly() {
        for seed in 0..<40 {
            var rng = SeededRandom(seed: UInt64(seed)), (e, _) = document(pages: 3)
            func state(_ e: DocumentEditor) -> [String] {
                e.order.map { "\($0) \(e.page($0)!.items.count) \(String(describing: e.ink($0))) \(e.bookmark($0) ?? "")" } + ["trash"] + e.trashed.map(\.description)
            }
            let start = state(e)
            for i in 0..<60 {
                let p = e.order.randomElement(using: &rng)!
                switch Int.random(in: 0..<8, using: &rng) {
                case 0, 1: e.edit(p, group: Bool.random(using: &rng) ? "g" : nil) { $0.items.append(note("\(i)")) }
                case 2: e.setInk(p, to: InkID())
                case 3: e.insert([Page()], at: Int.random(in: 0...e.order.count, using: &rng))
                case 4: e.move(p, to: Int.random(in: 0..<e.order.count, using: &rng))
                case 5: e.trash(p, date: t0)
                case 6: if let t = e.trashed.randomElement(using: &rng) { e.putBack(t) }
                default: e.setBookmark(p, "\(i)")
                }
            }
            let end = state(e)
            while e.canUndo { e.undo() }
            #expect(state(e) == start, "seed \(seed)")
            while e.canRedo { e.redo() }
            #expect(state(e) == end, "seed \(seed)")
        }
    }

    @Test func editSaveReopen() throws {
        let disk = MemoryDisk()
        var m = Manifest(title: "Trip", date: t0)
        let page = Page()
        m.pages = [PageRef(id: page.id)]
        var e = DocumentEditor(m)
        e.loaded(page, ink: nil)
        let store = DocumentStore(disk: disk, id: m.id), ink = InkID(), bytes = Data("strokes".utf8)
        e.setInk(page.id, to: ink)
        let extra = Page()
        e.insert([extra], at: 1)
        let taken4 = e.takeUnsaved()
        let p = try #require(taken4)
        let changed = Dictionary(uniqueKeysWithValues: p.pages.map { k, v in (k, PageContent(page: v, ink: p.ink[k]! == ink ? bytes : nil)) })
        e.saved(try store.save(p.manifest, changed: changed, inkChanged: p.inkChanged, now: t0))
        let back = try store.open().manifest
        #expect(back == e.currentManifest)
        #expect(store.load(back.pages[0]) == .ready(PageContent(page: page, ink: bytes)))
        #expect(store.load(back.pages[1]) == .ready(PageContent(page: extra)))
    }
}

@Suite struct ToolTests {
    @Test func barFitsEveryWidth() {
        for width in stride(from: 320.0, through: 1400, by: 1) {
            for (tools, hasHome) in [(Tool.finished, false), (Tool.allCases, false), (Tool.finished, true), (Tool.allCases, true)] {
                let b = BarLayout(width: width, tools: tools, hasHome: hasHome)
                #expect(b.left.contains(.home) == hasHome)
                #expect(width < 496 || !b.missing.contains(.pages))
                #expect(b.right.contains(.options), "the way to what is missing")
                #expect(b.neededWidth <= width, "\(width)")
                for t in [Tool.lasso, .writing, .eraser] { #expect(b.center.contains(.tool(t)), "\(width)") }
                let shown = b.center.compactMap { if case .tool(let t) = $0 { t } else { nil } }
                #expect(shown + b.hidden == tools)
                #expect(b.center.contains(.more) == !b.hidden.isEmpty)
            }
        }
        #expect(BarLayout(width: 1194, tools: Tool.allCases).hidden.isEmpty)
    }
    @Test func eraserGoesBack() {
        var t = ToolState()
        t.pick(.text)
        t.switchEraser()
        #expect(t.tool == .eraser)
        t.strokeEnded()
        #expect(t.tool == .eraser)
        t.returnsAfterErasing = true
        t.strokeEnded()
        #expect(t.tool == .text)
        t.kind = .highlighter
        #expect(t.tool == .writing && t.style.width == 20)
    }
    @Test func settingsSurviveSaving() throws {
        var t = ToolState()
        t.style.pickColor(2)
        t.kind = .pencil
        let back = try Coding.decode(ToolState.self, Coding.encode(t))
        #expect(back == t)
    }
    @Test func colorsStopAtTwelve() {
        var s = WritingStyle(colors: [1], widths: [1])
        for i in 2...12 { let ok = s.add(RGBA(hex: UInt32(i))); #expect(ok) }
        var ok = s.add(RGBA(hex: 99))
        #expect(!ok && s.colors.count == 12)
        ok = s.add(RGBA(hex: 3))
        #expect(ok && s.color == RGBA(hex: 3))
        s.removeColor(0)
        #expect(s.color == RGBA(hex: 3))
        while s.colors.count > 1 { s.removeColor(0) }
        s.removeColor(0)
        #expect(s.colors.count == 1)
    }
}

@Suite struct GeometryTests {
    private let ink = RGBA(hex: 0)
    private func loop(_ n: Int = 60, wobble: Double = 0, _ f: (Double) -> Point) -> [Point] {
        var rng = SeededRandom(seed: 3)
        return (0...n).map { i in
            let p = f(Double(i) / Double(n))
            return Point(p.x + .random(in: -wobble...wobble, using: &rng), p.y + .random(in: -wobble...wobble, using: &rng))
        }
    }
    private func along(_ corners: [Point], _ t: Double) -> Point {
        let k = min(Int(t * Double(corners.count - 1)), corners.count - 2), u = t * Double(corners.count - 1) - Double(k)
        return Point(corners[k].x + (corners[k + 1].x - corners[k].x) * u, corners[k].y + (corners[k + 1].y - corners[k].y) * u)
    }
    @Test func roughShapesBecomeClean() {
        let round = loop(wobble: 3) { Point(200 + 80 * cos($0 * 2 * .pi), 200 + 60 * sin($0 * 2 * .pi)) }
        #expect(Geometry.shape(from: round, width: 2, color: ink)?.kind == .oval)
        let box = [Point(10, 10), Point(210, 12), Point(208, 130), Point(12, 128), Point(10, 10)]
        #expect(Geometry.shape(from: loop(wobble: 3) { along(box, $0) }, width: 2, color: ink)?.kind == .rectangle)
        let roof = [Point(100, 0), Point(200, 160), Point(0, 160), Point(100, 0)]
        #expect(Geometry.shape(from: loop(wobble: 2) { along(roof, $0) }, width: 2, color: ink)?.kind == .triangle)
        #expect(Geometry.shape(from: loop(wobble: 2) { Point(300 * $0, 40 * $0) }, width: 2, color: ink)?.kind == .line)
        #expect(Geometry.shape(from: loop { Point(200 * $0, 60 * sin($0 * 9)) }, width: 2, color: ink) == nil)
        #expect(Geometry.shape(from: [Point(1, 1)], width: 2, color: ink) == nil)
        #expect(Geometry.shape(from: [], width: 2, color: ink) == nil)
    }
    @Test func scratchingOutIsNotWriting() {
        #expect(Geometry.isScribble(loop(80) { t in Point(100 + 50 * sin(t * 30), 100 + 10 * t) }))
        #expect(!Geometry.isScribble(loop(80) { t in Point(200 * t, 20 * sin(t * 40)) }))                       // a wavy line
        #expect(!Geometry.isScribble(loop { Point(80 * cos($0 * 6.28), 60 * sin($0 * 6.28)) }))                 // a circle
        #expect(!Geometry.isScribble(loop(80) { t in Point(120 * t + 12 * cos(t * 38), 14 * sin(t * 38)) }))    // joined "eeee"
        #expect(!Geometry.isScribble([]))
    }
    @Test func tappingAndLasso() {
        var p = Page()
        let a = TextBox(frame: Rect(x: 10, y: 10, width: 100, height: 30), text: "a"), b = TextBox(frame: Rect(x: 50, y: 10, width: 100, height: 30), text: "b")
        p.items = [.text(a), .text(b), .shape(Shape(kind: .line, start: Point(0, 300), end: Point(300, 0), width: 2, color: ink))]
        #expect(p.item(at: Point(60, 20))?.id == b.id && p.item(at: Point(15, 20))?.id == a.id)
        #expect(p.item(at: Point(20, 60)) == nil && p.item(at: Point(150, 152)) != nil)
        #expect(p.items(in: [Point(0, 0), Point(80, 0), Point(80, 60), Point(0, 60)]) == [a.id])
    }
    @Test func mathReadsInPageOrder() {
        var p = Page()
        func line(_ s: String, _ x: Double, _ y: Double) -> MathLine { MathLine(frame: Rect(x: x, y: y, width: 80, height: 30), source: s) }
        let use = line("a + b =", 10, 100), b = line("b = 3", 200, 8), a = line("a = b × 2", 300, 12)
        p.items = [.math(use), .math(a), .math(b)]
        #expect(p.mathLines.map(\.id) == [b.id, a.id, use.id])
        guard case .answer(let q, _)? = p.solved()[use.id] else { Issue.record("no answer"); return }
        #expect(q.text() == "9")
    }
    @Test func paperStaysOnThePage() {
        for style in PaperStyle.allCases {
            for spacing in [0, 5, 8, 30, 1000.0] {
                let g = PaperPattern(Paper(style: style, spacing: spacing), size: .a5)
                #expect(g.lines.allSatisfy { $0.to.y <= PageSize.a5.height && $0.to.x <= PageSize.a5.width })
                #expect((g.lines.isEmpty && g.dots.isEmpty) == (style == .blank) || spacing > 30)
            }
        }
    }

    /// Settings from a version that did not know one of them.
    @Test func olderSettingsAreKept() throws {
        var t = ToolState()
        t.eraserWidth = 33
        t.fingerDraws = true
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(t)) as? [String: Any])
        old["answersInk"] = nil
        let read = try #require(ToolState(saved: JSONSerialization.data(withJSONObject: old)))
        #expect(read == t)
        #expect(ToolState(saved: Data("no".utf8)) == nil)
    }
}
