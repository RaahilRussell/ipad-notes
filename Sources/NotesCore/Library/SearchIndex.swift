import Foundation

public enum SearchSource: String, Codable, Sendable, CaseIterable { case title, text, math, sticky, pdf, handwriting }

public struct SearchHit: Hashable, Sendable {
    public var document: DocumentID
    /// Nil when the title matched.
    public var page: PageID?
    public var source: SearchSource
    public var snippet: String
    /// The words are a letter or two off. Only when nothing matched exactly.
    public var isSimilar = false
}

/// Finds words in titles, typed text, math, PDFs and read handwriting. Safe to delete: it can be built again.
public struct SearchIndex: Hashable, Codable, Sendable {
    struct Doc: Hashable, Codable, Sendable {
        var title = "", modified = Date(timeIntervalSince1970: 0), order: [PageID] = []
        var pages: [PageID: [SearchSource: String]] = [:]
        /// The same words made plain once, so that each search does not have to. Bytes compare much faster than letters.
        var plainTitle = [UInt8](), plain: [PageID: [Plain]] = [:]
        /// The page file each entry was made from, so only changed pages are read again.
        var read: [PageID: PageRef] = [:]
        /// Pages whose PDF page has no words of its own, and what was read from the pictures of such PDF pages.
        /// A PDF page never changes, so it is read once, however much is written on it.
        var bare: [PageID: PDFBackground] = [:], scans: [PDFBackground: String] = [:]
        /// False for an index saved before PDF pages without words were noted down.
        var knowsBare = true

