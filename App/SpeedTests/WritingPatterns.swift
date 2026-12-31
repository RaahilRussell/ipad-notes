import NotesCore
import PencilKit
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import XCTest
@testable import Notes

/// Generated tests for PLAN-writing.md (names such as W18 and X3 are from there), in the real screens with made-up strokes.
/// The canvas and its gestures are asked first whether a touch would get through. Expected results come from the plan,
/// through the simple model below. What PencilKit itself does with a touch is played here, so only a Pencil proves that part.
@MainActor final class WritingPatterns: XCTestCase {
    private var window: UIWindow?, app: AppState!, library = "", began = Date()

    override func setUp() async throws {
        library = UUID().uuidString
        app = await makeApp()
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        window = UIWindow(windowScene: scene)
        window!.rootViewController = UIHostingController(rootView: RootView().environment(app))
        window!.makeKeyAndVisible()
        began = Date()
    }
    override func tearDown() async throws {
        print("PATTERN | \(name) took \(String(format: "%.1f", Date().timeIntervalSince(began))) s")
        window?.isHidden = true
        window = nil
    }
    private func makeApp() async -> AppState {
        setenv("NOTES_TEST_LIBRARY", library, 1)
        let a = AppState()
        a.model.indexDelay = 1000
        await a.start()
        return a
    }
    static func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    static func until(_ ms: Int = 1000, _ what: @escaping @MainActor () -> Bool) async -> Bool {
        for _ in 0..<(ms / 5) { if what() { return true }; await pause(5) }
        return what()
    }

    // MARK: Actions

    struct Act: CustomStringConvertible {
        enum Kind: String {
            case kind, penType, width, color, doubleTap, lasso, wholeEraser, preciseEraser, filter, fingers, zoom
            case draw, scribble, erase, moveInk, copyInk, deleteInk, shape, text, math
            case undo, redo, swipeBack, swipeOn, addPage, trashPage
        }
        var kind: Kind, a = 0, b = 0
        init(_ kind: Kind, _ a: Int = 0, _ b: Int = 0) { self.kind = kind; self.a = a; self.b = b }
        var description: String { "\(kind.rawValue)(\(a),\(b))" }
    }
    private static let usual: [Act.Kind] = [.kind, .kind, .penType, .width, .color, .doubleTap, .lasso, .wholeEraser, .preciseEraser, .fingers, .zoom, .draw, .draw, .draw, .draw, .draw, .draw, .scribble, .scribble, .erase, .erase, .erase,
                                            .moveInk, .copyInk, .deleteInk, .text, .math, .undo, .undo, .undo, .redo, .redo, .swipeBack, .swipeOn, .addPage, .trashPage]
    /// Few cells, so that erasers, scribbles and the lasso often meet ink.
    private static func acts(_ kinds: [Act.Kind], _ n: ClosedRange<Int>, _ r: inout Dice) -> [Act] {
        (0..<Int.random(in: n, using: &r)).map { _ in Act(kinds.randomElement(using: &r)!, [0, 1, 2, 9, 20, 47].randomElement(using: &r)!, Int.random(in: 0..<100, using: &r)) }
    }
    /// The same numbers every run.
    struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
    private func forEverySeed(_ name: String, count: Int = 40, make: (inout Dice) -> [Act], run: ([Act]) async -> String?) async {
        var failed: [Int] = [], first: [Act] = [], why = ""
        for seed in 0..<count {
            var r = Dice(state: UInt64(seed))
            let list = make(&r)
            if let w = await run(list) { if failed.isEmpty { first = list; why = w }; failed.append(seed) }
        }
        guard let seed = failed.first else { return }
        // Drops steps while it still fails. Each try takes a while, so not for long.
        var size = max(1, first.count / 2), runs = 0
        while runs < 25 {
            var i = 0, cut = false
            while i < first.count, runs < 25 {
                var shorter = first
                shorter.removeSubrange(i..<min(i + size, first.count))
                runs += 1
                if let w = await run(shorter) { first = shorter; why = w; cut = true } else { i += size }
            }
            if size == 1, !cut { break }
            size = max(1, size / 2)
        }
        let text = "\(name): \(failed.count) of \(count) sequences fail (seeds \(failed.prefix(8))). Seed \(seed), shortest steps: \(first.map(\.description).joined(separator: " > ")). \(why)"
        print("PATTERN | " + text)
        XCTFail(text)
    }

    // MARK: What is on a page

    /// One stroke, as a person sees it.
    struct Mark: CustomStringConvertible {
        var number: Int, type: PKInkingTool.InkType, color: RGBA, width: Double, box: CGRect
        init(_ s: PKStroke) {
            number = Int(s.path.creationDate.timeIntervalSince1970.rounded())
            type = s.ink.inkType
            color = RGBA(Color(uiColor: s.ink.color))
            width = Double(s.path.first?.size.width ?? 0)
            let p = s.path.map { $0.location.applying(s.transform) }, x = p.map(\.x), y = p.map(\.y)
            box = CGRect(x: x.min() ?? 0, y: y.min() ?? 0, width: (x.max() ?? 0) - (x.min() ?? 0), height: (y.max() ?? 0) - (y.min() ?? 0))
        }
        /// Half a point of drift is allowed after a save; anything else must be equal.
        func same(_ o: Mark) -> Bool {
            number == o.number && type == o.type && near(color, o.color) && abs(width - o.width) < 0.1
                && abs(box.minX - o.box.minX) <= 0.5 && abs(box.minY - o.box.minY) <= 0.5 && abs(box.maxX - o.box.maxX) <= 0.5 && abs(box.maxY - o.box.maxY) <= 0.5
        }
        var cell: Int { min(7, max(0, Int(box.midY / 120))) * 6 + min(5, max(0, Int(box.midX / 120))) }
        var description: String { "#\(number) \(type.rawValue.split(separator: ".").last ?? "") at \(Int(box.minX)),\(Int(box.minY))" }
    }
    nonisolated static func near(_ a: RGBA, _ b: RGBA) -> Bool { abs(a.red - b.red) < 0.01 && abs(a.green - b.green) < 0.01 && abs(a.blue - b.blue) < 0.01 }
    struct Thing: Equatable { var words: String, box: [Int] = [] }
    static func thing(_ i: Item) -> Thing {
        switch i {
        case .text(let t): Thing(words: "text \(t.text)")
        case .math(let m): Thing(words: "math \(m.source)")
        case .shape(let s): Thing(words: "\(s.kind)", box: [s.frame.x, s.frame.y, s.frame.maxX, s.frame.maxY].map { Int($0.rounded()) })
        default: Thing(words: "?")
        }
    }
    struct Sheet { var ink: [PKStroke] = [], things: [Thing] = [] }
    struct Doc { var order: [PageID], sheets: [PageID: Sheet] }

