import NotesCore
import UIKit

/// The slider always starts in the middle. A drag keeps the original number's precision.
private final class NumberBar: UIInputView {
    let slider = UISlider(), label = UILabel()
    var drag: (source: String, number: ScrubNumber, group: String)?
    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 48), inputViewStyle: .keyboard)
        autoresizingMask = .flexibleWidth
        label.font = .monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        label.textAlignment = .center
        slider.minimumValue = -20
        slider.maximumValue = 20
        slider.value = 0
        slider.accessibilityLabel = "Adjust number"
        slider.tintColor = Theme.accentUI
        let row = UIStackView(arrangedSubviews: [label, slider])
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -16),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.widthAnchor.constraint(equalToConstant: 104)
        ])
    }
    required init?(coder: NSCoder) { nil }

    func nearest(_ v: UITextView) -> ScrubNumber? {
        guard v.markedTextRange == nil, let line = v.text else { return nil }
        let caret = v.selectedRange.location
        func distance(_ n: ScrubNumber) -> Int {
            let r = NSRange(n.range, in: line)
            return max(0, r.location - caret, caret - NSMaxRange(r))
        }
        return NumberScrub.numbers(in: line).min { distance($0) < distance($1) }
    }
    func refresh(_ v: UITextView) {
        guard drag == nil else { return }
        let number = nearest(v)
        slider.isEnabled = number != nil
        label.text = number.map { String(v.text[$0.range]) } ?? "Type a number"
        slider.accessibilityValue = label.text
    }
}

/// Escape on an attached keyboard ends typing.
private final class TypingView: UITextView {
    var done: (() -> Void)?
    /// Typing in it is over. The system must not go back to it.
    var isOver = false
    override var canBecomeFirstResponder: Bool { !isOver && super.canBecomeFirstResponder }
    override var keyCommands: [UIKeyCommand]? {
        let k = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(end))
        k.wantsPriorityOverSystemBehavior = true
        return [k]
    }
    @objc private func end() { done?() }
}

/// TEMPORARY: finds out why the keyboard comes back with a menu.
@MainActor enum Probe {
    static let way = Int(ProcessInfo.processInfo.environment["NOTES_PROBE"] ?? "") ?? 6
    static var watch: NSObjectProtocol?, lines = ""
    static weak var found: UIResponder?
    static func say(_ s: String) {
        lines += "way \(way) " + s + "\n"
        try? FileManager.default.createDirectory(atPath: "/tmp/notes-pictures", withIntermediateDirectories: true)
        try? lines.write(toFile: "/tmp/notes-pictures/probe-\(way).txt", atomically: true, encoding: .utf8)
    }
    static func first() -> String {
        found = nil
        UIApplication.shared.sendAction(#selector(UIResponder.probeFirst), to: nil, from: nil, for: nil)
        guard let f = found else { return "none" }
        var c: [String] = [], r: UIResponder? = f
        while let x = r, c.count < 5 { c.append(String(describing: type(of: x))); r = x.next }
        return c.joined(separator: " < ")
    }
    fileprivate static func close(_ v: TypingView) {
        if watch == nil {
            watch = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { say("SHOW first: \(first())"); say(Thread.callStackSymbols.dropFirst(3).prefix(45).map { $0.split(separator: " ", omittingEmptySubsequences: true).dropFirst().filter { !$0.hasPrefix("0x") }.joined(separator: " ").prefix(150).description }.joined(separator: "\n   ")) }
            }
        }
        say("CLOSE first: \(first())")
        v.delegate = nil
        switch way {
        case 0:
            v.inputAccessoryView = nil; v.resignFirstResponder(); v.isEditable = false; v.isSelectable = false; v.removeFromSuperview()
        case 1:
            v.isHidden = true; v.resignFirstResponder(); v.isOver = true
            Task { try? await Task.sleep(for: .seconds(0.8)); v.removeFromSuperview() }
        case 2:
            v.inputAccessoryView = nil; v.inputView = UIView(); v.reloadInputViews()
            v.resignFirstResponder(); v.isOver = true; v.removeFromSuperview()
        case 3:
            v.window?.endEditing(true); v.isOver = true
            DispatchQueue.main.async { v.removeFromSuperview() }
        case 5:
            let w = v.window; v.resignFirstResponder(); v.isOver = true; v.removeFromSuperview(); w?.endEditing(true)
        case 6:
            let w = v.window; v.resignFirstResponder(); v.isOver = true; v.removeFromSuperview(); w?.endEditing(true)
            DispatchQueue.main.async { w?.endEditing(true) }
        case 7:
            let c = v.superview?.superview; v.isOver = true; say("canvas took it: \(c?.becomeFirstResponder() ?? false)"); v.resignFirstResponder(); v.removeFromSuperview()
        default:
            let s = v.superview; v.resignFirstResponder(); v.isOver = true; v.removeFromSuperview()
            let d = Dummy(); s?.addSubview(d); d.becomeFirstResponder(); d.resignFirstResponder(); d.removeFromSuperview()
        }
        say("CLOSED first: \(first())")
        Task { try? await Task.sleep(for: .seconds(1)); say("LATER first: \(first())") }
    }
    private final class Dummy: UIView { override var canBecomeFirstResponder: Bool { true } }
}
extension UIResponder { @objc fileprivate func probeFirst() { Probe.found = self } }

