import NotesCore
import PDFKit

/// A PDF's contents list and links. Based on OpenLeaf's PDFContents.swift (GPL-3.0).
enum PDFContents {
    struct Entry: Identifiable, Hashable, Sendable {
        struct Key: Hashable, Sendable { var file: FileID, number: Int }
        var id: Key, title: String, depth: Int
        /// The PDF page, from 0. Nil if the title leads nowhere.
        var page: Int?
        /// The place on that page, in the PDF's own units, if it names one.
        var at: Point?
    }
    /// So that a strange PDF cannot make an endless list.
    private static let deepest = 6, most = 3000

    static func entries(_ d: PDFDocument?, file: FileID) -> [Entry] {
        guard let d, let root = d.outlineRoot else { return [] }
        var out: [Entry] = []
        func walk(_ o: PDFOutline, _ depth: Int) {
            for i in 0..<o.numberOfChildren {
                guard out.count < most, let c = o.child(at: i) else { return }
                let title = (c.label ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
                if !title.isEmpty {
                    let to = place(c.destination, c.action, d)
                    out.append(Entry(id: .init(file: file, number: out.count), title: title, depth: depth, page: to?.page, at: to?.at))
                }
                if depth + 1 < deepest { walk(c, depth + 1) }
            }
        }
        walk(root, 0)
        return out
    }
    private static func place(_ to: PDFDestination?, _ action: PDFAction?, _ d: PDFDocument) -> (page: Int, at: Point?)? {
        guard let to = to ?? (action as? PDFActionGoTo)?.destination, let p = to.page else { return nil }
        let i = d.index(for: p), box = p.bounds(for: .cropBox), none = kPDFDestinationUnspecifiedValue
        guard i != NSNotFound else { return nil }
        // A place can leave out how far across or how far down it is.
        let x = to.point.x == none ? box.minX : to.point.x, y = to.point.y == none ? box.maxY : to.point.y
        return (i, to.point.x == none && to.point.y == none ? nil : Point(x, y))
    }

    /// A link's area on its PDF page, and where it leads.
    struct Area { var bounds: CGRect, link: Link, at: Point? }
    static func links(on p: PDFPage) -> [Area] {
        p.annotations.compactMap { a in
            guard let l = target(a, p.document) else { return nil }
            return Area(bounds: a.bounds, link: l, at: p.document.flatMap { place(a.destination, a.action, $0) }?.at)
        }
    }

    enum Link: Hashable { case web(URL), page(Int) }

    /// The link at a point, for a PDF page drawn as `PDFRender.draw` does in a page of this size. The nearest one within reach.
    static func link(at point: CGPoint, on p: PDFPage, size: CGSize, reach: CGFloat) -> Link? {
        let s = PDFRender.size(p)
        guard s.width > 0, s.height > 0, size.width > 0, size.height > 0 else { return nil }
        let k = min(size.width / s.width, size.height / s.height)
        let shown = CGPoint(x: (point.x - size.width / 2) / k + s.width / 2, y: s.height / 2 - (point.y - size.height / 2) / k)
        let at = shown.applying(p.transform(for: .cropBox).inverted())
        func distance(_ r: CGRect) -> CGFloat { hypot(max(r.minX - at.x, 0, at.x - r.maxX), max(r.minY - at.y, 0, at.y - r.maxY)) }
        let near = p.annotations.map { ($0, distance($0.bounds)) }.filter { $0.1 <= reach / k }.sorted { $0.1 < $1.1 }
        for (a, _) in near { if let l = target(a, p.document) { return l } }
        return nil
    }
    private static func target(_ a: PDFAnnotation, _ d: PDFDocument?) -> Link? {
        if let u = a.url ?? (a.action as? PDFActionURL)?.url { return PDFLinks.mayOpen(u) ? .web(u) : nil }
        return d.flatMap { place(a.destination, a.action, $0) }.map { .page($0.page) }
    }
}