    /// The app on screen, and the simple model it must agree with.
    @MainActor final class Desk {
        let app: AppState, s: Session, c: PageCanvas
        var states: [Doc], at = 0, number = 0, boxes = 0
        // The person's idea of the tools.
        var tool = Tool.writing, kind = WritingKind.pen, type = PenType.ball, back = Tool.writing, whole = false, erases = Set(WritingKind.allCases)
        var color: [WritingKind: Int] = [.pen: 0, .pencil: 0, .highlighter: 0], width: [WritingKind: Int] = [.pen: 1, .pencil: 1, .highlighter: 1]
        var now: Doc { states[at] }

        init?(_ app: AppState) async {
            self.app = app
            app.isReading = false
            app.tools = ToolState()
            app.tools.fingerDraws = true
            let old = app.canvas.canvas
            for id in app.model.tabs { await app.model.close(id) }
            guard let s = await app.model.create(title: "Pattern") else { return nil }
            self.s = s
            states = [Doc(order: [s.current], sheets: [s.current: Sheet()])]
            guard await until(3000, { app.canvas.canvas != nil && app.canvas.canvas !== old && app.canvas.canvas!.isDrawingEnabled }) else { return nil }
            c = app.canvas.canvas!
        }
        var hand: NSObject { c.delegate as! NSObject }
        var pen: PKInkingTool { c.tool as! PKInkingTool }

        func then(_ d: Doc) {
            states.removeSubrange((at + 1)...)
            states.append(d)
            if states.count > 101 { states.removeFirst() }
            at = states.count - 1
        }
        /// The page on screen now has this ink, as one new step.
        func then(ink: [PKStroke], on p: PageID? = nil) { var d = now; d.sheets[p ?? s.current]!.ink = ink; then(d) }
        func choose(_ t: Tool) { if t == .eraser, tool != .eraser { back = tool }; tool = t }

        // MARK: Making strokes

