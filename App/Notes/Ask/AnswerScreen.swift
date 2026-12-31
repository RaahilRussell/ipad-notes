import NotesCore
import PencilKit
import SwiftUI
import UIKit

/// Shows how an answer will look before it is added. It becomes a new page, or a text box in an empty place. Nothing on the page is changed.
struct AnswerScreen: View {
    private enum Place: Hashable { case page, beside }
    private struct Plan { var pages: [Page] = [], box: TextBox?, pictures: [UIImage] = [] }

    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let session: Session, answer: Answer
    var added: () -> Void = {}
    @State private var place = Place.page
    @State private var plans: [Place: Plan] = [:]
    @State private var on: PageID?
    @State private var isAdding = false

    var body: some View {
        let plan = plans[place]
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Where", selection: $place) { Text("New Page").tag(Place.page); Text("Beside My Writing").tag(Place.beside) }.pickerStyle(.segmented).padding(16)
                if place == .beside, let plan, plan.box == nil {
                    Text("There is no empty place on this page that is big enough. Add it as a new page.").font(.callout).foregroundStyle(Theme.small).multilineTextAlignment(.center).padding(40)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            ForEach((plan?.pictures ?? []).indices, id: \.self) { i in Image(uiImage: plan!.pictures[i]).resizable().scaledToFit().shadow(color: .black.opacity(0.15), radius: 6, y: 2).accessibilityLabel("How it will look") }
                            if plan == nil { ProgressView().padding(40) }
                        }.padding(16)
                    }
                }
            }
            .background(Theme.background)
            .navigationTitle("Add to Note").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add") { add() }.disabled(isAdding || plan == nil || plan!.pages.isEmpty && plan!.box == nil) }
            }
            .task(id: place) { if plans[place] == nil { plans[place] = await make(place) } }
        }
    }

    private var label: String { AskWords.label(app.ask.copiedFrom, isSummary: answer.hasTitle, date: Date()) }
    private func make(_ place: Place) async -> Plan {
        let p = on ?? session.current
        on = p
        guard let now = session.editor.page(p), place == .page || session.states[p]?.canEdit == true else { return Plan() }
        let answer = answer, label = label
        if place == .page {
            // Without lines, because typed words do not sit on them.
            let paper = now.background == nil ? Paper(style: .blank, color: now.paper.color) : Paper(style: .blank, color: .white)
            return await Task.detached(priority: .userInitiated) {
                let pages = answer.pages(size: now.size, paper: paper, label: label, measure: Self.high)
                return Plan(pages: pages, pictures: pages.prefix(20).map { PagePicture(page: $0, drawing: nil, pdf: nil, dark: $0.isDark(app: false)).image(width: 500) })
            }.value
        }
        guard var x = await app.picture(p, in: session) else { return Plan() }
        let q = app.ask.lastAsked, middle = app.canvas.canvas?.middle ?? CGPoint(x: now.size.width / 2, y: now.size.height / 2)
        let near = q?.page == p ? q?.circled.map { Point(Double($0.maxX), Double($0.midY)) } : nil
        // Answers beside handwritten sums are not ink, but nothing should cover them.
        let sums = app.canvas.canvas?.math.lines.map { CGRect(x: $0.frame.minX, y: $0.frame.minY, width: $0.frame.width + 140, height: $0.frame.height) } ?? []
        let picture = x
        let box = await Task.detached(priority: .userInitiated) { () -> TextBox? in
            // A little room to what is there already.
            guard let free = picture.freeSpace(besides: sums) else { return nil }
            let gap = 12.0
            let text = answer.text(label: label)
            for w in [360.0, 300, 240, 190] {
                let h = Self.high(text, 15, false, w)
                guard var f = free.place(width: w + 2 * gap, height: h + 2 * gap, near: near ?? Point(middle)) else { continue }
                (f.x, f.y, f.width, f.height) = (f.x + gap, f.y + gap, w, h)
                var t = TextBox(frame: f, text: text)
                t.size = 15
                return t
            }
            return nil
        }.value
        guard let box else { return Plan() }
        x.page.items.append(.text(box))
        let with = x, i = await Task.detached(priority: .userInitiated) { with.image(width: 500) }.value
        return Plan(box: box, pictures: [i])
    }
    private nonisolated static func high(_ s: String, _ size: Double, _ bold: Bool, _ width: Double) -> Double {
        var t = TextBox(frame: Rect(x: 0, y: 0, width: width, height: 0), text: s)
        (t.size, t.bold) = (size, bold)
        return Double(ItemDrawing.measure(ItemDrawing.text(t, dark: false), width: width).height)
    }

    /// One undo step. The page may have changed while the preview was open, so it is looked at again.
    private func add() {
        guard !isAdding, let plan = plans[place], let p = on else { return }
        guard app.model.session === session, !session.isReadOnly, !app.isReading, let i = session.editor.order.firstIndex(of: p), place == .page || session.states[p]?.canEdit == true else { app.tell("This page can't be changed now. Nothing was added"); return dismiss() }
        isAdding = true
        app.canvas.finishEditing()
        if let b = plan.box, place == .beside {
            session.change { $0.edit(p) { $0.items.append(.text(b)) } }
            if session.current == p { app.canvas.canvas?.items.select(b.id) }
        } else {
            session.change { $0.insert(plan.pages, at: i + 1) }
            if let first = plan.pages.first { Task { await session.show(first.id) } }
        }
        app.ask.added()
        added()
    }
}