        private enum CodingKeys: String, CodingKey { case title, modified, order, pages, read, bare, scans }
        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = try c.decode(String.self, forKey: .title)
            modified = try c.decode(Date.self, forKey: .modified)
            order = try c.decode([PageID].self, forKey: .order)
            pages = try c.decode([PageID: [SearchSource: String]].self, forKey: .pages)
            read = try c.decode([PageID: PageRef].self, forKey: .read)
            knowsBare = c.contains(.bare)
            bare = try c.decodeIfPresent([PageID: PDFBackground].self, forKey: .bare) ?? [:]
            scans = try c.decodeIfPresent([PDFBackground: String].self, forKey: .scans) ?? [:]
            plainTitle = SearchIndex.plain(title)
            for p in pages.keys { makePlain(p) }
        }
        mutating func makePlain(_ p: PageID) {
            plain[p] = SearchSource.allCases.compactMap { s in pages[p]?[s].map { Plain(source: s, text: SearchIndex.plain($0)) } }
        }
    }
    struct Plain: Hashable, Sendable { var source: SearchSource, text: [UInt8] }
    var docs: [DocumentID: Doc] = [:]
    public init() {}

    static func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }

    static func plain(_ s: String) -> [UInt8] { Array(fold(s).utf8) }
    private static func has(_ text: [UInt8], _ word: [UInt8]) -> Bool {
        guard let first = word.first, text.count >= word.count else { return false }
        return text.withUnsafeBufferPointer { t in
            word.withUnsafeBufferPointer { w in
                let end = t.count - w.count
                var i = 0
                while i <= end {
                    guard let f = memchr(t.baseAddress! + i, Int32(first), end - i + 1) else { return false }
                    i = t.baseAddress!.distance(to: f.assumingMemoryBound(to: UInt8.self))
                    if memcmp(t.baseAddress! + i, w.baseAddress!, w.count) == 0 { return true }
                    i += 1
                }
                return false
            }
        }
    }

    /// Matches the page list. Returns the pages that must be read again.
    public mutating func update(_ m: Manifest) -> [PageRef] {
        var d = docs[m.id] ?? Doc()
        d.title = m.title
        d.plainTitle = Self.plain(m.title)
        d.modified = m.modified
        d.order = m.pages.map(\.id)
        let here = Set(d.order)
        d.pages = d.pages.filter { here.contains($0.key) }
        d.read = d.read.filter { here.contains($0.key) }
        d.plain = d.plain.filter { here.contains($0.key) }
        let files = Set(m.files.map(\.id))
        d.bare = d.bare.filter { here.contains($0.key) }
        d.scans = d.scans.filter { files.contains($0.key.file) }
        docs[m.id] = d
        return m.pages.filter { r in d.read[r.id].map { $0.revision != r.revision || $0.ink != r.ink } ?? true }
    }
    /// `extra` holds PDF text and read handwriting, which the app supplies.
    public mutating func add(_ page: Page, ref: PageRef, extra: [SearchSource: String] = [:], in d: DocumentID) {
        guard docs[d]?.order.contains(page.id) == true else { return }
        var found: [SearchSource: [String]] = [:]
        for i in page.items {
            switch i {
            case .text(let t): found[.text, default: []].append(t.text)
            case .math(let m): found[.math, default: []].append(m.source)
            case .sticky(let s): found[.sticky, default: []].append(s.text)
            default: break
            }
        }
        var extra = extra
        docs[d]!.bare[page.id] = nil
        if let b = page.background, !Self.hasWords(extra[.pdf]) {
            docs[d]!.bare[page.id] = b
            extra[.pdf] = docs[d]!.scans[b]
        }
        docs[d]!.pages[page.id] = found.mapValues { $0.joined(separator: "\n") }.merging(extra) { a, _ in a }.filter { !$0.value.isEmpty }
        docs[d]!.makePlain(page.id)
        docs[d]!.read[page.id] = ref
    }
    private static func hasWords(_ s: String?) -> Bool { s?.contains { $0.isLetter || $0.isNumber } == true }

    // MARK: Scanned pages

    /// The next PDF page of a document that has to be read from its picture.
    func nextScan(in d: DocumentID, except: Set<PDFBackground> = []) -> PDFBackground? {
        guard let doc = docs[d], !doc.bare.isEmpty else { return nil }
        return doc.order.lazy.compactMap { doc.bare[$0] }.first { doc.scans[$0] == nil && !except.contains($0) }
    }
    /// Text read from a picture. An empty one counts too, so that the page is not read again.
    mutating func addScan(_ text: String, of b: PDFBackground, in d: DocumentID) {
        guard let doc = docs[d] else { return }
        docs[d]!.scans[b] = text
        guard !text.isEmpty else { return }
        for (p, other) in doc.bare where other == b {
            docs[d]!.pages[p, default: [:]][.pdf] = text
            docs[d]!.makePlain(p)
        }
    }
    /// Pages of an older index that may be scans. The rest of what is known about them stays.
    func unsure(in d: DocumentID) -> [PageRef] {
        guard let doc = docs[d], !doc.knowsBare else { return [] }
        return doc.order.compactMap { p in Self.hasWords(doc.pages[p]?[.pdf]) ? nil : doc.read[p] }
    }
    mutating func settle(_ bare: [PageID: PDFBackground], in d: DocumentID) {
        docs[d]?.bare.merge(bare) { a, _ in a }
        docs[d]?.knowsBare = true
    }

    /// One document's part, to work on away from the screen.
    func only(_ d: DocumentID) -> SearchIndex {
        var i = SearchIndex()
        i.docs[d] = docs[d]
        return i
    }
    mutating func take(_ d: DocumentID, from other: SearchIndex) { docs[d] = other.docs[d] }
    /// A page that cannot be read is not tried again until it changes.
    mutating func skip(_ r: PageRef, in d: DocumentID) { docs[d]?.read[r.id] = r }
    public mutating func remove(_ d: DocumentID) { docs[d] = nil }

    /// Every word must be on the page. Titles come first, then the newest documents. If there is nothing, handwriting that is nearly the same counts too, because it may have been misread.
    public func search(_ query: String, in allowed: Set<DocumentID>? = nil, limit: Int = 200) -> [SearchHit] {
        let words = SearchWords(query).words
        guard !words.isEmpty else { return [] }
        let list = docs.filter { allowed?.contains($0.key) ?? true }.sorted { a, b in
            // The names are only made for a tie. Making them for every pair took most of a search.
            a.value.modified != b.value.modified ? a.value.modified > b.value.modified : a.key.description > b.key.description
        }
        let exact = Self.search(words, list, similar: false, limit)
        return exact.isEmpty && words.contains { $0.wrong > 0 } ? Self.search(words, list, similar: true, limit) : exact
    }
    private static func search(_ words: [SearchWords.Word], _ list: [(key: DocumentID, value: Doc)], similar: Bool, _ limit: Int) -> [SearchHit] {
        /// The word as it is in the text, or nil.
        func find(_ w: SearchWords.Word, _ p: Plain) -> String? { has(p.text, w.bytes) ? w.text : similar && p.source == .handwriting ? w.like(in: p.text) : nil }
        var titles: [SearchHit] = [], rest: [SearchHit] = []
        for (id, d) in list {
            if words.allSatisfy({ has(d.plainTitle, $0.bytes) }) { titles.append(SearchHit(document: id, page: nil, source: .title, snippet: d.title, isSimilar: similar)) }
            for p in d.order {
                guard rest.count < limit else { break }
                guard let parts = d.plain[p], words.allSatisfy({ w in parts.contains { find(w, $0) != nil } }) else { continue }
                let found = parts.map { part in (source: part.source, words: words.compactMap { find($0, part) }) }
                guard let best = found.max(by: { $0.words.count < $1.words.count }), let text = d.pages[p]?[best.source] else { continue }
                rest.append(SearchHit(document: id, page: p, source: best.source, snippet: snippet(text, best.words), isSimilar: similar))
            }
        }
        return Array((titles + rest).prefix(limit))
    }

    /// The line with the first match, cut to a readable length around it.
    private static func snippet(_ text: String, _ words: [String]) -> String {
        func place(_ line: Substring) -> String.Index? { words.compactMap { line.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive])?.lowerBound }.min() }
        let lines = text.split(separator: "\n")
        var line = lines.first ?? "", hit: String.Index?
        for l in lines { if let h = place(l) { (line, hit) = (l, h); break } }
        guard line.utf8.count > 90, line.count > 90 else { return String(line) }
        // Five words before it, for context.
        var start = hit ?? line.startIndex, spaces = 0
        while start > line.startIndex {
            let before = line.index(before: start)
            if line[before] == " " { spaces += 1; if spaces == 6 { break } }
            start = before
        }
        return (start > line.startIndex ? "…" : "") + line[start...].prefix(90) + "…"
    }
}