        /// Cells of 120 points. A stroke stays inside its own, so it is clear what an eraser touches.
        static func stroke(_ number: Int, cell: Int, look: Int, with t: PKInkingTool) -> PKStroke {
            let x = Double(cell % 6) * 120 + 20, y = Double(cell / 6 % 8) * 120 + 40
            let p: [CGPoint] = switch look % 5 {
            case 0: [CGPoint(x: x + 40, y: y + 20), CGPoint(x: x + 40.5, y: y + 20.5)]
            case 1: (0..<12).map { CGPoint(x: x + Double($0) * 7, y: y + 20) }
            case 2: (0..<16).map { CGPoint(x: x + Double($0) * 5, y: y + 20 + sin(Double($0) / 2.5) * 18) }
            case 3: (0..<12).map { CGPoint(x: x + 40 + Double($0 % 2), y: y + Double($0) * 3.5) }
            default: (0..<300).map { CGPoint(x: x + Double($0) * 0.26, y: y + 20 + cos(Double($0) / 40) * 15) }
            }
            return make(number, p, t)
        }
        static func zigzag(_ number: Int, cell: Int, with t: PKInkingTool) -> PKStroke {
            let x = Double(cell % 6) * 120 + 6, y = Double(cell / 6 % 8) * 120 + 18
            var p: [CGPoint] = []
            for i in 0...10 { for k in 0..<10 {
                let across = Double(i % 2 == 0 ? k : 9 - k) * 12
                p.append(CGPoint(x: x + across, y: y + Double(i) * 8.4))
            } }
            return make(number, p, t)
        }
        static func make(_ number: Int, _ p: [CGPoint], _ t: PKInkingTool) -> PKStroke {
            PKStroke(ink: t.ink, path: PKStrokePath(controlPoints: p.enumerated().map { i, q in
                PKStrokePoint(location: q, timeOffset: Double(i) / 120, size: CGSize(width: t.width, height: t.width), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }, creationDate: Date(timeIntervalSince1970: Double(number))))
        }
        /// What a precise eraser leaves of a stroke crossed in the middle.
        static func cut(_ s: PKStroke) -> [PKStroke] {
            let p = Array(s.path), n = p.count / 3
            guard n >= 2 else { return [] }
            return [Array(p.prefix(n)), Array(p.suffix(n))].map { PKStroke(ink: s.ink, path: PKStrokePath(controlPoints: $0, creationDate: s.path.creationDate), transform: s.transform) }
        }
        func down() { c.delegate?.canvasViewDidBeginUsingTool?(c) }
        func up() { c.delegate?.canvasViewDidEndUsingTool?(c) }
        /// PencilKit ends a stroke, an erase or a lasso action. Nil means it changed nothing.
        func hands(_ strokes: [PKStroke]?) {
            down()
            if let strokes { c.drawing = PKDrawing(strokes: strokes) }
            up()
        }
        /// A touch the app listens for, only if the app would let it begin.
        func touch<G: UIGestureRecognizer>(_ type: G.Type, _ action: String, where fits: (G) -> Bool) {
            guard let g = c.gestureRecognizers?.compactMap({ $0 as? G }).first(where: { $0.delegate === c.delegate && $0.isEnabled && fits($0) }), g.delegate?.gestureRecognizerShouldBegin?(g) ?? true else { return }
            hand.perform(NSSelectorFromString(action), with: g)
        }
        func tapUndo() { touch(UITapGestureRecognizer.self, "manyTapped:") { $0.numberOfTouchesRequired == 2 } }
        func tapRedo() { touch(UITapGestureRecognizer.self, "manyTapped:") { $0.numberOfTouchesRequired == 3 } }
        func swipe(_ d: UISwipeGestureRecognizer.Direction) { touch(UISwipeGestureRecognizer.self, "swiped:") { $0.direction == d && $0.numberOfTouchesRequired == 2 } }
        func tap(_ p: CGPoint) { let g = Tap(); g.place = p; hand.perform(NSSelectorFromString("tapped:"), with: g) }
        final class Tap: UITapGestureRecognizer {
            var place = CGPoint.zero
            override func location(in v: UIView?) -> CGPoint { let z = (v as? PageCanvas)?.zoomScale ?? 1; return CGPoint(x: place.x * z, y: place.y * z) }
        }
        final class Hold: UILongPressGestureRecognizer {
            var place = CGPoint.zero, now = UIGestureRecognizer.State.began
            override var state: UIGestureRecognizer.State { get { now } set { now = newValue } }
            override func location(in v: UIView?) -> CGPoint { let z = (v as? PageCanvas)?.zoomScale ?? 1; return CGPoint(x: place.x * z, y: place.y * z) }
        }
        /// Draws along some points and holds still at the end. Returns the page's new shape, or nil if the stroke is still going.
        func drawAndHold(_ p: [CGPoint]) async -> PageShape? {
            let g = Hold(), before = s.editor.page(s.current)?.items.count ?? 0
            down()
            for (i, q) in p.enumerated() { g.place = q; g.now = i == 0 ? .began : .changed; hand.perform(NSSelectorFromString("watched:"), with: g) }
            _ = await until(900) { [s] in s.editor.page(s.current)?.items.count != before }
            g.now = .ended
            hand.perform(NSSelectorFromString("watched:"), with: g)
            guard let items = s.editor.page(s.current)?.items, items.count > before, case .shape(let made)? = items.last else { return nil }
            up()
            return made
        }
        func type(_ words: String) -> Bool {
            tap(CGPoint(x: 40, y: 30 + Double(boxes % 22) * 44))
            boxes += 1
            guard c.items.isEditing, let v = c.items.subviews.compactMap({ $0 as? UITextView }).last else { return false }
            v.insertText(words)
            c.items.finishEditing()
            return true
        }

        // MARK: One step

        func act(_ x: Act) async -> String? {
            var d = now
            let p = s.current
            guard var sheet = d.sheets[p] else { return "The page shown is not in the document" }
            let inCell = sheet.ink.indices.filter { Mark(sheet.ink[$0]).cell == x.a }
            func done() { d.sheets[p] = sheet; then(d) }
            switch x.kind {
            // Choosing. Nothing here may change the document.
            case .kind: kind = WritingKind.allCases[x.a % 3]; choose(.writing); app.tools.kind = kind
            case .penType: type = PenType.allCases[x.b % 5]; app.tools.penType = type
            case .width: width[kind] = x.b % 3; app.tools.style.pickWidth(x.b % 3)
            case .color: let i = x.b % app.tools.style.colors.count; color[kind] = i; app.tools.style.pickColor(i)
            case .doubleTap: app.tools.switchEraser(); if tool == .eraser { tool = back } else { choose(.eraser) }
            case .lasso: choose(.lasso); app.tools.pick(.lasso)
            case .wholeEraser, .preciseEraser: whole = x.kind == .wholeEraser; choose(.eraser); app.tools.pick(.eraser); app.tools.eraser = whole ? .stroke : .precise
            case .filter: await allow(Set(WritingKind.allCases.enumerated().filter { (x.b % 7 + 1) >> $0.offset & 1 == 1 }.map(\.element)))
            case .fingers: app.tools.fingerDraws.toggle()
            case .zoom: c.setRelativeZoom([0.1, 1, 2.37, 4, 9][x.b % 5])

            case .draw, .scribble:
                guard tool == .writing else { return nil }
                guard c.isDrawingEnabled, let t = c.tool as? PKInkingTool else { return "The pen does not write" }
                number += 1
                // Rubbing with the highlighter is left out: the plan does not say if it erases.
                let rubs = x.kind == .scribble && kind != .highlighter
                let made = rubs ? Self.zigzag(number, cell: x.a, with: t) : Self.stroke(number, cell: x.a, look: x.b, with: t)
                hands(sheet.ink + [made])
                if rubs, !inCell.isEmpty { inCell.reversed().forEach { sheet.ink.remove(at: $0) } } else { sheet.ink.append(made) }
                done()
            case .erase:
                guard tool == .eraser else { return nil }
                guard c.isDrawingEnabled, let t = c.tool as? PKEraserTool, (t.eraserType == .vector) == whole else { return "The eraser is not the one chosen" }
                func after(_ allowed: (PKStroke) -> Bool) -> [PKStroke] { sheet.ink.enumerated().flatMap { i, s in !inCell.contains(i) || !allowed(s) ? [s] : whole ? [] : Self.cut(s) } }
                let nothing = !inCell.contains { erases.contains(Self.kind(of: sheet.ink[$0])) }
                hands(inCell.isEmpty ? nil : after { _ in true })
                sheet.ink = after { erases.contains(Self.kind(of: $0)) }
                if !nothing { done() }
                await pause(20)
            case .moveInk, .copyInk, .deleteInk:
                guard tool == .lasso, !inCell.isEmpty else { return nil }
                guard c.lassoGesture.isEnabled else { return "The lasso is not chosen" }
                // By whole cells, and never off the page.
                let to = x.b % 48, by = CGAffineTransform(translationX: Double(to % 6 - x.a % 6) * 120, y: Double(to / 6 - x.a / 6) * 120)
                if x.kind == .moveInk, to == x.a { return nil }
                for i in inCell where x.kind != .deleteInk {
                    let old = sheet.ink[i], moved = old.transform.concatenating(by)
                    if x.kind == .moveInk { sheet.ink[i].transform = moved; continue }
                    number += 1
                    sheet.ink.append(PKStroke(ink: old.ink, path: PKStrokePath(controlPoints: Array(old.path), creationDate: Date(timeIntervalSince1970: Double(number))), transform: moved))
                }
                if x.kind == .deleteInk { inCell.reversed().forEach { sheet.ink.remove(at: $0) } }
                hands(sheet.ink)
                done()
            case .shape:
                guard tool == .writing else { return nil }
                let r = CGRect(x: 440 + Double(x.a), y: 80 + Double(x.b) * 6, width: 150, height: 110)
                guard let made = await drawAndHold((0...48).map { let a = Double($0) / 48 * 2 * .pi; return CGPoint(x: r.midX + cos(a) * r.width / 2, y: r.midY + sin(a) * r.height / 2) }) else { up(); return "W31: a held circle did not become a shape" }
                let s = app.tools.style
                if made.kind != .oval || abs(made.frame.x - r.minX) > 15 || abs(made.frame.maxX - r.maxX) > 15 || abs(made.frame.y - r.minY) > 11 || abs(made.frame.maxY - r.maxY) > 11 { return "W31: the circle became \(made.kind) at \(made.frame)" }
                if made.width != s.widths[width[kind]!] || !near(made.color, s.colors[color[kind]!]) { return "W31: the circle is not in the tool's color and width" }
                sheet.things.append(thing(.shape(made)))
                done()
            case .text, .math:
                let math = x.kind == .math, words = math ? ["2+3=", "1/0=", "x = 5"][x.b % 3] : ["a", "hé 🖊️", "two words"][x.b % 3]
                choose(math ? .math : .text)
                app.tools.pick(math ? .math : .text)
                await pause(40)
                if let w = await agree() { return w }
                guard type(words) else { return "No box to type in" }
                sheet.things.append(Thing(words: "\(math ? "math" : "text") \(words)"))
                done()
            // One at a time: the page may change with each.
            case .undo: for _ in 0...(x.b % 4) { tapUndo(); at = max(0, at - 1); if let w = await agree() { return w } }
            case .redo: for _ in 0...(x.b % 4) { tapRedo(); at = min(states.count - 1, at + 1); if let w = await agree() { return w } }
            case .swipeBack, .swipeOn:
                // Past the last page has a test of its own.
                guard let to = s.neighbor(x.kind == .swipeOn ? 1 : -1) else { return nil }
                c.setRelativeZoom(1)
                swipe(x.kind == .swipeOn ? .left : .right)
                if !(await until { self.s.current == to }) { return "The swipe did not turn the page" }
                await pause(20)
            case .addPage:
                guard d.order.count < 4 else { return nil }
                let place = x.a % (d.order.count + 1)
                app.addPage(to: s, at: place)
                let new = s.editor.order[place]
                if d.order.contains(new) { return "No page was added" }
                d.order.insert(new, at: place)
                d.sheets[new] = Sheet()
                then(d)
                if !(await until { self.s.current == new }) { return "The new page is not shown" }
                await pause(20)
            case .trashPage:
                guard d.order.count > 1 else { return nil }
                let q = d.order.remove(at: x.a % d.order.count)
                c.finishEditing()
                s.change { $0.trash(q, date: Date()) }
                then(d)
                await pause(20)
            }
            return await agree()
        }
        func allow(_ kinds: Set<WritingKind>) async { erases = kinds; app.tools.erases = kinds; await pause(40) }
        static func kind(of s: PKStroke) -> WritingKind { s.ink.inkType == .pencil ? .pencil : s.ink.inkType == .marker ? .highlighter : .pen }

        // MARK: Comparing

        /// Gives the screen up to a second to show what it should.
        func agree() async -> String? {
            _ = await until { self.wrong() == nil }
            return wrong()
        }
        private func wrong() -> String? {
            let d = now, e = s.editor
            if e.order != d.order { return "X3: \(e.order.count) pages in some order, should be \(d.order.count)" }
            for p in d.order where e.page(p) != nil { if let w = differs(s, p, d.sheets[p]!) { return "X3 X6, page \(d.order.firstIndex(of: p)! + 1): \(w)" } }
            guard let sheet = d.sheets[s.current] else { return "The page shown is not in the document" }
            if let w = marks(c.drawing.strokes, sheet.ink) { return "On screen: \(w)" }
            if e.canUndo != (at > 0) { return "X3: undo is \(e.canUndo ? "" : "not ")possible, and should not be so" }
            if e.canRedo != (at < states.count - 1) { return "X3: redo is \(e.canRedo ? "" : "not ")possible, and should not be so" }
            return wrongTool()
        }
        private func wrongTool() -> String? {
            let t = app.tools, draws = tool == .writing || tool == .eraser
            if t.tool != tool { return "X7: the tool is \(t.tool), should be \(tool)" }
            if c.isDrawingEnabled != (draws && !app.isReading) { return app.isReading ? "X8: the page takes ink in Read Only" : "The page does \(draws ? "not " : "")take ink with \(tool)" }
            if c.lassoGesture.isEnabled != (tool == .lasso && !app.isReading) { return "X7: the lasso is \(c.lassoGesture.isEnabled ? "on" : "off") with \(tool)" }
            if tool == .eraser {
                guard let e = c.tool as? PKEraserTool else { return "X7: the canvas has no eraser" }
                if (e.eraserType == .vector) != whole { return "X7: the canvas has another eraser" }
            }
            guard tool == .writing else { return nil }
            guard let k = c.tool as? PKInkingTool else { return "X7: the canvas has no pen" }
            let pens: [PenType: PKInkingTool.InkType] = [.ball: .pen, .fountain: .fountainPen, .brush: .watercolor, .crayon: .crayon, .monoline: .monoline]
            let type: PKInkingTool.InkType = kind == .pencil ? .pencil : kind == .highlighter ? .marker : pens[self.type]!
            let s = ToolState.defaultStyles[kind]!, r = type.validWidthRange
            if k.inkType != type { return "X7: the pen is \(k.inkType.rawValue), should be \(type.rawValue)" }
            if !near(RGBA(Color(uiColor: k.color)), s.colors[color[kind]!]) { return "X7: the \(kind) forgot its color" }
            // Whether three widths stay three has a test of its own.
            // The brush and crayon start at 10, wider than all three usual widths, so theirs are scaled to start there.
            let times = r.lowerBound > s.widths[1] ? r.lowerBound / s.widths[0] : 1, want = min(max(s.widths[width[kind]!] * times, r.lowerBound), r.upperBound)
            if abs(k.width - want) > 0.05 { return "X7: the \(kind) forgot its width: \(k.width), not \(want)" }
            return nil
        }
    }
    static func differs(_ s: Session, _ p: PageID, _ want: Sheet) -> String? {
        if let w = marks(s.drawing(p)?.strokes ?? [], want.ink) { return w }
        let things = (s.editor.page(p)?.items ?? []).map(thing)
        return things == want.things ? nil : "items are \(things.map(\.words)), should be \(want.things.map(\.words))"
    }
    static func marks(_ a: [PKStroke], _ b: [PKStroke]) -> String? {
        let x = a.map(Mark.init), y = b.map(Mark.init)
        return x.count == y.count && zip(x, y).allSatisfy({ $0.same($1) }) ? nil : "ink is \(x), should be \(y)"
    }

