import NotesCore
import PencilKit
import SwiftUI
import UIKit

// One live canvas for each visible page, and a zoom that is applied when the pinch ends:
// the design that OwlLuna's docs/ARCHITECTURE.md (MIT) measured and chose. See testing/PLAN-scroll.md.

/// A note's pages under one another. What it shows is passed in, so SwiftUI updates it whenever any of it changes.
struct StackView: UIViewRepresentable {
    struct Shown: Equatable { var id: PageID, page: Page?, ink: InkID?, state: PageState? }
    let app: AppState, session: Session
    let order: [PageID], current: PageID, jumps: Int, shown: [Shown]
    let tools: ToolState, isReading: Bool, topRoom: CGFloat, found: [FoundMarks]
    @Environment(\.colorScheme) private var scheme

    func makeUIView(context: Context) -> PageStackView {
        let v = PageStackView(app, session)
        app.canvas.stack = v
        app.canvas.canvas = nil
        return v
    }
    func updateUIView(_ v: PageStackView, context: Context) {
        v.topRoom = topRoom
        v.dark = scheme == .dark
        v.sync()
    }
    static func dismantleUIView(_ v: PageStackView, coordinator: ()) { v.leave() }
}

/// Scrolls and zooms the pages. It lets the Pencil write and leaves typed text and chosen things alone.
private final class StackScroll: UIScrollView, UIGestureRecognizerDelegate {
    var isWriting: () -> Bool = { false }
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        if g === panGestureRecognizer || g === pinchGestureRecognizer, isWriting() { return false }
        return super.gestureRecognizerShouldBegin(g)
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        if other.view === self { return true }
        // A palm that scrolls must not keep the Pencil from writing.
        if let c = other.view as? PageCanvas { return other !== c.drawingGestureRecognizer || c.drawingPolicy == .pencilOnly }
        return false
    }
    /// A drag on a chosen item moves the item.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
        g === panGestureRecognizer && other.view is SelectionBox && other is UIPanGestureRecognizer
    }
}

final class PageStackView: UIView, UIScrollViewDelegate, UIPencilInteractionDelegate {
    /// One page's place. It holds a picture of the page, and a canvas while the page is on screen.
    private final class Slot: UIView {
        let id: PageID, picture = UIImageView()
        var canvas: PageCanvas?, coordinator: PageView.Coordinator?
        /// A canvas that has handed over its ink, in view until the picture shows that ink too.
        var leaving: PageCanvas?
        var painted = "", painting: Task<Void, Never>?
        var problem: UIView?, state: PageState?
        init(_ p: PageID) {
            id = p
            super.init(frame: .zero)
            clipsToBounds = true
            picture.contentMode = .scaleToFill
            addSubview(picture)
        }
        required init?(coder: NSCoder) { nil }
        override func layoutSubviews() { super.layoutSubviews(); picture.frame = bounds; problem?.frame = bounds }
    }

    private let app: AppState, session: Session
    private let scroll = StackScroll(), content = UIView()
    private var stack = PageStack([]), slots: [PageID: Slot] = [:]
    var topRoom: CGFloat = 64, dark = false
    /// Screen points for one page unit, apart from a pinch that is going on.
    private var zoom: CGFloat = 0, fit: CGFloat = 1
    private var sized = CGSize.zero, room: CGFloat = 0, jumped: Int?
    private var isPlacing = false, isLeft = false, beganAtEnd = false, waitsToApply = false
    private let glide = Glide(), handle = ScrollHandle()
    private var reporting = false, follows = false, making = false, lastY: CGFloat = 0, isFast = false

