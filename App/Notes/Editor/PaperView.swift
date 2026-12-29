import NotesCore
import PDFKit
import UIKit

// Based on PaperUIView in OpenLeaf's Canvas.swift (GPL-3.0). Our papers, colors and page units.

private final class InstantTiledLayer: CATiledLayer {
    override class func fadeDuration() -> CFTimeInterval { 0 }
}

/// Draws the PDF page sharply when zoomed in, in tiles, away from the main thread.
private final class PDFTiles: NSObject, CALayerDelegate {
    private let lock = NSLock()
    private var page: PDFPage?, size = CGSize.zero
    /// True if that is something else than before.
    func set(_ p: PDFPage?, _ s: CGSize) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if p === page, s == size { return false }
        page = p
        size = s
        return true
    }
    func draw(_ layer: CALayer, in ctx: CGContext) {
        lock.lock()
        let p = page, s = size
        lock.unlock()
        if let p { PDFRender.draw(p, in: CGRect(origin: .zero, size: s), ctx) }
    }
    func action(for layer: CALayer, forKey event: String) -> CAAction? { NSNull() }
}

/// The paper or PDF under the ink. Its bounds are in page units; the canvas scales it.
final class PaperView: UIView {
    override class var layerClass: AnyClass { InstantTiledLayer.self }

    struct Look: Equatable { var paper = Paper(), size = PageSize.letter, dark = false, isPDF = false }
    var look = Look() { didSet { if look != oldValue { redraw() } } }
    /// Screen points for one page unit when the page fits.
    var fit: CGFloat = 1 { didSet { if fit != oldValue { showPDF(preview: false) } } }
    var zoom: CGFloat = 1 { didSet { if zoom != oldValue { updateTiles() } } }
    private(set) var pdf: PDFPage?
    private var neighbors: [PDFPage] = []