    /// X1, X2, X3, X5, X6 and X7 on one sequence.
    private func run(_ acts: [Act]) async -> String? {
        guard let d = await Desk(app) else { return "The page did not open" }
        for (i, x) in acts.enumerated() { if let w = await d.act(x) { return "After step \(i + 1), \(x): \(w)" } }
        let end = d.at
        while d.at > 0 { d.tapUndo(); d.at -= 1; if let w = await d.agree() { return "X1 on the way back, at \(d.at): \(w)" } }
        if end > 0 { d.tapRedo(); d.tapUndo(); if let w = await d.agree() { return "X2: \(w)" } }
        while d.at < end { d.tapRedo(); d.at += 1; if let w = await d.agree() { return "X1 on the way forward, at \(d.at): \(w)" } }
        // By itself for some, at once for others.
        if acts.count % 4 != 0 { _ = await d.s.save() }
        guard await Self.until(1500, { d.s.saveState == .saved }) else { return "X5: not saved after 1.5 seconds" }
        return await reopened(d.s.id, d.now)
    }
    /// Reads a document as after a force-quit.
    private func reopened(_ id: DocumentID, _ want: Doc) async -> String? {
        let again = await makeApp()
        guard let s = await again.model.open(id) else { return "X5: it could not be opened again" }
        if s.editor.order != want.order { return "X5: the pages differ" }
        for p in want.order { await s.show(p); if let w = Self.differs(s, p, want.sheets[p]!) { return "X5: \(w)" } }
        return nil
    }
    private func desk() async -> Desk? {
        let d = await Desk(app)
        if d == nil { XCTFail("The page did not open") }
        return d
    }
    /// Steps that must all go as planned.
    private func go(_ d: Desk, _ why: String, _ list: Act...) async { for x in list { if let w = await d.act(x) { XCTFail("\(why), \(x): \(w)") } } }

