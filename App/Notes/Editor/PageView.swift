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
    let found: FoundMarks
    @Environment(\.colorScheme) private var scheme

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> PageCanvas {
        let c = PageCanvas()
        context.coordinator.attach(c)
        app.canvas.canvas = c
        app.canvas.stack = nil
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
        private var isSetting = false, changed = false, commitWaiting = false
        private var penDown = false { didSet { canvas?.penIsDown = penDown; if penDown != oldValue { view?.app.ask.pen(isDown: penDown) } } }
        private var tool: ToolState?, dark = false, isAppDark = false
        /// The tool of the stroke being drawn, even if another is chosen before it ends.
        private var toldMissing: Set<PageID> = [], asked: Asked?, reading: Task<Void, Never>?, spelled: Spelled?, spelling: Task<Void, Never>?
        private let fingers = FingerWatch()
        private var zoomBefore: CGFloat?
        /// For links: only a finger follows one, and not the hand that has just written.
        private var tapIsFinger = false, penLifted = 0.0
        private var strokeTool: ToolState?, watchedTool: ToolState?, erasedShapes: Set<ItemID> = []
        private var track: [Point] = [], hold: Timer?
        private var oneFinger: [UISwipeGestureRecognizer] = []
        /// Set when this page is one of several under one another. Then this canvas belongs to its page for good.
        weak var stack: PageStackView?
        /// Called once PencilKit has drawn the ink.
        var drawn: (() -> Void)?
        private var ended = Date.distantPast
        /// How many strokes there were when the pen came down. More of them means that something was written.
        private var strokesBefore = 0
        private let drop = PageDrop()
        /// The Pencil is down here, and it is not the start of a pinch.
        var isWriting: Bool { penDown && !fingers.areTogether }
        /// Ink of this page may still be on its way, so its canvas must stay.
        var isBusy: Bool { penDown || commitWaiting || changed || !erasedShapes.isEmpty || Date().timeIntervalSince(ended) < 0.5 }
        var isBare: Bool { last.strokes.isEmpty }
        /// The page has left the screen. Hands over everything before the canvas goes.
        func retire() {
            hold?.invalidate()
            if penDown { dropStroke() }
            canvas?.finishEditing()
            commit()
            reading?.cancel()
            stack = nil
        }

        func attach(_ c: PageCanvas) {
            canvas = c
            c.delegate = self
            c.flush = { [weak self] in self?.commit() }
            c.settle = { [weak self] in self?.settle() }
            c.catchUp = { [weak self] in self?.catchUp() }
            c.replayChanged = { [weak self] in self?.showReplay() }
            c.toolChosen = { [weak self] in self?.applyTool($0) }
            c.lassoGesture.delegate = self
            c.lasso.read = { [weak self] in
                guard let self, self.mayChange, let v = self.view, let p = self.shown, let page = v.session.editor.page(p) else { return nil }
                self.commit()
                return (self.last, page)
            }
            c.lasso.write = { [weak self] d, items in self?.write(d, items) }
            c.lasso.preview = { [weak self] d in self?.quietly { $0.drawing = d } }
            c.lasso.hasFile = { [weak self] f in self?.view?.session.editor.files.contains { $0.id == f } == true }
            c.lasso.addsSpace = { [weak self] in self?.view?.app.canvas.addsSpace == true }
            c.lasso.spaceAdded = { [weak self] in self?.view?.app.canvas.addsSpace = false }
            c.lasso.tell = { [weak self] in self?.view?.app.tell($0) }
            c.lasso.holds = { [weak self] in self?.view?.app.ask.pen(isDown: $0) }
            c.lasso.ask = { [weak self] in self?.ask(about: $0) }
            c.items.ask = { [weak self] in self?.ask(about: $0) }
            drop.target = { [weak self] in
                guard let self, self.mayChange, !self.penDown, let v = self.view, let p = self.shown else { return nil }
                return (v.app, v.session, p)
            }
            drop.refused = { [weak self] in self?.view?.app.tell("This page can't be changed now") }
            c.addInteraction(UIDropInteraction(delegate: drop))
            c.lasso.pickedChanged = { [weak self] in self?.view?.app.canvas.pickedChanged() }
            c.items.colors = { [weak self] in self?.view?.app.tools.styles[.pen]?.colors ?? [] }
            c.lassoGesture.addTarget(self, action: #selector(looped))
            if stack == nil { c.addInteraction(UIPencilInteraction(delegate: self)) }
            c.onZoom = { [weak self] z in
                // Not during a SwiftUI update.
                DispatchQueue.main.async { self?.view?.app.canvas.zoom = z }
            }
            c.items.change = { [weak self] group, body in
                guard let self, self.mayChange, let v = self.view, let p = self.shown else { return }
                v.session.change { $0.edit(p, group: group, body) }
                self.showItems()
            }
            c.pictures.load = { [weak self] file, done in
                guard let v = self?.view else { return }
                if let i = v.app.pictures.ready(file) { return done(i) }
                Task { done(await v.app.pictures.image(file, in: v.session)) }
            }
            c.math.graph = { [weak self, weak c] l, copy in if self?.mayChange == true { c?.items.addGraph(of: copy, under: l.frame) } }
            c.math.retype = { [weak self] in self?.retype($0, source: $1) }
            c.spelling.fix = { [weak self] in self?.rewrite($0, as: $1) }
            c.spelling.ignore = { [weak self] in SpellingRules.ignore($0.word); self?.checkAgain() }
            c.items.style = { [weak self] in self?.view?.app.tools.typing ?? TypingStyle() }
            c.items.typing = { [weak self] t in self?.view?.app.tools.typing = TypingStyle(t) }
            c.items.endGroup = { [weak self] in self?.view?.session.change { $0.endGroup() } }

            let watch = UILongPressGestureRecognizer(target: self, action: #selector(watched))
            watch.minimumPressDuration = 0
            watch.allowableMovement = .greatestFiniteMagnitude
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
            var all: [UIGestureRecognizer] = [watch, tap]
            for d in stack == nil ? [UISwipeGestureRecognizer.Direction.left, .right] : [] {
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
            fingers.landed = { [weak self, weak c] in self?.stack?.holdStill(); c?.glide.stop() }
            fingers.joined = { [weak self] in self?.zoomBefore = self?.view?.app.canvas.zoom; self?.dropPinchedStroke() }
            all.append(fingers)
            for g in all {
                g.cancelsTouchesInView = false
                g.delaysTouchesEnded = false
                g.delegate = self
                c.addGestureRecognizer(g)
            }
        }

        private func ask(about r: CGRect) {
            guard let c = canvas, let v = view, let p = shown else { return }
            let z = c.zoomScale, place = CGRect(x: r.minX * z, y: r.minY * z, width: r.width * z, height: r.height * z)
            // Once the menu has gone.
            DispatchQueue.main.async { v.app.askBox(about: r, on: p, in: c, at: place) }
        }

        // MARK: Showing

        func update(_ v: PageView, dark app: Bool) {
            guard let c = canvas else { return }
            isAppDark = app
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
            } else if v.ink != shownInk, !changed {
                // Undo or redo changed the ink.
                if penDown { dropStroke() }
                setDrawing(c)
            }
            if v.page != nil { dark = v.page!.isDark(app: app); look(c); showItems() }
            c.show(v.page == nil ? FoundMarks() : v.found) { !penDown && v.app.finder.shouldGo(to: v.found) }

            c.topRoom = v.topRoom
            c.drawingPolicy = v.tools.fingerDraws ? .anyInput : .pencilOnly
            oneFinger.forEach { $0.isEnabled = !v.tools.fingerDraws || !v.tools.draws || v.isReading }
            if v.isReading { c.items.select(nil); c.lasso.clear() }
            applyTool()
        }
        private func catchUp() {
            if let stack { return stack.sync() }
            guard let v = view else { return }
            let s = v.session, p = s.current
            update(PageView(app: v.app, session: s, pageID: p, page: s.editor.page(p), ink: s.editor.ink(p), state: s.states[p],
                            tools: v.app.tools, isReading: v.app.isReading, topRoom: v.topRoom, found: v.app.finder.found(on: p)), dark: isAppDark)
        }
        /// The app's own tools are always the newest. This view hears of them a moment later.
        private func applyTool(_ chosen: ToolState? = nil) {
            // A stroke keeps the tool it began with.
            guard !penDown, let c = canvas, let v = view else { return }
            let t = chosen ?? v.app.tools
            if tool != t {
                if tool?.tool != t.tool { c.finishEditing(); c.items.select(nil); c.lasso.clear() }
                tool = t
                c.tool = t.pencilKitTool
            }
            c.isDrawingEnabled = t.leavesInk && canEdit
            c.lassoGesture.isEnabled = t.tool == .lasso && canEdit
        }
        /// The page on the canvas can be changed, even while the next one is on its way.
        private var mayChange: Bool {
            guard let v = view, let p = shown else { return false }
            // Asks the app itself: this view hears of Read Only a moment later.
            return !v.app.isReading && !v.session.isReadOnly && v.session.states[p]?.canEdit == true
        }
        private var covered: PageID?
        private func quietly(_ body: (PageCanvas) -> Void) {
            guard let c = canvas else { return }
            isSetting = true
            body(c)
            isSetting = false
        }
        private func dropStroke() {
            // An eraser that was stopped must not take a shape away when it lifts, perhaps on another page.
            hold?.invalidate()
            track = []
            canvas?.cancelStroke()
            penDown = false
            strokeTool = nil
            view?.session.isDrawing = false
        }
        /// With finger drawing on, the first finger of a pinch or a two-finger tap must not write.
        private func dropPinchedStroke() {
            guard penDown, fingers.areTogether, canvas?.drawingPolicy == .anyInput else { return }
            dropStroke()
            // Whatever the canvas kept of it goes too.
            if !changed, let c = canvas, c.drawing != last { last = last.fresh; quietly { $0.drawing = last } }
        }
        private func settle() {
            // Ink that redo brings back was not written now, so the page does not move up for it.
            strokesBefore = .max
            if penDown { dropStroke(); if last != canvas?.drawing { changed = true } }
            commit()
        }
        /// One step for ink and objects together.
        private func write(_ d: PKDrawing?, _ items: @escaping (inout Page) -> Void) {
            guard mayChange, let v = view, let p = shown else { return }
            if let d = d?.fresh {
                let old = last.bounds
                quietly { $0.drawing = d }
                last = d
                v.session.setDrawing(d.strokes.isEmpty ? nil : d, on: p, items: items)
                shownInk = v.session.editor.ink(p)
                drawAgain(over: old, on: p)
            } else { v.session.change { $0.edit(p, items) } }
            showItems()
        }
        /// PencilKit can leave a part of the old ink on screen if the keyboard or a menu moves while the ink changes. An invisible stroke over the old place, shown for a moment, makes it draw there again.
        private func drawAgain(over old: CGRect, on p: PageID) {
            guard !old.isNull, !old.isEmpty else { return }
            let d = last
            func isStill() -> Bool { shown == p && isQuiet && last == d && canvas?.lasso.isPicking == false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, isStill() else { return }
                let points = [CGPoint(x: old.minX, y: old.minY), CGPoint(x: old.maxX, y: old.minY), CGPoint(x: old.minX, y: old.maxY), CGPoint(x: old.maxX, y: old.maxY)].enumerated().map {
                    PKStrokePoint(location: $0.element, timeOffset: Double($0.offset), size: CGSize(width: 2, height: 2), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
                }
                let cover = PKStroke(ink: PKInk(.pen, color: UIColor.black.withAlphaComponent(0.004)), path: PKStrokePath(controlPoints: points, creationDate: Date()))
                self.isCovered = true
                self.quietly { $0.drawing = PKDrawing(strokes: d.strokes + [cover]) }
                self.uncoverSoon(p)
            }
        }
        /// The invisible stroke must never be saved, also if something was written in that moment.
        private func uncover() {
            guard isCovered, let c = canvas else { return }
            isCovered = false
            let d = bare(c.drawing)
            quietly { $0.drawing = d }
        }
        private func bare(_ d: PKDrawing) -> PKDrawing { PKDrawing(strokes: d.strokes.filter { $0.ink.color.cgColor.alpha > 0.01 }) }
        /// A finished stroke may not have arrived yet.
        private var isQuiet: Bool { !penDown && !changed && Date().timeIntervalSince(ended) > 0.5 }
        private func uncoverSoon(_ p: PageID) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                guard let self, self.isCovered, self.shown == p else { return }
                if self.isQuiet { self.uncover() } else { self.uncoverSoon(p) }
            }
        }
        private var isCovered: Bool {
            get { covered != nil && covered == shown }
            set { covered = newValue ? shown : nil }
        }
        private var canEdit: Bool {
            guard let v = view else { return false }
            return shown == v.pageID && v.page != nil && v.state?.canEdit == true && !v.session.isReadOnly && !v.app.isReading
        }

        private func clear(_ c: PageCanvas) {
            c.lasso.forget()
            c.replay.hide()
            isSetting = true
            c.drawing = PKDrawing()
            isSetting = false
            last = PKDrawing()
            shownInk = nil
            changed = false
            c.paper.setPDF(nil, neighbors: [])
            c.pictures.show([])
            c.items.show(Page(), results: [:], dark: dark)
            reading?.cancel()
            asked = nil
            c.math.show([], dark: dark)
            spelling?.cancel()
            spelled = nil
            c.spelling.show([])
        }
        private func turn(_ c: PageCanvas, animated: Bool) {
            guard let v = view, let page = v.page else { return }
            if penDown {
                // A page button was tapped mid-stroke. The stroke must not end up on the next page.
                dropStroke()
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
            c.lasso.forget()
            isSetting = true
            last = v.session.drawing(v.pageID)?.fresh ?? PKDrawing()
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
            // In a stack, the pages beside it have their own pictures.
            let near = (stack == nil ? [v.session.neighbor(1), v.session.neighbor(-1)] : []).compactMap { $0 }.compactMap { v.app.pdfs.page(v.session.editor.page($0)?.background, in: v.session) }
            let pdf = v.app.pdfs.page(page.background, in: v.session)
            c.paper.setPDF(pdf, neighbors: near)
            if pdf == nil, page.background != nil, toldMissing.insert(page.id).inserted {
                // A white page without a word would look as if the PDF had been empty. Not during a SwiftUI update.
                DispatchQueue.main.async { v.app.model.notice = "The PDF behind this page could not be read. What you wrote is safe." }
            }
        }
        private func showItems() {
            guard let v = view, let p = shown, let page = v.session.editor.page(p) else { return }
            defer {
                canvas?.lasso.refresh(last, page)
                readMath(page)
                checkSpelling(page)
                showReplay()
            }
            // Most changes are ink, and then the items and answers are the same as before.
            if solved?.page.items == page.items, solved?.page.id == page.id, solved?.degrees == v.tools.degrees {
                if canvas?.items.isShowing(page, dark: dark) == true { return }
            } else {
                solved = (page, v.tools.degrees, page.solved(degrees: v.tools.degrees))
            }
            canvas?.pictures.show(page.items)
            canvas?.items.degrees = v.tools.degrees
            canvas?.items.show(page, results: solved!.results, dark: dark)
        }

        /// While a recording is played, ink from later than the sound is faint. That lies over the ink and changes nothing in it.
        private func showReplay() {
            guard let c = canvas, let v = view, let p = shown, let page = v.session.editor.page(p), let r = v.app.player.replay(in: v.session) else { canvas?.replay.hide(); return }
            c.replay.show(last, r, at: v.app.player.time, page: page, pdf: v.app.pdfs.page(page.background, in: v.session), dark: dark, load: c.pictures.load)
        }

        // MARK: Handwritten math

        private struct Asked: Equatable { var page: PageID, ink: InkID?, typed: [InkPage.Typed], degrees: Bool, dark: Bool, mode: InkAnswerMode }
        /// Answers written sums, a moment after the writing stops.
        private func readMath(_ page: Page) {
            guard let c = canvas, let v = view else { return }
            guard v.app.tools.answersInk, let math = v.app.math else {
                reading?.cancel()
                asked = nil
                c.math.show([], dark: dark)
                return
            }
            let typed = page.items.compactMap { i -> InkPage.Typed? in
                if case .math(let m) = i { InkPage.Typed(frame: Rect(c.items.frame(of: i)), source: m.source) } else { nil }
            }
            let new = Asked(page: page.id, ink: shownInk, typed: typed, degrees: v.app.tools.degrees, dark: dark, mode: v.app.tools.inkAnswerMode)
            guard new != asked else { return }
            let turned = asked?.page != new.page
            if turned { c.math.show([], dark: dark) }
            asked = new
            reading?.cancel()
            let ink = last, app = v.app, size = page.size.cg
            reading = Task { [weak self] in
                do {
                    if !turned { try await Task.sleep(for: .seconds(0.45)) }
                    let r = try await math.lines(new.page, ink, typed: typed, degrees: new.degrees, revision: new.ink, size: size)
                    try Task.checkCancellation()
                    guard let self, self.asked == new else { return }
                    self.canvas?.math.show(r.lines.map { $0.presented(on: new.page, mode: new.mode) }, dark: new.dark)
                    if r.failed { app.mathFailed() }
                } catch {}
            }
        }
        /// The written line goes, and the same math comes back typed, ready to correct. One undo step.
        private func retype(_ l: WrittenLine, source: String) {
            guard mayChange, let c = canvas, let v = view, let p = shown, let math = v.app.math else { return }
            commit()
            guard !penDown, let id = l.revision, id == shownInk, c.math.lines.contains(l), !l.indices.isEmpty else { return }
            let ink = last
            Task { [weak self] in
                let left = await math.without(l.indices, ink)
                guard let left, let self, self.shown == p, self.shownInk == id, !self.penDown, !self.changed, self.last == ink, self.mayChange else { return }
                let m = MathLine(frame: Rect(x: Double(l.frame.minX), y: Double(l.frame.minY), width: 200, height: 30), source: source)
                self.write(left) { $0.items.append(.math(m)) }
                v.app.tools.pick(.math)
                c.items.edit(m.id)
            }
        }

        // MARK: Tidying

        /// Strokes written here since the page was opened that have not been looked at yet. What was there before is never moved.
        private var untidy: Set<Date> = []
        private var tidying: Task<Void, Never>?
        /// After a pause, new words are made a little neater. One undo step, and what was undone is not done again.
        /// Not after an undo, because a new step would take away Redo.
        private func tidySoon(after s: Double = 0.9, holdsLast: Bool = true) {
            tidying?.cancel()
            guard let v = view, v.app.tidiesWriting, let p = shown else { untidy = []; return }
            tidying = Task { [weak self] in
                try? await Task.sleep(for: .seconds(s))
                guard !Task.isCancelled, let self, self.shown == p, self.isQuiet, self.mayChange, !v.session.editor.canRedo, let c = self.canvas, let page = v.session.editor.page(p), !c.lasso.isBusy, !c.items.isEditing else { return }
                let ink = self.last, new = self.untidy, sums = c.math.lines.map(\.frame), size = page.size.cg, paper = page.paper
                let work = Task.detached(priority: .userInitiated) { Tidying.tidied(ink, size: size, paper: paper, avoid: sums, holdsLast: holdsLast) { new.contains($0.path.creationDate) } }
                let made = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
                // If the pen came down again, the next pause does it.
                guard !Task.isCancelled, self.shown == p, self.last == ink, self.isQuiet, self.mayChange, !v.session.editor.canRedo, !c.lasso.isBusy, !c.items.isEditing else { return }
                self.untidy.subtract(new.subtracting(made.held))
                if let d = made.drawing { self.write(d) { _ in } }
                // The last word is finished if nothing more comes.
                if holdsLast, !self.untidy.isEmpty { self.tidySoon(after: 3, holdsLast: false) }
            }
        }

        // MARK: Spelling

        private var spellingWork: Task<[Misspelled], Never>?
        private struct Spelled: Equatable { var page: PageID, ink: InkID? }
        private func checkAgain() {
            spelled = nil
            if let p = shown, let page = view?.session.editor.page(p) { checkSpelling(page) }
        }
        /// Marks misspelled words in the ink, once the writing has rested for a while.
        private func checkSpelling(_ page: Page) {
            guard let c = canvas, let v = view else { return }
            guard v.app.checksSpelling, canEdit else {
                spelling?.cancel()
                spelled = nil
                c.spelling.show([])
                return
            }
            let new = Spelled(page: page.id, ink: shownInk)
            guard new != spelled else { return }
            // The strokes are other ones now, so an old mark must not be used.
            c.spelling.show([])
            spelled = new
            spelling?.cancel()
            let ink = last, size = page.size.cg
            guard !ink.strokes.isEmpty else { return }
            let before = spellingWork, items = page.items.map(\.frame.cg)
            spelling = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                // Reading a page cannot be stopped halfway, so two never run at once.
                _ = await before?.value
                guard !Task.isCancelled, let self, self.spelled == new, let c = self.canvas else { return }
                // By now the sums are known.
                let sums = c.math.lines.map(\.frame)
                let work = Task.detached(priority: .utility) { await Spelling.find(ink, size: size, ink: new.ink, avoid: sums, items: items) }
                self.spellingWork = work
                let found = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
                guard !Task.isCancelled, self.spelled == new, self.canEdit else { return }
                c.spelling.show(found)
                // Only words written just now, one at a time. A word that was put back with undo is not corrected again.
                if v.app.fixesSpelling, self.isQuiet, !v.session.editor.canRedo, !c.lasso.isBusy, !c.items.isEditing,
                   let m = found.first(where: { m in m.sure != nil && m.strokes.allSatisfy { ink.strokes.indices.contains($0) && self.fresh.contains(ink.strokes[$0].path.creationDate) } }), let word = m.sure {
                    self.rewrite(m, as: word, isAsked: false)
                }
            }
        }
        /// The misspelled word goes, and the right one comes in its place. One undo step.
        /// Strokes written here since the page was opened, in words that have not been corrected.
        private var fresh: Set<Date> = []
        private func rewrite(_ m: Misspelled, as word: String, isAsked: Bool = true) {
            guard mayChange, !penDown, let v = view, let p = shown, m.ink == shownInk else { return }
            let ink = last, app = v.app
            Task { [weak self] in
                let made = await Task.detached(priority: .userInitiated) { () -> PKDrawing? in
                    guard let writer = Spelling.writer, let new = Spelling.rewrite(m, as: word, in: ink, writer: writer), let first = m.strokes.min() else { return nil }
                    let gone = Set(m.strokes)
                    var all: [PKStroke] = []
                    for (n, s) in ink.strokes.enumerated() {
                        if n == first { all += new }
                        if !gone.contains(n) { all.append(s) }
                    }
                    return PKDrawing(strokes: all)
                }.value
                guard let self, self.shown == p, self.mayChange else { return }
                // A stroke that was just finished may not have arrived yet, and would be lost.
                for _ in 0..<20 where isAsked && !self.penDown && !self.isQuiet { try? await Task.sleep(for: .seconds(0.05)) }
                let isFree = isAsked || !(v.session.editor.canRedo || self.canvas?.lasso.isBusy == true || self.canvas?.items.isEditing == true)
                guard self.shown == p, self.mayChange, self.shownInk == m.ink, self.isQuiet, self.last == ink, isFree else { return isAsked ? app.tell("The page changed, so “\(m.word)” was left as it is. Tap it again to correct it.") : () }
                for n in m.strokes { self.fresh.remove(ink.strokes[n].path.creationDate) }
                guard let made else { return isAsked ? app.tell("There is no good way to write “\(word)” here") : () }
                // It remembers strokes by their number, and those are others now.
                self.canvas?.lasso.clear()
                self.write(made) { _ in }
            }
        }

        // MARK: Ink

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isSetting, shown != nil else { return }
            changed = true
            if !penDown { commitSoon() }
        }
        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            // A quick writer can begin again before the last stroke was handed over.
            // The canvas already draws this stroke with `t`, so handing over the last one must not change the tool now.
            let t = tool ?? view?.tools
            penDown = true
            view?.app.canvas.closeMenus()
            strokesBefore = canvas?.drawing.strokes.count ?? 0
            if changed { commit() }
            strokeTool = t
            view?.session.isDrawing = true
            _ = stack?.came(to: self)
            // Once every recognizer has heard of the touch, because a palm that landed first must not stop the Pencil.
            DispatchQueue.main.async { [weak self] in self?.dropPinchedStroke() }
            canvas?.items.select(nil)
        }
        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
            // Not for a stroke that was dropped because two fingers came down.
            if penDown { view?.app.canvas.lastPen = canvasView.drawingGestureRecognizer.location(in: nil); view?.app.strokeEnded() }
            penDown = false
            penLifted = CACurrentMediaTime()
            ended = Date()
            view?.session.isDrawing = false
            stack?.wrote()
            glideSoon()
            // The finished stroke can arrive just after this call.
            commitSoon()
            // If another tool was chosen meanwhile, its turn comes once the stroke is handed over.
            DispatchQueue.main.async { [weak self] in self?.applyTool() }
        }
        /// After a pause, writing near the bottom of the screen moves up.
        private func glideSoon() {
            let tool = strokeTool ?? view?.tools, lifted = penLifted
            guard let v = view, v.app.followsWriting, tool?.tool == .writing, tool?.kind != .highlighter else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + Glide.pause) { [weak self] in
                guard let self, let v = self.view, let c = self.canvas, let p = self.shown, !self.penDown, self.penLifted == lifted, v.app.followsWriting, v.app.tools.tool == .writing,
                      !v.isReading, !c.items.isEditing, !c.lasso.isPicking, c.drawing.strokes.count > self.strokesBefore, let ink = c.drawing.strokes.last else { return }
                if let s = self.stack { s.glide(past: ink.renderBounds, on: p) } else { c.glide(past: ink.renderBounds) }
            }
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
            let shapes = erasedShapes
            // An eraser that met no ink changes nothing, and must not be remembered.
            guard changed || !shapes.isEmpty else { if !penDown { strokeTool = nil }; return }
            guard let c = canvas, let v = view, let p = shown else { return }
            changed = false
            erasedShapes = []
            // Comparing and listing ink takes longer the more there is, so each is done once.
            // Never while another stroke is being drawn, which could be lost.
            if !penDown { uncover() }
            var d = isCovered ? bare(c.drawing) : c.drawing, isNew = d != last
            let t = strokeTool ?? tool ?? v.tools
            if !penDown { strokeTool = nil }
            var gone = shapes.intersection(v.session.editor.page(p)?.items.map(\.id) ?? [])
            if isNew, t.tool == .eraser, InkRules.isSame(last, d, t.erases) {
                // Only protected ink was rubbed, so nothing happened.
                last = last.fresh
                d = last
                isNew = false
                quietly { $0.drawing = d }
            }
            guard isNew || !gone.isEmpty else { return }
            var fixed: PKDrawing?
            if !isNew {} else if t.tool == .eraser, t.erases.count < WritingKind.allCases.count {
                fixed = InkRules.protect(last, d, erases: t.erases)
            } else if t.tool == .writing, t.kind != .highlighter, t.scribbleErases, case let all = d.strokes, InkRules.mayScribble(all.last), all.count > last.strokes.count {
                fixed = InkRules.scribble(d)
                gone = InkRules.scribbled(d, v.session.editor.page(p)?.items ?? [])
                if fixed == nil, !gone.isEmpty { fixed = PKDrawing(strokes: d.strokes.dropLast()) }
            }
            if let fixed {
                isNew = fixed != last
                d = fixed.fresh
                quietly { $0.drawing = d }
            }
            if isNew, fixed == nil, t.tool == .writing, t.kind != .highlighter, d.strokes.count > last.strokes.count {
                for s in d.strokes.suffix(d.strokes.count - last.strokes.count) { untidy.insert(s.path.creationDate); fresh.insert(s.path.creationDate) }
                tidySoon()
            }
            if !isNew { v.session.change { $0.edit(p) { $0.items.removeAll { gone.contains($0.id) } } } } else {
                last = d
                v.session.setDrawing(d.strokes.isEmpty ? nil : d, on: p, items: gone.isEmpty ? nil : { $0.items.removeAll { gone.contains($0.id) } })
                shownInk = v.session.editor.ink(p)
            }
            if !gone.isEmpty { showItems() }
            if t.tool == .eraser, t.returnsAfterErasing { v.app.tools.strokeEnded() }
        }
        func leave() {
            hold?.invalidate()
            canvas?.finishEditing()
            commit()
            // Holds the session until its ink is on disk, even if its tab has gone.
            guard let s = view?.session else { return }
            s.isDrawing = false
            penDown = false
            view?.app.ask.pen(isDown: false)
            if s.editor.hasUnsaved { Task { _ = await s.finish() } }
        }

        // MARK: Hold for a clean shape

        @objc private func watched(_ g: UILongPressGestureRecognizer) {
            if g.state == .began { watchedTool = penDown ? strokeTool ?? tool : tool }
            guard let c = canvas, let v = view, let t = watchedTool, t.leavesInk, canEdit else { return }
            let p = Point(c.pagePoint(g)), holds = t.tool == .writing && t.holdMakesShapes
            switch g.state {
            case .began:
                track = [p]
                if holds { waitForHold() }
            case .changed:
                guard let l = track.last, l.distance(to: p) * Double(c.zoomScale) > 3 else { return }
                track.append(p)
                if holds { waitForHold() }
            default:
                hold?.invalidate()
                if t.tool == .eraser, g.state == .ended, track.count > 1, let page = shown.flatMap({ v.session.editor.page($0) }) {
                    // In the same step as the ink this stroke erased.
                    erasedShapes.formUnion(InkRules.erased(track + [p], t, page.items))
                    if !erasedShapes.isEmpty { commitSoon() }
                }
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
            guard penDown, track.count > 6, let v = view, let p = shown, let t = strokeTool ?? tool,
                  let s = Geometry.shape(from: track, width: t.style.width, color: t.style.color) else { return }
            track = []
            dropStroke()
            // A highlighter line stays see-through.
            var shape = s
            if t.kind == .highlighter { shape.color.alpha = 0.4 }
            v.session.change { $0.edit(p) { $0.items.append(.shape(shape)) } }
            showItems()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        // MARK: Other touches

        func canvasViewDidFinishRendering(_ canvasView: PKCanvasView) { drawn?(); drawn = nil }
        @objc private func looped(_ g: LassoGesture) { if g.state == .began { _ = stack?.came(to: self) } }

        @objc private func tapped(_ g: UITapGestureRecognizer) {
            guard let c = canvas, let v = view else { return }
            // A finger beside the tools at the tip only puts them away.
            if tapIsFinger, v.app.canvas.tip != nil { v.app.canvas.tip = nil; return }
            // The first tap outside only ends typing, also on another page.
            if canEdit, stack?.came(to: self) == true { return }
            let p = c.pagePoint(g), hit = c.items.item(at: p)
            // With a recording open, a tap on ink plays from there, unless this touch writes.
            if hit == nil, !c.items.isEditing, !penDown, CACurrentMediaTime() - penLifted > 0.6, !(canEdit && v.tools.draws && (c.drawingPolicy == .anyInput || !tapIsFinger)),
               v.app.player.hear(at: p, on: last, in: v.session, reach: 14 / c.zoomScale) { return }
            guard canEdit else { if hit == nil { followLink(at: p) }; return }
            let mayAsk = !v.tools.leavesInk ? !(v.tools.tool == .lasso && c.lasso.contains(p)) : c.drawingPolicy == .pencilOnly && tapIsFinger && !penDown && CACurrentMediaTime() - penLifted > 0.6
            // With the pen, only a finger can ask about an answer, because the Pencil writes there.
            if hit == nil, !c.items.isEditing, mayAsk, let l = c.math.line(at: p) { return c.math.showMenu(l) }
            if hit == nil, !c.items.isEditing, mayAsk, let w = c.spelling.word(at: p) { return c.spelling.showMenu(w) }
            if hit == nil, c.drawingPolicy == .pencilOnly, followLink(at: p) { return }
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
            case .lasso where c.lasso.contains(p): c.lasso.showMenu()
            case .lasso, .image:
                let had = c.lasso.isPicking || c.items.selected != nil
                c.lasso.clear()
                c.items.select(hit?.id)
                if hit != nil { c.items.showMenu() } else if !had, v.tools.tool == .lasso { c.lasso.offerPaste(at: p) }
            default: break
            }
        }
        /// True if there is a link in the PDF here.
        @discardableResult private func followLink(at p: CGPoint) -> Bool {
            guard tapIsFinger, !penDown, CACurrentMediaTime() - penLifted > 0.6, let c = canvas, let v = view, shown == v.pageID,
                  !c.items.isEditing, c.items.selected == nil, !c.lasso.isPicking,
                  let b = v.page?.background, let pdf = v.app.pdfs.page(b, in: v.session),
                  let l = PDFContents.link(at: p, on: pdf, size: c.pageSize.cg, reach: 6 / c.zoomScale) else { return false }
            v.app.follow(l, file: b.file, in: v.session)
            return true
        }
        @objc private func manyTapped(_ g: UITapGestureRecognizer) {
            // A quick pinch can look like a tap.
            // So can two parts of the hand beside the Pencil.
            let before = zoomBefore
            zoomBefore = nil
            guard canEdit, let v = view, !fingers.haveMoved, before.map({ abs($0 - v.app.canvas.zoom) < 0.005 }) ?? true, CACurrentMediaTime() - FingerWatch.pencilAt > 0.6 else { return }
            switch g.numberOfTouchesRequired + fingers.onHandle {
            case 2: v.app.undo(v.session)
            case 3: v.app.redo(v.session)
            default: break
            }
        }
        @objc private func swiped(_ g: UISwipeGestureRecognizer) {
            guard let v = view else { return }
            let s = v.session
            guard let next = s.neighbor(g.direction == .left ? 1 : -1) else {
                if g.direction == .left, canEdit { v.app.goPastEnd(s) }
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
            if g is FingerWatch { return true }
            if g is UITapGestureRecognizer { tapIsFinger = touch.type != .pencil }
            if g is UILongPressGestureRecognizer || g is LassoGesture { return c.drawingPolicy == .anyInput || touch.type == .pencil }
            return true
        }
        func scrollViewDidEndZooming(_ s: UIScrollView, with view: UIView?, atScale scale: CGFloat) { canvas?.zoomEnded() }

        func pencilInteraction(_ i: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
            view?.app.pencil(tap, in: i.view)
        }
        func pencilInteraction(_ i: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
            view?.app.pencil(squeeze, in: i.view)
        }
    }
}
