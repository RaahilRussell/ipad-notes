import Foundation

/// A note's pages under one another, in page units. Decides which pages are on screen and which of them can be written on.
public struct PageStack: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public var id: PageID, size: PageSize
        public init(_ id: PageID, _ size: PageSize) { self.id = id; self.size = size }
    }
    public static let gap = 24.0
    /// A canvas takes a lot of memory.
    public static let mostCanvases = 4

    public let pages: [Entry], width: Double, height: Double
    private let tops: [Double], places: [PageID: Int]

    public init(_ pages: [Entry]) {
        var y = 0.0, tops: [Double] = []
        for p in pages { tops.append(y); y += p.size.height + Self.gap }
        self.pages = pages
        self.tops = tops
        width = pages.map(\.size.width).max() ?? 0
        height = max(0, y - Self.gap)
        places = Dictionary(pages.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    public func frame(_ p: PageID) -> Rect? { places[p].map(frame) }
    private func frame(_ i: Int) -> Rect {
        let s = pages[i].size
        return Rect(x: (width - s.width) / 2, y: tops[i], width: s.width, height: s.height)
    }

    /// Pages with any part between two heights, from top to bottom.
    public func visible(from top: Double, to bottom: Double) -> [PageID] {
        // The first page that ends below the top.
        var low = 0, high = pages.count
        while low < high { let m = (low + high) / 2; if tops[m] + pages[m].size.height > top { high = m } else { low = m + 1 } }
        return pages[low...].enumerated().prefix { tops[low + $0.offset] < bottom }.map(\.element.id)
    }
    /// The same, with one more page on each side.
    public func near(from top: Double, to bottom: Double) -> [PageID] {
        let i = visible(from: top, to: bottom).compactMap { places[$0] }
        guard let a = i.first, let b = i.last else { return [] }
        return pages[max(0, a - 1)...min(pages.count - 1, b + 1)].map(\.id)
    }
    /// Pages that are at least half on screen, or fill at least half of it.
    public func clear(from top: Double, to bottom: Double) -> [PageID] {
        visible(from: top, to: bottom).filter { share($0, top, bottom) >= min(frame($0)!.height, bottom - top) / 2 }
    }
    private func share(_ p: PageID, _ top: Double, _ bottom: Double) -> Double {
        guard let f = frame(p) else { return 0 }
        return max(0, min(bottom, f.y + f.height) - max(top, f.y))
    }
    /// The page at a height. Between two pages, the nearer one.
    public func page(at y: Double) -> PageID? {
        func away(_ i: Int) -> Double { max(tops[i] - y, y - tops[i] - pages[i].size.height, 0) }
        return pages.indices.min { away($0) < away($1) }.map { pages[$0].id }
    }

    /// Pages that may have a canvas. A page being written on always keeps its own. Then come the pages that show most.
    /// A canvas that has just left the screen stays while there is room. None is made for a page off the screen.
    public func canvases(from top: Double, to bottom: Double, now: Set<PageID>, busy: Set<PageID>) -> Set<PageID> {
        var out = busy.filter { places[$0] != nil }
        let seen = visible(from: top, to: bottom), around = near(from: top, to: bottom)
        let wanted = seen.sorted { share($0, top, bottom) > share($1, top, bottom) } + around.filter { now.contains($0) && !seen.contains($0) }
        for p in wanted where out.count < Self.mostCanvases { out.insert(p) }
        return out
    }

    /// The part of a page its canvas covers: never bigger than the screen, never outside the page. Measured from the page's corner.
    public static func window(of page: Rect, in view: Rect) -> Rect {
        let w = min(page.width, view.width), h = min(page.height, view.height)
        return Rect(x: min(max(view.x - page.x, 0), page.width - w), y: min(max(view.y - page.y, 0), page.height - h), width: w, height: h)
    }

    /// Pulling past the end asks for a new page, but not when a quick scroll only runs into it.
    public static func asksForPage(pulled: Double, beganAtEnd: Bool) -> Bool { beganAtEnd && pulled >= 90 }
}
