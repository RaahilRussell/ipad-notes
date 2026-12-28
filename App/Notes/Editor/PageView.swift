import NotesCore
import PencilKit
import SwiftUI
import UIKit

/// Connects the canvas to the open document. Everything the canvas shows is passed in,
/// so SwiftUI updates it whenever any of it changes.
struct PageView: UIViewRepresentable {
    let app: AppState, session: Session
    let pageID: PageID, page: Page?, ink: InkID?
    let state: PageState?
    let tools: ToolState
    let isReading: Bool, topRoom: CGFloat
    @Environment(\.colorScheme) private var scheme

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> PageCanvas {
        let c = PageCanvas()
        context.coordinator.attach(c)
        app.canvas.canvas = c
        return c
    }
    func updateUIView(_ c: PageCanvas, context: Context) { context.coordinator.update(self, dark: scheme == .dark) }
    static func dismantleUIView(_ c: PageCanvas, coordinator: Coordinator) { coordinator.leave() }

    @MainActor final class Coordinator: NSObject, PKCanvasViewDelegate, UIGestureRecognizerDelegate, UIPencilInteractionDelegate {
        private weak var canvas: PageCanvas?
        private var view: PageView?
        /// The page and ink the canvas holds now. Changes are always saved to this page.
        private var shown: PageID?, shownInk: InkID?, last = PKDrawing()
        private var solved: (page: Page, degrees: Bool, results: [ItemID: LineResult])?
        private var isSetting = false, changed = false, commitWaiting = false, penDown = false
        private var tool: ToolState?, dark = false
        private var track: [Point] = [], hold: Timer?
        private var oneFinger: [UISwipeGestureRecognizer] = []

