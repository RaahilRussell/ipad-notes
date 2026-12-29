import NotesCore
import PencilKit
import SwiftUI
import UIKit

/// One finger or the Pencil, from the very place it touched. A second finger ends it, so pinching and scrolling still work.
/// Not final, so that tests can play one.
class LassoGesture: UIGestureRecognizer {
    fileprivate(set) var points: [CGPoint] = []
    private var active: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let a = active {
            // A palm beside the Pencil is not a second finger.
            if a.type == .pencil { touches.forEach { ignore($0, for: event) } } else { state = state == .possible ? .failed : .cancelled }
            return
        }
        guard touches.count == 1, let t = touches.first else { state = .failed; return }
        active = t
        points = [t.location(in: view)]
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = active, touches.contains(t) else { return }
        points += (event.coalescedTouches(for: t) ?? [t]).map { $0.location(in: view) }
        if state != .possible { state = .changed } else if hypot(points.last!.x - points[0].x, points.last!.y - points[0].y) > 5 { state = .began }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = active, touches.contains(t) else { return }
        state = state == .possible ? .failed : .ended
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .cancelled }
    override func reset() { active = nil; points = [] }
}

/// What is copied: ink and objects together.
private struct Clip: Codable {
    static let type = "private.notes.selection"
    var ink: Data?, items: [Item]
}

/// Picks ink and objects with a loop, then moves, copies or deletes them as one step.
/// PencilKit has a lasso too, but it cannot move what it picked unless the page is at exactly its own size.
final class LassoLayer: UIView, UIEditMenuInteractionDelegate, UIColorPickerViewControllerDelegate {
    private struct Picked { var strokes: Set<Int>, items: Set<ItemID>, frame: CGRect }
    private struct Lifted { var from: CGPoint, by = CGAffineTransform.identity, before: PKDrawing, isResizing = false, isTurning = false }
    /// Space being added or taken out at `line`.
    private struct Space { var line: CGFloat, move: SpaceMove, isFull = false }

    weak var canvas: PageCanvas?
    /// The page as it is now. Nil if it cannot be changed.
    var read: (() -> (drawing: PKDrawing, page: Page)?)?
    /// Changes the page in one step. No drawing means the ink stays as it is.
    var write: ((PKDrawing?, @escaping (inout Page) -> Void) -> Void)?
    /// Shows ink on the canvas without changing the document.
    var preview: ((PKDrawing) -> Void)?
    var hasFile: ((FileID) -> Bool)?
    /// The next drag adds space instead of drawing a loop.
    var addsSpace: (() -> Bool)?
    var spaceAdded: (() -> Void)?
    var tell: ((String) -> Void)?
    /// Asks about a part of the page.
    var ask: ((CGRect) -> Void)?
    /// The Pencil is down for a loop or a drag, or was just lifted.
    var holds: ((Bool) -> Void)?

