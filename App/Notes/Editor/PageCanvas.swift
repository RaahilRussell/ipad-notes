import NotesCore
import PencilKit
import UIKit

/// The writing surface. The drawing is always in page units, and zoom scales it to the screen.
/// Turning the iPad therefore never changes the ink. The layering follows OpenLeaf's canvas (GPL-3.0).
final class PageCanvas: PKCanvasView {
    let paper = PaperView(), pictures = PicturesView(), marks = FindMarksView(), items = ItemsView(), math = WrittenMathView(), spelling = SpellingView(), replay = ReplayView(), lasso = LassoLayer(), lassoGesture = LassoGesture()
    var pageSize = PageSize.letter { didSet { if pageSize != oldValue { fitted = .zero; if isInStack { placed = 0 }; setNeedsLayout() } } }
    /// Room kept clear for the floating tool menu.
    var topRoom: CGFloat = 64 {
        didSet {
            // Keeps the zoom and place when another tool is chosen.
            guard topRoom != oldValue, !isInStack else { return }
            let atTop = contentOffset.y <= -contentInset.top + 1
            contentInset.top = topRoom
            if atTop { contentOffset.y = -topRoom }
        }
    }
    var onZoom: ((CGFloat) -> Void)?
    private(set) var fit: CGFloat = 1
    private var fitted = CGSize.zero, placed: CGFloat = 0
    /// One of several pages under one another. The stack owns the zoom and the place, and this is a window onto its page.
    private(set) var isInStack = false
    func joinStack() {
        isInStack = true
        isScrollEnabled = false
        alwaysBounceVertical = false
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInset = .zero
    }
    /// Typing asks every scroll view around it to move. Only the stack may.
    override func scrollRectToVisible(_ r: CGRect, animated: Bool) { if !isInStack { super.scrollRectToVisible(r, animated: animated) } }
    /// Shows the part of the page that begins at `corner`, in screen points.
    func show(from corner: CGPoint, zoom z: CGFloat, fit f: CGFloat) {
        if fit != f { fit = f; paper.fit = f }
        if zoomScale != z || minimumZoomScale != z || maximumZoomScale != z {
            minimumZoomScale = min(z, zoomScale)
            maximumZoomScale = max(z, zoomScale)
            zoomScale = z
            minimumZoomScale = z
            maximumZoomScale = z
            pinchGestureRecognizer?.isEnabled = false
            place()
            zoomEnded()
        }
        if contentOffset != corner { contentOffset = corner }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityIdentifier = "Canvas"      // so that the screen tests can put fingers on the page
        backgroundColor = .clear
        isOpaque = false
        contentInsetAdjustmentBehavior = .never
        alwaysBounceVertical = true
        bouncesZoom = true
        addSubview(paper)
        addSubview(pictures)
        pictures.isUserInteractionEnabled = false
        addSubview(marks)
        addSubview(replay)
        replay.layer.zPosition = 0.5
        addSubview(items)
        items.layer.zPosition = 1
        addSubview(math)
        math.layer.zPosition = 1
        addSubview(spelling)
        spelling.layer.zPosition = 1
        lasso.canvas = self
        lasso.layer.zPosition = 2
        addSubview(lasso)
        addInteraction(lasso.menu)
        lassoGesture.addTarget(lasso, action: #selector(LassoLayer.dragged))
        lassoGesture.isEnabled = false
        addGestureRecognizer(lassoGesture)
        panGestureRecognizer.require(toFail: lassoGesture)
        // A drag on the chosen item moves it, and does not draw or scroll.
        drawingGestureRecognizer.require(toFail: items.move)
        panGestureRecognizer.require(toFail: items.move)
    }
    required init?(coder: NSCoder) { nil }

    /// The document has one undo list for everything, so PencilKit must not keep another.
    override var undoManager: UndoManager? { nil }
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }

