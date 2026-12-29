import NotesCore
import PencilKit
import UIKit

/// What one handwritten line of math shows: its answer, or dots under what is not clear.
struct WrittenLine: Equatable {
    enum Show: Equatable { case answer(String), unclear([CGRect]), trouble(String), graph(GraphCopy) }
    var show: Show
    /// What was read, such as "5+5=".
    var source: String
    /// Positions belong only to this exact revision, even after another page is read.
    var revision: InkID?, indices: Set<Int>
    /// Around the writing, and where the answer goes.
    var frame: CGRect, place: AnswerPlace

    // Persist only an opaque fingerprint, never the contents of the equation.
    var suggestion: String?
    func presented(on page: PageID, mode: InkAnswerMode) -> Self {
        guard mode == .suggest, !text.isEmpty else { return self }
        let identity = "\(page)|\(frame.midX.rounded())|\(frame.midY.rounded())|\(source)|\(text)"
        let key = "acceptedInk." + SHA256.text(Data(identity.utf8))
        var copy = self
        copy.suggestion = UserDefaults.standard.bool(forKey: key) ? nil : key
        return copy
    }

    var text: String { if case .answer(let s) = show { s } else { "" } }
    var font: UIFont {
        // Capital letters and digits are about this much of a font's size.
        let f = UIFont(name: "BradleyHandITCTT-Bold", size: 100) ?? .systemFont(ofSize: 100)
        return f.withSize(min(max(place.height / f.capHeight * 100, 12), 160))
    }
    /// The answer's box in page units.
    var answerFrame: CGRect {
        if case .graph = show {
            let h = max(place.height, 18)
            return CGRect(x: place.x + h * 0.6, y: place.baseline - h, width: h * 1.2, height: h)
        }
        guard !text.isEmpty else { return frame }
        let f = font, w = ceil((text as NSString).size(withAttributes: [.font: f]).width), x = place.endsAtX ? place.x - w : place.x + place.height * 0.3
        return CGRect(x: x, y: place.baseline - f.ascender, width: w + 2, height: f.lineHeight)
    }
    /// Under the sum if there is something else, or the edge of the page, where the answer would go.
    func placed(on size: CGSize, isTaken: (CGRect) -> Bool) -> WrittenLine {
        // As high as the digits.
        func fits(_ l: WrittenLine) -> Bool {
            let f = l.answerFrame, h = l.place.height, r = CGRect(x: f.minX + 1, y: l.place.baseline - h * 0.85, width: f.width - 2, height: h * 0.7)
            return CGRect(origin: .zero, size: size).contains(r) && !isTaken(r)
        }
        guard !text.isEmpty, !indices.isEmpty, !fits(self) else { return self }
        var m = self
        m.place.x = max(frame.maxX, answerFrame.width + 4)
        m.place.endsAtX = true
        m.place.baseline = frame.maxY + place.height * 1.3
        return fits(m) || answerFrame.maxX > size.width && m.place.baseline < size.height ? m : self
    }
    var spoken: String {
        switch show {
        case .answer(let s): "\(source) answer \(s)"
        case .unclear: "\(source) not clear"
        case .trouble(let s): "\(source) \(s)"
        case .graph: "\(source) can be a graph"
        }
    }

    func draw(dark: Bool, in ctx: CGContext) {
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }
        func dots(_ r: CGRect, _ c: UIColor) {
            let p = UIBezierPath()
            p.move(to: CGPoint(x: r.minX, y: r.maxY + 5))
            p.addLine(to: CGPoint(x: max(r.maxX, r.minX + 6), y: r.maxY + 5))
            p.lineWidth = 2.5
            p.lineCapStyle = .round
            p.setLineDash([0, 5], count: 2, phase: 0)
            c.setStroke()
            p.stroke()
        }
        switch show {
        case .answer(let s): (s as NSString).draw(at: answerFrame.origin, withAttributes: [.font: font, .foregroundColor: Theme.answer(dark: dark)])
        case .unclear(let all): for r in all { dots(r, Theme.answer(dark: dark)) }
        case .graph:
            let c = Theme.answer(dark: dark)
            UIImage(systemName: "chart.xyaxis.line")?.withTintColor(c, renderingMode: .alwaysOriginal).draw(in: answerFrame)
        case .trouble: dots(frame, UIColor(hex: dark ? 0xF2A59F : 0xB3261E))
        }
    }
}

