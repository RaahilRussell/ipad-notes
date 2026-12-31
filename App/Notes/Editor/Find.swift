import NotesCore
import PencilKit
import SwiftUI

/// What a search found on one page, in page units, and which of them it is at.
struct FoundMarks: Equatable {
    var places: [CGRect] = [], at = 0
    /// Goes up each time the person asks for a match. Only then may the page move.
    var asked = 0
    var place: CGRect? { places.indices.contains(at) ? places[at] : nil }
}

/// The search in the open document. The places are worked out when a page is shown, so the index stays small.
@MainActor @Observable final class Finder {
    /// Changes when the page has to be looked at again.
    struct Key: Equatable { var search: Int, page: PageID, content: Page?, ink: InkID? }

    private(set) var document: DocumentID?
    private(set) var query = ""
    private(set) var isSimilar = false
    private(set) var isLooking = false
    private(set) var pages: [PageID] = []
    private var search = 0
    private var page: PageID?
    private var marks = FoundMarks()
    @ObservationIgnored private var asks = 0
    @ObservationIgnored private var went = 0
    /// Set by Previous Match, which comes to a page from its end.
    @ObservationIgnored private var fromEnd = false
    /// Which way to go on when a page has nothing after all, and how many pages may still be passed over.
    @ObservationIgnored private var direction = 1
    @ObservationIgnored private var skips = 0

    func start(_ q: String, _ hit: SearchHit, _ model: Model) {
        let found = model.pages(with: q, in: hit.document, similar: hit.isSimilar)
        // Only the title matched.
        guard !found.isEmpty else { return end(hit.document) }
        document = hit.document
        query = q.trimmingCharacters(in: .whitespacesAndNewlines)
        isSimilar = hit.isSimilar
        pages = found
        forget()
        fromEnd = false
        // A title says nothing about the page.
        (direction, skips) = (1, hit.page == nil ? found.count : 0)
        search += 1
        asks += 1
    }
    /// True once for each match asked for. Writing or scrolling with an open search must not pull the page back.
    func shouldGo(to m: FoundMarks) -> Bool {
        guard m.place != nil, m.asked != went else { return false }
        went = m.asked
        return true
    }
    /// Ends the search in this document, and leaves one in another alone.
    func end(_ id: DocumentID) {
        guard document == id else { return }
        document = nil
        pages = []
        forget()
        search += 1
    }
    private func forget() { page = nil; marks = FoundMarks(); isLooking = false }

    func found(on p: PageID) -> FoundMarks { p == page ? marks : FoundMarks() }
    func key(_ s: Session) -> Key? {
        document == s.id ? Key(search: search, page: s.current, content: s.editor.page(s.current), ink: s.editor.ink(s.current)) : nil
    }

    /// Marks the words on the page on screen.
    func look(in s: Session, _ app: AppState) async {
        guard document == s.id else { return }
        let p = s.current, now = search
        // After a change, waits for a pause in writing.
        if page == p { do { try await Task.sleep(for: .seconds(1.5)) } catch { return } }
        // Not loaded yet. It is looked at when it is.
        guard let content = s.editor.page(p) else { isLooking = true; return }
        isLooking = true
        let words = SearchWords(query), written = SearchWords(query, similar: isSimilar), ink = s.drawing(p), size = content.size.cg, reader = app.pdfText
        let pdf = content.background.flatMap { b in s.editor.files.first { $0.id == b.file }.map { (path: s.store.filePath($0), page: b.page) } }
        let typed = content.items.flatMap { ItemDrawing.places(of: words, in: $0) }
        let rest = await Task.detached(priority: .userInitiated) {
            (pdf.map { reader.places(of: words, path: $0.path, page: $0.page, size: size) } ?? []) + (ink.map { HandwritingReader.places(of: written, in: $0, size: size) } ?? [])
        }.value
        guard !Task.isCancelled, now == search, s.current == p else { return }
        isLooking = false
        let places = SearchOrder.reading((typed + rest).map { Rect($0) }).map(\.cg)
        if page == p {
            marks = FoundMarks(places: places, at: min(marks.at, max(places.count - 1, 0)), asked: asks)
        } else {
            marks = FoundMarks(places: places, at: fromEnd ? max(places.count - 1, 0) : 0, asked: asks)
            page = p
            fromEnd = false
        }
        // The index can be a little behind the page.
        if places.isEmpty, skips > 0 { skips -= 1; await turn(direction, in: s, app) } else { skips = 0 }
    }

    func step(_ by: Int, in s: Session, _ app: AppState) {
        let next = marks.at + by
        asks += 1
        if page == s.current, marks.places.indices.contains(next) { marks.at = next; marks.asked = asks; return say(s) }
        (direction, skips) = (by, pages.count)
        Task { await turn(by, in: s, app) }
    }
    private func turn(_ by: Int, in s: Session, _ app: AppState) async {
        guard let p = SearchOrder.page(from: s.current, step: by, order: s.editor.order, found: Set(pages)) else { return }
        if p == s.current {
            // The only page: go round on it.
            skips = 0
            marks.at = by > 0 ? 0 : max(marks.places.count - 1, 0)
            marks.asked = asks
            return say(s)
        }
        fromEnd = by < 0
        app.canvas.finishEditing()
        // Showing the page cancels the task that asked for it, so this goes on in its own.
        Task { await s.show(p) }
    }

    func label(_ s: Session) -> String {
        guard page == s.current, !(isLooking && marks.places.isEmpty) else { return "Looking…" }
        return marks.places.isEmpty ? "Not on this page" : "\(marks.at + 1) of \(marks.places.count) on this page"
    }
    private func say(_ s: Session) { UIAccessibility.post(notification: .announcement, argument: label(s)) }
}

/// Soft marks under the ink. They are never part of the note, and touches go through them.
final class FindMarksView: UIView {
    var shown = FoundMarks() { didSet { draw() } }
    private let all = CAShapeLayer(), one = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        all.fillColor = UIColor.systemYellow.withAlphaComponent(0.4).cgColor
        one.fillColor = UIColor.systemOrange.withAlphaComponent(0.55).cgColor
        for l in [all, one] { layer.addSublayer(l) }
    }
    required init?(coder: NSCoder) { nil }

    private func draw() {
        let path = CGMutablePath()
        for (i, r) in shown.places.enumerated() where i != shown.at { path.addPath(Self.mark(r)) }
        all.path = path
        one.path = shown.place.map(Self.mark)
    }
    private static func mark(_ r: CGRect) -> CGPath { UIBezierPath(roundedRect: r.insetBy(dx: -3, dy: -2), cornerRadius: 4).cgPath }
}

struct FindBar: View {
    @Environment(AppState.self) private var app
    let session: Session
    var body: some View {
        let f = app.finder
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(f.isSimilar ? "Similar to “\(f.query)”" : "“\(f.query)”").font(.footnote.bold()).lineLimit(1)
                Text(f.label(session)).font(.caption.monospacedDigit()).foregroundStyle(Theme.small)
            }.foregroundStyle(Theme.text).frame(maxWidth: 220, alignment: .leading).fixedSize(horizontal: true, vertical: false).padding(.horizontal, 12)
            IconButton(name: "Previous Match", symbol: "chevron.up", tint: Theme.text) { f.step(-1, in: session, app) }
            IconButton(name: "Next Match", symbol: "chevron.down", tint: Theme.text) { f.step(1, in: session, app) }
            IconButton(name: "End Search", symbol: "xmark", tint: Theme.text) { f.end(session.id) }
        }.card()
    }
}