    /// PencilKit answers a finger's tap with its own Paste menu, which took the keyboard away from new text at once.
    /// So touches that cannot draw go to the page itself. The app has its own menus.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let found = super.hitTest(point, with: event)
        guard let hit = found, hit !== self else { return found }
        for ours in [items, lasso, pictures] as [UIView] where hit.isDescendant(of: ours) { return hit }
        let touches = event?.allTouches ?? []
        let isFinger = !touches.isEmpty && !touches.contains { $0.type == .pencil }
        return !isDrawingEnabled || (drawingPolicy == .pencilOnly && isFinger) ? self : hit
    }

    /// PencilKit describes only the ink, so VoiceOver would never find typed text and math.
    override var accessibilityElements: [Any]? {
        get { (super.accessibilityElements ?? []) + pictures.subviews + items.spoken + math.spoken + (spelling.accessibilityElements ?? []) + (lasso.isAccessibilityElement ? [lasso] : []) }
        set { super.accessibilityElements = newValue }
    }

    /// How big the page looks: 1 means it fills the width.
    var relativeZoom: CGFloat { zoomScale / fit }
    /// Hands over ink that has not reached the document yet.
    var flush: (() -> Void)?
    /// Hears of a new tool at once. SwiftUI passes it on a moment later, and a quick writer could begin with the old one.
    var toolChosen: ((ToolState) -> Void)?
    /// Shows what the document holds now, without waiting for SwiftUI. Ink drawn before that would go to a page that is gone.
    var catchUp: (() -> Void)?
    /// Drops a stroke that is still being drawn, and hands over the finished ones.
    var settle: (() -> Void)?
    /// The sound has moved on, or began or ended.
    var replayChanged: (() -> Void)?
    /// Call before leaving a page, a document or the app.
    func finishEditing() { items.finishEditing(); flush?() }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 60, bounds.height > 60 else { return }
        if fitted != bounds.size, !isInStack { refit() }
        place()
    }

    private func refit() {
        let first = fitted == .zero, relative = first ? 1 : relativeZoom
        fitted = bounds.size
        let page = pageSize.cg
        fit = min((bounds.width - 40) / page.width, 1000 / page.width)
        let whole = min(fit, (bounds.height - topRoom - 20) / page.height)
        minimumZoomScale = max(0.1, min(fit, whole))
        maximumZoomScale = fit * 4
        paper.fit = fit
        zoomScale = min(max(fit * relative, minimumZoomScale), maximumZoomScale)
        placed = 0
        place()
        if first { contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top) }
        // Not in every layout: scroll indicators also want to be in front, and the two would never settle.
        bringSubviewToFront(items)
        zoomEnded()
        // The keyboard may have covered what is being typed.
        if let r = items.editorFrame { scrollRectToVisible(convert(r, from: items).insetBy(dx: -20, dy: -20), animated: false) }
    }

    private func place() {
        let z = zoomScale, page = pageSize.cg
        if subviews.first !== paper || subviews[1] !== pictures || subviews[2] !== marks { sendSubviewToBack(marks); sendSubviewToBack(pictures); sendSubviewToBack(paper) }
        guard z != placed else { return }
        placed = z
        for v in [paper, pictures, marks, items, math, spelling, replay, lasso] as [UIView] {
            v.transform = .identity
            v.bounds = CGRect(origin: .zero, size: page)
            v.center = CGPoint(x: page.width * z / 2, y: page.height * z / 2)
            v.transform = CGAffineTransform(scaleX: z, y: z)
        }
        contentSize = CGSize(width: page.width * z, height: page.height * z)
        if !isInStack {
            let side = max(20, (bounds.width - contentSize.width) / 2)
            contentInset = UIEdgeInsets(top: topRoom, left: side, bottom: 80, right: side)
        }
        paper.zoom = z
        lasso.zoom = z
        (replay.zoom, replay.fit) = (z, fit)
        onZoom?(relativeZoom)
    }
    func zoomEnded() { items.sharpen(zoom: zoomScale); math.sharpen(zoom: zoomScale) }

    func setRelativeZoom(_ r: CGFloat) {
        let z = min(max(r * fit, minimumZoomScale), maximumZoomScale)
        // Keep the middle of the screen where it is.
        let middle = CGPoint(x: (contentOffset.x + bounds.width / 2) / zoomScale, y: (contentOffset.y + bounds.height / 2) / zoomScale)
        zoomScale = z
        place()
        let x = middle.x * z - bounds.width / 2, y = middle.y * z - bounds.height / 2
        contentOffset = CGPoint(x: min(max(x, -contentInset.left), max(-contentInset.left, contentSize.width + contentInset.right - bounds.width)),
                                y: min(max(y, -contentInset.top), max(-contentInset.top, contentSize.height + contentInset.bottom - bounds.height)))
        zoomEnded()
    }
    /// The middle of what is on screen, in page units.
    var middle: CGPoint { CGPoint(x: (contentOffset.x + bounds.width / 2) / zoomScale, y: (contentOffset.y + bounds.height / 2) / zoomScale) }
    var seek: ((CGRect) -> Void)?
    /// Shows what a search found, and moves to the match it is at.
    func show(_ f: FoundMarks, go: () -> Bool) {
        guard f != marks.shown else { return }
        marks.shown = f
        guard let r = f.place, go() else { return }
        // Among other pages, the page itself never scrolls.
        if isInStack { seek?(r); return }
        let z = zoomScale
        scrollRectToVisible(CGRect(x: r.minX * z, y: r.minY * z, width: r.width * z, height: r.height * z).insetBy(dx: -40, dy: -90), animated: !UIAccessibility.isReduceMotionEnabled)
    }
    func showTop() { if !isInStack { contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top) } }

    /// Page units for a touch in this view.
    func pagePoint(_ g: UIGestureRecognizer) -> CGPoint {
        let p = g.location(in: self)
        return CGPoint(x: p.x / zoomScale, y: p.y / zoomScale)
    }
    /// Ends the stroke being drawn without keeping it.
    func cancelStroke() {
        drawingGestureRecognizer.isEnabled = false
        drawingGestureRecognizer.isEnabled = true
    }
}