    private let lock = NSLock()
    private var drawn = Look()          // the copy tiles are drawn from
    private let picture = CALayer(), tiles = InstantTiledLayer(), tileSource = PDFTiles()
    private var ready: [(page: PDFPage, pixels: CGSize, image: CGImage)] = []
    private var working: Set<ObjectIdentifier> = []
    private static let queue = DispatchQueue(label: "notes.pdf", qos: .userInitiated)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        for l in [layer as? CATiledLayer, tiles].compactMap({ $0 }) {
            l.levelsOfDetail = 4
            l.levelsOfDetailBias = 3
            l.tileSize = CGSize(width: 512, height: 512)
        }
        picture.contentsGravity = .resize
        picture.isHidden = true
        tiles.delegate = tileSource
        tiles.isHidden = true
        layer.addSublayer(picture)
        layer.addSublayer(tiles)
        layer.shadowOpacity = 0.12
        layer.shadowRadius = 10
        layer.shadowOffset = CGSize(width: 0, height: 4)
        redraw()
    }
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        quietly {
            picture.frame = bounds
            tiles.frame = bounds
        }
        layer.shadowPath = UIBezierPath(rect: bounds).cgPath
        updateTiles()
    }
    private func quietly(_ f: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        f()
        CATransaction.commit()
    }
    private var settling: DispatchWorkItem?
    /// The layer asks for tiles only when it changes itself, and not when the views around it move, such as for a video.
    /// Then parts that came into sight stayed without lines. So all of them are drawn once more when everything is in place.
    func surroundingsChanged() {
        settling?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.layer.contents = nil; self?.setNeedsDisplay() }
        settling = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
    }
    private func redraw() {
        lock.lock()
        drawn = look
        lock.unlock()
        // Under the tiles, so that a page whose lines are still being drawn is plain paper and not a hole.
        layer.backgroundColor = (look.isPDF ? UIColor.white : PaperDrawing.background(look.paper.color, dark: look.dark)).cgColor
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        lock.lock()
        let l = drawn
        lock.unlock()
        PaperDrawing.draw(l.paper, size: l.size, dark: l.dark, isPDF: l.isPDF, in: ctx)
    }

    // MARK: PDF

    func setPDF(_ p: PDFPage?, neighbors n: [PDFPage]) {
        neighbors = n
        let changed = p !== pdf
        pdf = p
        if changed { showPDF(preview: true) } else { prepareNeighbors() }
    }
    private var pixels: CGSize {
        let k = fit * max(traitCollection.displayScale, 1)
        return CGSize(width: (look.size.cg.width * k).rounded(), height: (look.size.cg.height * k).rounded())
    }
    private func showPDF(preview: Bool) {
        updateTiles()
        guard let p = pdf, pixels.width > 1 else {
            quietly { picture.contents = nil; picture.isHidden = true }
            prepareNeighbors()
            return
        }
        quietly {
            picture.isHidden = false
            if let r = ready.first(where: { $0.page === p && $0.pixels == pixels }) { picture.contents = r.image; return }
            // A small picture at once, then the sharp one. Turning a page never shows the wrong page.
            if preview { picture.contents = PDFRender.image(p, pixels: CGSize(width: max(1, pixels.width * 0.3), height: max(1, pixels.height * 0.3))) }
            make(p)
        }
        prepareNeighbors()
    }
    private func prepareNeighbors() {
        for n in neighbors where n !== pdf && !ready.contains(where: { $0.page === n }) { make(n) }
    }
    private func make(_ p: PDFPage) {
        let id = ObjectIdentifier(p), size = PDFRender.size(p)
        guard !working.contains(id), size.width > 0, size.height > 0 else { return }
        // A neighbor can have another size, so measure it by its own shape.
        let target = p === pdf ? pixels : CGSize(width: pixels.width, height: (pixels.width * size.height / size.width).rounded())
        working.insert(id)
        Self.queue.async { [weak self] in
            let image = PDFRender.image(p, pixels: target)
            DispatchQueue.main.async {
                guard let self else { return }
                self.working.remove(id)
                guard let image else { return }
                self.ready.removeAll { $0.page === p }
                self.ready.append((p, target, image))
                while self.ready.count > 3, let i = self.ready.firstIndex(where: { $0.page !== self.pdf }) { self.ready.remove(at: i) }
                guard p === self.pdf else { return }
                self.quietly { self.picture.contents = image }
                if target != self.pixels { self.make(p) }
            }
        }
    }
    private func updateTiles() {
        let on = pdf != nil && zoom > fit * 1.01
        // The layer itself makes sharper tiles when zooming. Starting over at every step of a pinch would draw the PDF again and again.
        guard tileSource.set(on ? pdf : nil, bounds.size) else { return }
        quietly { tiles.isHidden = !on }
        if on { tiles.setNeedsDisplay() } else { tiles.contents = nil }
    }
}

/// Draws paper anywhere: on screen, in a thumbnail or in a PDF.
enum PaperDrawing {
    static func background(_ c: PaperColor, dark: Bool) -> UIColor {
        if dark { return UIColor(hex: 0x24221F) }
        return switch c {
        case .cream: UIColor(hex: 0xFFFEFA)
        case .white: .white
        case .grey: UIColor(hex: 0xECECEA)
        case .dark: UIColor(hex: 0x24221F)
        }
    }
    static func draw(_ p: Paper, size: PageSize, dark: Bool, isPDF: Bool, in ctx: CGContext) {
        ctx.setFillColor(isPDF ? UIColor.white.cgColor : background(p.color, dark: dark).cgColor)
        ctx.fill(CGRect(origin: .zero, size: size.cg))
        guard !isPDF else { return }
        let g = PaperPattern(p, size: size), ink = dark ? UIColor.white : UIColor(hex: 0x3A4A66)
        for strong in [false, true] {
            ctx.setStrokeColor(ink.withAlphaComponent(strong ? 0.4 : 0.17).cgColor)
            ctx.setLineWidth(strong ? 1.2 : 0.8)
            for l in g.lines where l.strong == strong { ctx.move(to: l.from.cg); ctx.addLine(to: l.to.cg) }
            ctx.strokePath()
        }
        ctx.setFillColor(ink.withAlphaComponent(0.32).cgColor)
        for d in g.dots { ctx.fillEllipse(in: CGRect(x: d.x - 1.1, y: d.y - 1.1, width: 2.2, height: 2.2)) }
    }
}

extension Page {
    /// PDFs are always white paper. Other pages follow their own color, then the app.
    func isDark(app: Bool) -> Bool { background == nil && (paper.color == .dark || app) }
}
