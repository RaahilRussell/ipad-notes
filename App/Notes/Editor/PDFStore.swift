import NotesCore
import PDFKit
import UIKit

/// PDF drawing. Based on OpenLeaf's PDFSupport.swift (GPL-3.0).
enum PDFRender {
    static func size(_ p: PDFPage) -> CGSize {
        let b = p.bounds(for: .cropBox)
        return p.rotation % 180 == 0 ? b.size : CGSize(width: b.height, height: b.width)
    }
    /// Page sizes in our units, 96 to the inch. Nil if the PDF cannot be opened.
    static func pageSizes(_ data: Data) -> [PageSize]? {
        guard let d = PDFDocument(data: data), !d.isLocked, d.pageCount > 0 else { return nil }
        return (0..<d.pageCount).map { i in
            guard let p = d.page(at: i) else { return .letter }
            let s = size(p)
            guard s.width > 1, s.height > 1 else { return .letter }
            return PageSize(width: Double(s.width) * 96 / 72, height: Double(s.height) * 96 / 72)
        }
    }
    static func draw(_ p: PDFPage, in r: CGRect, _ ctx: CGContext) {
        let s = size(p)
        guard s.width > 0, s.height > 0 else { return }
        let k = min(r.width / s.width, r.height / s.height)
        ctx.saveGState()
        ctx.clip(to: r)
        ctx.translateBy(x: r.midX - s.width * k / 2, y: r.midY + s.height * k / 2)
        ctx.scaleBy(x: k, y: -k)
        p.draw(with: .cropBox, to: ctx)
        ctx.restoreGState()
    }
    /// From the PDF's own places to ours, for a page drawn as `draw` does.
    static func toPage(_ p: PDFPage, _ to: CGSize) -> CGAffineTransform {
        let s = size(p), k = min(to.width / max(s.width, 1), to.height / max(s.height, 1))
        return p.transform(for: .cropBox)
            .concatenating(CGAffineTransform(scaleX: k, y: -k))
            .concatenating(CGAffineTransform(translationX: (to.width - s.width * k) / 2, y: (to.height + s.height * k) / 2))
    }
    static func image(_ p: PDFPage, pixels: CGSize) -> CGImage? {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = true
        return UIGraphicsImageRenderer(size: pixels, format: f).image { c in
            UIColor.white.setFill()
            c.fill(CGRect(origin: .zero, size: pixels))
            draw(p, in: CGRect(origin: .zero, size: pixels), c.cgContext)
        }.cgImage
    }
}

/// Keeps PDFs of open documents ready.
@MainActor final class PDFStore {
    private let root: URL
    private var open: [String: PDFDocument] = [:]
    private var warning: NSObjectProtocol?
    init(root: URL) {
        self.root = root
        // An open PDF keeps the pictures of every page it has shown.
        warning = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.letGo() } }
    }
    deinit { if let warning { NotificationCenter.default.removeObserver(warning) } }

    /// Pages only hold their PDF weakly, so the ones of the note on screen stay.
    private var folder = ""
    private func letGo() { open = open.filter { $0.key.hasPrefix(folder + "/") } }
    func page(_ b: PDFBackground?, in s: Session) -> PDFPage? {
        guard let b, let f = s.editor.files.first(where: { $0.id == b.file }) else { return nil }
        let path = s.store.filePath(f)
        folder = path.split(separator: "/").prefix(2).joined(separator: "/")
        if open[path] == nil {
            if open.count > 3 { open.removeAll() }
            open[path] = PDFDocument(url: root.appendingPathComponent(path))
        }
        return open[path]?.page(at: b.page)
    }

    private var contents: [String: [PDFContents.Entry]] = [:]
    /// The contents list of a PDF, read away from the screen from a copy of its own.
    func contents(of f: FileRef, in s: Session) async -> [PDFContents.Entry] {
        let path = s.store.filePath(f), url = root.appendingPathComponent(path)
        if let c = contents[path] { return c }
        let c = await Task.detached { PDFContents.entries(PDFDocument(url: url), file: f.id) }.value
        contents[path] = c
        return c
    }
}

/// Reads PDF text for search, away from the screen. Uses its own copy of the PDF.
final class PDFTextReader: @unchecked Sendable {
    private let root: URL, lock = NSLock()
    private var last: (path: String, document: PDFDocument)?
    let scans: ScanReader
    init(root: URL) { self.root = root; scans = ScanReader(root: root) }

    func text(path: String, page: Int) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return find(path, page)?.string
    }
    /// Where the words are, on a page of our size.
    func places(of words: SearchWords, path: String, page: Int, size: CGSize) -> [CGRect] {
        lock.lock()
        defer { lock.unlock() }
        guard let p = find(path, page) else { return [] }
        guard let text = p.string, text.contains(where: { $0.isLetter || $0.isNumber }) else { return scans.places(of: words, path: path, page: page, size: size) }
        let t = PDFRender.toPage(p, size)
        return words.ranges(in: text).flatMap { p.selection(for: NSRange($0, in: text))?.selectionsByLine() ?? [] }
            .map { $0.bounds(for: p).applying(t) }.filter { $0.width > 0 && $0.height > 0 }
    }
    private func find(_ path: String, _ page: Int) -> PDFPage? {
        if last?.path != path { last = PDFDocument(url: root.appendingPathComponent(path)).map { (path, $0) } }
        return last?.document.page(at: page)
    }
}