/// Follows the fingers on the page and never claims them. The Pencil does not count as a finger.
final class FingerWatch: UIGestureRecognizer {
    /// Called when another finger lands.
    var joined: (() -> Void)?
    private var starts: [UITouch: CGPoint] = [:], firstAt = 0.0, pencils: Set<UITouch> = []
    /// Two or more fingers that landed almost at once, and no Pencil. A palm beside the Pencil, or a finger that comes late, is not this.
    private(set) var areTogether = false
    /// Whether any of the fingers has gone further than a tap does.
    private(set) var haveMoved = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for t in touches {
            if t.type == .pencil { pencils.insert(t); continue }
            if starts.isEmpty { firstAt = t.timestamp; haveMoved = false }
            starts[t] = t.location(in: nil)
        }
        // The other finger can be beside the page, such as on the toolbar.
        let down = (event.allTouches ?? touches).filter { $0.phase != .ended && $0.phase != .cancelled }, now = touches.first?.timestamp ?? 0
        if down.count > 1, now - firstAt < 0.25 { areTogether = true }
        if !pencils.isEmpty || down.contains(where: { $0.type == .pencil }) { areTogether = false }
        if areTogether { joined?() }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        for t in touches { if let s = starts[t] { let p = t.location(in: nil); if hypot(p.x - s.x, p.y - s.y) > 20 { haveMoved = true } } }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
    private func lift(_ touches: Set<UITouch>) {
        for t in touches { starts[t] = nil; pencils.remove(t) }
        if starts.isEmpty && pencils.isEmpty { state = .failed }
    }
    override func reset() { starts = [:]; pencils = []; areTogether = false }
}