        func attach(_ c: PageCanvas) {
            canvas = c
            c.delegate = self
            c.flush = { [weak self] in self?.commit() }
            c.addInteraction(UIPencilInteraction(delegate: self))
            c.onZoom = { [weak self] z in
                // Not during a SwiftUI update.
                DispatchQueue.main.async { self?.view?.app.canvas.zoom = z }
            }
            c.items.change = { [weak self] group, body in
                guard let self, let v = self.view, let p = self.shown else { return }
                v.session.change { $0.edit(p, group: group, body) }
                self.showItems()
            }
            c.pictures.load = { [weak self] file, done in
                guard let v = self?.view else { return }
                if let i = v.app.pictures.ready(file) { return done(i) }
                Task { done(await v.app.pictures.image(file, in: v.session)) }
            }
            c.items.endGroup = { [weak self] in self?.view?.session.change { $0.endGroup() } }

            let watch = UILongPressGestureRecognizer(target: self, action: #selector(watched))
            watch.minimumPressDuration = 0
            watch.allowableMovement = .greatestFiniteMagnitude
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
            var all: [UIGestureRecognizer] = [watch, tap]
            for d in [UISwipeGestureRecognizer.Direction.left, .right] {
                for n in [1, 2] {
                    let s = UISwipeGestureRecognizer(target: self, action: #selector(swiped))
                    s.direction = d
                    s.numberOfTouchesRequired = n
                    if n == 1 { oneFinger.append(s) }
                    all.append(s)
                }
            }
            for n in [2, 3] {
                let t = UITapGestureRecognizer(target: self, action: #selector(manyTapped))
                t.numberOfTouchesRequired = n
                if let pinch = c.pinchGestureRecognizer { t.require(toFail: pinch) }
                all.append(t)
            }
            for g in all {
                g.cancelsTouchesInView = false
                g.delaysTouchesEnded = false
                g.delegate = self
                c.addGestureRecognizer(g)
            }
        }

        // MARK: Showing

        func update(_ v: PageView, dark app: Bool) {
            guard let c = canvas else { return }
            view = v
            if shown != v.pageID, shown != nil {
                // Keep what was just written on the old page before showing the new one.
                c.finishEditing()
                commit()
            }
            if shown != v.pageID {
                let turning = shown != nil
                if v.page != nil { turn(c, animated: turning) } else { shown = nil; clear(c) }
            } else if v.page == nil {
                shown = nil
                clear(c)
            } else if v.ink != shownInk, !changed, !penDown {
                // Undo or redo changed the ink.
                setDrawing(c)
            }
            if v.page != nil { dark = v.page!.isDark(app: app); look(c); showItems() }

            c.topRoom = v.topRoom
            c.drawingPolicy = v.tools.fingerDraws ? .anyInput : .pencilOnly
            oneFinger.forEach { $0.isEnabled = !v.tools.fingerDraws || !v.tools.draws || v.isReading }
            if tool != v.tools {
                if tool?.tool != v.tools.tool { c.finishEditing(); c.items.select(nil) }
                tool = v.tools
                c.tool = v.tools.pencilKitTool
            }
            c.isDrawingEnabled = v.tools.draws && canEdit
        }
        private var canEdit: Bool {
            guard let v = view else { return false }
            return shown == v.pageID && v.page != nil && v.state?.canEdit == true && !v.session.isReadOnly && !v.isReading
        }

        private func clear(_ c: PageCanvas) {
            isSetting = true
            c.drawing = PKDrawing()
            isSetting = false
            last = PKDrawing()
            shownInk = nil
            changed = false
            c.paper.setPDF(nil, neighbors: [])
            c.pictures.show([])
            c.items.show(Page(), results: [:], dark: dark)
        }
        private func turn(_ c: PageCanvas, animated: Bool) {
            guard let v = view, let page = v.page else { return }
            if penDown {
                // A page button was tapped mid-stroke. The stroke must not end up on the next page.
                c.cancelStroke()
                penDown = false
                v.session.isDrawing = false
            }
            let old = animated ? c.snapshotView(afterScreenUpdates: false) : nil
            let order = v.session.editor.order
            let forward = shown.flatMap { order.firstIndex(of: $0) }.map { $0 < (order.firstIndex(of: v.pageID) ?? 0) } ?? true
            shown = v.pageID
            c.pageSize = page.size
            setDrawing(c)
            c.layoutIfNeeded()
            c.showTop()
            guard let old, let host = c.superview else { return }
            old.frame = c.frame
            host.insertSubview(old, aboveSubview: c)
            let calm = UIAccessibility.isReduceMotionEnabled, w = forward ? c.bounds.width : -c.bounds.width
            if !calm { c.transform = CGAffineTransform(translationX: w, y: 0) }
            UIView.animate(withDuration: calm ? 0.2 : 0.3, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                if calm { old.alpha = 0 } else { c.transform = .identity; old.transform = CGAffineTransform(translationX: -w, y: 0) }
            } completion: { _ in old.removeFromSuperview() }
        }
        private func setDrawing(_ c: PageCanvas) {
            guard let v = view else { return }
            isSetting = true
            last = v.session.drawing(v.pageID) ?? PKDrawing()
            c.drawing = last
            isSetting = false
            shownInk = v.session.editor.ink(v.pageID)
            changed = false
        }
        private func look(_ c: PageCanvas) {
            guard let v = view, let page = v.page else { return }
            let style: UIUserInterfaceStyle = dark ? .dark : .light
            if c.overrideUserInterfaceStyle != style { c.overrideUserInterfaceStyle = style }
            c.pageSize = page.size
            c.paper.look = PaperView.Look(paper: page.paper, size: page.size, dark: dark, isPDF: page.background != nil)
            let near = [v.session.neighbor(1), v.session.neighbor(-1)].compactMap { $0 }.compactMap { v.app.pdfs.page(v.session.editor.page($0)?.background, in: v.session) }
            c.paper.setPDF(v.app.pdfs.page(page.background, in: v.session), neighbors: near)
        }
        private func showItems() {
            guard let v = view, let p = shown, let page = v.session.editor.page(p) else { return }
            canvas?.pictures.show(page.items)
            // Most changes are ink, and then the answers are the same as before.
            if solved?.page.items != page.items || solved?.page.id != page.id || solved?.degrees != v.tools.degrees {
                solved = (page, v.tools.degrees, page.solved(degrees: v.tools.degrees))
            }
            canvas?.items.show(page, results: solved!.results, dark: dark)
        }

        // MARK: Ink

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isSetting, shown != nil else { return }
            changed = true
            if !penDown { commitSoon() }
        }
        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            penDown = true
            view?.session.isDrawing = true
            canvas?.items.select(nil)
        }
        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
            penDown = false
            view?.session.isDrawing = false
            // The finished stroke can arrive just after this call.
            commitSoon()
        }
        private func commitSoon() {
            guard !commitWaiting else { return }
            commitWaiting = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.commitWaiting = false
                // Another stroke has begun. It will commit both when it ends.
                if !self.penDown { self.commit() }
            }
        }
        /// Hands the canvas's ink to the document.
        private func commit() {
            guard changed, let c = canvas, let v = view, let p = shown else { return }
            changed = false
            var d = c.drawing
            guard d != last else { return }
            let t = v.tools
            var fixed: PKDrawing?
            if t.tool == .eraser, t.erases.count < WritingKind.allCases.count {
                fixed = InkRules.protect(last, d, erases: t.erases)
            } else if t.tool == .writing, t.kind != .highlighter, t.scribbleErases, d.strokes.count == last.strokes.count + 1 {
                fixed = InkRules.scribble(d)
            }
            if let fixed {
                d = fixed
                isSetting = true
                c.drawing = d
                isSetting = false
            }
            last = d
            v.session.setDrawing(d.strokes.isEmpty ? nil : d, on: p)
            shownInk = v.session.editor.ink(p)
            if t.tool == .eraser, t.returnsAfterErasing { v.app.tools.strokeEnded() }
        }
        func leave() {
            hold?.invalidate()
            canvas?.finishEditing()
            commit()
            // Holds the session until its ink is on disk, even if its tab has gone.
            guard let s = view?.session else { return }
            s.isDrawing = false
            if s.editor.hasUnsaved { Task { _ = await s.finish() } }
        }