    private var picked: Picked? { didSet { if (picked == nil) != (oldValue == nil) { pickedChanged?() } } }
    var pickedChanged: (() -> Void)?
    private var lifted: Lifted?, space: Space?, loop: [CGPoint] = [], pastePlace: CGPoint?
    private let line = CAShapeLayer(), knob = CAShapeLayer(), floating = UIImageView()
    lazy var menu = UIEditMenuInteraction(delegate: self)
    var zoom: CGFloat = 1 { didSet { if zoom != oldValue { outline() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        addSubview(floating)
        line.fillColor = nil
        line.strokeColor = Theme.accentUI.cgColor
        layer.addSublayer(line)
        knob.fillColor = Theme.accentUI.cgColor
        layer.addSublayer(knob)
        accessibilityLabel = "Selection"
    }
    required init?(coder: NSCoder) { nil }

    var isPicking: Bool { picked != nil }
    /// Also while a loop is being drawn.
    var isBusy: Bool { picked != nil || !loop.isEmpty || lifted != nil }
    override var accessibilityFrame: CGRect {
        get { UIAccessibility.convertToScreenCoordinates(picked?.frame ?? .zero, in: self) }
        set {}
    }
    /// A little room around it, so thin things can be grabbed.
    func contains(_ p: CGPoint) -> Bool { picked?.frame.insetBy(dx: -12 / zoom, dy: -12 / zoom).contains(p) ?? false }
    private func isOnKnob(_ p: CGPoint) -> Bool { picked.map { hypot(p.x - $0.frame.maxX, p.y - $0.frame.maxY) < 20 / zoom } ?? false }
    /// Where the round handle for turning is. Ink turns; typed text and pictures stay upright, so with those there is none.
    private var pivot: CGPoint? {
        guard let p = picked, p.items.isEmpty, !p.strokes.isEmpty, space == nil else { return nil }
        let f = p.frame, far = 34 / zoom
        return CGPoint(x: f.midX, y: f.minY > far + 8 / zoom ? f.minY - far : f.maxY + far)
    }
    private func isOnPivot(_ p: CGPoint) -> Bool { pivot.map { hypot(p.x - $0.x, p.y - $0.y) < 20 / zoom } ?? false }
    private func outline() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        line.lineWidth = 1.5 / zoom
        line.lineDashPattern = [NSNumber(value: Double(6 / zoom)), NSNumber(value: Double(4 / zoom))]
        let path = UIBezierPath()
        knob.path = nil
        if let s = space {
            for y in [s.line, s.line + (lifted?.by.ty ?? 0)] { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: bounds.width, y: y)) }
        } else if let p = picked {
            let n = 7 / zoom, isTurning = lifted?.isTurning == true
            let f = p.frame.applying(isTurning ? .identity : lifted?.by ?? .identity).insetBy(dx: -4 / zoom, dy: -4 / zoom)
            let knobs = isTurning ? UIBezierPath() : UIBezierPath(ovalIn: CGRect(x: f.maxX - n, y: f.maxY - n, width: 2 * n, height: 2 * n)), box = UIBezierPath(roundedRect: f, cornerRadius: 3 / zoom)
            if let q = pivot, lifted == nil || isTurning {
                knobs.append(UIBezierPath(ovalIn: CGRect(x: q.x - n, y: q.y - n, width: 2 * n, height: 2 * n)))
                box.move(to: CGPoint(x: q.x, y: q.y < f.minY ? f.minY : f.maxY)); box.addLine(to: q)
            }
            if isTurning, let t = lifted?.by { box.apply(t); knobs.apply(t) }
            knob.path = knobs.cgPath
            path.append(box)
        } else if let a = loop.first {
            path.move(to: a)
            loop.dropFirst().forEach { path.addLine(to: $0) }
        }
        line.path = path.cgPath
        isAccessibilityElement = picked != nil
    }

    /// Lets go. Anything being dragged goes back to where it was.
    func clear() {
        if let l = lifted { drop(); preview?(l.before) }
        guard picked != nil || !loop.isEmpty else { return }
        picked = nil
        loop = []
        menu.dismissMenu()
        outline()
    }
    /// The page's ink was replaced, so what was picked may not exist.
    func forget() { drop(); picked = nil; loop = []; menu.dismissMenu(); outline() }
    private func drop() {
        guard lifted != nil else { return }
        slide(.identity)
        lifted = nil
        floating.image = nil
        if space != nil { space = nil; picked = nil; outline() }
    }

    // MARK: Drawing the loop, and dragging

    @objc func dragged(_ g: LassoGesture) {
        guard let c = canvas else { return }
        let p = g.points.map { CGPoint(x: $0.x / c.zoomScale, y: $0.y / c.zoomScale) }
        if g.state != .changed { holds?(g.state == .began) }
        switch g.state {
        case .began, .changed:
            guard let first = p.first, let last = p.last else { return }
            if g.state == .began {
                menu.dismissMenu()
                if addsSpace?() == true { clear(); c.items.select(nil); liftBelow(first) }
                else if isOnPivot(first) { lift(first, resizing: false); lifted?.isTurning = true }
                else if isOnKnob(first) || contains(first) { lift(first, resizing: isOnKnob(first)) } else { clear(); c.items.select(nil) }
            }
            if lifted != nil { drag(to: last) } else if addsSpace?() != true { loop = p; outline() }
        case .ended:
            if lifted != nil { putDown() } else if addsSpace?() != true { pick() }
        default:
            if lifted != nil { let l = lifted!; drop(); preview?(l.before); outline() } else { loop = []; outline() }
        }
    }
    private func pick() {
        let path = loop.map(Point.init)
        loop = []
        guard path.count > 2, let around = Rect(around: path)?.cg, let now = read?() else { outline(); return }
        // Most of a stroke must be inside, so a loop that only brushes past does not take it.
        let strokes = Set(now.drawing.strokes.enumerated().filter { _, s in
            guard s.renderBounds.intersects(around) else { return false }
            // Not what the eraser took out of it.
            let q = s.visiblePoints(every: 4)
            return Double(q.filter { Geometry.contains(path, $0) }.count) >= 0.5 * Double(max(q.count, 1))
        }.map(\.offset))
        choose(strokes, Set(canvas?.items.items(in: path) ?? []))
    }
    private func choose(_ strokes: Set<Int>, _ items: Set<ItemID>, menu shows: Bool = true) {
        guard let now = read?(), let c = canvas else { return }
        // One object alone gets its own box, which can also resize it.
        if strokes.isEmpty, items.count <= 1 {
            forget()
            c.items.select(items.first)
            if shows, !items.isEmpty { c.items.showMenu() }
            return
        }
        c.items.select(nil)
        picked = Picked(strokes: strokes, items: items, frame: frame(strokes, items, now.drawing, now.page))
        outline()
        if shows { showMenu() }
    }
    private func frame(_ strokes: Set<Int>, _ items: Set<ItemID>, _ d: PKDrawing, _ page: Page) -> CGRect {
        var f = CGRect.null
        for (n, s) in d.strokes.enumerated() where strokes.contains(n) { f = f.union(s.renderBounds) }
        for i in page.items where items.contains(i.id) { f = f.union(canvas?.items.frame(of: i) ?? i.frame.cg) }
        return f
    }
    /// The objects changed, such as by an undo, so the box goes where they are now.
    func refresh(_ d: PKDrawing, _ page: Page) {
        guard let p = picked, lifted == nil else { return }
        let items = p.items.intersection(page.items.map(\.id))
        guard !p.strokes.isEmpty || !items.isEmpty else { return forget() }
        picked = Picked(strokes: p.strokes, items: items, frame: frame(p.strokes, items, d, page))
        outline()
    }
    private func liftBelow(_ from: CGPoint) {
        guard let c = canvas, let now = read?() else { return }
        let y = Double(from.y), strokes = now.drawing.strokes
        let items = now.page.items.filter { if case .unknown = $0 { false } else { true } }
        let parts = strokes.map { s in SpaceMove.Part(frame: s.renderBounds.isNull ? Rect(.zero) : Rect(s.renderBounds), points: s.visiblePoints(every: 4), line: y) }
            + items.map { SpaceMove.Part(frame: Rect(c.items.frame(of: $0)), line: y) }
        let move = SpaceMove(parts, pageHeight: c.pageSize.height)
        guard !move.moving.isEmpty else { tell?("Nothing below here to move"); return }
        let ink = move.moving.filter { $0 < strokes.count }, ids = Set(move.moving.subtracting(ink).map { items[$0 - strokes.count].id })
        picked = Picked(strokes: ink, items: ids, frame: frame(ink, ids, now.drawing, now.page))
        lift(from, resizing: false)
        if lifted == nil { picked = nil } else { space = Space(line: from.y, move: move) }
    }
    private func lift(_ from: CGPoint, resizing: Bool) {
        guard let p = picked, let now = read?() else { return }
        lifted = Lifted(from: from, before: now.drawing, isResizing: resizing)
        guard !p.strokes.isEmpty else { return }
        // The rest stays on the canvas. What moves is a picture until it is put down, so even a full page moves smoothly.
        let mine = PKDrawing(strokes: now.drawing.strokes.enumerated().filter { p.strokes.contains($0.offset) }.map(\.element)), area = mine.bounds.insetBy(dx: -2, dy: -2)
        let scale = min(max(traitCollection.displayScale, 1) * max(zoom, 1), 8000 / max(area.width, area.height, 1), (24_000_000 / max(area.width * area.height, 1)).squareRoot())
        traitCollection.performAsCurrent { floating.image = mine.image(from: area, scale: scale) }
        floating.frame = area
        preview?(PKDrawing(strokes: now.drawing.strokes.enumerated().filter { !p.strokes.contains($0.offset) }.map(\.element)))
    }
    private func drag(to q: CGPoint) {
        guard let l = lifted, let p = picked, let page = canvas?.pageSize else { return }
        let size = page.cg, d = CGPoint(x: q.x - l.from.x, y: q.y - l.from.y)
        if let s = space {
            let y = s.move.distance(Double(d.y)), isFull = Double(d.y) > s.move.down
            if isFull, !s.isFull { tell?("No more room on this page") }
            space!.isFull = isFull
            return show(CGAffineTransform(translationX: 0, y: y))
        }
        if l.isTurning {
            let m = CGPoint(x: p.frame.midX, y: p.frame.midY)
            var a = atan2(q.y - m.y, q.x - m.x) - atan2(l.from.y - m.y, l.from.x - m.x)
            // It holds for a moment at every eighth of a turn.
            let near = (a / (.pi / 4)).rounded() * .pi / 4
            if abs(a - near) < 0.06 { a = near }
            return show(CGAffineTransform(translationX: m.x, y: m.y).rotated(by: a).translatedBy(x: -m.x, y: -m.y))
        }
        if l.isResizing {
            let k = Geometry.scale(Rect(p.frame), corner: Double(d.x), Double(d.y), page: page), a = p.frame.origin
            return show(CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: a.x * (1 - k), ty: a.y * (1 - k)))
        }
        // Part of it always stays on the page, or it could not be picked again.
        let keepX = min(20, p.frame.width), keepY = min(20, p.frame.height)
        show(CGAffineTransform(translationX: min(max(d.x, keepX - p.frame.maxX), size.width - keepX - p.frame.minX),
                               y: min(max(d.y, keepY - p.frame.maxY), size.height - keepY - p.frame.minY)))
    }
    private func show(_ t: CGAffineTransform) {
        lifted?.by = t
        slide(t)
        outline()
    }
    private func slide(_ t: CGAffineTransform) {
        floating.show(by: t)
        guard let p = picked, let c = canvas else { return }
        c.items.slide(p.items, t)
        for i in p.items { c.pictures.views[i]?.show(by: t) }
    }
    private func putDown() {
        guard let l = lifted, let p = picked else { return }
        let t = l.by, addedSpace = space != nil, a = Point(p.frame.origin)
        drop()
        guard t != .identity else { preview?(l.before); outline(); return }
        change(p, in: l.before) { $0.transformed(t) } item: { l.isResizing ? $0.scaled(Double(t.a), around: a) : $0.moved(Double(t.tx), Double(t.ty)) }
        if addedSpace { spaceAdded?() } else { showMenu() }
    }
    /// Changes what was picked in one step. It stays picked, unless space was added.
    private func change(_ p: Picked, in d: PKDrawing, ink: (PKStroke) -> PKStroke, item: @escaping (Item) -> Item) {
        let new = p.strokes.isEmpty ? nil : PKDrawing(strokes: d.strokes.enumerated().map { p.strokes.contains($0.offset) ? ink($0.element) : $0.element })
        write?(new) { page in for n in page.items.indices where p.items.contains(page.items[n].id) { page.items[n] = item(page.items[n]) } }
        outline()
    }
    private func restyle(menu shows: Bool = true, ink: (PKStroke) -> PKStroke, item: @escaping (Item) -> Item) {
        guard let p = picked, let now = read?() else { return }
        change(p, in: now.drawing, ink: ink, item: item)
        if shows { showMenu() }
    }

    // MARK: Menu

    func showMenu() {
        guard let f = picked?.frame, let c = canvas else { return }
        pastePlace = nil
        // Below it if there is no room above.
        let top = convert(CGPoint(x: f.midX, y: f.minY - 6 / zoom), to: c)
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: top))
    }
    static var canPaste: Bool { UIPasteboard.general.contains(pasteboardTypes: [Clip.type]) }
    func offerPaste(at p: CGPoint) {
        guard Self.canPaste, let c = canvas else { return }
        pastePlace = p
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: convert(p, to: c)))
    }
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor _: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        if let p = pastePlace { return UIMenu(children: [UIAction(title: "Paste") { [weak self] _ in self?.paste(at: p) }]) }
        guard let p = picked, let now = read?() else { return nil }
        let items = now.page.items.filter { p.items.contains($0.id) }
        let hasLines = !p.strokes.isEmpty || items.contains { if case .shape = $0 { true } else { false } }
        var styles: [UIMenuElement] = []
        if canColor { styles.append(StyleMenu.colors(canvas?.items.colors?() ?? [], other: { [weak self] in self?.chooseColor() }) { [weak self] c in self?.color(c, menu: true) }) }
        if ask != nil { styles.append(UIAction(title: "Ask AI") { [weak self] _ in self?.ask?(p.frame) }) }
        if hasLines { styles.append(StyleMenu.thickness { [weak self] k in self?.restyle { $0.thickened(k) } item: { $0.thickened(k) } }) }
        if !p.strokes.isEmpty {
            styles.append(UIMenu(title: "Convert", children: [
                UIAction(title: "Turn into Typed Text") { [weak self] _ in self?.type(replacing: true) },
                UIAction(title: "Copy as Text") { [weak self] _ in self?.type(replacing: false) },
            ]))
        }
        // First, because the menu hides what does not fit.
        let erase = UIAction(title: p.strokes.isEmpty ? "Delete" : "Erase", attributes: .destructive) { [weak self] _ in self?.deletePicked() }
        return UIMenu(children: [erase] + styles + [
            UIAction(title: "Cut") { [weak self] _ in self?.copyPicked(); self?.deletePicked() },
            UIAction(title: "Copy") { [weak self] _ in self?.copyPicked() },
            UIAction(title: "Duplicate") { [weak self] _ in self?.duplicatePicked() },
        ])
    }
    /// Beside what was picked, never over it, so it can still be dragged.
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor _: UIEditMenuConfiguration) -> CGRect {
        guard let c = canvas else { return .null }
        if let p = pastePlace { return CGRect(origin: convert(p, to: c), size: .zero) }
        return picked.map { convert($0.frame, to: c).insetBy(dx: -14, dy: -14) } ?? .null
    }
    /// Ink, shapes and typed text have a color. Pictures do not.
    var canColor: Bool {
        guard let p = picked, let now = read?() else { return false }
        return !p.strokes.isEmpty || now.page.items.contains { i in p.items.contains(i.id) && { switch i { case .shape, .text: true; default: false } }() }
    }
    /// One step to undo. It stays picked, so another color can be tried.
    func color(_ c: RGBA, menu shows: Bool = false) { restyle(menu: shows) { $0.colored(c) } item: { $0.colored(c) } }
    func chooseColor() {
        guard let p = picked, let c = canvas else { return }
        menu.dismissMenu()
        let v = UIColorPickerViewController()
        v.supportsAlpha = false
        v.delegate = self
        v.modalPresentationStyle = .popover
        v.popoverPresentationController?.sourceView = c
        v.popoverPresentationController?.sourceRect = convert(p.frame, to: c)
        var top = c.window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(v, animated: true)
    }
    func colorPickerViewController(_ v: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        // Not for every place a finger slides over.
        guard !continuously, let p = picked, let now = read?() else { return }
        // On dark paper, PencilKit turns colors around. What was chosen is what should be seen.
        let c = RGBA(Color(uiColor: canvas?.traitCollection.userInterfaceStyle == .dark ? PKInkingTool.convertColor(color, from: .dark, to: .light) : color))
        change(p, in: now.drawing) { $0.colored(c) } item: { $0.colored(c) }
    }
    /// Reads the chosen handwriting. It becomes a text box in the same place, or goes to the clipboard.
    func type(replacing: Bool) {
        guard let p = picked, let now = read?(), let size = canvas?.pageSize.cg else { return }
        let mine = PKDrawing(strokes: now.drawing.strokes.enumerated().filter { p.strokes.contains($0.offset) }.map(\.element))
        Task { [weak self] in
            let lines = await Task.detached(priority: .userInitiated) { HandwritingReader.picture(mine, size).map { HandwritingReader.typed($0.image) } ?? [] }.value
            guard let self else { return }
            guard !lines.isEmpty else { tell?("No words could be read there"); return }
            guard replacing else { AskAI.copyOut(lines.joined(separator: "\n")); tell?("Copied as text"); return }
            // Something else happened meanwhile.
            guard let still = picked, still.strokes == p.strokes, let page = read?(), page.drawing == now.drawing else { return }
            var t = TextBox(frame: Rect(x: p.frame.minX, y: p.frame.minY, width: 0, height: 0), text: lines.joined(separator: "\n"))
            t.size = min(max((Double(p.frame.height) / Double(lines.count) * 0.55).rounded(), 14), 48)
            if let c = mine.strokes.first?.ink.color { t.color = RGBA(Color(uiColor: c.withAlphaComponent(1))) }
            let wide = ItemDrawing.measure(NSAttributedString(string: t.text, attributes: [.font: ItemDrawing.font(t)])).width + 8
            t.frame.width = min(max(Double(wide), 60), max(60, Double(size.width - p.frame.minX) - 8))
            let rest = PKDrawing(strokes: now.drawing.strokes.enumerated().filter { !p.strokes.contains($0.offset) }.map(\.element)), made = t
            forget()
            write?(rest) { $0.items.append(.text(made)) }
            choose([], [made.id])
        }
    }
    private var clip: Clip? {
        guard let p = picked, let now = read?() else { return nil }
        let s = now.drawing.strokes.enumerated().filter { p.strokes.contains($0.offset) }.map(\.element)
        return Clip(ink: s.isEmpty ? nil : PKDrawing(strokes: s).dataRepresentation(), items: now.page.items.filter { p.items.contains($0.id) })
    }
    func copyPicked() {
        guard let c = clip, let d = try? JSONEncoder().encode(c) else { return }
        UIPasteboard.general.setData(d, forPasteboardType: Clip.type)
    }
    func deletePicked() {
        guard let p = picked, let now = read?() else { return }
        forget()
        let rest = p.strokes.isEmpty ? nil : PKDrawing(strokes: now.drawing.strokes.enumerated().filter { !p.strokes.contains($0.offset) }.map(\.element))
        write?(rest) { $0.items.removeAll { p.items.contains($0.id) } }
    }
    func duplicatePicked() { if let c = clip { add(c, by: CGPoint(x: 20, y: 20)) } }
    func paste(at p: CGPoint) {
        pastePlace = nil
        guard let d = UIPasteboard.general.data(forPasteboardType: Clip.type), let c = try? JSONDecoder().decode(Clip.self, from: d) else { return }
        var f = c.ink.flatMap { try? PKDrawing(data: $0) }?.bounds ?? .null
        for i in c.items { f = f.union(i.frame.cg) }
        guard !f.isNull, let size = canvas?.pageSize.cg else { return }
        // Around the place tapped, but on the page.
        let x = min(max(p.x - f.width / 2, 0), max(0, size.width - f.width)), y = min(max(p.y - f.height / 2, 0), max(0, size.height - f.height))
        add(c, by: CGPoint(x: x - f.minX, y: y - f.minY))
    }
    /// Adds copies in front, and picks them.
    private func add(_ c: Clip, by d: CGPoint) {
        guard let now = read?() else { return }
        let ink = (c.ink.flatMap { try? PKDrawing(data: $0) }?.strokes ?? []).map { $0.moved(d) }
        // A picture's file belongs to its own document.
        let items = c.items.filter { if case .image(let p) = $0 { hasFile?(p.file) == true } else { true } }.compactMap { $0.moved(Double(d.x), Double(d.y)).copied }
        guard !ink.isEmpty || !items.isEmpty else { return }
        let first = now.drawing.strokes.count
        forget()
        write?(ink.isEmpty ? nil : PKDrawing(strokes: now.drawing.strokes + ink)) { $0.items += items }
        choose(Set(first..<(first + ink.count)), Set(items.map(\.id)))
    }
}

extension PKStroke {
    func moved(_ d: CGPoint) -> PKStroke {
        var s = self
        s.transform = s.transform.concatenating(CGAffineTransform(translationX: d.x, y: d.y))
        return s
    }
}
extension Item {
    /// The same thing as a new item.
    var copied: Item? {
        switch self {
        case .text(var t): t.id = ItemID(); return .text(t)
        case .math(var m): m.id = ItemID(); return .math(m)
        case .shape(var s): s.id = ItemID(); return .shape(s)
        case .image(var p): p.id = ItemID(); return .image(p)
        case .graph(var g): g.id = ItemID(); return .graph(g)
        default: return nil
        }
    }
}