/// Everything that changes how an item looks.
private struct Look: Equatable { var item: Item, result: String, dark: Bool, typing: Bool }

/// Draws one item, and stays sharp when zoomed.
private final class ItemView: UIView {
    var item: Item, result: LineResult?, dark: Bool, hidesSource = false, look: Look?
    init(_ i: Item) {
        item = i
        dark = false
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.translateBy(x: -frame.minX, y: -frame.minY)
        ItemDrawing.draw(item, result, dark: dark, hideSource: hidesSource, in: ctx)
    }
}

/// The box around a chosen item. Drag it to move; drag the corner to resize.
final class SelectionBox: UIView {
    let handle = UIView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.borderColor = Theme.accentUI.cgColor
        layer.cornerRadius = 3
        handle.backgroundColor = Theme.accentUI
        handle.isAccessibilityElement = true
        handle.accessibilityLabel = "Resize"
        addSubview(handle)
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { nil }
    /// Keeps the line and handle the same size on screen at any zoom.
    func fit(zoom: CGFloat) {
        layer.borderWidth = 1.5 / zoom
        let n = 14 / zoom
        handle.frame = CGRect(x: bounds.maxX - n / 2, y: bounds.maxY - n / 2, width: n, height: n)
        handle.layer.cornerRadius = n / 2
    }
    var zoom: CGFloat = 1
    /// A 3D graph is turned by dragging inside. The edge still moves it.
    var isOpen = false
    /// Around text being typed: only the edge moves it, and the text takes the other touches.
    var isTyping = false
    func isOnHandle(_ p: CGPoint) -> Bool { !handle.isHidden && hypot(p.x - bounds.maxX, p.y - bounds.maxY) < 26 / zoom }
    override func point(inside p: CGPoint, with event: UIEvent?) -> Bool {
        if isTyping { return bounds.insetBy(dx: -18 / zoom, dy: -18 / zoom).contains(p) && !bounds.insetBy(dx: 4, dy: 4).contains(p) }
        return bounds.insetBy(dx: -10 / zoom, dy: -10 / zoom).contains(p) && !(isOpen && bounds.insetBy(dx: 18 / zoom, dy: 18 / zoom).contains(p)) || isOnHandle(p)
    }
}

