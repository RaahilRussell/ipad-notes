import Foundation
import Testing
@testable import NotesCore

// Generated tests for PLAN-writing.md (names such as W26 and X1 are from there). Expected results come from the plan,
// through a simple model kept here, never from the code being tested.

private typealias Ink = [String]
@MainActor private let codec = InkCodec<Ink>(decode: { String(decoding: $0, as: UTF8.self).components(separatedBy: "|") }, encode: { Data($0.joined(separator: "|").utf8) })
@MainActor private func start(_ d: MemoryDisk) async -> NotesModel<Ink> {
    let m = NotesModel(disk: d, codec: codec)
    m.indexDelay = 1000
    await m.start()
    return m
}

// MARK: - Shortest failing sequence

/// Drops pieces of a failing sequence while it still fails.
@MainActor func shortest<A: Sendable>(_ all: [A], limit: Int = 400, _ fails: @MainActor ([A]) async -> String?) async -> ([A], String) {
    var list = all, why = await fails(all) ?? "", runs = 0, size = max(1, all.count / 2)
    while runs < limit {
        var i = 0, cut = false
        while i < list.count, runs < limit {
            var shorter = list
            shorter.removeSubrange(i..<min(i + size, list.count))
            runs += 1
            if let w = await fails(shorter) { list = shorter; why = w; cut = true } else { i += size }
        }
        if size == 1, !cut { break }
        size = max(1, size / 2)
    }
    return (list, why)
}
/// Runs many sequences. Reports the first failure, with its seed and shortest steps, and how many failed.
@MainActor func forEverySeed<A: Sendable>(_ name: String, count: Int = 300, make: (inout SeededRandom) -> [A], run: @MainActor ([A]) async -> String?) async {
    var failed: [Int] = [], first: (Int, [A])?
    for seed in 0..<count {
        var rng = SeededRandom(seed: UInt64(seed))
        let acts = make(&rng)
        if await run(acts) != nil { failed.append(seed); if first == nil { first = (seed, acts) } }
    }
    guard let (seed, acts) = first else { return }
    let (steps, why) = await shortest(acts, run)
    let text = "\(name): \(failed.count) of \(count) sequences fail. Seed \(seed), shortest steps: \(steps.map { "\($0)" }.joined(separator: " > ")). \(why)"
    print("PATTERN | " + text)
    Issue.record(Comment(rawValue: text))
}

// MARK: - The document and its model

private struct Act: Sendable, CustomStringConvertible {
    enum Kind: String, CaseIterable, Sendable {
        case draw, eraseWhole, erasePiece, moveInk, copyInk, deleteInk
        case type, typeNothing, math, shape, moveItem, copyItem, resizeText, deleteItem
        case addPage, movePage, trashPage, putBack, bookmark, paper
        case undo, redo, show, save, reopen
    }
    var kind: Kind, a: Int, b: Int, c: Int
    var description: String { "\(kind.rawValue)(\(a),\(b),\(c))" }
    static func random(_ kinds: [Kind], _ r: inout SeededRandom) -> Act {
        let many = Int.random(in: 0..<20, using: &r) == 0
        return Act(kind: kinds.randomElement(using: &r)!, a: Int.random(in: 0..<(many ? 120 : 6), using: &r), b: Int.random(in: 0..<1000, using: &r), c: Int.random(in: 0..<1000, using: &r))
    }
    static let usual: [Kind] = [.draw, .draw, .draw, .draw, .eraseWhole, .erasePiece, .moveInk, .copyInk, .deleteInk, .type, .type, .math, .shape, .moveItem, .copyItem, .resizeText, .deleteItem,
                                .addPage, .movePage, .trashPage, .putBack, .bookmark, .paper, .undo, .undo, .undo, .redo, .redo, .show, .show, .save, .reopen]
    static let looking: [Kind] = [.show, .save]
}

private struct Sheet: Equatable { var ink: Ink = [], items: [Item] = [], paper = Paper() }
private struct Doc: Equatable {
    struct Gone: Equatable { var page: PageID, place: Int }
    var order: [PageID], trash: [Gone] = [], marks: [PageID: String] = [:], sheets: [PageID: Sheet]
}

/// Drives a real session and the simple model side by side.
@MainActor private final class Both {
    let disk = MemoryDisk()
    var app: NotesModel<Ink>, s: DocumentSession<Ink>
    /// Every state in order. `at` is the one showing.
    var states: [Doc], at = 0, stroke = 0
    var now: Doc { states[at] }