    init(_ a: AppState, _ s: Session) {
        app = a
        session = s
        super.init(frame: .zero)
        scroll.delegate = self
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.alwaysBounceVertical = true
        scroll.bouncesZoom = true
        scroll.delaysContentTouches = false
        scroll.backgroundColor = .clear
        scroll.accessibilityIdentifier = "Pages"
        let fingers = [NSNumber(value: UITouch.TouchType.direct.rawValue), NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        scroll.panGestureRecognizer.allowedTouchTypes = fingers
        scroll.pinchGestureRecognizer?.allowedTouchTypes = fingers
        // A loop or a drag counts on the size the page has now.
        scroll.isWriting = { [weak self] in self?.isWriting == true || self?.canvases.contains { [.began, .changed].contains($0.lassoGesture.state) } == true }
        scroll.addSubview(content)
        addSubview(scroll)
        handle.follow(scroll)
        handle.began = { [weak self] in self?.glide.stop() }
        handle.ended = { [weak self] in self?.rest() }
        addSubview(handle)
        // Only here. One on each canvas would switch the tool several times.
        addInteraction(UIPencilInteraction(delegate: self))
        toolChosen(a.tools)
    }
    required init?(coder: NSCoder) { nil }

    private var isWriting: Bool { slots.values.contains { $0.coordinator?.isWriting == true } }
    var canvases: [PageCanvas] { slots.values.compactMap(\.canvas) }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        // Only a strip. It lay over the whole page, which may be why screen tests could not place two fingers there.
        handle.frame = CGRect(x: app.handleIsOnLeft ? 0 : bounds.width - ScrollHandle.wide, y: 0, width: ScrollHandle.wide, height: bounds.height)
        if sized != bounds.size { sync() }
    }

    /// With a tool that draws by finger, one finger draws and two move the pages.
    func toolChosen(_ t: ToolState) {
        let n = t.fingerDraws && t.draws && !app.isReading ? 2 : 1
        if scroll.panGestureRecognizer.minimumNumberOfTouches != n { scroll.panGestureRecognizer.minimumNumberOfTouches = n }
    }

    // MARK: Following the document

    /// Shows what the document holds now. Safe to call at any time.
    func sync() {
        guard !isLeft, bounds.width > 60, bounds.height > 60 else { return }
        toolChosen(app.tools)
        handle.room.top = topRoom
        handle.isOff = !app.showsHandle
        if handle.isOnLeft != app.handleIsOnLeft { handle.isOnLeft = app.handleIsOnLeft; setNeedsLayout() }
        if scroll.zoomScale != 1, !scroll.isZooming, !scroll.isZoomBouncing { applyZoom() }
        let new = PageStack(session.editor.order.map { .init($0, session.size(of: $0)) })
        if new != stack || sized != bounds.size || room != topRoom { arrange(new) }
        if jumped != session.jumps, scroll.zoomScale == 1 {
            // A page button was tapped mid-stroke. The stroke is dropped, as with one page at a time.
            if isWriting { canvases.forEach { $0.settle?() }; if waitsToApply { arrange(new) } }
            jumped = session.jumps
            showTop()
        }
        place()
        for s in slots.values {
            s.coordinator?.update(PageView(app: app, session: session, pageID: s.id, page: session.editor.page(s.id), ink: session.editor.ink(s.id),
                                           state: session.states[s.id], tools: app.tools, isReading: app.isReading, topRoom: 0, found: app.finder.found(on: s.id)), dark: dark)
            tell(s)
            if s.canvas == nil { paint(s) }
        }
        app.canvas.canvas = slots[session.current]?.canvas
    }

