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

/// Draws the paper's lines sharply at any zoom, in tiles, away from the main thread.
private final class LineTiles: NSObject, CALayerDelegate {
    private let lock = NSLock()
    private var look = PaperView.Look()
    func set(_ l: PaperView.Look) { lock.lock(); look = l; lock.unlock() }
    func draw(_ layer: CALayer, in ctx: CGContext) {
        lock.lock()
        let l = look
        lock.unlock()
        PaperDrawing.draw(l.paper, size: l.size, dark: l.dark, isPDF: l.isPDF, in: ctx)
    }
    func action(for layer: CALayer, forKey event: String) -> CAAction? { NSNull() }
}

/// The paper or PDF under the ink. Its bounds are in page units; the canvas scales it.
final class PaperView: UIView {
    struct Look: Equatable { var paper = Paper(), size = PageSize.letter, dark = false, isPDF = false }
    var look = Look() { didSet { if look != oldValue { redraw() } } }
    /// Screen points for one page unit when the page fits.
    var fit: CGFloat = 1 { didSet { if fit != oldValue { setNeedsLayout(); showPDF(preview: false) } } }
    var zoom: CGFloat = 1 { didSet { if zoom != oldValue { updateTiles() } } }
    private(set) var pdf: PDFPage?
    private var neighbors: [PDFPage] = []

    /// The whole paper in one picture. It is always there, under the tiles, so a missing tile is never a page without lines.
    private let whole = CALayer(), lines = InstantTiledLayer(), lineSource = LineTiles()
    private let picture = CALayer(), tiles = InstantTiledLayer(), tileSource = PDFTiles()
    private var ready: [(page: PDFPage, pixels: CGSize, image: CGImage)] = []
    private var working: Set<ObjectIdentifier> = []
    private static let queue = DispatchQueue(label: "notes.pdf", qos: .userInitiated)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        for l in [lines, tiles] {
            l.levelsOfDetail = 4
            l.levelsOfDetailBias = 3
            l.tileSize = CGSize(width: 512, height: 512)
        }
        picture.contentsGravity = .resize
        picture.isHidden = true
        tiles.delegate = tileSource
        tiles.isHidden = true
        lines.delegate = lineSource
        lines.needsDisplayOnBoundsChange = true
        whole.contentsGravity = .resize
        whole.minificationFilter = .trilinear      // thin lines stay even when the page is small
        layer.addSublayer(whole)
        layer.addSublayer(lines)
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
            // As sharp as the layer of a view.
            let sharp = max(traitCollection.displayScale, 1)
            if lines.contentsScale != sharp { lines.contentsScale = sharp }
            for l in [whole, lines] where l.frame != bounds { l.frame = bounds }
            picture.frame = bounds
            tiles.frame = bounds
        }
        showWhole()
        layer.shadowPath = UIBezierPath(rect: bounds).cgPath
        updateTiles()
    }
    private func quietly(_ f: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        f()
        CATransaction.commit()
    }
    private func redraw() {
        lineSource.set(look)
        // Under everything, so that a PDF that is still being drawn is plain paper and not a hole.
        layer.backgroundColor = (look.isPDF ? UIColor.white : PaperDrawing.background(look.paper.color, dark: look.dark)).cgColor
        quietly { lines.isHidden = look.isPDF; whole.isHidden = look.isPDF }
        // Tiles of another paper must not stay over the new one.
        lines.contents = nil
        if !look.isPDF { lines.setNeedsDisplay() }
        setNeedsLayout()
    }
    /// Pages mostly have the same paper, so they share its picture.
    private static let wholes: NSCache<NSString, CGImage> = { let c = NSCache<NSString, CGImage>(); c.countLimit = 3; return c }()
    private var wholeKey = ""
    /// Drawn before the page shows, unlike tiles, which come a moment later and leave gaps when the views around the page move.
    private func showWhole() {
        guard !look.isPDF, fit > 0, pixels.width > 1, pixels.height > 1 else { wholeKey = ""; whole.contents = nil; return }
        let p = pixels, k = min(1, 4096 / max(p.width, p.height)), size = CGSize(width: max(1, (p.width * k).rounded()), height: max(1, (p.height * k).rounded()))
        let key = "\(look) \(size)"
        guard key != wholeKey else { return }
        wholeKey = key
        let image: CGImage? = Self.wholes.object(forKey: key as NSString) ?? { () -> CGImage? in
            let f = UIGraphicsImageRendererFormat(), l = look
            f.scale = 1
            f.opaque = true
            f.preferredRange = .standard
            return UIGraphicsImageRenderer(size: size, format: f).image { c in
                c.cgContext.scaleBy(x: size.width / l.size.cg.width, y: size.height / l.size.cg.height)
                PaperDrawing.draw(l.paper, size: l.size, dark: l.dark, isPDF: false, in: c.cgContext)
            }.cgImage
        }()
        if let image { Self.wholes.setObject(image, forKey: key as NSString) }
        quietly { whole.contents = image }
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