/// Lets the zoom buttons and the app reach the canvas on screen.
@MainActor @Observable final class CanvasLink {
    /// The page's canvas. When scrolling through pages, the one of the page the number shows.
    @ObservationIgnored weak var canvas: PageCanvas?
    /// Set while scrolling through pages.
    @ObservationIgnored weak var stack: PageStackView?
    private var all: [PageCanvas] { stack?.canvases ?? [canvas].compactMap { $0 } }
    var isEditing: Bool { all.contains { $0.items.isEditing } }
    func finishEditing() { all.forEach { $0.finishEditing() } }
    func settle() { all.forEach { $0.settle?() } }
    func toolChosen(_ t: ToolState) { all.forEach { $0.toolChosen?(t) }; stack?.toolChosen(t) }
    func catchUp() { if let stack { stack.sync() } else { canvas?.catchUp?() } }
    func replayChanged() { all.forEach { $0.replayChanged?() } }
    var zoom: CGFloat = 1
    /// Insert Space is on, for one drag.
    var addsSpace = false
    /// What pops out of the chosen pen or eraser, and the tools at the tip of the Pencil, in the window.
    var showsStyle = false
    var tip: CGPoint?
    func closeMenus() { if showsStyle { showsStyle = false }; if tip != nil { tip = nil } }
    func step(_ by: CGFloat) {
        let z = (zoom * 100 + by * 100).rounded() / 100
        if let stack { stack.setRelativeZoom(z) } else { canvas?.setRelativeZoom(z) }
    }
    func fit() {
        if let stack { stack.setRelativeZoom(1); stack.showTop(); return }
        canvas?.setRelativeZoom(1)
        canvas?.showTop()
    }
}

// MARK: - Ink helpers

extension PKDrawing {
    /// The same strokes in a new drawing. PencilKit can bring undone strokes back with the next one if it is given an earlier state of a drawing it has shown.
    var fresh: PKDrawing { PKDrawing(strokes: strokes) }
}

extension ToolState {
    var pencilKitTool: PKTool {
        switch tool {
        case .eraser:
            if eraser == .stroke { return PKEraserTool(.vector) }
            let r = PKEraserTool.EraserType.fixedWidthBitmap.validWidthRange
            return PKEraserTool(.fixedWidthBitmap, width: min(max(eraserWidth, r.lowerBound), r.upperBound))
        default:
            let type: PKInkingTool.InkType = switch kind {
            case .pencil: .pencil
            case .highlighter: .marker
            case .pen:
                switch penType {
                case .ball: .pen
                case .fountain: .fountainPen
                case .brush: .watercolor
                case .crayon: .crayon
                case .monoline: .monoline
                }
            }
            let r = type.validWidthRange
            // The brush and crayon start much wider, so their widths are scaled up. Otherwise all three would look the same.
            let usual = Self.defaultStyles[kind]?.widths ?? [1, 1], k = r.lowerBound > usual[1] ? r.lowerBound / usual[0] : 1
            return PKInkingTool(type, color: style.color.ui, width: min(max(style.width * k, r.lowerBound), r.upperBound))
        }
    }
    /// The Pencil draws something, so one finger must not turn the page while fingers draw too.
    var draws: Bool { leavesInk || tool == .lasso }
    /// PencilKit's own tools. The lasso is ours.
    var leavesInk: Bool { tool == .writing || tool == .eraser }
}

extension PKStroke {
    var kind: WritingKind {
        switch ink.inkType {
        case .pencil: .pencil
        case .marker: .highlighter
        default: .pen
        }
    }
    /// Points along the stroke, in page units.
    func points(every step: CGFloat) -> [Point] {
        path.interpolatedPoints(by: .distance(step)).map { Point($0.location.applying(transform)) }
    }
}

