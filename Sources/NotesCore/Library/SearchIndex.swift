import Foundation

public enum SearchSource: String, Codable, Sendable, CaseIterable { case title, text, math, sticky, pdf, handwriting }

public struct SearchHit: Hashable, Sendable {
    public var document: DocumentID
    /// Nil when the title matched.
    public var page: PageID?
    public var source: SearchSource
    public var snippet: String
}

/// Finds words in titles, typed text, math, PDFs and read handwriting. Safe to delete: it can be built again.
public struct SearchIndex: Hashable, Codable, Sendable {
    struct Doc: Hashable, Codable, Sendable {
        var title = "", modified = Date(timeIntervalSince1970: 0), order: [PageID] = []
        var pages: [PageID: [SearchSource: String]] = [:]
        /// The page file each entry was made from, so only changed pages are read again.
        var read: [PageID: PageRef] = [:]
    }
    var docs: [DocumentID: Doc] = [:]
    public init() {}

    static func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }

    /// Matches the page list. Returns the pages that must be read again.
    public mutating func update(_ m: Manifest) -> [PageRef] {
        var d = docs[m.id] ?? Doc()
        d.title = m.title
        d.modified = m.modified
        d.order = m.pages.map(\.id)
        let here = Set(d.order)
        d.pages = d.pages.filter { here.contains($0.key) }
        d.read = d.read.filter { here.contains($0.key) }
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
        docs[d]!.pages[page.id] = found.mapValues { $0.joined(separator: "\n") }.merging(extra) { a, _ in a }.filter { !$0.value.isEmpty }
        docs[d]!.read[page.id] = ref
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

    /// Every word must be on the page. Titles come first, then the newest documents.
    public func search(_ query: String, in allowed: Set<DocumentID>? = nil, limit: Int = 200) -> [SearchHit] {
        let words = Self.fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        let list = docs.filter { allowed?.contains($0.key) ?? true }.sorted { ($0.value.modified, $0.key.description) > ($1.value.modified, $1.key.description) }
        var titles: [SearchHit] = [], rest: [SearchHit] = []
        for (id, d) in list {
            let title = Self.fold(d.title)
            if words.allSatisfy(title.contains) { titles.append(SearchHit(document: id, page: nil, source: .title, snippet: d.title)) }
            for p in d.order {
                guard rest.count < limit, let sources = d.pages[p] else { continue }
                let parts = SearchSource.allCases.compactMap { s in sources[s].map { (s, $0, Self.fold($0)) } }
                guard words.allSatisfy({ w in parts.contains { $0.2.contains(w) } }) else { continue }
                guard let best = parts.max(by: { a, b in words.filter(a.2.contains).count < words.filter(b.2.contains).count }) else { continue }
                rest.append(SearchHit(document: id, page: p, source: best.0, snippet: Self.snippet(best.1, words)))
            }
        }
        return Array((titles + rest).prefix(limit))
    }

    /// The line with the first match, cut to a readable length around it.
    private static func snippet(_ text: String, _ words: [String]) -> String {
        let lines = text.split(separator: "\n").map(String.init)
        let line = lines.first { l in words.contains(where: fold(l).contains) } ?? lines.first ?? ""
        guard line.count > 90 else { return line }
        let all = line.split(separator: " ").map(String.init)
        let hit = all.firstIndex { w in words.contains(where: fold(w).contains) } ?? 0
        let start = max(0, hit - 5)
        return (start > 0 ? "…" : "") + String(all[start...].joined(separator: " ").prefix(90)) + "…"
    }
}