    // MARK: Any sequence

    func testAnySequence() async { await forEverySeed("X1 X2 X3 X5 X6 X7", make: { Self.acts(Self.usual, 1...16, &$0) }, run: run) }
    func testAnySequenceWithHeldShapes() async { await forEverySeed("The same with shapes", count: 8, make: { Self.acts([.kind, .color, .width, .draw, .draw, .shape, .undo, .redo], 2...6, &$0) }, run: run) }
    /// W18, W19, W21: the same, with the eraser limited to some kinds, over one pen, one pencil and one highlighter stroke.
    func testAnySequenceWithEraserFilters() async {
        await forEverySeed("X3 with eraser filters", make: { r in
            [Act(.draw, 0, 1), Act(.kind, 1), Act(.draw, 0, 1), Act(.kind, 2), Act(.draw, 0, 1), Act(.wholeEraser)]
                + Self.acts([.filter, .filter, .erase, .erase, .erase, .wholeEraser, .preciseEraser, .undo, .redo, .draw, .kind], 1...8, &r).map { $0.kind == .erase || $0.kind == .draw ? Act($0.kind, 0, $0.b) : $0 }
        }, run: run)
    }

    /// W18: each of 8 choices of what may be erased, with both erasers, over a pen, a pencil and a highlighter stroke and a text box.
    func testEveryEraserFilter() async {
        for whole in [true, false] { for n in 0..<8 {
            guard let d = await desk() else { return }
            await go(d, "W18", Act(.draw, 6, 1), Act(.kind, 1), Act(.draw, 6, 1), Act(.kind, 2), Act(.draw, 6, 1), Act(.text, 0, 2), Act(whole ? .wholeEraser : .preciseEraser))
            await d.allow(Set(WritingKind.allCases.enumerated().filter { n >> $0.offset & 1 == 1 }.map(\.element)))
            await go(d, "W18 \(whole ? "whole stroke" : "precise"), erases \(d.erases.map(\.rawValue).sorted())", Act(.erase, 6), Act(.undo))
        } }
    }
    /// W21: touching only what may not be erased costs nothing, so redo still works.
    func testErasingNothingKeepsRedo() async {
        guard let d = await desk() else { return }
        await go(d, "W21", Act(.draw, 0, 1), Act(.draw, 1, 1), Act(.undo), Act(.wholeEraser), Act(.erase, 9))
        await d.allow([.pencil])
        await go(d, "W21, only pencil may be erased, over a pen stroke", Act(.erase, 0), Act(.redo))
    }

