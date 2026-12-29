import NotesCore
import PDFKit
import PencilKit
import UIKit

/// While a recording is played: makes ink faint that was written later than the sound has got to.
/// It lays the page's own paper over that ink, nearly closed. The ink itself is never touched, so it cannot be changed or saved wrongly.
final class ReplayView: UIView {
    /// A copy of the page without ink, seen only through the shape of some strokes.
    private final class Veil: UIView {
        let paper = PaperView(), pictures = PicturesView()
        private let shape = CALayer()
        init() {
            super.init(frame: .zero)
            addSubview(paper)
            addSubview(pictures)
            layer.mask = shape
            alpha = 0.8
        }
        required init?(coder: NSCoder) { nil }
        override func layoutSubviews() {
            super.layoutSubviews()
            for v in [paper, pictures] as [UIView] where v.frame != bounds { v.frame = bounds }
            shape.frame = bounds
        }
        func cover(_ list: ArraySlice<Mark>) {
            var paths: [CGFloat: CGMutablePath] = [:]
            for m in list { let p = paths[m.width] ?? CGMutablePath(); p.addPath(m.path); paths[m.width] = p }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            shape.sublayers = paths.map { w, p in
                let l = CAShapeLayer()
                (l.path, l.lineWidth, l.fillColor, l.strokeColor, l.lineCap, l.lineJoin) = (p, w, nil, UIColor.black.cgColor, .round, .round)
                return l
            }
            CATransaction.commit()
            isHidden = list.isEmpty
        }
    }
    private struct Mark: @unchecked Sendable { var at: Double, path: CGPath, width: CGFloat }
    private struct Made: @unchecked Sendable { var pens: [Mark], markers: [Mark], under: UIImage? }

    private var ink: PKDrawing?, recording: Recording?, page: Page?, dark = false, time = 0.0
    private var made: Made?, making: Task<Void, Never>?, shown: (pens: Int, markers: Int) = (-1, -1)
    /// Highlighter ink lies over other writing. So that writing is drawn again over the veil.
    private var markers: Veil?, pens: Veil?
    private let under = UIImageView()
    var zoom: CGFloat = 1, fit: CGFloat = 1
    /// How many strokes are faint now.
    var hiddenCount: Int { isHidden || made == nil ? 0 : max(shown.pens, 0) + max(shown.markers, 0) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isHidden = true
        under.contentMode = .scaleToFill
    }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() { super.layoutSubviews(); for v in [markers, pens, under].compactMap({ $0 }) where v.frame != bounds { v.frame = bounds } }

    func hide() {
        guard !isHidden || recording != nil else { return }
        making?.cancel()
        (ink, recording, page, made, isHidden, shown) = (nil, nil, nil, nil, true, (-1, -1))
        subviews.forEach { $0.removeFromSuperview() }
        (markers, pens, under.image) = (nil, nil, nil)
    }
    /// `load` gets the page's pictures.
    func show(_ d: PKDrawing, _ r: Recording, at t: Double, page p: Page, pdf: PDFPage?, dark: Bool, load: ((FileID, @escaping (UIImage?) -> Void) -> Void)?) {
        time = t
        if page?.id != p.id { hide(); time = t }
        if markers == nil {
            for v in [Veil(), Veil()] { v.isHidden = true; v.pictures.load = load; if markers == nil { markers = v } else { pens = v } }
            [markers!, under, pens!].forEach(addSubview)
            setNeedsLayout()
        }
        for v in [markers!, pens!] {
            // At once, because the lines and the PDF take a moment to be drawn.
            v.backgroundColor = p.background != nil ? .white : PaperDrawing.background(p.paper.color, dark: dark)
            v.paper.look = PaperView.Look(paper: p.paper, size: p.size, dark: dark, isPDF: p.background != nil)
            if v.paper.fit != fit { v.paper.fit = fit }
            if v.paper.zoom != zoom { v.paper.zoom = zoom }
            v.paper.setPDF(pdf, neighbors: [])
            if page?.items != p.items { v.pictures.show(p.items) }
        }
        let isNew = ink != d || recording?.id != r.id || self.dark != dark
        (ink, recording, page, self.dark) = (d, r, p, dark)
        if isNew { make(d, r, p.size.cg, dark) } else { follow() }
        isHidden = false
    }
    private func make(_ d: PKDrawing, _ r: Recording, _ size: CGSize, _ dark: Bool) {
        making?.cancel()
        let scale = min(3, max(1, fit * traitCollection.displayScale))
        making = Task { [weak self] in
            let work = Task.detached(priority: .userInitiated) { autoreleasepool { Self.marks(d, r, size, dark, scale) } }
            let m = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            guard let self, !Task.isCancelled else { return }
            self.made = m
            self.shown = (-1, -1)
            self.under.image = m.under
            self.follow()
        }
    }
    nonisolated private static func marks(_ d: PKDrawing, _ r: Recording, _ size: CGSize, _ dark: Bool, _ scale: CGFloat) -> Made {
        var pens: [Mark] = [], markers: [Mark] = [], areas: [CGRect] = []
        for s in d.strokes {
            if Task.isCancelled { break }
            guard let t = r.time(of: s.path.creationDate) else { continue }
            let k = s.transform, grown = sqrt(abs(k.a * k.d - k.b * k.c)), path = CGMutablePath()
            var points = s.path.interpolatedPoints(by: .distance(2)).map { $0.location.applying(k) }
            if points.count == 1 { points.append(points[0]) }
            path.addLines(between: points)
            // A little wider than the ink. What shows there is the same paper.
            let wide = (s.path.map { max($0.size.width, $0.size.height) }.max() ?? 2) * grown + 2, m = Mark(at: t, path: path, width: wide.rounded(.up))
            if s.kind == .highlighter { markers.append(m); areas.append(s.renderBounds) } else { pens.append(m) }
        }
        let below = areas.isEmpty ? [] : d.strokes.filter { s in s.kind != .highlighter && areas.contains { $0.intersects(s.renderBounds) } }
        var image: UIImage?
        if !below.isEmpty { UITraitCollection(userInterfaceStyle: dark ? .dark : .light).performAsCurrent { image = PKDrawing(strokes: below).image(from: CGRect(origin: .zero, size: size), scale: scale) } }
        return Made(pens: pens.sorted { $0.at < $1.at }, markers: markers.sorted { $0.at < $1.at }, under: image)
    }
    /// Uncovers what the sound has reached.
    private func follow() {
        guard let m = made else { return }
        func later(_ l: [Mark]) -> ArraySlice<Mark> { l[(l.firstIndex { $0.at > time } ?? l.count)...] }
        let a = later(m.pens), b = later(m.markers)
        guard shown != (a.count, b.count) else { return }
        shown = (a.count, b.count)
        pens?.cover(a)
        markers?.cover(b)
        under.isHidden = b.isEmpty
    }
}
