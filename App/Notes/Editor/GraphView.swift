import NotesCore
import SwiftUI
import UIKit

/// A graph on the page that can be moved, zoomed, touched and turned. Its bounds are in page units.
final class GraphView: UIView, UIGestureRecognizerDelegate {
    /// The graph was moved, zoomed, turned or changed. `ended` is false while fingers are still down, so a whole gesture can be one undo step.
    var onChange: ((_ graph: Graph, _ ended: Bool) -> Void)?
    var graph: Graph { model.graph }

    @Observable fileprivate final class Model {
        var graph: Graph
        var readings: [ItemID: GraphReading]
        var dark: Bool
        var touch: GraphTouch?
        @ObservationIgnored var area = CGRect.zero
        @ObservationIgnored var turned: ((Double, Double) -> Void)?
        init(_ g: Graph, _ r: [ItemID: GraphReading], _ d: Bool) { graph = g; readings = r; dark = d }
    }
    private struct Root: View {
        let model: Model
        var body: some View {
            GraphPlot(graph: model.graph, readings: model.readings, dark: model.dark, touch: model.touch, onArea: { model.area = $0 }, onTurn: { model.turned?($0, $1) })
        }
    }
    private let model: Model, content: UIView
    private let hold = UILongPressGestureRecognizer(), pan = UIPanGestureRecognizer(), pinch = UIPinchGestureRecognizer()
    private var settle: Task<Void, Never>?