    init() async {
        app = await start(disk)
        s = await app.create(title: "x")!
        let p = s.current
        states = [Doc(order: [p], sheets: [p: Sheet()])]
    }
    /// The model's whole undo rule: something new forgets what was undone, and 100 steps are kept.
    private func then(_ d: Doc) {
        guard d != now else { return }
        states.removeSubrange((at + 1)...)
        states.append(d)
        if states.count > 101 { states.removeFirst() }
        at = states.count - 1
    }
    private func shifted(_ i: Item, _ dx: Double, _ dy: Double, new: Bool = false) -> Item {
        switch i {
        case .text(var t): t.frame.x += dx; t.frame.y += dy; if new { t.id = ItemID() }; return .text(t)
        case .math(var t): t.frame.x += dx; t.frame.y += dy; if new { t.id = ItemID() }; return .math(t)
        case .shape(var t): t.start = Point(t.start.x + dx, t.start.y + dy); t.end = Point(t.end.x + dx, t.end.y + dy); if new { t.id = ItemID() }; return .shape(t)
        default: return i
        }
    }

    func act(_ x: Act) async {
        var d = now
        let p = s.current, words = ["a", "héllo 🖊️", String(repeating: "long ", count: 400), "two\nlines"], sums = ["2+3=", "1/0=", "x = 5", "2x="]
        var sheet = d.sheets[p]!
        func ink() { s.setDrawing(sheet.ink.isEmpty ? nil : sheet.ink, on: p); d.sheets[p] = sheet; then(d) }
        func items(_ body: @escaping (inout [Item]) -> Void) {
            s.change { $0.edit(p) { body(&$0.items) } }
            body(&sheet.items)
            d.sheets[p] = sheet
            then(d)
        }
        let i = sheet.ink.isEmpty ? 0 : x.b % sheet.ink.count, n = sheet.items.isEmpty ? 0 : x.b % sheet.items.count
        let hasInk = !sheet.ink.isEmpty, hasItem = !sheet.items.isEmpty
        switch x.kind {
        case .draw: stroke += 1; sheet.ink.append("s\(stroke)"); ink()
        case .eraseWhole, .deleteInk: if hasInk { sheet.ink.removeSubrange(i..<min(i + 1 + x.a, sheet.ink.count)); ink() }
        case .erasePiece: if hasInk { sheet.ink.replaceSubrange(i...i, with: [sheet.ink[i] + "<", sheet.ink[i] + ">"]); ink() }
        case .moveInk: if hasInk { sheet.ink[i] += "+\(x.c)"; ink() }
        case .copyInk: if hasInk { stroke += 1; sheet.ink.append(sheet.ink[i] + "c\(stroke)"); ink() }
        case .type, .typeNothing:
            // One box typed letter by letter, as the app does it: one step.
            var t = TextBox(frame: Rect(x: Double(x.b), y: Double(x.c), width: 200, height: 0), text: "")
            let g = "type \(t.id)", empty = t
            s.change { $0.edit(p, group: g) { $0.items.append(.text(empty)) } }
            if x.kind == .type {
                for part in [words[x.b % 4].prefix(1), words[x.b % 4][...]] {
                    t.text = String(part)
                    let typed = t
                    s.change { $0.edit(p, group: g) { $0.items[$0.items.count - 1] = .text(typed) } }
                }
                sheet.items.append(.text(t))
            } else {
                s.change { $0.edit(p, group: g) { $0.items.removeAll { $0.id == empty.id } } }
            }
            s.change { $0.endGroup() }
            d.sheets[p] = sheet
            then(d)
        case .math: let m = Item.math(MathLine(frame: Rect(x: Double(x.b), y: Double(x.c), width: 200, height: 30), source: sums[x.b % 4])); items { $0.append(m) }
        case .shape: let m = Item.shape(Shape(kind: ShapeKind.allCases[x.b % 5], start: Point(1, 2), end: Point(Double(x.b), Double(x.c)), width: 2, color: RGBA(hex: UInt32(x.c)))); items { $0.append(m) }
        case .moveItem:
            guard hasItem else { return }
            // One drag, in three parts.
            let was = sheet.items[n], g = "move \(was.id)"
            for k in 1...3 { let to = shifted(was, Double(x.c * k), Double(x.a * k)); s.change { $0.edit(p, group: g) { $0.items[n] = to } } }
            s.change { $0.endGroup() }
            sheet.items[n] = shifted(was, Double(x.c * 3), Double(x.a * 3))
            d.sheets[p] = sheet
            then(d)
        case .copyItem: if hasItem { let c = shifted(sheet.items[n], 20, 20, new: true); items { $0.append(c) } }
        case .resizeText: if hasItem, case .text(var t) = sheet.items[n] { t.frame.width = Double(40 + x.c); let r = t; items { $0[n] = .text(r) } }
        case .deleteItem: if hasItem { items { $0.remove(at: n) } }
        case .addPage:
            guard d.order.count < 6 else { return }
            let new = Page(), place = x.b % (d.order.count + 1)
            s.change { $0.insert([new], at: place) }
            d.order.insert(new.id, at: place); d.sheets[new.id] = Sheet(); then(d)
        case .movePage:
            let q = d.order[x.b % d.order.count], place = x.c % d.order.count
            s.change { $0.move(q, to: place) }
            d.order.removeAll { $0 == q }; d.order.insert(q, at: place); then(d)
        case .trashPage:
            let k = x.b % d.order.count, q = d.order[k]
            s.change { $0.trash(q, date: Date(timeIntervalSince1970: 0)) }
            if d.order.count > 1 { d.order.remove(at: k); d.trash.append(.init(page: q, place: k)); then(d) }
        case .putBack:
            guard !d.trash.isEmpty else { return }
            let g = d.trash.remove(at: x.b % d.trash.count)
            s.change { $0.putBack(g.page) }
            d.order.insert(g.page, at: min(g.place, d.order.count)); then(d)
        case .bookmark: let m = x.c % 3 == 0 ? nil : "m\(x.c)"; s.change { $0.setBookmark(p, m) }; d.marks[p] = m; then(d)
        case .paper:
            let q = Paper(style: PaperStyle.allCases[x.b % 6], color: PaperColor.allCases[x.c % 4])
            s.change { $0.edit(p) { $0.paper = q } }; sheet.paper = q; d.sheets[p] = sheet; then(d)
        case .undo: for _ in 0...x.a { s.undo(); at = max(0, at - 1) }
        case .redo: for _ in 0...x.a { s.redo(); at = min(states.count - 1, at + 1) }
        case .show: await s.show(d.order[x.b % d.order.count])
        case .save: _ = await s.save()
        case .reopen:
            let id = s.id
            if x.b % 2 == 0 { _ = await app.close(id) } else { await app.saveAll(); app = await start(disk) }
            s = await app.open(id)!
            // The plan promises the same document, and says nothing about old undo steps.
            states = [d]; at = 0
        }
        // Undo may have changed page: the page data must be there before the next step.
        if s.states[s.current]?.canEdit != true { await s.show(s.current) }
    }

