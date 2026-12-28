/// What the page calls. It keeps each open page's written sums and does the reading away from the main thread.
///
/// After a short pause in the writing, cancel the last task and start a new one:
/// `let lines = try await math.update(page, strokes: ink)`. Then draw each line's `result` at its `line.answer`.
public actor WrittenMath {
    private let reader: any InkReader
    private var pages: [PageID: InkPage] = [:]
    public init(reader: any InkReader) { self.reader = reader }

    /// Throws only if the task was cancelled. What was read until then is kept.
    public func update(_ page: PageID, strokes: [InkStroke], typed: [InkPage.Typed] = [], before: [String] = [], degrees: Bool = false) throws -> InkPage {
        // Older calls may have waited here while the person wrote on.
        try Task.checkCancellation()
        var p = pages[page] ?? InkPage()
        defer { pages[page] = p }
        try p.update(strokes, typed: typed, before: before, degrees: degrees, with: reader)
        return p
    }
    /// When a page is closed or deleted.
    public func forget(_ page: PageID) { pages[page] = nil }
}