    // MARK: Tools

    /// W02, W05 and "three widths, up to 12 colors each": every tool with every color and width.
    func testEveryToolColorAndWidth() async {
        guard let d = await desk() else { return }
        var pens: [(name: String, kind: WritingKind, type: PenType)] = PenType.allCases.map { ($0.rawValue, .pen, $0) }
        pens += [("pencil", .pencil, .ball), ("highlighter", .highlighter, .ball)]
        var types: Set<String> = []
        for p in pens {
            var t = ToolState()
            t.penType = p.type
            t.kind = p.kind
            for i in 0..<12 where t.style.colors.count < 12 { _ = t.style.add(RGBA(hex: UInt32(0x102030 + i * 0x0A0B0C))) }
            XCTAssertEqual(t.style.colors.count, 12)
            XCTAssertFalse(t.style.add(RGBA(hex: 0x123456)), "W06: a 13th color")
            var widths: [Double] = []
            for w in 0..<3 {
                t.style.pickWidth(w)
                for c in 0..<12 {
                    t.style.pickColor(c)
                    guard let k = t.pencilKitTool as? PKInkingTool else { XCTFail("no pen"); continue }
                    XCTAssertTrue(Self.near(RGBA(Color(uiColor: k.color)), t.style.colors[c]), "\(p.name) color \(c + 1)")
                    if c == 0 { widths.append(k.width); types.insert(k.inkType.rawValue) }
                }
                app.tools = t
                let want = t.pencilKitTool as? PKInkingTool
                let ok = await Self.until { (d.c.tool as? PKInkingTool) == want }
                XCTAssertTrue(ok, "The canvas does not use \(p.name), width \(w + 1)")
            }
            XCTAssertTrue(widths[0] < widths[1] && widths[1] < widths[2], "Three widths: thin, medium and thick \(p.name) are \(widths)")
        }
        XCTAssertEqual(types.count, 7, "W05: every pen is its own kind of ink")
    }

    /// W10: the eraser is chosen while a stroke is being drawn. The stroke stays what it was.
    func testChoosingTheEraserMidStroke() async {
        for (i, kind) in WritingKind.allCases.enumerated() { for only in WritingKind.allCases {
            guard let d = await desk() else { return }
            await d.allow([only])
            await go(d, "W10", Act(.kind, i))
            let line = Desk.stroke(1, cell: 8, look: 1, with: d.pen)
            d.down()
            app.tools.pick(.eraser)
            d.choose(.eraser)
            await Self.pause(60)
            d.c.drawing = PKDrawing(strokes: [line])
            d.up()
            d.then(ink: [line])
            if let w = await d.agree() { XCTFail("W10: \(kind) stroke, eraser (only \(only)) chosen before it ended: \(w)") }
        } }
    }
    /// W10 the other way: a pen is chosen while erasing. What may not be erased must still stay.
    func testChoosingThePenMidErase() async {
        guard let d = await desk() else { return }
        await go(d, "W10", Act(.draw, 8, 1), Act(.wholeEraser))
        await d.allow([.pencil])
        d.down()
        app.tools.kind = .pen
        d.choose(.writing)
        await Self.pause(60)
        d.c.drawing = PKDrawing()
        d.up()
        await Self.pause(60)
        if let w = await d.agree() { XCTFail("W10 W18: pen chosen while erasing, only pencil may be erased, over a pen stroke: \(w)") }
    }

    // MARK: Undo, holding, scribbling