    /// What differs between the app and the model, in words.
    func difference(everyPage: Bool = false) async -> String? {
        let d = now, e = s.editor
        if e.order != d.order { return "Pages are in a different order, or missing (\(e.order.count), should be \(d.order.count))" }
        if e.trashed != d.trash.map(\.page) { return "The page trash differs" }
        if everyPage { let c = s.current; for p in d.order { await s.show(p); if let w = sheet(p, d) { return w } }; await s.show(c) }
        for p in d.order { if e.bookmark(p) != d.marks[p] { return "A bookmark differs" }; if let w = sheet(p, d) { return w } }
        if e.canUndo != (at > 0) { return "Undo is \(e.canUndo ? "possible" : "not possible"), and should not be so" }
        if e.canRedo != (at < states.count - 1) { return "Redo is \(e.canRedo ? "possible" : "not possible"), and should not be so" }
        return nil
    }
    private func sheet(_ p: PageID, _ d: Doc) -> String? {
        guard let q = s.editor.page(p) else { return nil }      // far away and saved; read again when shown
        let want = d.sheets[p]!, ink = s.drawing(p) ?? []
        if ink != want.ink { return "Ink is \(ink), should be \(want.ink)" }
        if q.items != want.items { return "Items differ: \(q.items.count), should be \(want.items.count)" }
        return q.paper == want.paper ? nil : "The paper differs"
    }
}

