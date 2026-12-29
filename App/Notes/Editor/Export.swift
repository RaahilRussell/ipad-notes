import NotesCore
import PDFKit
import PencilKit
import SwiftUI
import UIKit

/// Everything needed to draw a page away from the screen.
struct PagePicture: @unchecked Sendable {
    var page: Page, drawing: PKDrawing?, pdf: PDFPage?, dark = false
    var pictures: [FileID: UIImage] = [:]

    /// Without a scale, ink is drawn as shapes that stay sharp. That is for PDFs.
    func draw(in ctx: CGContext, inkScale: CGFloat? = nil) {
        let area = CGRect(origin: .zero, size: page.size.cg)
        PaperDrawing.draw(page.paper, size: page.size, dark: dark, isPDF: page.background != nil, in: ctx)
        if let pdf { PDFRender.draw(pdf, in: area, ctx) }
        UIGraphicsPushContext(ctx)
        for case .image(let p) in page.items { pictures[p.file]?.draw(in: p.frame.cg) }
        UIGraphicsPopContext()
        if let drawing, inkScale == nil {
            InkShapes.draw(drawing, in: area, dark: dark, ctx)
        } else if let drawing, let inkScale {
            UITraitCollection(userInterfaceStyle: dark ? .dark : .light).performAsCurrent {
                // The system cannot make a picture with a side over 8192 dots.
                let image = drawing.image(from: area, scale: min(inkScale, 8000 / max(area.width, area.height)))
                UIGraphicsPushContext(ctx)
                image.draw(in: area)
                UIGraphicsPopContext()
            }
        }
        let results = page.solved(degrees: degrees)
        for i in page.items { if let g = graphs[i.id] { g.draw(in: i.frame.cg, ctx) } else { ItemDrawing.draw(i, results[i.id], dark: dark, in: ctx) } }
        for l in written { l.draw(dark: dark, in: ctx) }
    }
    var degrees = false
    /// Made on the main thread, before drawing.
    var graphs: [ItemID: GraphPicture] = [:]
    /// Answers to handwritten sums.
    var written: [WrittenLine] = []

    func image(width: CGFloat) -> UIImage {
        let s = page.size.cg, k = width / s.width, f = UIGraphicsImageRendererFormat()
        f.scale = 2
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: s.height * k), format: f).image { c in
            c.cgContext.scaleBy(x: k, y: k)
            draw(in: c.cgContext, inkScale: max(1, k * 2))
        }
    }
}

extension AppState {
    /// A page from memory, or from disk if it is not loaded. Nil if it cannot be read.
    func picture(_ p: PageID, in s: Session, dark: Bool = false) async -> PagePicture? {
        if let page = s.editor.page(p) {
            let ink = s.drawing(p)      // now, before anything waits
            return PagePicture(page: page, drawing: ink, pdf: pdfs.page(page.background, in: s), dark: page.isDark(app: dark), pictures: await pictures(of: page, in: s), degrees: tools.degrees, graphs: graphs(of: page, dark: dark))
        }
        guard let ref = s.editor.ref(p) else { return nil }
        let store = s.store
        let load = await Task.detached(priority: .utility) { store.load(ref) }.value
        switch load {
        case .ready(let c), .older(let c):
            var d: PKDrawing?
            if let data = c.ink {
                d = await Task.detached(priority: .userInitiated) { try? PKDrawing(data: data) }.value
                if d == nil { return nil }
            }
            return PagePicture(page: c.page, drawing: d, pdf: pdfs.page(c.page.background, in: s), dark: c.page.isDark(app: dark), pictures: await pictures(of: c.page, in: s), degrees: tools.degrees, graphs: graphs(of: c.page, dark: dark))
        case .damaged, .unreadable: return nil
        }
    }

    private func graphs(of page: Page, dark: Bool) -> [ItemID: GraphPicture] {
        let all = page.items.compactMap { i -> Graph? in if case .graph(let g) = i { g } else { nil } }
        guard !all.isEmpty else { return [:] }
        let r = page.graphReadings(degrees: tools.degrees), isDark = page.isDark(app: dark)
        return all.reduce(into: [:]) { $0[$1.id] = GraphPicture($1, r, dark: isDark) }
    }
    private func pictures(of page: Page, in s: Session) async -> [FileID: UIImage] {
        var out: [FileID: UIImage] = [:]
        for case .image(let p) in page.items where out[p.file] == nil { out[p.file] = await pictures.image(p.file, in: s) }
        return out
    }