    /// Pages came, went, moved or changed size, or the window did. What the person looks at stays where it is.
    private func arrange(_ new: PageStack) {
        // Not under a pinch or a stroke: its touches count on the old places.
        guard scroll.zoomScale == 1, !slots.values.contains(where: { $0.coordinator?.isWriting == true && new.frame($0.id) != nil }) else { waitsToApply = true; return }
        waitsToApply = false
        glide.stop()
        let first = zoom == 0, relative = first ? 1 : zoom / fit
        let oldTop = first ? 0 : (scroll.contentOffset.y + room) / zoom, oldBottom = first ? 0 : (scroll.contentOffset.y + sized.height) / zoom
        let onScreen = stack.visible(from: Double(oldTop), to: Double(oldBottom))
        let anchor = (onScreen.filter { $0 == session.current } + onScreen).first { new.frame($0) != nil }
        let from = anchor.flatMap { stack.frame($0) }.map { oldTop - $0.y }
        let middleX = first ? 0.5 : (scroll.contentOffset.x + sized.width / 2) / max(content.bounds.width, 1)
        let widthChanged = sized.width != bounds.width || new.width != stack.width
        stack = new
        sized = bounds.size
        room = topRoom
        let w = max(CGFloat(new.width), 1), tallest = CGFloat(new.pages.map(\.size.height).max() ?? 1)
        fit = min((bounds.width - 40) / w, 1000 / w)
        let least = max(0.1, min(fit, (bounds.height - topRoom - 20) / tallest))
        zoom = min(max(fit * relative, least), fit * 4)
        quietly {
            scroll.minimumZoomScale = min(1, least / zoom)
            scroll.maximumZoomScale = max(1, fit * 4 / zoom)
            content.frame = CGRect(x: 0, y: 0, width: w * zoom, height: CGFloat(new.height) * zoom)
            scroll.contentSize = content.frame.size
            inset()
            let y = anchor.flatMap { new.frame($0) }.map { (CGFloat($0.y) + (from ?? 0)) * zoom - room } ?? scroll.contentOffset.y
            scroll.contentOffset = clamped(CGPoint(x: widthChanged ? content.bounds.width * middleX - bounds.width / 2 : scroll.contentOffset.x, y: y))
        }
        if !first { canvases.forEach { $0.paper.surroundingsChanged() } }
        // The keyboard may have covered what is being typed.
        for s in slots.values {
            guard let r = s.canvas?.items.editorFrame, let f = new.frame(s.id) else { continue }
            quietly { scroll.scrollRectToVisible(CGRect(x: (f.x + r.minX) * zoom, y: (f.y + r.minY) * zoom, width: r.width * zoom, height: r.height * zoom).insetBy(dx: -20, dy: -20), animated: false) }
        }
        tellZoom()
    }
    private func quietly(_ f: () -> Void) {
        let was = isPlacing
        isPlacing = true
        f()
        isPlacing = was
    }
    private func inset() {
        let side = max(20, (bounds.width - scroll.contentSize.width) / 2), new = UIEdgeInsets(top: room, left: side, bottom: 80, right: side)
        if scroll.contentInset != new { scroll.contentInset = new }
    }
    private var lowest: CGFloat { max(-scroll.contentInset.top, scroll.contentSize.height + scroll.contentInset.bottom - bounds.height) }
    private func clamped(_ p: CGPoint) -> CGPoint {
        let i = scroll.contentInset
        return CGPoint(x: min(max(p.x, -i.left), max(-i.left, scroll.contentSize.width + i.right - bounds.width)), y: min(max(p.y, -i.top), lowest))
    }
    private func tellZoom() {
        // Not during a SwiftUI update.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isLeft else { return }
            let z = self.zoom * self.scroll.zoomScale / self.fit
            if self.app.canvas.zoom != z { self.app.canvas.zoom = z }
        }
    }

    // MARK: Placing pages

    private var top: Double { Double(scroll.contentOffset.y / (zoom * scroll.zoomScale)) }
    private var bottom: Double { Double((scroll.contentOffset.y + bounds.height) / (zoom * scroll.zoomScale)) }

    private func place() {
        guard zoom > 0, !isLeft else { return }
        let a = top, b = bottom, still = scroll.zoomScale == 1
        let busy = Set(slots.values.filter { $0.coordinator?.isBusy == true }.map(\.id)), now = Set(slots.values.filter { $0.canvas != nil }.map(\.id))
        let may = still ? stack.canvases(from: a, to: b, now: now, busy: busy) : now
        // Ink first: a canvas hands over its page's ink before anything is taken away.
        for s in slots.values where s.canvas != nil && (!may.contains(s.id) || stack.frame(s.id) == nil) { retire(s) }
        let near = Set(stack.near(from: a, to: b)).union(may)
        for (id, s) in slots where !near.contains(id) {
            s.painting?.cancel()
            s.removeFromSuperview()
            slots[id] = nil
        }
        for id in near {
            guard let f = stack.frame(id) else { continue }
            let s = slots[id] ?? {
                let s = Slot(id)
                slots[id] = s
                content.addSubview(s)
                paint(s)
                tell(s)
                return s
            }()
            let r = CGRect(x: f.x * zoom, y: f.y * zoom, width: f.width * zoom, height: f.height * zoom)
            if s.frame != r { s.frame = r }
            s.backgroundColor = PaperDrawing.background(session.editor.page(id)?.paper.color ?? .cream, dark: session.editor.page(id)?.isDark(app: dark) ?? dark)
        }
        guard still else { return }
        // Only pages that the session keeps in memory get a canvas, one at a time, and none while pages fly past.
        let missing = stack.visible(from: a, to: b).filter { may.contains($0) && slots[$0]?.canvas == nil && session.seen.contains($0) && session.editor.page($0) != nil && session.states[$0]?.canEdit == true }
        if !isFast, let id = missing.first, let s = slots[id] {
            make(s)
            if missing.count > 1, !making {
                making = true
                DispatchQueue.main.async { [weak self] in self?.making = false; self?.place() }
            }
        }
        slots.values.forEach(aim)
        report()
    }
    /// Lays a page's canvas over the part of the page that is on screen.
    private func aim(_ s: Slot) {
        guard let c = s.canvas else { return }
        let view = Rect(x: Double(scroll.contentOffset.x), y: Double(scroll.contentOffset.y), width: Double(bounds.width), height: Double(bounds.height))
        var w = PageStack.window(of: Rect(s.frame), in: view).cg
        let k = max(traitCollection.displayScale, 1)
        w.origin = CGPoint(x: (w.minX * k).rounded() / k, y: (w.minY * k).rounded() / k)
        if c.frame != w { c.frame = w }
        c.show(from: w.origin, zoom: zoom, fit: fit)
    }
    private func make(_ s: Slot) {
        let c = PageCanvas(), k = PageView.Coordinator()
        c.joinStack()
        k.stack = self
        k.attach(c)
        c.seek = { [weak self, weak s] r in if let self, let s { self.show(r, on: s.id) } }
        s.canvas = c
        s.coordinator = k
        if let p = session.editor.page(s.id) { c.pageSize = p.size }
        s.insertSubview(c, aboveSubview: s.leaving ?? s.picture)
        aim(s)
        k.update(PageView(app: app, session: session, pageID: s.id, page: session.editor.page(s.id), ink: session.editor.ink(s.id),
                          state: session.states[s.id], tools: app.tools, isReading: app.isReading, topRoom: 0, found: app.finder.found(on: s.id)), dark: dark)
        aim(s)
        if s.id == session.current { app.canvas.canvas = c }
        // The picture below shows the ink until PencilKit has drawn it. Nearly clear still takes touches.
        guard !k.isBare else { return }
        c.alpha = 0.02
        k.drawn = { [weak c] in c?.alpha = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak c] in c?.alpha = 1 }
    }
    /// The only way a canvas goes. Its ink is in the document when this returns.
    private func retire(_ s: Slot) {
        guard let c = s.canvas else { return }
        s.coordinator?.retire()
        c.isUserInteractionEnabled = false
        s.canvas = nil
        s.coordinator = nil
        if app.canvas.canvas === c { app.canvas.canvas = nil }
        s.leaving?.removeFromSuperview()
        s.leaving = c
        c.alpha = 1
        paint(s)
    }
    /// Draws the page's picture away from the main thread, if it looks different now.
    private func paint(_ s: Slot) {
        let id = s.id, key = Thumbnails.key(id, session, dark: dark)
        func done() { s.leaving?.removeFromSuperview(); s.leaving = nil }
        guard key != s.painted else { if s.painting == nil { done() }; return }
        s.painted = key
        s.painting?.cancel()
        s.painting = Task { [weak self, weak s] in
            guard let self else { return }
            let i = await self.app.thumbnails.image(id, self.session, dark: self.dark, app: self.app, width: 400)
            guard let s, !Task.isCancelled else { return }
            if let i { s.picture.image = i }
            s.leaving?.removeFromSuperview()
            s.leaving = nil
            s.painting = nil
        }
    }
    /// Says why a page cannot be written on.
    private func tell(_ s: Slot) {
        let state = session.states[s.id]
        guard state != s.state else { return }
        s.state = state
        s.problem?.removeFromSuperview()
        s.problem = nil
        guard let state, state != .ready, state != .loading else { return }
        let v = UIHostingConfiguration { PageProblem(session: session, page: s.id, state: state).frame(maxWidth: .infinity, maxHeight: .infinity) }.margins(.all, 0).makeContentView()
        if state == .older { v.isUserInteractionEnabled = false }
        v.backgroundColor = .clear
        v.layer.zPosition = 3
        v.frame = s.bounds
        s.problem = v
        s.addSubview(v)
    }

    // MARK: Telling the session

    /// Tells the session what is on screen, a moment later, because this can run during a SwiftUI update.
    private func report() {
        guard !reporting else { return }
        reporting = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.reporting = false
            let follow = self.follows
            self.follows = false
            // Someone asked for another page. That comes first.
            guard !self.isLeft, self.zoom > 0, self.scroll.zoomScale == 1, self.jumped == self.session.jumps else { return }
            let a = self.top, b = self.bottom, visible = self.stack.visible(from: a, to: b), now = self.session.current
            guard let middle = self.stack.page(at: (a + b) / 2) else { return }
            let had = self.session.seen
            self.session.scrolled(to: follow || !visible.contains(now) ? middle : now, showing: Set(visible).union(self.slots.values.filter { $0.canvas != nil }.map(\.id)),
                                  clearly: Set(self.stack.clear(from: a, to: b)))
            self.app.canvas.canvas = self.slots[self.session.current]?.canvas
            if had != self.session.seen { self.place() }
        }
    }
    /// The person writes, taps or draws a loop on a page. The other pages let go. True if something was being typed there.
    func came(to k: PageView.Coordinator) -> Bool {
        guard let mine = slots.values.first(where: { $0.coordinator === k }) else { return false }
        if k.isWriting, scroll.isTracking || scroll.isDecelerating {
            // The page must not move on under the tip.
            for g in [scroll.panGestureRecognizer, scroll.pinchGestureRecognizer] as [UIGestureRecognizer?] where mine.canvas?.drawingPolicy == .pencilOnly { g?.isEnabled = false; g?.isEnabled = true }
            scroll.setContentOffset(scroll.contentOffset, animated: false)
            isFast = false
            lastY = scroll.contentOffset.y
        }
        var typed = false
        for s in slots.values where s !== mine {
            guard let c = s.canvas else { continue }
            if c.items.isEditing { typed = true; c.finishEditing() }
            c.items.select(nil)
            c.lasso.clear()
        }
        session.touched(mine.id)
        app.canvas.canvas = mine.canvas
        return typed
    }
    /// A stroke has ended. What waited for it can happen once its ink is safe.
    func wrote() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.sync() } }
    func leave() {
        guard !isLeft else { return }
        for s in slots.values { s.painting?.cancel(); s.coordinator?.stack = nil; s.coordinator?.leave() }
        isLeft = true
        // Not during a SwiftUI update.
        DispatchQueue.main.async { [session] in session.scrolled(to: session.current, showing: [], clearly: []) }
    }

    // MARK: Moving

    /// Writing ended near the bottom, so the page moves up, on into the next one.
    func glide(past r: CGRect, on p: PageID) {
        guard !isLeft, !isWriting, scroll.zoomScale == 1, !scroll.isTracking, !scroll.isDecelerating, !handle.isDragging, let f = stack.frame(p),
              let by = Glide.distance(from: (f.y + r.maxY) * zoom - scroll.contentOffset.y, height: bounds.height) else { return }
        glide.go(scroll, to: clamped(CGPoint(x: 0, y: scroll.contentOffset.y + by)).y) { [weak self] in self?.rest() }
    }
    /// Something has touched the page.
    func holdStill() { if glide.isOn { glide.stop(); rest() } }
    func showTop() {
        glide.stop()
        guard let f = stack.frame(session.current), zoom > 0 else { return }
        applyZoom()
        quietly { scroll.setContentOffset(clamped(CGPoint(x: -scroll.contentInset.left, y: f.y * zoom - room)), animated: false) }
        isFast = false
        place()
    }
    /// Brings a part of a page into view.
    private func show(_ r: CGRect, on p: PageID) {
        // Not while it is being laid out.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isLeft, !self.isWriting, self.scroll.zoomScale == 1, let f = self.stack.frame(p) else { return }
            let z = self.zoom
            self.scroll.scrollRectToVisible(CGRect(x: (f.x + r.minX) * z, y: (f.y + r.minY) * z, width: r.width * z, height: r.height * z).insetBy(dx: -40, dy: -90), animated: false)
            self.isFast = false
            self.lastY = self.scroll.contentOffset.y
            self.place()
        }
    }
    func setRelativeZoom(_ r: CGFloat) {
        guard zoom > 0, !isWriting else { return }
        applyZoom()
        guard scroll.zoomScale == 1 else { return }
        let k = min(max(r * fit / zoom, scroll.minimumZoomScale), scroll.maximumZoomScale)
        guard k != 1 else { return }
        // Keep the middle of the screen where it is.
        let x = (scroll.contentOffset.x + bounds.width / 2) * k - bounds.width / 2, y = (scroll.contentOffset.y + bounds.height / 2) * k - bounds.height / 2
        quietly { scroll.zoomScale = k }
        applyZoom(at: CGPoint(x: x, y: y))
    }
    /// Makes the size the pinch reached the real one, so that ink is drawn sharply again.
    private func applyZoom(at p: CGPoint? = nil) {
        let k = scroll.zoomScale
        // Not under a stroke. It waits for the stroke to end.
        guard k != 1, !isWriting else { return }
        let o = p ?? scroll.contentOffset, least = scroll.minimumZoomScale * zoom, most = scroll.maximumZoomScale * zoom
        quietly {
            scroll.zoomScale = 1
            zoom *= k
            scroll.minimumZoomScale = min(1, least / zoom)
            scroll.maximumZoomScale = max(1, most / zoom)
            content.frame = CGRect(x: 0, y: 0, width: CGFloat(stack.width) * zoom, height: CGFloat(stack.height) * zoom)
            scroll.contentSize = content.frame.size
            inset()
            scroll.contentOffset = clamped(o)
        }
        lastY = scroll.contentOffset.y
        isFast = false
        place()
        tellZoom()
    }

    func viewForZooming(in s: UIScrollView) -> UIView? { content }
    func scrollViewWillBeginZooming(_ s: UIScrollView, with view: UIView?) {
        // Pages can come into view beyond the edges of their canvases.
        for s in slots.values { paint(s) }
    }
    func scrollViewDidZoom(_ s: UIScrollView) {
        guard !isPlacing else { return }
        quietly { inset() }
        place()
        tellZoom()
    }
    func scrollViewDidEndZooming(_ s: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        guard !isPlacing else { return }
        follows = true
        applyZoom()
        sync()
    }
    func scrollViewDidScroll(_ s: UIScrollView) {
        guard !isPlacing else { return }
        let y = s.contentOffset.y
        isFast = abs(y - lastY) > 60
        lastY = y
        if s.isTracking || s.isDecelerating || handle.isDragging { follows = true }
        place()
    }
    func scrollViewWillBeginDragging(_ s: UIScrollView) { glide.stop(); beganAtEnd = s.contentOffset.y >= lowest - 40 }
    func scrollViewDidEndDragging(_ s: UIScrollView, willDecelerate: Bool) {
        if s.zoomScale == 1, !s.isZooming, PageStack.asksForPage(pulled: Double(s.contentOffset.y - lowest), beganAtEnd: beganAtEnd) {
            // What was just written counts too.
            app.canvas.finishEditing()
            app.goPastEnd(session)
        }
        if !willDecelerate { rest() }
    }
    func scrollViewDidEndDecelerating(_ s: UIScrollView) { rest() }
    private func rest() { isFast = false; if waitsToApply { sync() } else { place() } }

    // MARK: Pencil

    func pencilInteraction(_ i: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        app.pencilTapped(UIPencilInteraction.preferredTapAction, at: tap.timestamp)
    }
    func pencilInteraction(_ i: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        if squeeze.phase == .ended { app.pencilSqueezed(UIPencilInteraction.preferredSqueezeAction, at: squeeze.timestamp, tip: squeeze.hoverPose.flatMap { p in i.view.map { $0.convert(p.location, to: nil) } }) }
    }
}