/// X1, X2, X3, X5 and X6 on one sequence. Returns the first thing that is wrong.
@MainActor private func run(_ acts: [Act]) async -> String? {
    let b = await Both()
    for (i, x) in acts.enumerated() {
        await b.act(x)
        if let w = await b.difference() { return "X3 after step \(i + 1) (\(x)): \(w)" }
        if b.at > 0, i % 4 == 0 {
            b.s.undo(); b.at -= 1
            if let w = await b.difference() { return "X2 undo after step \(i + 1): \(w)" }
            b.s.redo(); b.at += 1
            if let w = await b.difference() { return "X2 redo after step \(i + 1): \(w)" }
            // As after any other step: a redo may have changed page, and the page data must be there before the next one.
            if b.s.states[b.s.current]?.canEdit != true { await b.s.show(b.s.current) }
        }
    }
    let end = b.at
    while b.at > 0 { b.s.undo(); b.at -= 1; if let w = await b.difference() { return "X1 on the way back, at \(b.at): \(w)" } }
    while b.at < end { b.s.redo(); b.at += 1; if let w = await b.difference() { return "X1 on the way forward, at \(b.at): \(w)" } }
    guard await b.s.finish() else { return "X5: it could not be saved" }
    for round in 1...2 {
        let app = await start(b.disk), want = b.now
        guard let s = await app.open(b.s.id) else { return "X5: it could not be opened again" }
        b.app = app; b.s = s; b.states = [want]; b.at = 0
        if let w = await b.difference(everyPage: true) { return "X5 opened again (\(round)): \(w)" }
        _ = await s.finish()
    }
    return nil
}

@MainActor @Suite(.serialized) struct WritingPatterns {
    @Test func anySequenceUndoesRedoesAndSaves() async {
        await forEverySeed("X1 X2 X3 X5 X6", make: { r in let n = Int.random(in: 1...150, using: &r); return (0..<n).map { _ in Act.random(Act.usual, &r) } }, run: run)
    }

    /// A text box opened and left empty is nothing written: no step, and redo stays (as W21, and "" in the plan's table).
    @Test func anEmptyTextBoxCostsNothing() async {
        await forEverySeed("X3 with empty text boxes", make: { r in let n = Int.random(in: 1...30, using: &r); return (0..<n).map { _ in Act.random(Act.usual + Array(repeating: .typeNothing, count: 6), &r) } }, run: run)
    }

    @Test func lookingIsNotEditing() async {
        await forEverySeed("X4", make: { r in
            let n = Int.random(in: 1...40, using: &r), m = Int.random(in: 1...40, using: &r)
            return [(0..<n).map { _ in Act.random(Act.usual, &r) }, (0..<m).map { _ in Act.random(Act.looking, &r) }]
        }) { parts in
            let b = await Both()
            for x in parts.first ?? [] { await b.act(x) }
            b.s.undo(); b.at = max(0, b.at - 1)
            for x in parts.dropFirst().joined() { await b.act(x); if let w = await b.difference() { return "after \(x): \(w)" } }
            return nil
        }
    }

    @Test func aReadOnlyDocumentIsAWall() async {
        await forEverySeed("X8", make: { r in let n = Int.random(in: 1...150, using: &r); return (0..<n).map { _ in Act.random(Act.usual.filter { $0 != .reopen }, &r) } }) { acts in
            let b = await Both()
            b.s.setDrawing(["first"], on: b.s.current)
            _ = await b.s.finish()
            // Only this document: the library list is saved on its own time.
            let name = b.s.id.description, files = b.disk.files.filter { $0.key.contains(name) }, store = b.s.store
            guard let o = try? store.open() else { return "could not open" }
            b.s = DocumentSession(OpenedDocument(manifest: o.manifest, source: .current, isReadOnly: true), store: store, worker: DiskWorker(), codec: codec)
            await b.s.show(b.s.current)
            var d = b.now
            d.sheets[b.s.current]!.ink = ["first"]
            for x in acts {
                b.states = [d]; b.at = 0
                await b.act(x)
                b.states = [d]; b.at = 0
                if let w = await b.difference() { return "after \(x): \(w)" }
            }
            _ = await b.s.finish()
            return b.disk.files.filter { $0.key.contains(name) } == files ? nil : "Files changed"
        }
    }

    // MARK: Tools