    /// Makes a PDF of some pages. Says so if any page could not be included.
    func makePDF(_ s: Session, pages: [PageID]) async -> URL? {
        canvas.finishEditing()
        var list: [PagePicture] = [], photos: [[FileID: URL]] = [], noPicture = 0, held: [PDFDocument] = []      // a page holds its PDF only weakly
        for p in pages {
            guard var x = await picture(p, in: s) else { continue }
            if let d = x.pdf?.document, held.last !== d { held.append(d) }
            if tools.answersInk, let d = x.drawing, let math {
                let solved = x.page.solved(degrees: tools.degrees)
                let typed = x.page.items.compactMap { i -> InkPage.Typed? in if case .math(let m) = i { InkPage.Typed(frame: Rect(ItemDrawing.frame(i, solved[i.id])), source: m.source) } else { nil } }
                // Only answers are shared. Dots are for the person writing.
                x.written = (try? await math.lines(p, d, typed: typed, degrees: tools.degrees, size: x.page.size.cg).lines.filter { !$0.text.isEmpty && $0.presented(on: p, mode: tools.inkAnswerMode).suggestion == nil }) ?? []
            }
            // A long note has more photos than fit in memory, so each is read again when its page is drawn.
            var urls: [FileID: URL] = [:]
            for case .image(let i) in x.page.items {
                if x.pictures[i.file] == nil { noPicture += 1 } else if let f = s.editor.files.first(where: { $0.id == i.file }) { urls[i.file] = place.root.appendingPathComponent(s.store.filePath(f)) }
            }
            x.pictures = [:]
            photos.append(urls)
            list.append(x)
        }
        let missing = pages.count - list.count
        let noPDF = list.filter { $0.page.background != nil && $0.pdf == nil }.count
        if noPDF > 0 { model.notice = "The PDF behind \(noPDF) page\(noPDF == 1 ? "" : "s") could not be read, so only your writing is in this file." }
        if noPicture > 0 { model.notice = "\(noPicture) picture\(noPicture == 1 ? "" : "s") could not be read and \(noPicture == 1 ? "is" : "are") not in this file." }
        if missing > 0 { model.notice = "\(missing) page\(missing == 1 ? "" : "s") could not be read and \(missing == 1 ? "is" : "are") not in this PDF." }
        guard !list.isEmpty else { return nil }
        let name = s.editor.title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: " ").shortened(to: 200)
        let all = list, files = photos
        defer { withExtendedLifetime(held) {} }
        return await Task.detached { () -> URL? in
            let k = PDFTrail.unit, trail = PDFTrail(all), began = Date()
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let url = folder.appendingPathComponent((name.isEmpty ? "Notes" : name) + ".pdf")
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).writePDF(to: url) { c in
                    for (n, x) in all.enumerated() {
                        autoreleasepool {
                            c.beginPage(withBounds: CGRect(x: 0, y: 0, width: x.page.size.width * k, height: x.page.size.height * k), pageInfo: [:])
                            trail.mark(n, c)
                            c.cgContext.scaleBy(x: k, y: k)
                            var x = x
                            x.pictures = files[n].compactMapValues { PictureFile.small($0, longest: 2400) }
                            x.draw(in: c.cgContext)
                            // Reading takes about a second a page, and nobody should have to wait long to share.
                            if let d = x.drawing, Date().timeIntervalSince(began) < 20 { HandwritingReader.write(d, size: x.page.size.cg, in: c.cgContext) }
                        }
                    }
                    trail.addContents(c.cgContext)
                }
                return url
            } catch { return nil }
        }.value
    }
}

/// Small page pictures for the Pages panel, kept in memory.
@MainActor final class Thumbnails {
    private let cache = NSCache<NSString, UIImage>()
    init() { cache.totalCostLimit = 50_000_000 }

    /// Changes whenever the page looks different.
    static func key(_ p: PageID, _ s: Session, dark: Bool) -> String {
        let r = s.editor.ref(p)
        if let page = s.editor.page(p) { return "\(p) \(s.editor.ink(p).map(\.description) ?? "-") \(page.hashValue) \(dark)" }
        return "\(p) \(r?.revision ?? 0) \(r?.ink ?? 0) \(dark)"
    }
    func image(_ p: PageID, _ s: Session, dark: Bool, app: AppState, width: CGFloat = 130) async -> UIImage? {
        let key = "\(Self.key(p, s, dark: dark)) \(width)" as NSString
        if let i = cache.object(forKey: key) { return i }
        guard let x = await app.picture(p, in: s, dark: dark), !Task.isCancelled else { return nil }
        let i = await Task.detached(priority: .utility) { x.image(width: width) }.value
        cache.setObject(i, forKey: key, cost: Int(i.size.width * i.size.height * 16))
        return i
    }
}

private extension String {
    /// A file name can hold 255 bytes, and one letter can be several.
    func shortened(to bytes: Int) -> String {
        var s = self
        while s.utf8.count > bytes { s.removeLast() }
        return s
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ v: UIActivityViewController, context: Context) {}
}
extension URL: @retroactive Identifiable { public var id: String { absoluteString } }
