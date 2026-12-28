import Foundation
import Testing
@testable import NotesCore

@Suite struct SearchWordsTests {
    private func index(_ texts: [String], title: String = "Untitled") -> (SearchIndex, [PageRef]) {
        var x = SearchIndex(), m = Manifest(title: title, date: Date(timeIntervalSince1970: 0))
        let pages = texts.map { _ in Page() }
        m.pages = pages.map { PageRef(id: $0.id) }
        _ = x.update(m)
        for (i, p) in pages.enumerated() { x.add(p, ref: m.pages[i], extra: [.handwriting: texts[i]], in: m.id) }
        return (x, m.pages)
    }
    private func finds(_ q: String, in text: String, title: String = "Untitled") -> Bool { !index([text], title: title).0.search(q).isEmpty }

    @Test func nearMatchesOnlyWithoutExactOnes() {
        let (x, p) = index(["the mitcsis of a cell", "mitosis"])
        #expect(x.search("mitosis").map(\.page) == [p[1].id] && !x.search("mitosis")[0].isSimilar)
        let (y, q) = index(["one\nthe Mitcsis of a cell", "mitten"])
        let hits = y.search("mitosis cell")
        #expect(hits.map(\.page) == [q[0].id] && hits[0].isSimilar && hits[0].snippet == "the Mitcsis of a cell")
    }
    @Test func howManyLettersMayBeWrong() {
        #expect(!finds("cat", in: "cot"))
        #expect(finds("cell", in: "cel") && finds("cell", in: "ce1l") && !finds("cell", in: "cola"))
        #expect(finds("biology", in: "bio1ogy") && !finds("biology", in: "bio1ogu"))
        #expect(finds("respiration", in: "respiratlom") && !finds("respiration", in: "resplratlom"))
        #expect(!finds("2024", in: "2025") && !finds("room12345", in: "room12346"))
        #expect(finds("школа", in: "шкопа") && finds("biology", in: "“bio1ogy”"))
    }
    /// Only handwriting is misread. What was typed is as it is.
    @Test func typedWordsMustMatch() {
        #expect(finds("biology", in: "", title: "Biology") && !finds("biology", in: "", title: "Bio1ogy"))
    }
    @Test func whereTheWordsAre() {
        func words(_ q: String, _ t: String, similar: Bool = false) -> [String] { SearchWords(q, similar: similar).ranges(in: t).map { String(t[$0]) } }
        #expect(words("creme cell", "Cells and Crème, CELL") == ["Cell", "Crème", "CELL"])
        #expect(words("abc bcd", "xabcdx") == ["abcd"])
        #expect(words("mitosis", "Mitcsis, mitosis; mitten", similar: true) == ["Mitcsis", "mitosis"])
        #expect(words("mitosis", "Mitcsis").isEmpty && words(" ", "a b").isEmpty)
    }
    @Test func nextAndPrevious() {
        let p = (0..<4).map { _ in PageID() }, found: Set = [p[0], p[2]]
        #expect(SearchOrder.page(from: p[0], step: 1, order: p, found: found) == p[2])
        #expect(SearchOrder.page(from: p[2], step: 1, order: p, found: found) == p[0])
        #expect(SearchOrder.page(from: p[1], step: -1, order: p, found: found) == p[0])
        #expect(SearchOrder.page(from: p[0], step: 1, order: p, found: [p[0]]) == p[0])
        #expect(SearchOrder.page(from: p[0], step: 1, order: p, found: []) == nil)
        let a = Rect(x: 50, y: 10, width: 9, height: 20), b = Rect(x: 5, y: 14, width: 9, height: 20), c = Rect(x: 0, y: 40, width: 9, height: 20)
        #expect(SearchOrder.reading([c, a, b]) == [b, a, c])
    }
    /// Notes of 200 words, and words that are nowhere, nearly there and there. The limit is for an optimized build.
    @Test func speed() {
        #if DEBUG
        let notes = 50
        #else
        let notes = 2000
        #endif
        var x = SearchIndex()
        let some = "respire station organic cells membrane notes energy carbon water lecture".split(separator: " ")
        for n in 0..<notes {
            var m = Manifest(title: "Note \(n)", date: Date(timeIntervalSince1970: Double(n)))
            let p = Page()
            m.pages = [PageRef(id: p.id)]
            _ = x.update(m)
            x.add(p, ref: m.pages[0], extra: [.handwriting: (0..<200).map { "\(some[($0 * 7 + n) % 10])" }.joined(separator: " ")], in: m.id)
        }
        for q in ["xylophonist", "respirxyzon", "respira", "respore statoin"] {
            let time = ContinuousClock().measure { _ = x.search(q) }
            print("\(notes) notes, \(q): \(time)")
            #if !DEBUG
            #expect(time < .milliseconds(50))
            #endif
        }
    }
}