        // MARK: Hold for a clean shape

        @objc private func watched(_ g: UILongPressGestureRecognizer) {
            guard let c = canvas, let v = view, v.tools.tool == .writing, v.tools.holdMakesShapes, canEdit else { return }
            let p = Point(c.pagePoint(g))
            switch g.state {
            case .began:
                track = [p]
                waitForHold()
            case .changed:
                guard let l = track.last, l.distance(to: p) * Double(c.zoomScale) > 3 else { return }
                track.append(p)
                waitForHold()
            default:
                hold?.invalidate()
                track = []
            }
        }
        private func waitForHold() {
            hold?.invalidate()
            hold = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.held() }
            }
        }
        private func held() {
            guard penDown, track.count > 6, let c = canvas, let v = view, let p = shown,
                  let s = Geometry.shape(from: track, width: v.tools.style.width, color: v.tools.style.color) else { return }
            track = []
            c.cancelStroke()
            penDown = false
            v.session.isDrawing = false
            // A highlighter line stays see-through.
            var shape = s
            if v.tools.kind == .highlighter { shape.color.alpha = 0.4 }
            v.session.change { $0.edit(p) { $0.items.append(.shape(shape)) } }
            showItems()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        // MARK: Other touches

        @objc private func tapped(_ g: UITapGestureRecognizer) {
            guard let c = canvas, let v = view, canEdit else { return }
            let p = c.pagePoint(g), hit = c.items.item(at: p)
            switch v.tools.tool {
            case .text, .math:
                let math = v.tools.tool == .math
                switch hit {
                case .text(let t) where !math: c.items.edit(t.id)
                case .math(let m) where math: c.items.edit(m.id)
                case let i? where !c.items.isEditing: c.items.select(i.id); c.items.showMenu()
                default:
                    // The first tap outside only ends typing.
                    if c.items.isEditing { c.items.finishEditing() }
                    else if CGRect(origin: .zero, size: c.pageSize.cg).contains(p) { c.items.add(math: math, at: p) }
                }
            case .lasso, .image:
                c.items.select(hit?.id)
                if hit != nil { c.items.showMenu() }
            default: break
            }
        }
        @objc private func manyTapped(_ g: UITapGestureRecognizer) {
            guard canEdit, let s = view?.session else { return }
            if g.numberOfTouchesRequired == 2 { s.undo() } else { s.redo() }
        }
        @objc private func swiped(_ g: UISwipeGestureRecognizer) {
            guard let v = view else { return }
            let s = v.session
            guard let next = s.neighbor(g.direction == .left ? 1 : -1) else {
                // Past the last page: a new one, unless the last is still empty.
                if g.direction == .left, canEdit, let page = v.page, !page.items.isEmpty || page.background != nil || s.drawing(page.id) != nil { v.app.addPage(to: s, at: s.editor.order.count) }
                return
            }
            Task { await s.show(next) }
        }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let c = canvas else { return false }
            // When zoomed in, a swipe moves the page and does not turn it.
            if g is UISwipeGestureRecognizer { return !penDown && c.relativeZoom < 1.03 && !c.items.isEditing }
            return true
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let c = canvas else { return false }
            // Touches on the chosen item or the text being typed belong to them.
            if let v = touch.view, v !== c.items, v.isDescendant(of: c.items) { return false }
            if g is UISwipeGestureRecognizer { return touch.type == .direct }
            if let t = g as? UITapGestureRecognizer, t.numberOfTouchesRequired > 1 { return touch.type == .direct }
            if g is UILongPressGestureRecognizer { return c.drawingPolicy == .anyInput || touch.type == .pencil }
            return true
        }
        func scrollViewDidEndZooming(_ s: UIScrollView, with view: UIView?, atScale scale: CGFloat) { canvas?.zoomEnded() }

        func pencilInteraction(_ i: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
            if UIPencilInteraction.preferredTapAction != .ignore { view?.app.tools.switchEraser() }
        }
        func pencilInteraction(_ i: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
            if squeeze.phase == .ended, UIPencilInteraction.preferredSqueezeAction != .ignore { view?.app.tools.switchEraser() }
        }
    }
}