/// Typed text, math and shapes, above the ink. Its bounds are in page units.
final class ItemsView: UIView, UITextViewDelegate, UIEditMenuInteractionDelegate {
    /// Changes the page. The group makes a run of changes one undo step.
    var change: ((_ group: String?, _ body: (inout Page) -> Void) -> Void)?
    var endGroup: (() -> Void)?
    /// Asks about a part of the page.
    var ask: ((CGRect) -> Void)?
    /// Colors to offer for what is chosen.
    var colors: (() -> [RGBA])?
    /// How new text looks, and what to call when older text is opened.
    var style: (() -> TypingStyle)?, typing: ((TextBox) -> Void)?
    private(set) var page = Page()
    private(set) var selected: ItemID?
    private var results: [ItemID: LineResult] = [:], dark = false, zoom: CGFloat = 1
    private var views: [ItemID: ItemView] = [:], graphs: [ItemID: GraphView] = [:], readings: [ItemID: GraphReading] = [:]
    var degrees = false
    let box = SelectionBox(), move = UIPanGestureRecognizer()
    private var editor: UITextView?, editing: ItemID?
    /// A box just opened. It joins the page with its first letter, so an empty one leaves no trace.
    private var draft: Item?
    private var start: (item: Item, resizing: Bool)?
    private lazy var menu = UIEditMenuInteraction(delegate: self)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        box.isHidden = true
        addSubview(box)
        move.addTarget(self, action: #selector(moved))
        move.maximumNumberOfTouches = 1
        box.addGestureRecognizer(move)
        box.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(boxTapped)))
        addInteraction(menu)
    }
    required init?(coder: NSCoder) { nil }

    // Touches go through to the canvas unless they land on the box or the text being typed.
    override func hitTest(_ p: CGPoint, with event: UIEvent?) -> UIView? {
        let v = super.hitTest(p, with: event)
        return v === self ? nil : v
    }

    func isShowing(_ p: Page, dark d: Bool) -> Bool { p == page && d == dark }
    func show(_ p: Page, results r: [ItemID: LineResult], dark d: Bool) {
        if p.id != page.id { finishEditing(); select(nil) }
        page = p
        results = r
        dark = d
        let ids = Set(p.items.map(\.id))
        for (id, v) in views where !ids.contains(id) { v.removeFromSuperview(); views[id] = nil }
        for (id, v) in graphs where !ids.contains(id) { v.keepGestures(); v.removeFromSuperview(); graphs[id] = nil }
        if p.items.contains(where: { if case .graph = $0 { true } else { false } }) { readings = p.graphReadings(degrees: degrees) }
        for (n, i) in p.items.enumerated() {
            switch i {
            case .unknown, .image: continue      // pictures have a view of their own, under the ink
            case .graph(let g):
                let v = graphs[g.id] ?? newGraph(g)
                if n >= subviews.count || subviews[n] !== v { insertSubview(v, at: min(n, subviews.count)) }
                v.show(g, readings, dark: d)
                if v.transform.isIdentity, v.frame != g.frame.cg { v.frame = g.frame.cg }
                continue
            default: break
            }
            let v = views[i.id] ?? ItemView(i), look = Look(item: i, result: ItemDrawing.shown(r[i.id]), dark: d, typing: i.id == editing)
            if n >= subviews.count || subviews[n] !== v { insertSubview(v, at: min(n, subviews.count)) }
            // Drawing is the slow part, so only what changed is drawn again.
            guard views[i.id] == nil || v.look != look else { continue }
            views[i.id] = v
            v.look = look
            v.item = i
            v.result = r[i.id]
            v.dark = d
            v.hidesSource = i.id == editing
            v.frame = ItemDrawing.frame(i, r[i.id])
            v.contentScaleFactor = sharpness(for: v.bounds.size)
            v.isAccessibilityElement = true
            v.accessibilityLabel = Self.spoken(i, r[i.id])
            v.setNeedsDisplay()
        }
        if let s = selected, !ids.contains(s) { select(nil) }
        if let e = editing, !ids.contains(e), draft?.id != e { closeEditor() }
        placeBox()
        placeEditor()
    }
    private func newGraph(_ g: Graph) -> GraphView {
        let v = GraphView(g, readings, dark: dark), id = g.id
        // Off until it is chosen, so that the Pencil can write over it.
        v.isUserInteractionEnabled = false
        v.sharpen(sharpness)
        v.onChange = { [weak self] g, ended in
            guard let self else { return }
            // The frame may have changed since.
            if case .graph(let old)? = self.page.items.first(where: { $0.id == id }) {
                var g = g
                g.frame = old.frame
                if g != old { self.replace(.graph(g), group: "graph \(id)") }
            }
            if ended { self.endGroup?() }
        }
        graphs[id] = v
        return v
    }
    /// Draws a typed equation below its line.
    private func addGraph(of m: MathLine, _ e: GraphEquation) {
        var g = Graph(frame: room(under: frame(of: .math(m))), line: m.id)
        g.fit(e)
        add(g)
    }
    /// A graph of a handwritten line. It keeps its own copy of the equation.
    func addGraph(of c: GraphCopy, under f: CGRect) {
        var g = Graph(frame: room(under: f), copy: c)
        if case .graph(let e) = c.reading { g.fit(e) }
        add(g)
    }
    private func room(under f: CGRect) -> Rect {
        let w = min(360, page.size.width - 16), h = min(320, page.size.height - 16)
        return Rect(x: min(max(8, Double(f.minX)), page.size.width - w - 8), y: min(Double(f.maxY) + 12, page.size.height - h - 8), width: w, height: h)
    }
    /// Adds a graph and chooses it.
    func add(_ g: Graph) {
        change?(nil) { $0.items.append(.graph(g)) }
        select(g.id)
    }
    private static func spoken(_ i: Item, _ r: LineResult?) -> String {
        switch i {
        case .text(let t): return t.text
        case .math(let m):
            switch r {
            case .answer(let q, _): return "\(m.source) \(q.text())"
            case .error(let e): return "\(m.source). \(e.message)"
            default: return m.source
            }
        case .shape(let s): return s.kind.rawValue
        default: return ""
        }
    }

    private var sharpness: CGFloat { max(1, traitCollection.displayScale) * min(max(zoom, 1), 4) }
    /// Big items are drawn a little softer when zoomed, or a few of them could use up the memory.
    private func sharpness(for s: CGSize) -> CGFloat { max(1, min(sharpness, (6_000_000 / max(1, s.width * s.height)).squareRoot())) }
    /// Call when zooming ends. Redrawing during a pinch would stutter.
    func sharpen(zoom z: CGFloat) {
        zoom = z
        box.zoom = z
        for v in views.values { v.contentScaleFactor = sharpness(for: v.bounds.size); v.setNeedsDisplay() }
        for v in graphs.values { v.sharpen(sharpness) }
        editor?.contentScaleFactor = sharpness
        placeBox()
    }

    // MARK: Choosing and moving

    /// The page with text and math as big as they are drawn. The page itself only knows where text starts and how wide it is.
    private var drawn: Page {
        var p = page
        for n in p.items.indices {
            let f = Rect(frame(of: p.items[n]))
            switch p.items[n] {
            case .text(var t): t.frame = f; p.items[n] = .text(t)
            case .math(var m): m.frame = f; p.items[n] = .math(m)
            default: break
            }
        }
        return p
    }
    func item(at p: CGPoint) -> Item? {
        guard let id = drawn.item(at: Point(p), slack: 8 / Double(max(zoom, 0.5)))?.id else { return nil }
        return page.items.first { $0.id == id }
    }
    func items(in loop: [Point]) -> [ItemID] { drawn.items(in: loop) }
    func select(_ id: ItemID?) {
        selected = id
        if id == nil { menu.dismissMenu() }
        placeBox()
    }
    private var selectedItem: Item? { page.items.first { $0.id == selected } }
    func frame(of i: Item) -> CGRect { ItemDrawing.frame(i, results[i.id]) }
    /// Shows items elsewhere for now, while they are dragged.
    func slide(_ ids: Set<ItemID>, _ t: CGAffineTransform) { for i in ids { views[i]?.show(by: t); graphs[i]?.show(by: t) } }
    private func placeBox() {
        let chosen = editing == nil ? selectedItem.flatMap { graphs[$0.id] } : nil
        for v in graphs.values where v !== chosen && v.isUserInteractionEnabled { v.isUserInteractionEnabled = false; v.keepGestures() }
        if let chosen, !chosen.isUserInteractionEnabled {
            chosen.isUserInteractionEnabled = true
            for g in chosen.gestures { box.addGestureRecognizer(g) }
        }
        box.isOpen = chosen?.isSolid ?? false
        box.isTyping = editing != nil
        if let v = editor, editing != nil {
            // Text can be moved and made wider while it is typed.
            box.isHidden = false
            box.frame = v.frame.insetBy(dx: -8, dy: -6)
            if case .text? = typed(editing) { box.handle.isHidden = false } else { box.handle.isHidden = true }
            box.zoom = zoom
            box.fit(zoom: max(zoom, 0.1))
            insertSubview(box, belowSubview: v)
            return
        }
        guard let i = selectedItem else { box.isHidden = true; return }
        box.isHidden = false
        box.frame = ItemDrawing.frame(i, results[i.id]).insetBy(dx: -4, dy: -4)
        if case .math = i { box.handle.isHidden = true } else { box.handle.isHidden = false }
        box.zoom = zoom
        box.fit(zoom: max(zoom, 0.1))
        bringSubviewToFront(box)
    }
    @objc private func boxTapped() { if editing == nil { showMenu() } }
    var editorFrame: CGRect? { editor?.frame }
    func showMenu() {
        guard selectedItem != nil else { return }
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: box.frame.midX, y: box.frame.minY)))
    }
    @objc private func moved(_ g: UIPanGestureRecognizer) {
        switch g.state {
        case .began:
            guard let i = editing == nil ? selectedItem : typed(editing) else { return }
            start = (i, box.isOnHandle(g.location(in: box)))
            menu.dismissMenu()
        case .changed:
            guard let s = start else { return }
            let d = g.translation(in: self), new = s.resizing ? Self.resized(s.item, d) : onPage(s.item, d)
            if draft?.id == new.id { draft = new; placeEditor(); placeBox(); return }
            replace(new, group: "move \(new.id)")
        default:
            start = nil
            endGroup?()
        }
    }
    /// Some of it always stays on the page, or it could not be taken back.
    private func onPage(_ i: Item, _ d: CGPoint) -> Item {
        let f = frame(of: i), w = page.size.width, h = page.size.height, keep = 40.0
        let x = min(max(Double(d.x), keep - Double(f.maxX)), w - keep - Double(f.minX)), y = min(max(Double(d.y), keep * 0.6 - Double(f.maxY)), h - keep * 0.6 - Double(f.minY))
        return i.moved(x, y)
    }
    /// Changes the text being typed or chosen.
    func restyleText(_ s: TypingStyle) {
        guard let id = editing ?? selected, case .text(let t)? = typed(id) else { return }
        let new = Item.text(s.on(t))
        if let v = editor, editing == id { v.font = ItemDrawing.font(s.on(t)); v.textColor = s.color.ui(dark: dark) }
        if draft?.id == id { draft = new; placeEditor(); placeBox() } else { replace(new, group: nil) }
    }
    private static func resized(_ i: Item, _ d: CGPoint) -> Item {
        switch i {
        case .text(var t):
            t.frame.width = max(40, t.frame.width + Double(d.x))
            t.frame.height = 0       // as tall as its text
            return .text(t)
        case .image(var p):
            // Keeps its shape.
            let k = max(40 / max(p.frame.width, 1), 1 + max(Double(d.x) / max(p.frame.width, 1), Double(d.y) / max(p.frame.height, 1)))
            p.frame.width *= k
            p.frame.height *= k
            return .image(p)
        case .graph(var g):
            g.frame.width = max(180, g.frame.width + Double(d.x))
            g.frame.height = max(160, g.frame.height + Double(d.y))
            return .graph(g)
        case .shape(var s):
            s.end = Point(s.end.x + Double(d.x), s.end.y + Double(d.y))
            return .shape(s)
        default: return i
        }
    }
    private func replace(_ i: Item, group: String?) {
        change?(group) { p in if let n = p.items.firstIndex(where: { $0.id == i.id }) { p.items[n] = i } }
    }
    func deleteSelected() {
        guard let id = selected else { return }
        select(nil)
        change?(nil) { $0.items.removeAll { $0.id == id } }
    }
    private func restyle(_ id: ItemID, _ body: (Item) -> Item) {
        guard let i = page.items.first(where: { $0.id == id }) else { return }
        replace(body(i), group: nil)
        showMenu()
    }
    private func duplicateSelected() {
        guard let copy = selectedItem?.moved(20, 20).copied else { return }
        change?(nil) { $0.items.append(copy) }
        select(copy.id)
    }

    /// Beside the box, never over it, so it can still be dragged.
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor _: UIEditMenuConfiguration) -> CGRect { box.frame.insetBy(dx: -14 / zoom, dy: -14 / zoom) }
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor c: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let i = selectedItem else { return nil }
        var actions: [UIMenuElement] = []
        switch i {
        case .text, .math: actions.append(UIAction(title: "Edit") { [weak self] _ in self?.edit(i.id) })
        default: break
        }
        if case .math(let m) = i, case .graph(let e)? = page.graphReadings(degrees: degrees)[m.id] {
            actions.append(UIAction(title: "Make Graph") { [weak self] _ in self?.addGraph(of: m, e) })
            // The last graph on the page, if this fits on it.
            let last = page.items.reversed().compactMap { x -> Graph? in if case .graph(let g) = x { g } else { nil } }.first
            if var g = last, graphs[g.id]?.isSolid == e.isSurface, !g.lines.contains(where: { $0.line == m.id }) {
                actions.append(UIAction(title: "Add to Graph") { [weak self] _ in g.lines.append(GraphLine(line: m.id)); self?.replace(.graph(g), group: nil) })
            }
        }
        if let v = graphs[i.id] { actions += v.actions }
        let isShape = if case .shape = i { true } else { false }, isText = if case .text = i { true } else { false }
        if isShape || isText { actions.append(StyleMenu.colors(colors?() ?? []) { [weak self] c in self?.restyle(i.id) { $0.colored(c) } }) }
        if ask != nil { actions.append(UIAction(title: "Ask AI") { [weak self] _ in if let self { self.ask?(self.frame(of: i)) } }) }
        if isShape { actions.append(StyleMenu.thickness { [weak self] k in self?.restyle(i.id) { $0.thickened(k) } }) }
        if case .answer(let q, _)? = results[i.id] { actions.append(UIAction(title: "Copy Answer") { _ in AskAI.copyOut(q.text()) }) }
        actions.append(UIAction(title: "Duplicate") { [weak self] _ in self?.duplicateSelected() })
        actions.append(UIAction(title: "Delete", attributes: .destructive) { [weak self] _ in self?.deleteSelected() })
        return UIMenu(children: actions)
    }

    // MARK: Typing

    func add(math: Bool, at p: CGPoint) {
        finishEditing()
        let w = Double(page.size.width), x = min(max(Double(p.x), 8), w - 60), y = min(max(Double(p.y) - 14, 0), Double(page.size.height) - 30)
        let i: Item = math ? .math(MathLine(frame: Rect(x: x, y: y, width: 200, height: 30), source: "")) : .text((style?() ?? TypingStyle()).on(TextBox(frame: Rect(x: x, y: y, width: min(360, w - x - 8), height: 0), text: "")))
        draft = i
        edit(i.id)
    }
    func edit(_ id: ItemID) {
        let new = draft?.id == id ? draft : nil
        finishEditing()
        draft = new
        guard let i = typed(id) else { return }
        let v = TypingView()
        v.done = { [weak self] in self?.finishEditing() }
        v.backgroundColor = .clear
        v.textContainerInset = .zero
        v.textContainer.lineFragmentPadding = 0
        v.isScrollEnabled = false
        v.delegate = self
        v.tintColor = Theme.accentUI
        switch i {
        case .text(let t):
            if new == nil { typing?(t) }
            v.font = ItemDrawing.font(t)
            v.textColor = t.color.ui(dark: dark)
            v.text = t.text
        case .math(let m):
            v.font = ItemDrawing.font(m)
            v.textColor = RGBA(hex: 0x26231F).ui(dark: dark)
            v.text = m.source
            v.autocorrectionType = .no
            v.autocapitalizationType = .none
            v.spellCheckingType = .no
            v.smartDashesType = .no
            v.smartQuotesType = .no
            v.inlinePredictionType = .no
            v.mathExpressionCompletionType = .no      // our calculator answers, not Apple's
            v.returnKeyType = .done
            let bar = NumberBar()
            bar.slider.addTarget(self, action: #selector(adjustNumber(_:)), for: .valueChanged)
            bar.slider.addTarget(self, action: #selector(finishNumberDrag), for: [.touchUpInside, .touchUpOutside, .touchCancel])
            v.inputAccessoryView = bar
            bar.refresh(v)
        default: return
        }
        editing = id
        editor = v
        selected = id
        v.contentScaleFactor = sharpness
        addSubview(v)
        placeEditor()
        placeBox()
        views[id]?.hidesSource = true
        views[id]?.setNeedsDisplay()
        v.becomeFirstResponder()
    }
    private func placeEditor() {
        guard let v = editor, let i = typed(editing) else { return }
        switch i {
        case .text(let t):
            if v.text != t.text { v.text = t.text }      // after an undo
            let h = v.sizeThatFits(CGSize(width: t.frame.width, height: .greatestFiniteMagnitude)).height
            v.frame = CGRect(x: t.frame.x, y: t.frame.y, width: t.frame.width, height: max(h, 24))
        case .math(let m):
            if v.text != m.source { v.text = m.source; (v.inputAccessoryView as? NumberBar)?.refresh(v) }
            // Just past the typed part, so the answer beside it stays in view.
            let s = ItemDrawing.measure(NSAttributedString(string: m.source.isEmpty ? " " : m.source, attributes: [.font: ItemDrawing.font(m)]))
            v.frame = CGRect(x: m.frame.x, y: m.frame.y, width: max(s.width + 12, 60), height: max(s.height, 26))
        default: break
        }
        bringSubviewToFront(v)
        if box.isTyping { box.frame = v.frame.insetBy(dx: -8, dy: -6); box.fit(zoom: max(zoom, 0.1)) }
    }
    func textViewDidChangeSelection(_ v: UITextView) {
        (v.inputAccessoryView as? NumberBar)?.refresh(v)
    }
    @objc private func adjustNumber(_ slider: UISlider) {
        guard let v = editor, let bar = v.inputAccessoryView as? NumberBar, slider === bar.slider,
              case .math(var line)? = typed(editing), v.markedTextRange == nil else { return }
        if bar.drag == nil, let n = bar.nearest(v) {
            bar.drag = (v.text, n, "scrub \(UUID())")
        }
        guard let drag = bar.drag else { return }
        defer { if !slider.isTracking { finishNumberDrag() } } // VoiceOver adjustment
        let n = drag.number, ticks = Double(slider.value.rounded())
        let value = n.value + ticks * n.step
        guard let source = ticks == 0 ? drag.source : NumberScrub.replacing(n.range, in: drag.source, with: value),
              source != v.text else { return }
        let old = NSRange(n.range, in: drag.source)
        let range = NSRange(location: old.location, length: old.length + source.utf16.count - drag.source.utf16.count)
        bar.label.text = (source as NSString).substring(with: range)
        slider.accessibilityValue = bar.label.text
        v.text = source
        v.selectedRange = range
        line.source = source
        replace(.math(line), group: drag.group)
    }
    @objc private func finishNumberDrag() {
        guard let v = editor, let bar = v.inputAccessoryView as? NumberBar else { return }
        bar.drag = nil
        bar.slider.setValue(0, animated: true)
        bar.refresh(v)
    }
    func textViewDidChange(_ v: UITextView) {
        (v.inputAccessoryView as? NumberBar)?.refresh(v)
        guard let id = editing, var i = typed(id) else { return }
        switch i {
        case .text(var t): t.text = v.text; i = .text(t)
        case .math(var m): m.source = v.text; i = .math(m)
        default: return
        }
        if draft?.id == id {
            draft = nil
            change?("type \(id)") { $0.items.append(i) }
        } else { replace(i, group: "type \(id)") }
    }
    private func typed(_ id: ItemID?) -> Item? { page.items.first { $0.id == id } ?? (draft?.id == id ? draft : nil) }
    func textView(_ v: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        if case .math? = typed(editing), text.contains("\n") {
            finishEditing()
            return false
        }
        return true
    }
    func textViewDidEndEditing(_ v: UITextView) { if v === editor { finishEditing() } }

    /// Safe to call at any time.
    func finishEditing() {
        guard let id = editing else { return }
        closeEditor()
        if let i = page.items.first(where: { $0.id == id }) {
            switch i {
            case .text(let t) where t.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty: remove(id)
            case .math(let m) where m.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty: remove(id)
            default: break
            }
        }
        endGroup?()
    }
    private func remove(_ id: ItemID) {
        // In the same group as adding it, so an empty box leaves no undo step.
        change?("type \(id)") { $0.items.removeAll { $0.id == id } }
    }
    private func closeEditor() {
        let v = editor, id = editing
        editor = nil
        editing = nil
        draft = nil
        selected = nil
        if let v = v as? TypingView { Probe.close(v) }
        if let id { views[id]?.hidesSource = false; views[id]?.setNeedsDisplay() }
        placeBox()
    }
    /// What VoiceOver can reach, in page order, with the box being typed in.
    var spoken: [UIView] {
        page.items.compactMap { i in i.id == editing ? editor : views[i.id] ?? graphs[i.id] } + (draft != nil ? [editor].compactMap { $0 } : []) + (box.isHidden || box.handle.isHidden ? [] : [box.handle])
    }
    var isEditing: Bool { editing != nil }
}
