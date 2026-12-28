import NotesCore
import PencilKit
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
final class LassoLayer: UIView, UIEditMenuInteractionDelegate {
    private struct Picked { var strokes: Set<Int>, items: Set<ItemID>, frame: CGRect }
    private struct Lifted { var from: CGPoint, by = CGPoint.zero, before: PKDrawing }

    weak var canvas: PageCanvas?
    /// The page as it is now. Nil if it cannot be changed.
    var read: (() -> (drawing: PKDrawing, page: Page)?)?
    /// Changes the page in one step. No drawing means the ink stays as it is.
    var write: ((PKDrawing?, @escaping (inout Page) -> Void) -> Void)?
    /// Shows ink on the canvas without changing the document.
    var preview: ((PKDrawing) -> Void)?
    var hasFile: ((FileID) -> Bool)?

    private var picked: Picked?, lifted: Lifted?, loop: [CGPoint] = [], pastePlace: CGPoint?
    private let line = CAShapeLayer(), floating = UIImageView()
    lazy var menu = UIEditMenuInteraction(delegate: self)
    var zoom: CGFloat = 1 { didSet { if zoom != oldValue { outline() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        addSubview(floating)
        line.fillColor = nil
        line.strokeColor = Theme.accentUI.cgColor
        layer.addSublayer(line)
        accessibilityLabel = "Selection"
    }
    required init?(coder: NSCoder) { nil }

    var isPicking: Bool { picked != nil }
    override var accessibilityFrame: CGRect {
        get { UIAccessibility.convertToScreenCoordinates(picked?.frame ?? .zero, in: self) }
        set {}
    }
    /// A little room around it, so thin things can be grabbed.
    func contains(_ p: CGPoint) -> Bool { picked?.frame.insetBy(dx: -12 / zoom, dy: -12 / zoom).contains(p) ?? false }
    private func outline() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        line.lineWidth = 1.5 / zoom
        line.lineDashPattern = [NSNumber(value: Double(6 / zoom)), NSNumber(value: Double(4 / zoom))]
        let path = UIBezierPath()
        if let p = picked {
            let f = p.frame.offsetBy(dx: lifted?.by.x ?? 0, dy: lifted?.by.y ?? 0).insetBy(dx: -4 / zoom, dy: -4 / zoom)
            path.append(UIBezierPath(roundedRect: f, cornerRadius: 3 / zoom))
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
        lifted = nil
        floating.image = nil
        slide(.zero)
    }

    // MARK: Drawing the loop, and dragging

    @objc func dragged(_ g: LassoGesture) {
        guard let c = canvas else { return }
        let p = g.points.map { CGPoint(x: $0.x / c.zoomScale, y: $0.y / c.zoomScale) }
        switch g.state {
        case .began, .changed:
            guard let first = p.first, let last = p.last else { return }
            if g.state == .began {
                menu.dismissMenu()
                if contains(first) { lift(first) } else { clear(); c.items.select(nil) }
            }
            if lifted != nil { drag(to: last) } else { loop = p; outline() }
        case .ended:
            if lifted != nil { putDown() } else { pick() }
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
            let q = s.points(every: 4)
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
        var f = CGRect.null
        for (n, s) in now.drawing.strokes.enumerated() where strokes.contains(n) { f = f.union(s.renderBounds) }
        for i in now.page.items where items.contains(i.id) { f = f.union(c.items.frame(of: i)) }
        picked = Picked(strokes: strokes, items: items, frame: f)
        outline()
        if shows { showMenu() }
    }
    private func lift(_ from: CGPoint) {
        guard let p = picked, let now = read?() else { return }
        lifted = Lifted(from: from, before: now.drawing)
        guard !p.strokes.isEmpty else { return }
        // The rest stays on the canvas. What moves is a picture until it is put down, so even a full page moves smoothly.
        let mine = PKDrawing(strokes: now.drawing.strokes.enumerated().filter { p.strokes.contains($0.offset) }.map(\.element)), area = mine.bounds.insetBy(dx: -2, dy: -2)
        let scale = min(max(traitCollection.displayScale, 1) * max(zoom, 1), 8000 / max(area.width, area.height, 1))
        traitCollection.performAsCurrent { floating.image = mine.image(from: area, scale: scale) }
        floating.frame = area
        preview?(PKDrawing(strokes: now.drawing.strokes.enumerated().filter { !p.strokes.contains($0.offset) }.map(\.element)))
    }
    private func drag(to q: CGPoint) {
        guard let l = lifted, let p = picked, let size = canvas?.pageSize.cg else { return }
        // Part of it always stays on the page, or it could not be picked again.
        let keepX = min(20, p.frame.width), keepY = min(20, p.frame.height)
        lifted!.by = CGPoint(x: min(max(q.x - l.from.x, keepX - p.frame.maxX), size.width - keepX - p.frame.minX),
                             y: min(max(q.y - l.from.y, keepY - p.frame.maxY), size.height - keepY - p.frame.minY))
        slide(lifted!.by)
        outline()
    }
    private func slide(_ d: CGPoint) {
        let t = CGAffineTransform(translationX: d.x, y: d.y)
        floating.transform = t
        guard let p = picked, let c = canvas else { return }
        c.items.slide(p.items, t)
        for i in p.items { c.pictures.views[i]?.transform = t }
    }
    private func putDown() {
        guard let l = lifted, let p = picked else { return }
        let d = l.by
        drop()
        guard d != .zero else { preview?(l.before); outline(); return }
        picked!.frame = p.frame.offsetBy(dx: d.x, dy: d.y)
        let new = p.strokes.isEmpty ? nil : PKDrawing(strokes: l.before.strokes.enumerated().map { p.strokes.contains($0.offset) ? $0.element.moved(d) : $0.element })
        let keep = picked
        write?(new) { page in for n in page.items.indices where p.items.contains(page.items[n].id) { page.items[n] = page.items[n].moved(Double(d.x), Double(d.y)) } }
        picked = keep
        outline()
        showMenu()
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
        guard picked != nil else { return nil }
        return UIMenu(children: [
            UIAction(title: "Cut") { [weak self] _ in self?.copyPicked(); self?.deletePicked() },
            UIAction(title: "Copy") { [weak self] _ in self?.copyPicked() },
            UIAction(title: "Duplicate") { [weak self] _ in self?.duplicatePicked() },
            UIAction(title: "Delete", attributes: .destructive) { [weak self] _ in self?.deletePicked() },
        ])
    }
    /// Beside what was picked, never over it, so it can still be dragged.
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor _: UIEditMenuConfiguration) -> CGRect {
        guard let c = canvas else { return .null }
        if let p = pastePlace { return CGRect(origin: convert(p, to: c), size: .zero) }
        return picked.map { convert($0.frame, to: c).insetBy(dx: -14, dy: -14) } ?? .null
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
