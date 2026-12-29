import NotesCore
import PDFKit
import PencilKit
import UIKit

/// The links and the contents list of imported PDFs, led to where their pages are in a new PDF.
struct PDFTrail {
    /// PDF units for one of ours.
    static let unit = 72.0 / 96
    private struct Link { var area: CGRect, url: URL? = nil, name: String? = nil }
    private var links: [[Link]], places: [[(name: String, at: CGPoint)]]
    private var contents: [Title] = []
    private final class Title {
        let text: String, page: Int?, at: CGPoint
        var inside: [Title] = []
        init(_ t: String, _ p: Int?, _ at: CGPoint) { (text, page, self.at) = (t, p, at) }
        /// Without titles that lead nowhere now, unless something under them still does.
        var kept: Title? { inside = inside.compactMap(\.kept); return page == nil && inside.isEmpty ? nil : self }
        var firstPage: (Int, CGPoint)? { page.map { ($0, at) } ?? inside.lazy.compactMap(\.firstPage).first }
        var dictionary: [String: Any] {
            var d: [String: Any] = [kCGPDFOutlineTitle as String: text]
            // A title whose own page is gone leads to the first one under it.
            if let (p, at) = firstPage {
                d[kCGPDFOutlineDestination as String] = p + 1
                d[kCGPDFOutlineDestinationRect as String] = CGRect(origin: at, size: .zero).dictionaryRepresentation
            }
            if !inside.isEmpty { d[kCGPDFOutlineChildren as String] = inside.map(\.dictionary) }
            return d
        }
    }

    init(_ all: [PagePicture]) {
        links = all.map { _ in [] }
        places = all.map { _ in [] }
        // Of two copies of a page, the first counts, as in the app.
        let new = Dictionary(all.enumerated().compactMap { n, x in x.pdf == nil ? nil : x.page.background.map { ($0, n) } }, uniquingKeysWith: { a, _ in a })
        /// A place on a page of the new PDF. Links and places count from the bottom there, also while drawing counts from the top.
        func find(_ b: PDFBackground, _ at: Point?) -> (page: Int, at: CGPoint)? {
            guard let n = new[b], let p = all[n].pdf else { return nil }
            let size = all[n].page.size.cg, q = at.map { $0.cg.applying(PDFRender.toPage(p, size)) } ?? .zero
            return (n, CGPoint(x: min(max(q.x, 0), size.width) * Self.unit, y: (size.height - min(max(q.y, 0), size.height)) * Self.unit))
        }
        var seen = Set<FileID>()
        for (n, x) in all.enumerated() {
            guard let p = x.pdf, let b = x.page.background else { continue }
            let t = PDFRender.toPage(p, x.page.size.cg).concatenating(CGAffineTransform(a: Self.unit, b: 0, c: 0, d: -Self.unit, tx: 0, ty: x.page.size.height * Self.unit))
            for l in PDFContents.links(on: p) {
                let area = l.bounds.applying(t)
                switch l.link {
                case .web(let u): links[n].append(Link(area: area, url: u))
                case .page(let q):
                    guard let to = find(PDFBackground(file: b.file, page: q), l.at) else { continue }
                    let name = "place \(n + 1).\(links[n].count + 1)"
                    links[n].append(Link(area: area, name: name))
                    places[to.page].append((name, to.at))
                }
            }
            guard seen.insert(b.file).inserted else { continue }
            var open: [Title] = []
            for e in PDFContents.entries(p.document, file: b.file) {
                let to = e.page.flatMap { find(PDFBackground(file: b.file, page: $0), e.at) }, new = Title(e.title, to?.page, to?.at ?? .zero)
                open.removeLast(max(open.count - e.depth, 0))
                if let last = open.last { last.inside.append(new) } else { contents.append(new) }
                open.append(new)
            }
        }
        contents = contents.compactMap(\.kept)
    }

    /// Call once for each page, after it has begun.
    func mark(_ n: Int, _ c: UIGraphicsPDFRendererContext) {
        for p in places[n] { c.addDestination(withName: p.name, at: p.at) }
        for l in links[n] {
            if let u = l.url { c.setURL(u, for: l.area) } else if let name = l.name { c.setDestinationWithName(name, for: l.area) }
        }
    }
    func addContents(_ c: CGContext) {
        if !contents.isEmpty { CGPDFContextSetOutline(c, [kCGPDFOutlineChildren as String: contents.map(\.dictionary)] as CFDictionary) }
    }
}

extension HandwritingReader {
    /// Puts what was read over the ink, unseen, so that the PDF can be searched and its words copied.
    static func write(_ d: PKDrawing, size: CGSize, in ctx: CGContext) {
        guard let p = picture(d, size) else { return }
        for l in lines(p.image) {
            let r = CGRect(x: p.area.minX + l.place.minX * p.area.width, y: p.area.minY + l.place.minY * p.area.height, width: l.place.width * p.area.width, height: l.place.height * p.area.height)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: l.text, attributes: [.font: UIFont.systemFont(ofSize: max(r.height * 0.8, 1))]))
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            guard width > 0, r.width > 0 else { continue }
            ctx.saveGState()
            ctx.setTextDrawingMode(.invisible)
            ctx.translateBy(x: r.minX, y: r.maxY - r.height * 0.2)
            ctx.scaleBy(x: r.width / width, y: -1)
            ctx.textMatrix = .identity
            ctx.textPosition = .zero
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }
    }
}
