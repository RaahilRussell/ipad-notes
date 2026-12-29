import NotesCore
import PDFKit
import Vision

/// Reads PDF pages that are only pictures, on this iPad, away from the screen.
final class ScanReader: @unchecked Sendable {
    private let root: URL, lock = NSLock()
    /// The last pages looked at, so that going from match to match does not read them again.
    private var recent: [(path: String, page: Int, shape: CGSize, lines: [VNRecognizedTextObservation])] = []
    init(root: URL) { self.root = root }

    /// Every line on the page. Empty if there are none, nil if the page could not be read or the task was cancelled.
    func text(path: String, page: Int) async -> String? {
        let r = Stoppable()
        return await withTaskCancellationHandler {
            guard !Task.isCancelled else { return nil }
            let found = read(path, page, r.request)
            return Task.isCancelled ? nil : found?.lines.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        } onCancel: { r.request.cancel() }
    }
    private struct Stoppable: @unchecked Sendable { let request = VNRecognizeTextRequest() }

    /// Where the words are, on a page of our size.
    func places(of words: SearchWords, path: String, page: Int, size: CGSize) -> [CGRect] {
        lock.lock()
        defer { lock.unlock() }
        if !recent.contains(where: { $0.path == path && $0.page == page }) {
            guard let new = read(path, page, VNRecognizeTextRequest()) else { return [] }
            recent = recent.suffix(3) + [(path, page, new.shape, new.lines)]
        }
        guard let r = recent.first(where: { $0.path == path && $0.page == page }) else { return [] }
        // In the middle of the page, as `PDFRender.draw` puts it.
        let k = min(size.width / r.shape.width, size.height / r.shape.height), w = r.shape.width * k, h = r.shape.height * k
        return HandwritingReader.places(of: words, in: r.lines).map { CGRect(x: (size.width - w) / 2 + $0.minX * w, y: (size.height - h) / 2 + $0.minY * h, width: $0.width * w, height: $0.height * h) }
    }

    /// Opens the PDF anew each time. An open one keeps the pictures of every page it has shown, which is too much for a long scan.
    private func read(_ path: String, _ page: Int, _ r: VNRecognizeTextRequest) -> (shape: CGSize, lines: [VNRecognizedTextObservation])? {
        autoreleasepool {
            guard let p = PDFDocument(url: root.appendingPathComponent(path))?.page(at: page) else { return nil }
            // Enough for small print on a sheet of paper: about 220 dots to the inch.
            let s = PDFRender.size(p), k = 2400 / max(s.width, s.height, 1)
            guard s.width * k >= 8, s.height * k >= 8, let i = PDFRender.image(p, pixels: CGSize(width: (s.width * k).rounded(), height: (s.height * k).rounded())) else { return nil }
            return HandwritingReader.request(i, r).map { (s, $0) }
        }
    }
}