    private enum Pick: Sendable, CustomStringConvertible {
        case tool(Tool), kind(WritingKind), type(PenType), width(Int), color(Int), add(UInt32), remove(Int), doubleTap, relaunch
        var description: String {
            switch self {
            case .tool(let t): "\(t)"
            case .kind(let k): "\(k)"
            case .type(let t): "\(t)"
            case .width(let i): "width \(i)"
            case .color(let i): "color \(i)"
            case .add(let c): "add #\(String(c, radix: 16))"
            case .remove(let i): "remove color \(i)"
            case .doubleTap: "double-tap"
            case .relaunch: "relaunch"
            }
        }
    }
    @Test func everyToolRemembersItsOwnSettings() async {
        await forEverySeed("X7 W01 W02 W06 W07 W08 W09", make: { r in
            let n = Int.random(in: 1...150, using: &r)
            return (0..<n).map { _ -> Pick in
                switch Int.random(in: 0..<12, using: &r) {
                case 0, 1: .tool([Tool.lasso, .writing, .eraser, .text, .math].randomElement(using: &r)!)
                case 2, 3: .kind(WritingKind.allCases.randomElement(using: &r)!)
                case 4: .type(PenType.allCases.randomElement(using: &r)!)
                case 5: .width(Int.random(in: 0..<3, using: &r))
                case 6: .color(Int.random(in: 0..<12, using: &r))
                case 7: .add([0, 0xFFFFFF, 0xFBF6EA, UInt32.random(in: 0...0xFFFFFF, using: &r)].randomElement(using: &r)!)
                case 8: .remove(Int.random(in: 0..<12, using: &r))
                case 9, 10: .doubleTap
                default: .relaunch
                }
            }
        }) { picks in
            struct Mine { var colors: [RGBA], color: RGBA, width: Double, widths: [Double] }
            var t = ToolState(), kind = t.kind, type = t.penType, tool = t.tool, back = Tool.writing
            var mine = ToolState.defaultStyles.mapValues { Mine(colors: $0.colors, color: $0.color, width: $0.width, widths: $0.widths) }
            func choose(_ new: Tool) { if new == .eraser, tool != .eraser { back = tool }; tool = new }
            for (n, p) in picks.enumerated() {
                switch p {
                case .tool(let x): t.pick(x); choose(x)
                case .kind(let k): t.kind = k; kind = k; choose(.writing)
                case .type(let x): t.penType = x; type = x
                case .width(let i): t.style.pickWidth(i); mine[kind]!.width = mine[kind]!.widths[i]
                case .color(let i): t.style.pickColor(i); if i < mine[kind]!.colors.count { mine[kind]!.color = mine[kind]!.colors[i] }
                case .add(let h):
                    let c = RGBA(hex: h), has = mine[kind]!.colors.contains(c), fits = has || mine[kind]!.colors.count < 12
                    if t.style.add(c) != fits { return "step \(n + 1): adding a color \(fits ? "was refused" : "went past 12")" }
                    if fits { if !has { mine[kind]!.colors.append(c) }; mine[kind]!.color = c }
                case .remove(let i):
                    guard i < mine[kind]!.colors.count, mine[kind]!.colors.count > 1 else { t.style.removeColor(i); break }
                    t.style.removeColor(i)
                    let gone = mine[kind]!.colors.remove(at: i)
                    // The plan leaves open which color comes next, only that it is one of the row.
                    if gone == mine[kind]!.color { guard mine[kind]!.colors.contains(t.style.color) else { return "step \(n + 1): the color in use is not in the row" }; mine[kind]!.color = t.style.color }
                case .doubleTap: t.switchEraser(); if tool == .eraser { tool = back } else { choose(.eraser) }
                case .relaunch:
                    guard let d = try? JSONEncoder().encode(t), let u = try? JSONDecoder().decode(ToolState.self, from: d) else { return "settings could not be stored" }
                    t = u
                }
                if t.tool != tool { return "step \(n + 1): the tool is \(t.tool), should be \(tool)" }
                if t.kind != kind || t.penType != type { return "step \(n + 1): \(t.kind) \(t.penType), should be \(kind) \(type)" }
                for k in WritingKind.allCases {
                    let s = t.styles[k]!, m = mine[k]!
                    if s.colors != m.colors || s.color != m.color || s.width != m.width { return "step \(n + 1): the \(k) forgot its color or width" }
                }
            }
            return nil
        }
    }

    // MARK: Shapes and scribbles