enum InkRules {
    static func mayScribble(_ s: PKStroke?) -> Bool { s.map { let p = $0.points(every: 6); return Geometry.isScribble(p) || Geometry.isZigzag(p) } ?? false }
    /// What a stroke covers if it is a scribble. Otherwise nil.
    static func scribbleArea(_ s: PKStroke?) -> Rect? {
        guard let p = s?.points(every: 6), Geometry.isScribble(p) else { return nil }
        return Rect(around: p)?.grown(by: 4)
    }
    /// If the last stroke scratches out others, returns the drawing without them. Otherwise nil.
    static func scribble(_ d: PKDrawing) -> PKDrawing? {
        let isPlain = scribbleArea(d.strokes.last) != nil
        guard let path = d.strokes.last?.points(every: 6), isPlain || Geometry.isZigzag(path), let area = Rect(around: path)?.grown(by: 4) else { return nil }
        // The dot of an i can be just outside.
        let wide = area.grown(by: area.height * 0.3)
        var hits = 0, isShading = false
        let kept = d.strokes.dropLast().filter { s in
            guard s.renderBounds.intersects(wide.cg) else { return true }
            let q = s.points(every: 4), b = s.renderBounds
            if max(b.width, b.height) < area.height * 0.25 { return !q.allSatisfy(wide.contains) }
            // Most of a stroke must be under the scribble before it goes.
            guard Double(q.filter(area.contains).count) >= 0.6 * Double(max(q.count, 1)) else { return true }
            if !isPlain, s.kind != .highlighter {
                hits += Geometry.crossings(path, q)
                // A ring or box as large as the strokes in it is being filled in.
                if let f = q.first, let l = q.last, max(b.width, b.height) > 40, f.distance(to: l) < 0.25 * max(b.width, b.height), b.width > area.width * 0.8, b.height > area.height * 0.8 { isShading = true }
            }
            return false
        }
        // Up and down is only a scribble where it goes across writing. Over a highlight it may be a word.
        guard isPlain || hits >= 4 && !isShading else { return nil }
        // It covered nothing, so it was only drawing.
        return kept.count < d.strokes.count - 1 ? PKDrawing(strokes: kept) : nil
    }

    /// Clean shapes that the last stroke scratches out.
    static func scribbled(_ d: PKDrawing, _ items: [Item]) -> Set<ItemID> {
        guard let area = scribbleArea(d.strokes.last) else { return [] }
        return Set(items.filter { i in
            guard case .shape(let s) = i else { return false }
            let q = s.outline(every: 4)
            return Double(q.filter(area.contains).count) >= 0.6 * Double(max(q.count, 1))
        }.map(\.id))
    }
    /// Clean shapes that the eraser went over. A see-through one was drawn with the highlighter.
    static func erased(_ track: [Point], _ t: ToolState, _ items: [Item]) -> Set<ItemID> {
        let reach = (t.eraser == .precise ? t.eraserWidth / 2 : 4)
        return Set(items.filter { i in
            guard case .shape(let s) = i, t.erases.contains(s.color.alpha < 1 ? .highlighter : .pen) else { return false }
            return s.isTouched(by: track, reach: reach + s.width / 2)
        }.map(\.id))
    }
    /// True if every stroke the eraser may touch is just as it was.
    static func isSame(_ a: PKDrawing, _ b: PKDrawing, _ kinds: Set<WritingKind>) -> Bool {
        let x = a.strokes.filter { kinds.contains($0.kind) }, y = b.strokes.filter { kinds.contains($0.kind) }
        return x.count == y.count && zip(x, y).allSatisfy { $0.path.creationDate == $1.path.creationDate && $0.path.count == $1.path.count && $0.renderBounds == $1.renderBounds && $0.mask?.bounds == $1.mask?.bounds }
    }

    /// Puts back strokes the eraser was not allowed to touch.
    static func protect(_ before: PKDrawing, _ after: PKDrawing, erases: Set<WritingKind>) -> PKDrawing? {
        let kept = before.strokes.filter { !erases.contains($0.kind) }
        guard !kept.isEmpty else { return nil }
        // Pieces of an erased stroke keep its date and its place among the others. Pasted ink keeps its old date, so dates alone do not give the order.
        var left = after.strokes.filter { erases.contains($0.kind) }[...], all: [PKStroke] = []
        for s in before.strokes {
            guard erases.contains(s.kind) else { all.append(s); continue }
            while let piece = left.first, piece.path.creationDate == s.path.creationDate { all.append(piece); left.removeFirst() }
        }
        return PKDrawing(strokes: all + left)
    }
}