    init(_ g: Graph, _ readings: [ItemID: GraphReading], dark: Bool) {
        let m = Model(g, readings, dark)
        model = m
        content = UIHostingConfiguration { Root(model: m) }.margins(.all, 0).makeContentView()
        super.init(frame: g.frame.cg)
        backgroundColor = .clear
        content.backgroundColor = .clear
        addSubview(content)
        hold.minimumPressDuration = 0.25
        hold.addTarget(self, action: #selector(held))
        pan.minimumNumberOfTouches = 2
        pan.maximumNumberOfTouches = 2
        pan.addTarget(self, action: #selector(panned))
        pinch.addTarget(self, action: #selector(pinched))
        for g in [hold, pan, pinch] { g.delegate = self; addGestureRecognizer(g) }
        m.turned = { [weak self] in self?.turned($0, $1) }
        isAccessibilityElement = true
        accessibilityTraits = .image
        update()
    }
    required init?(coder: NSCoder) { nil }

    /// Call when the page changes. Only what is different is drawn again.
    func show(_ g: Graph, _ readings: [ItemID: GraphReading], dark: Bool) {
        if model.graph != g { model.graph = g }
        let mine = readings.filter { r in g.lines.contains { $0.line == r.key } }
        if model.readings != mine { model.readings = mine }
        if model.dark != dark { model.dark = dark }
        update()
    }
    private var entries: [GraphEntry] { GraphEntry.all(model.graph, model.readings, dark: model.dark) }
    var isSolid: Bool { GraphPlot.isSolid(entries) }
    private func update() {
        // In 2D the gestures here do everything. In 3D the plot turns itself.
        content.isUserInteractionEnabled = isSolid
        hold.isEnabled = !isSolid
        pan.isEnabled = !isSolid
        accessibilityLabel = "Graph of " + entries.map { $0.equation?.text ?? $0.problem ?? "" }.joined(separator: ", ")
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        content.frame = bounds
    }

    private func set(_ ended: Bool, _ body: (inout Graph) -> Void) {
        var g = model.graph
        body(&g)
        guard g != model.graph || ended else { return }
        model.graph = g
        onChange?(g, ended)
    }
    private var area: Rect { Rect(model.area) }

    // MARK: Fingers

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        // Holding a line does not mix with moving the graph.
        if g === hold || other === hold { return other.view.map { !$0.isDescendant(of: self) } ?? true }
        return true
    }
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { g === hold ? touch(at: g.location(in: self)) != nil : true }

    /// The gestures, for the box around a chosen graph. It covers the graph, so it gets the touches.
    var gestures: [UIGestureRecognizer] { isSolid ? [] : [hold, pan, pinch] }
    /// Takes them back.
    func keepGestures() { for g in [hold, pan, pinch] where g.view !== self { addGestureRecognizer(g) } }

    /// The page must not scroll, zoom or turn along with the graph, and the box must not move.
    private func takeOver() {
        var v = superview
        for g in hold.view?.gestureRecognizers ?? [] where hold.view !== self && ![hold, pan, pinch].contains(g) && g is UIPanGestureRecognizer { g.isEnabled = false; g.isEnabled = true }
        while let s = v {
            for g in s.gestureRecognizers ?? [] where g.isEnabled && (g is UIPanGestureRecognizer || g is UIPinchGestureRecognizer) { g.isEnabled = false; g.isEnabled = true }
            v = s.superview
        }
    }
    private func touch(at p: CGPoint) -> GraphTouch? {
        guard !isSolid else { return nil }
        return GraphTouch.nearest(to: Point(p), equations: entries.map { $0.line.isHidden == true ? nil : $0.equation }, view: model.graph.view, area: area, reach: 26)
    }
    @objc private func held() {
        switch hold.state {
        case .began:
            takeOver()
            model.touch = touch(at: hold.location(in: self))
            if model.touch != nil { UISelectionFeedbackGenerator().selectionChanged() }
        case .changed:
            // Stays on the same line, and follows the finger along it.
            let r = area
            guard model.touch != nil, r.width > 0 else { return }
            let x = min(max(Double(hold.location(in: self).x), r.x), r.maxX)
            model.touch?.x = model.graph.view.onGraph(Point(x, r.y), in: r).x
        default: model.touch = nil
        }
        accessibilityValue = model.touch.flatMap { t in entries[t.index].equation?.reading(near: t.x, view: model.graph.view, area: area)?.text }
    }
    @objc private func panned() {
        switch pan.state {
        case .began, .changed:
            if pan.state == .began { takeOver() }
            let d = pan.translation(in: self), r = area
            pan.setTranslation(.zero, in: self)
            guard r.width > 0, r.height > 0 else { return }
            set(false) { $0.view = $0.view.panned(Double(d.x), Double(d.y), in: r) }
        case .ended, .cancelled: end()
        default: break
        }
    }
    @objc private func pinched() {
        switch pinch.state {
        case .began, .changed:
            if pinch.state == .began { takeOver() }
            let k = Double(pinch.scale), r = isSolid ? Rect(bounds) : area, p = isSolid ? r.center : Point(pinch.location(in: self))
            pinch.scale = 1
            guard r.width > 0, r.height > 0, pinch.numberOfTouches > 1 else { return }
            set(false) { $0.view = $0.view.zoomed(k, k, about: p, in: r) }
        case .ended, .cancelled: end()
        default: break
        }
    }
    /// Moving and zooming at once is one step. It ends when the last of the two ends.
    private func end() {
        let busy = [pan, pinch].filter { $0.state == .began || $0.state == .changed }
        if busy.isEmpty { set(true) { _ in } }
    }
    private func turned(_ turn: Double, _ tilt: Double) {
        set(false) { $0.turn = turn; $0.tilt = tilt }
        // Charts does not say when the finger lifts, so a short rest is the end.
        settle?.cancel()
        settle = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.set(true) { _ in }
        }
    }

    /// SwiftUI draws as sharp as this says, so a graph is not blurred when the page is zoomed.
    // UIKit traps if an override is read before its first assignment.
    private var appliedScale: CGFloat?
    func sharpen(_ scale: CGFloat) {
        guard scale.isFinite, scale > 0, appliedScale != scale else { return }
        appliedScale = scale
        traitOverrides.displayScale = scale
    }

    // MARK: Menu

    /// For the menu of the chosen item.
    var actions: [UIMenuElement] {
        let list = entries, equations = list.filter { $0.line.isHidden != true }.compactMap(\.equation), r = area
        var out: [UIMenuElement] = []
        if !isSolid {
            out.append(UIAction(title: "Show All of It") { [weak self] _ in self?.set(true) { $0.view = $0.view.fitting(equations) } })
            out.append(UIAction(title: "Same Scale on Both Axes") { [weak self] _ in if r.width > 0 { self?.set(true) { $0.view = $0.view.equalized(in: r) } } })
        }
        out.append(UIAction(title: "Center on 0, 0") { [weak self] _ in self?.set(true) { $0.view = $0.view.centered } })
        for e in list {
            func change(_ body: @escaping (inout GraphLine) -> Void) -> UIActionHandler {
                { [weak self] _ in self?.set(true) { g in if g.lines.indices.contains(e.id) { body(&g.lines[e.id]) } } }
            }
            let hidden = e.line.isHidden == true
            var items: [UIMenuElement] = [UIAction(title: hidden ? "Show" : "Hide", handler: change { $0.isHidden = hidden ? nil : true })]
            if list.count > 1 { items.append(UIAction(title: "Remove from Graph", attributes: .destructive) { [weak self] _ in self?.set(true) { g in if g.lines.indices.contains(e.id) { g.lines.remove(at: e.id) } } }) }
            let colors = zip(GraphColors.names, GraphColors.light).map { name, hex in
                UIAction(title: name, image: UIImage(systemName: "circle.fill")?.withTintColor(UIColor(hex: hex), renderingMode: .alwaysOriginal), handler: change { $0.color = RGBA(hex: hex) })
            }
            items.append(UIMenu(title: "Color", children: colors))
            out.append(UIMenu(title: e.equation?.text ?? "Line \(e.id + 1)", children: items))
        }
        return out
    }
}
