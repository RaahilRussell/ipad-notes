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
        /// The same words made plain once, so that each search does not have to. Bytes compare much faster than letters.
        var plainTitle = [UInt8](), plain: [PageID: [Plain]] = [:]
        /// The page file each entry was made from, so only changed pages are read again.
        var read: [PageID: PageRef] = [:]

        private enum CodingKeys: String, CodingKey { case title, modified, order, pages, read }
        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = try c.decode(String.self, forKey: .title)
            modified = try c.decode(Date.self, forKey: .modified)
            order = try c.decode([PageID].self, forKey: .order)
            pages = try c.decode([PageID: [SearchSource: String]].self, forKey: .pages)
            read = try c.decode([PageID: PageRef].self, forKey: .read)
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
        docs[d]!.makePlain(page.id)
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
        let plain = words.map { Array($0.utf8) }
        let list = docs.filter { allowed?.contains($0.key) ?? true }.sorted { a, b in
            // The names are only made for a tie. Making them for every pair took most of a search.
            a.value.modified != b.value.modified ? a.value.modified > b.value.modified : a.key.description > b.key.description
        }
        var titles: [SearchHit] = [], rest: [SearchHit] = []
        for (id, d) in list {
            if plain.allSatisfy({ Self.has(d.plainTitle, $0) }) { titles.append(SearchHit(document: id, page: nil, source: .title, snippet: d.title)) }
            for p in d.order {
                guard rest.count < limit else { break }
                guard let parts = d.plain[p], plain.allSatisfy({ w in parts.contains { Self.has($0.text, w) } }) else { continue }
                func count(_ part: Plain) -> Int { plain.reduce(0) { $0 + (Self.has(part.text, $1) ? 1 : 0) } }
                guard let best = parts.max(by: { count($0) < count($1) }), let text = d.pages[p]?[best.source] else { continue }
                rest.append(SearchHit(document: id, page: p, source: best.source, snippet: Self.snippet(text, words)))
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