    /// A hand-drawn outline: starts anywhere, goes either way, shakes a little.
    private func outline(_ corners: [Point], closed: Bool = true, shake: Double, _ r: inout SeededRandom) -> [Point] {
        var c = corners
        if closed {
            let k = Int.random(in: 0..<c.count, using: &r)
            c = Array(c[k...] + c[..<k])
            if Bool.random(using: &r) { c.reverse() }
            c.append(c[0])
        }
        var out: [Point] = []
        for (a, b) in zip(c, c.dropFirst()) {
            let n = max(2, Int(a.distance(to: b) / 6))
            for i in 0..<n { let t = Double(i) / Double(n); out.append(Point(a.x + (b.x - a.x) * t + .random(in: -shake...shake, using: &r), a.y + (b.y - a.y) * t + .random(in: -shake...shake, using: &r))) }
        }
        return out + [c.last!]
    }
    private func box(_ r: inout SeededRandom) -> Rect { let w = Double.random(in: 40...600, using: &r); return Rect(x: .random(in: 0...200, using: &r), y: .random(in: 0...300, using: &r), width: w, height: min(700, max(40, w * .random(in: 0.5...2, using: &r)))) }

    @Test(arguments: [ShapeKind.oval, .rectangle, .triangle, .line]) func heldShapesBecomeClean(_ kind: ShapeKind) {
        var bad: [String] = []
        for seed in 0..<300 {
            var r = SeededRandom(seed: UInt64(seed))
            let b = box(&r), shake = min(b.width, b.height) * 0.015
            let c: [Point] = switch kind {
            case .oval: (0..<40).map { let a = Double($0) / 40 * 2 * .pi; return Point(b.center.x + cos(a) * b.width / 2, b.center.y + sin(a) * b.height / 2) }
            case .rectangle: [Point(b.x, b.y), Point(b.maxX, b.y), Point(b.maxX, b.maxY), Point(b.x, b.maxY)]
            case .triangle: [Point(b.center.x, b.y), Point(b.maxX, b.maxY), Point(b.x, b.maxY)]
            default: Bool.random(using: &r) ? [Point(b.x, b.y), Point(b.maxX, b.maxY)] : [Point(b.maxX, b.y), Point(b.x, b.maxY)]
            }
            guard let s = Geometry.shape(from: outline(c, closed: kind != .line, shake: shake, &r), width: 3, color: RGBA(hex: 0xFF0000)) else { bad.append("seed \(seed) \(b): stayed as drawn"); continue }
            let f = Rect(around: [s.start, s.end])!
            let far = max(abs(f.x - b.x), abs(f.maxX - b.maxX)) > b.width * 0.1 || max(abs(f.y - b.y), abs(f.maxY - b.maxY)) > b.height * 0.1
            if s.kind != kind || far || s.width != 3 || s.color != RGBA(hex: 0xFF0000) { bad.append("seed \(seed) \(b): became \(s.kind) at \(f)") }
        }
        #expect(bad.isEmpty, "W31 \(kind): \(bad.count) of 300. \(bad.first ?? "")")
    }

    /// W31 again: "a triangle, at the drawn place", for triangles that do not point up. Every drawn corner must be on the clean outline.
    @Test func trianglesPointingOtherWaysStayWhereTheyWereDrawn() {
        var bad: [String] = []
        for seed in 0..<300 {
            var r = SeededRandom(seed: UInt64(seed))
            let b = box(&r), way = ["down", "left", "right", "right-angled"][seed % 4]
            let c: [Point] = switch way {
            case "down": [Point(b.x, b.y), Point(b.maxX, b.y), Point(b.center.x, b.maxY)]
            case "left": [Point(b.maxX, b.y), Point(b.maxX, b.maxY), Point(b.x, b.center.y)]
            case "right": [Point(b.x, b.y), Point(b.x, b.maxY), Point(b.maxX, b.center.y)]
            default: [Point(b.x, b.y), Point(b.x, b.maxY), Point(b.maxX, b.maxY)]
            }
            guard let s = Geometry.shape(from: outline(c, shake: 0.5, &r), width: 3, color: RGBA(hex: 0)) else { bad.append("seed \(seed) \(way): stayed as drawn"); continue }
            let clean = s.triangle + [s.triangle[0]]
            if s.kind != .triangle || c.contains(where: { Geometry.distance($0, toPath: clean) > b.diagonal * 0.1 }) { bad.append("seed \(seed) \(way): became \(s.kind)\(s.kind == .triangle ? " pointing up" : "")") }
        }
        #expect(bad.isEmpty, "W31 turned triangles: \(bad.count) of 300. \(bad.prefix(4).joined(separator: "; "))")
    }