    /// W29: undo while the next stroke is being drawn. What was undone stays away.
    func testUndoWhileDrawing() async {
        for n in 1...4 {
            guard let d = await desk() else { return }
            for i in 0..<n { await go(d, "W29", Act(.draw, i, 1)) }
            let next = Desk.stroke(50, cell: 20, look: 1, with: d.pen)
            d.down()
            d.s.undo()      // the button, with the other hand
            await Self.pause(60)
            // PencilKit adds the finished stroke to whatever the canvas shows.
            d.c.drawing.strokes.append(next)
            d.up()
            await Self.pause(100)
            let ink = (d.s.drawing(d.s.current)?.strokes ?? []).map { Mark($0).number }
            XCTAssertFalse(ink.contains(n), "W29: stroke \(n) was undone while drawing, and came back. Ink: \(ink)")
            XCTAssertTrue(ink.starts(with: Array(1..<n)), "W29: older ink stays. Ink: \(ink)")
        }
    }
    /// W29, first part: 50 fast rounds.
    func testFastUndoRedo() async {
        guard let d = await desk() else { return }
        for i in 0..<50 {
            for k in 0..<2 {
                d.number += 1
                d.hands(d.c.drawing.strokes + [Desk.stroke(d.number, cell: (i + k) % 48, look: 1, with: d.pen)])
                d.c.flush?()
                if k == 0 {
                    d.s.undo(); d.s.redo()
                    _ = await Self.until { d.c.drawing.strokes.count == d.number }
                }
            }
        }
        XCTAssertEqual((d.s.drawing(d.s.current)?.strokes ?? []).map { Mark($0).number }, Array(1...100))
    }

    /// W33: holding at the end of ordinary writing. No ink may disappear; if it does change, undo must bring it back.
    func testHoldingAfterWriting() async {
        func wave(_ w: Double, _ h: Double, _ loops: Double) -> [CGPoint] { (0...90).map { let t = Double($0) / 90; return CGPoint(x: 100 + t * w, y: 400 - h * (1 - cos(t * loops * 2 * .pi)) / 2) } }
        let writing: [(String, [CGPoint])] = [
            ("the letter S", (0...40).map { let t = Double($0) / 40; return CGPoint(x: 300 + 30 * sin(t * 2 * .pi), y: 300 + t * 90) }),
            ("a spiral", (0...120).map { let a = Double($0) / 120 * 6 * .pi, r = 8 + a * 5; return CGPoint(x: 350 + cos(a) * r, y: 350 + sin(a) * r) }),
            ("a signature", wave(260, 45, 6)), ("a long word", wave(300, 20, 9)), ("a longer word", wave(420, 24, 13)),
        ]
        for (name, p) in writing {
            guard let d = await desk() else { return }
            guard let made = await d.drawAndHold(p) else {
                // It stayed ink: PencilKit finishes the stroke as usual.
                d.c.drawing = PKDrawing(strokes: [Desk.make(1, p, d.pen)])
                d.up()
                await Self.pause(60)
                XCTAssertEqual(d.s.drawing(d.s.current)?.strokes.count, 1, "W33 \(name)")
                continue
            }
            var found = false
            while d.s.editor.canUndo, !found { d.s.undo(); found = d.s.drawing(d.s.current)?.strokes.isEmpty == false && d.s.editor.page(d.s.current)?.items.isEmpty == true }
            XCTAssertTrue(found, "W33: \(name), held at the end, became a \(made.kind), and undo does not bring the writing back")
        }
    }
    /// W34, W35 and W36, with an eraser that may only erase pencil.
    func testScribbleRules() async {
        guard let d = await desk() else { return }
        await d.allow([.pencil])
        await go(d, "W35, on blank paper it is ink", Act(.scribble, 30))
        await go(d, "W34 W36, over a pen stroke", Act(.draw, 9, 1), Act(.scribble, 9), Act(.undo), Act(.redo))
        await go(d, "W36, over a text box it is ink and the text stays", Act(.text, 0, 2), Act(.kind, 0), Act(.scribble, 0))
    }

    // MARK: Pages, zoom and turning

    /// W38: turning in the same moment as lifting, and trying to while drawing.
    func testPageTurnRightAfterWriting() async {
        guard let d = await desk() else { return }
        await go(d, "W38", Act(.addPage, 1))
        for i in 0..<20 {
            let p = d.s.current, way: UISwipeGestureRecognizer.Direction = p == d.s.editor.order[0] ? .left : .right
            let strokes = d.now.sheets[p]!.ink + [Desk.stroke(i + 1, cell: i, look: 1, with: d.pen)]
            d.down()
            if i % 3 == 0 {
                // Pencil still down: the swipe must wait, and the stroke stays whole on its page.
                d.swipe(way)
                await Self.pause(30)
                XCTAssertEqual(d.s.current, p, "W38: turned mid-stroke")
            }
            d.c.drawing = PKDrawing(strokes: strokes)
            d.up()
            d.swipe(way)
            d.then(ink: strokes, on: p)
            let turned = await Self.until { d.s.current != p }
            XCTAssertTrue(turned, "W38: the page did not turn")
            if let w = await d.agree() { return XCTFail("W38 round \(i): \(w)") }
        }
    }
    /// W39, with the owner's decision of 28 December 2026: past a written last page, one page is added. Past an empty one, nothing.
    func testSwipingPastTheEnds() async {
        for written in [false, true] {
            guard let d = await desk() else { return }
            if written { await go(d, "W39", Act(.draw, 1, 1)) }
            d.swipe(.right)
            d.swipe(.left)
            await Self.pause(150)
            XCTAssertEqual(d.s.editor.order.count, written ? 2 : 1, "W39: pages after swiping past the last one\(written ? ", which has ink" : "")")
            guard written else { continue }
            XCTAssertEqual(d.s.pageNumber, 2)
            XCTAssertEqual(app.hint, "Page added", "The app says so")
            d.swipe(.left)
            await Self.pause(150)
            XCTAssertEqual(d.s.editor.order.count, 2, "The new page is empty, so there is no third")
            d.tapUndo()
            XCTAssertEqual(d.s.editor.order.count, 1, "One step")
            XCTAssertEqual(d.s.drawing(d.s.current)?.strokes.count, 1, "The ink is still there")
        }
    }
    /// W37 and W40: zoom ends and turning the iPad change nothing on the page.
    func testZoomAndTurning() async {
        guard let d = await desk(), let w = window else { return }
        await go(d, "W40", Act(.kind, 2), Act(.color, 0, 2), Act(.draw, 7, 2), Act(.draw, 8, 1), Act(.undo))
        let c = d.c, full = w.frame.size
        for size in [full, CGSize(width: full.height, height: full.width), full] {
            w.frame = CGRect(origin: .zero, size: size)
            w.layoutIfNeeded()
            await Self.pause(100)
            if let x = await d.agree() { XCTFail("W40 after turning: \(x)") }
            c.setRelativeZoom(99)
            XCTAssertEqual(c.relativeZoom, 4, accuracy: 0.01, "W37: 400% at most")
            c.setRelativeZoom(0.001)
            let room = CGSize(width: c.bounds.width, height: c.bounds.height - c.topRoom), page = c.contentSize
            XCTAssertTrue(page.width <= room.width && page.height <= room.height, "W37: the whole page is in view at the smallest zoom")
            // "Whole page" may have a margin. Under 80% of the room both ways it is a small page, not the whole one.
            XCTAssertTrue(page.width >= room.width * 0.8 || page.height >= room.height * 0.8, "W37: the smallest zoom shows a page of \(page) in a room of \(room)")
            c.setRelativeZoom(2.5)
        }
        await go(d, "W40, after turning", Act(.redo))
    }