/// Reads the handwritten math on pages, away from the main thread.
actor PageMath {
    private let math: WrittenMath
    /// Turning ink into points is slow on a full page, so it is done once for each stroke.
    private var known: [PageID: [Key: [InkStroke]]] = [:]
    private struct Key: Hashable {
        var date: Date, seed: UInt32, count: Int, bounds: [CGFloat], mask: CGPath?
        init(_ s: PKStroke) {
            let b = s.renderBounds, t = s.transform
            date = s.path.creationDate
            seed = s.randomSeed
            count = s.path.count
            mask = s.mask?.cgPath
            bounds = [b.minX, b.minY, b.width, b.height, t.a, t.b, t.c, t.d]
        }
    }

    init?() {
        guard let r = try? ModelReader<MathModel>(bundle: .main) else { return nil }
        math = WrittenMath(reader: r)
    }

    private func ink(_ d: PKDrawing, _ page: PageID) -> ([InkStroke], [StrokeID: (index: Int, pieces: Int)]) {
        let known = self.known[page] ?? [:]
        var owner: [StrokeID: (index: Int, pieces: Int)] = [:]
        var used: [Key: [InkStroke]] = [:], out: [InkStroke] = []
        for (index, s) in d.strokes.enumerated() where s.kind != .highlighter {
            let k = Key(s)
            // A duplicate path in the same drawing still needs distinct IDs.
            let made = used[k] == nil ? (known[k] ?? Self.points(s)) : Self.points(s)
            if used[k] == nil { used[k] = made }
            for piece in made { owner[piece.id] = (index, made.count) }
            out += made
        }
        // A long note must not fill the memory.
        if self.known.count > 12 { self.known = [:] }
        self.known[page] = used
        return (out, owner)
    }
    /// A stroke that was partly erased gives one piece for each part that is left.
    private static func points(_ s: PKStroke) -> [InkStroke] {
        guard s.path.count > 0 else { return [] }
        let start = s.path.creationDate.timeIntervalSinceReferenceDate
        return s.visibleRanges.compactMap { part in
            var points = s.path.interpolatedPoints(in: part, by: .distance(1.5)).map { p in
                let q = p.location.applying(s.transform)
                return InkPoint(q.x, q.y, time: start + p.timeOffset)
            }
            if points.isEmpty {
                let p = s.path.interpolatedPoint(at: part.lowerBound), q = p.location.applying(s.transform)
                points = [InkPoint(q.x, q.y, time: start + p.timeOffset)]
            }
            return InkStroke(points: points)
        }
    }

    /// Throws only if it was cancelled, because the writing went on.
    func lines(_ page: PageID, _ d: PKDrawing, typed: [InkPage.Typed], degrees: Bool, revision: InkID? = nil, size: CGSize? = nil) async throws -> (lines: [WrittenLine], failed: Bool) {
        let (strokes, owner) = ink(d, page)
        let found = try await math.update(page, strokes: strokes, typed: typed, degrees: degrees)
        let byID = Dictionary(strokes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func box(_ id: StrokeID) -> CGRect? {
            guard let p = byID[id]?.points, let a = p.first else { return nil }
            return p.reduce(CGRect(x: a.x, y: a.y, width: 0, height: 0)) { $0.union(CGRect(x: $1.x, y: $1.y, width: 0, height: 0)) }
        }
        let out = found.lines.compactMap { l -> WrittenLine? in
            let show: WrittenLine.Show
            switch l.result.verdict {
            case .answer(let q, let exact): show = .answer(q.text() + (exact.map { " or \($0)" } ?? ""))
            // Ordinary notes are full of things like F = ma. Only a line that asks for an answer gets dots.
            case .unclear(let ids): if case .statement = l.line.kind { return nil }; show = .unclear(ids.compactMap(box))
            case .unsolved(let t): if case .statement = l.line.kind { return nil }; show = .trouble(t.message)
            case .graph(let f): if let c = f.copy { show = .graph(c) } else { return nil }
            case .set, .silent: return nil
            }
            // Avoid removing an unrelated fragment of a partly erased stroke.
            let ids = Set(l.line.strokes + l.line.sign)
            let parts = ids.compactMap { owner[$0] }
            let groups = Dictionary(grouping: parts) { $0.index }
            let complete = parts.count == ids.count && groups.values.allSatisfy { $0.first?.pieces == $0.count }
            return WrittenLine(show: show, source: l.result.source ?? "", revision: revision, indices: complete ? Set(groups.keys) : [], frame: l.line.frame.cg, place: l.line.answer)
        }
        guard let size, out.contains(where: { !$0.text.isEmpty }) else { return (out, found.readerFailed) }
        // A highlight may lie under an answer. Of a long curve, only the ink itself is in the way.
        let ink = d.strokes.enumerated().filter { $0.element.kind != .highlighter }.map { (n: $0.offset, box: $0.element.renderBounds, stroke: $0.element) }, items = typed.map(\.frame.cg)
        return (out.map { l in
            l.placed(on: size) { r in
                items.contains { $0.intersects(r) } || ink.contains { s in !l.indices.contains(s.n) && s.box.intersects(r) && s.stroke.visiblePoints(every: 3).contains { r.contains(CGPoint(x: $0.x, y: $0.y)) } }
            }
        }, found.readerFailed)
    }
    /// The strokes of a page that are not part of a line, to replace the line with typed math. Nil if none of the line was found.
    func without(_ indices: Set<Int>, _ d: PKDrawing) -> PKDrawing? {
        let left = PKDrawing(strokes: d.strokes.enumerated().compactMap { indices.contains($0.offset) ? nil : $0.element })
        return left.strokes.count < d.strokes.count ? left : nil
    }
}

/// Shows the answers above the ink. They are worked out again each time, and never become part of the note's ink.
final class WrittenMathView: UIView, UIEditMenuInteractionDelegate {
    private(set) var lines: [WrittenLine] = []
    private var dark = false, views: [LineView] = [], zoom: CGFloat = 1, chosen: WrittenLine?
    /// Replaces a line with typed math.
    var retype: ((WrittenLine, String) -> Void)?
    /// Puts a graph of a line under it.
    var graph: ((WrittenLine, GraphCopy) -> Void)?
    private lazy var menu = UIEditMenuInteraction(delegate: self)

    private final class LineView: UIView {
        var line: WrittenLine, dark: Bool
        init(_ l: WrittenLine, _ d: Bool) {
            line = l
            dark = d
            super.init(frame: l.answerFrame.union(l.frame).insetBy(dx: -4, dy: -10))
            backgroundColor = .clear
            isOpaque = false
            isAccessibilityElement = true
            accessibilityLabel = l.suggestion == nil ? l.spoken : "Suggested " + l.spoken + ". Tap to accept."
            if l.suggestion != nil { alpha = 0.55 }
            accessibilityTraits = .button
        }
        required init?(coder: NSCoder) { nil }
        override func draw(_ rect: CGRect) {
            guard let c = UIGraphicsGetCurrentContext() else { return }
            c.translateBy(x: -frame.minX, y: -frame.minY)
            line.draw(dark: dark, in: c)
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        addInteraction(menu)
    }
    required init?(coder: NSCoder) { nil }
    var spoken: [UIView] { views }
    // The canvas asks `line(at:)` when it is tapped. Everything else goes through, so the Pencil can write over an answer.
    override func hitTest(_ p: CGPoint, with event: UIEvent?) -> UIView? { nil }

    func show(_ new: [WrittenLine], dark d: Bool) {
        guard new != lines || d != dark else { return }
        lines = new
        dark = d
        var old = views
        views = new.map { l in
            // What has not changed stays, so nothing flickers while writing.
            if let n = old.firstIndex(where: { $0.line == l && $0.dark == d }) { return old.remove(at: n) }
            let v = LineView(l, d)
            v.contentScaleFactor = sharpness(v)
            addSubview(v)
            return v
        }
        old.forEach { $0.removeFromSuperview() }
    }
    private func sharpness(_ v: UIView) -> CGFloat { max(1, min(max(1, traitCollection.displayScale) * min(max(zoom, 1), 4), (6_000_000 / max(1, v.bounds.width * v.bounds.height)).squareRoot())) }
    func sharpen(zoom z: CGFloat) {
        zoom = z
        for v in views { v.contentScaleFactor = sharpness(v); v.setNeedsDisplay() }
    }

    /// The answer, or the dotted writing, at a place on the page.
    func line(at p: CGPoint) -> WrittenLine? {
        lines.first { l in
            let slack = 8 / max(zoom, 0.5)
            if case .graph = l.show { return l.answerFrame.insetBy(dx: -slack, dy: -slack).contains(p) }
            if case .answer = l.show {
                // The = sign counts too, as in Apple's notes.
                let a = l.answerFrame
                return a.union(CGRect(x: a.minX - l.place.height * 1.2, y: l.frame.minY, width: 1, height: l.frame.height)).insetBy(dx: -slack, dy: -slack).contains(p)
            }
            return l.frame.insetBy(dx: -slack, dy: -slack).contains(p)
        }
    }
    func showMenu(_ l: WrittenLine) {
        if let key = l.suggestion, let index = lines.firstIndex(of: l) {
            UserDefaults.standard.set(true, forKey: key)
            var accepted = lines
            accepted[index].suggestion = nil
            show(accepted, dark: dark)
            UIAccessibility.post(notification: .announcement, argument: "Answer accepted")
            return
        }
        chosen = l
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: l.answerFrame.midX, y: l.answerFrame.minY)))
    }
    func editMenuInteraction(_ i: UIEditMenuInteraction, targetRectFor _: UIEditMenuConfiguration) -> CGRect { chosen?.answerFrame ?? .null }
    func editMenuInteraction(_ i: UIEditMenuInteraction, menuFor c: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let l = chosen else { return nil }
        var all: [UIMenuElement] = [UIAction(title: "Read as " + (l.source.isEmpty ? "nothing" : l.source), attributes: .disabled) { _ in }]
        // Near the front, because the menu hides what does not fit behind an arrow.
        all.append(contentsOf: correctionActions(for: l))
        if case .trouble(let why) = l.show { all.append(UIAction(title: why, attributes: .disabled) { _ in }) }
        if case .graph(let c) = l.show { all.append(UIAction(title: "Make Graph") { [weak self] _ in self?.graph?(l, c) }) }
        if !l.text.isEmpty { all.append(UIAction(title: "Copy Answer") { _ in AskAI.copyOut(l.text) }) }
        if !l.source.isEmpty, !l.indices.isEmpty { all.append(UIAction(title: "Change to Typed Math") { [weak self] _ in self?.retype?(l, l.source) }) }
        return UIMenu(children: all)
    }
}