    /// W34: a hard scribble over a word is a scribble, whichever way the hand goes.
    @Test(arguments: [0, 30, 60, 90]) func scribblesAreSeen(_ angle: Int) {
        var bad: [String] = []
        for seed in 0..<300 {
            var r = SeededRandom(seed: UInt64(seed))
            let w = Double.random(in: 60...300, using: &r), h = Double.random(in: 20...50, using: &r), passes = Int.random(in: 8...14, using: &r), a = Double(angle) * .pi / 180
            let c = (0...passes).map { i -> Point in let x = i % 2 == 0 ? 0 : w, y = h * Double(i) / Double(passes); return Point(300 + x * cos(a) - y * sin(a), 300 + x * sin(a) + y * cos(a)) }
            if !Geometry.isScribble(outline(c, closed: false, shake: 1, &r)) { bad.append("seed \(seed) \(Int(w))x\(Int(h)), \(passes) passes") }
        }
        #expect(bad.isEmpty, "W34 at \(angle)°: \(bad.count) of 300 not seen. \(bad.first ?? "")")
    }

    // MARK: Single cases

    @Test func exactlyAHundredSteps() async throws {      // W26
        let b = await Both(), s = b.s, p = s.current
        for i in 1...101 { s.setDrawing((1...i).map { "s\($0)" }, on: p) }
        for i in 1...100 { s.undo(); #expect(s.drawing(p)?.count == 101 - i) }
        #expect(!s.editor.canUndo)
        s.undo()
        #expect(s.drawing(p) == ["s1"])
        for _ in 1...101 { s.redo() }
        #expect(s.drawing(p) == (1...101).map { "s\($0)" } && !s.editor.canRedo)
    }

    @Test func undoStaysInItsOwnDocument() async throws {      // W30
        let m = await start(MemoryDisk())
        let a = try #require(await m.create(title: "A")), b = try #require(await m.create(title: "B"))
        a.setDrawing(["a1"], on: a.current)
        b.setDrawing(["b1"], on: b.current)
        a.setDrawing(["a1", "a2"], on: a.current)
        b.undo(); b.undo()
        #expect(b.drawing(b.current) == nil && a.drawing(a.current) == ["a1", "a2"])
        a.undo()
        #expect(a.drawing(a.current) == ["a1"])
    }

    @Test func quickNotesStayOnlyIfWrittenOn() async throws {      // W45
        for (name, stays) in [("one dot", true), ("drawn, undone", false), ("drawn, erased, erase undone", true)] {
            let m = await start(MemoryDisk()), s = try #require(await m.create(title: "q", quick: true)), p = s.current
            s.setDrawing(["dot"], on: p)
            if name == "drawn, undone" { s.undo() }
            if name.hasSuffix("erase undone") { s.setDrawing(nil, on: p); s.undo() }
            await m.goHome()
            #expect((m.library.entries[s.id] != nil) == stays, "W45 \(name): the note should \(stays ? "stay" : "go")")
        }
    }

    /// W44: leaving in the same instant, for every way out the core knows. Also W43 with the last act an erase or an undo.
    @Test func leavingAtOnceKeepsTheLastAct() async throws {
        for way in 0..<4 { for last in 0..<3 { for round in 0..<20 {
            let d = MemoryDisk(), m = await start(d), s = try #require(await m.create(title: "x")), other = try #require(await m.create(title: "y")), p = s.current
            await m.open(s.id)
            s.setDrawing(["1", "2"], on: p)
            if round % 2 == 0 { _ = await s.save() }
            var want = ["1", "2", "3"]
            s.setDrawing(want, on: p)
            if last == 1 { want = ["1"]; s.setDrawing(want, on: p) }
            if last == 2 { want = ["1", "2"]; s.undo() }
            switch way {
            case 0: _ = await m.close(s.id)
            case 1: await m.goHome()
            case 2: await m.saveAll()
            default: await m.open(other.id); #expect(await s.finish())
            }
            let again = await start(d), t = try #require(await again.open(s.id))
            #expect(t.drawing(p) == want, "way \(way), last act \(last), round \(round)")
            let u = try #require(await again.open(other.id))
            #expect(u.drawing(other.current) == nil)
        } } }
    }
}