    // MARK: Read Only

    /// X8 and W41: any touches while Read Only is on, then everything as before.
    func testReadOnlyIsAWall() async {
        let app = app!
        await forEverySeed("X8 W41", make: { Self.acts([.draw, .draw, .erase, .undo, .undo, .redo, .redo, .shape, .text, .swipeOn, .swipeBack, .zoom, .doubleTap, .kind, .wholeEraser, .lasso, .fingers], 1...12, &$0) }) { acts in
            guard let d = await Desk(app) else { return "The page did not open" }
            for x in [Act(.draw, 1, 1), Act(.text, 0, 1), Act(.addPage, 1), Act(.kind, 0), Act(.draw, 2, 2), Act(.undo)] { if let w = await d.act(x) { return "Before: \(w)" } }
            app.isReading = true
            for (i, x) in acts.enumerated() {
                if let w = await d.agree() { return "Before step \(i + 1): \(w)" }
                switch x.kind {
                case .draw, .erase: break      // `agree` looks if the page takes ink
                case .undo: d.tapUndo()
                case .redo: d.tapRedo()
                case .text: d.tap(CGPoint(x: 40, y: 700)); if d.c.items.isEditing { return "Step \(i + 1): a box opened" }
                case .shape:
                    guard x.b % 4 == 0 else { continue }
                    if await d.drawAndHold((0...20).map { CGPoint(x: 100 + Double($0) * 15, y: 300) }) != nil { return "Step \(i + 1): a held line became a shape" }
                    d.up()
                case .swipeOn, .swipeBack: d.c.setRelativeZoom(1); d.swipe(x.kind == .swipeOn ? .left : .right); await Self.pause(30)
                default: if let w = await d.act(x) { return "Step \(i + 1), \(x): \(w)" }
                }
                await Self.pause(10)
                if let w = await d.agree() { return "Step \(i + 1), \(x): \(w)" }
            }
            app.isReading = false
            await Self.pause(60)
            d.tapRedo()
            d.at += 1
            return await d.agree().map { "Redo after Read Only: " + $0 }
        }
    }
    /// W41: Read Only is turned on while a box is being typed in.
    func testReadOnlyWhileTyping() async {
        guard let d = await desk() else { return }
        app.tools.pick(.text)
        d.choose(.text)
        await Self.pause(60)
        d.tap(CGPoint(x: 60, y: 200))
        guard let v = d.c.items.subviews.compactMap({ $0 as? UITextView }).last else { return XCTFail("No box to type in") }
        v.insertText("before")
        app.isReading = true
        await Self.pause(200)
        // Letters only arrive while the box still has the keyboard.
        if v.window != nil, v.isFirstResponder { v.insertText(" after") }
        await Self.pause(50)
        XCTAssertEqual((d.s.editor.page(d.s.current)?.items ?? []).map(Self.thing).map(\.words), ["text before"], "W41: typing went on in Read Only")
        app.isReading = false
    }

    // MARK: Leaving

    /// W44: leaving in the same moment as lifting, the way the app's own buttons do it. 20 times each.
    func testLeavingAtOnce() async {
        for way in ["close", "library", "home screen", "other document"] { for round in 0..<20 {
            guard let d = await desk() else { return }
            let p = d.s.current, ink = (1...2).map { Desk.stroke($0, cell: $0, look: round, with: d.pen) }
            d.hands([ink[0]])
            if round % 2 == 0 { await Self.pause(20) }
            d.hands(ink)
            if way == "home screen" { app.saveBeforeLeaving() } else {
                d.c.finishEditing()
                switch way {
                case "close": await app.model.close(d.s.id)
                case "library": await app.model.goHome()
                default: await app.model.create(title: "Other")
                }
            }
            // Nothing here saves for the app: it must do so by itself.
            let saved = await Self.until(1500) { d.s.saveState == .saved && !d.s.editor.hasUnsaved }
            XCTAssertTrue(saved, "W44 \(way): not saved")
            if let w = await reopened(d.s.id, Doc(order: [p], sheets: [p: Sheet(ink: ink)])) { return XCTFail("W44 \(way), round \(round): \(w)") }
        } }
    }
}