extension PagePicture {
    /// Where nothing is written, drawn or printed.
    func freeSpace(besides more: [CGRect]) -> FreeSpace? {
        var plain = self
        plain.dark = false
        plain.page.paper = Paper(style: .blank, color: .white)
        let cell = 8.0, dots = 4, columns = Int(page.size.width / cell), rows = Int(page.size.height / cell), w = columns * dots, h = rows * dots
        guard columns > 0, rows > 0, let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        let k = Double(dots) / cell
        // Upside down, as UIKit draws.
        c.translateBy(x: 0, y: CGFloat(h))
        c.scaleBy(x: k, y: -k)
        c.setFillColor(gray: 1, alpha: 1)
        c.fill(CGRect(origin: .zero, size: page.size.cg))
        plain.draw(in: c, isPlain: true)
        c.setFillColor(gray: 0, alpha: 1)
        more.forEach { c.fill($0) }
        guard let d = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var taken = Array(repeating: false, count: columns * rows)
        for y in 0..<h { for x in 0..<w where d[y * w + x] < 243 { taken[y / dots * columns + x / dots] = true } }
        return FreeSpace(columns: columns, rows: rows, cell: cell, taken: taken)
    }
}

/// Words and pictures dragged onto a page, such as from an answer in the sidebar.
final class PageDrop: NSObject, UIDropInteractionDelegate {
    /// The page it lands on. Nil if it cannot be changed.
    var target: (() -> (app: AppState, session: Session, page: PageID)?)?
    var refused: (() -> Void)?
    private var toldRefused = false

    func dropInteraction(_ i: UIDropInteraction, canHandle s: UIDropSession) -> Bool { s.canLoadObjects(ofClass: UIImage.self) || s.canLoadObjects(ofClass: NSString.self) }
    func dropInteraction(_ i: UIDropInteraction, sessionDidEnter s: UIDropSession) { if target?() == nil, !toldRefused { toldRefused = true; refused?() } }
    func dropInteraction(_ i: UIDropInteraction, sessionDidEnd s: UIDropSession) { toldRefused = false }
    func dropInteraction(_ i: UIDropInteraction, sessionDidUpdate s: UIDropSession) -> UIDropProposal { UIDropProposal(operation: target?() == nil ? .forbidden : .copy) }
    func dropInteraction(_ i: UIDropInteraction, performDrop s: UIDropSession) {
        guard let c = i.view as? PageCanvas, let t = target?() else { return }
        let at = s.location(in: c), p = CGPoint(x: at.x / c.zoomScale, y: at.y / c.zoomScale)
        // One thing at a time, so that a drop is one undo step.
        guard let from = s.items.first?.itemProvider else { return }
        if from.canLoadObject(ofClass: UIImage.self) {
            _ = from.loadDataRepresentation(for: .image) { d, _ in Task { @MainActor in await t.app.addPicture(d, to: t.session, on: t.page, at: p) } }
        } else if from.canLoadObject(ofClass: NSString.self) {
            from.loadObject(ofClass: NSString.self) { s, _ in
                let words = (s as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                Task { @MainActor in t.app.addText(words, to: t.session, on: t.page, at: p) }
            }
        }
    }
}

extension AppState {
    /// A text box where the words were dropped, as wide as they need.
    func addText(_ s: String, to session: Session, on p: PageID, at place: CGPoint) {
        guard !s.isEmpty else { return }
        // A page dragged out of the Pages panel is not text.
        if session.editor.order.contains(where: { "page " + $0.description == s }) { return }
        guard mayAdd(to: session, p), let size = session.editor.page(p)?.size else { return }
        let long = "That is too long for one page. Copy it, then add it from the sidebar"
        guard s.count <= 10_000 else { return tell(long) }
        canvas.finishEditing()
        var t = TextBox(frame: Rect(x: 0, y: 0, width: 0, height: 0), text: s)
        t.size = 16
        let words = ItemDrawing.text(t, dark: false), most = max(60, min(420, size.width - 32))
        t.frame.width = min(Double(ItemDrawing.measure(words).width) + 8, most)
        let high = Double(ItemDrawing.measure(words, width: t.frame.width).height)
        guard high <= size.height - 16 else { return tell(long) }
        t.frame.height = high
        t.frame.x = min(max(Double(place.x), 8), size.width - t.frame.width - 8)
        t.frame.y = min(max(Double(place.y) - 10, 8), size.height - high - 8)
        let made = t
        session.change { $0.edit(p) { $0.items.append(.text(made)) } }
        if session.current == p { canvas.canvas?.items.select(made.id) }
    }
}
