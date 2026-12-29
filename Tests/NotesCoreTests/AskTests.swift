import Foundation
import Testing
@testable import NotesCore

struct AskTests {
    private func measure(_ s: String, _ size: Double, _ bold: Bool, _ width: Double) -> Double {
        s.components(separatedBy: "\n").reduce(0) { $0 + max(1, (Double($1.count) * size * 0.5 / width).rounded(.up)) * size * 1.2 }
    }
    private func words(_ pages: [Page]) -> String { pages.flatMap(\.items).compactMap { if case .text(let t) = $0 { t.text } else { nil } }.joined(separator: "\n") }

    @Test func summaryLayout() {
        let a = Answer("```markdown\n# Limits\n## Idea\n- A limit is **close**, not equal\n  - see $x^2$\n$$\n\\frac{dy}{dx} = 2x\n$$\nPlain words.\n```")
        #expect(a.blocks == [.title("Limits"), .heading("Idea"), .bullet("A limit is close, not equal", level: 0), .bullet("see x²", level: 1), .math("dy/dx = 2x"), .text("Plain words.")])
        #expect(a.hasTitle)
    }
    @Test func nothingIsDropped() {
        #expect(Answer("It costs $5 and $10, or 2 * 3 * 4.").blocks == [.text("It costs $5 and $10, or 2 * 3 * 4.")])
        #expect(Answer("```python\nfor i in x:\n    print(i)  # one\n```").blocks == [.code("for i in x:\n    print(i)  # one")])
        // What cannot be put on a line stays as LaTeX.
        let m = "\\begin{bmatrix} 1 & 2 \\\\ 3 & 4 \\end{bmatrix}"
        #expect(Answer("$$\(m)$$").blocks == [.math(m)])
        // An equation that never ends does not eat the rest.
        #expect(Answer("$$x = 1\nnext line\n- point").blocks == [.text("x = 1"), .text("next line"), .bullet("point", level: 0)])
        #expect(Answer(" \n\n").isEmpty)
        for s in ["x = 2**3 + 4**5", "def __init__(self)", "+ 3x = 6", "I have $5, you have US$ too"] { #expect(Answer(s).blocks == [.text(s)], "\(s)") }
        #expect(Answer("```x = 5```\nnext").blocks == [.text("x = 5"), .text("next")])
        #expect(Answer("**bold** and __more__ and `a*b` and 2**3").blocks == [.text("bold and more and a*b and 2**3")])
    }
    /// Odd text must not stop the app. These took seconds or crashed before.
    @Test func oddTextIsQuick() {
        let began = Date()
        for s in ["\\[x\n", "$$x\n", "\\(x ", "[a", "**a ", "`", "$x "] { _ = Answer(String(repeating: s, count: 6000)) }
        #expect(Date().timeIntervalSince(began) < 20)
    }
    @Test func readableMath() {
        let cases = ["E=mc^2": "E = mc²", "\\frac{a+b}{2}": "(a + b)/2", "\\sqrt{x}": "√x", "\\sqrt{x+1}": "√(x + 1)", "x_{12}^{-1}": "x₁₂⁻¹", "\\sin x": "sin x", "\\sin\\theta": "sin θ",
                     "a-b": "a − b", "-b": "−b", "\\int_0^1 x\\,dx": "∫₀¹ x dx", "90^\\circ": "90°", "e^{i\\pi}": "e^(iπ)", "\\left(\\frac{1}{2}\\right)": "(1/2)", "v = 3\\ \\text{m/s}": "v = 3 m/s", "f'(x)": "f′(x)"]
        for (l, s) in cases { #expect(PlainMath.text(l) == s, "\(l)") }
        for l in ["\\foo", "{", "}", "x^", "a & b", "\\", "\\frac{1}", String(repeating: "{", count: 5000), String(repeating: "\\sqrt", count: 12000), String(repeating: "\\hat", count: 12000)] { #expect(PlainMath.text(l) == nil, "\(l.prefix(20))") }
    }
    @Test func pagesKeepEveryWordAndFit() {
        let long = (1...400).map { "- point number \($0) with a few words behind it to fill the line up a bit more than once" }.joined(separator: "\n")
        let one = (1...3000).map { "w\($0)" }.joined(separator: " ")
        for size in [PageSize.letter, .a5, PageSize.a5.turned] {
            let pages = Answer("# T\n\(long)\n## H\n\(one)").pages(size: size, paper: Paper(), label: "AI", measure: measure)
            #expect(pages.count > 2)
            for i in pages.flatMap(\.items) { #expect(i.frame.maxY <= size.height && i.frame.maxX <= size.width) }
            for p in pages { #expect(!p.items.isEmpty) }
            let all = Set(words(pages).split(whereSeparator: \.isWhitespace).map(String.init))
            for n in [1, 200, 400] { #expect(all.contains("\(n)")) }
            for n in 1...3000 { #expect(all.contains("w\(n)")) }
        }
    }
    @Test func oneUndoRemovesAllPages() {
        var e = DocumentEditor(Manifest(title: "n", date: Date()))
        e.insert([Page()], at: 0)
        let before = e.order
        e.insert(Answer((1...400).map { "line \($0)" }.joined(separator: "\n")).pages(size: .a5, paper: Paper(), label: "AI", measure: measure), at: 1)
        #expect(e.order.count > 2)
        _ = e.undo()
        #expect(e.order == before)
    }
    @Test func freeSpaceIsEmptyAndNear() {
        // 20 by 20 squares of 10, with writing in the upper left quarter.
        let taken = (0..<400).map { $0 / 20 < 10 && $0 % 20 < 10 }, s = FreeSpace(columns: 20, rows: 20, cell: 10, taken: taken)!
        let r = s.place(width: 60, height: 50, near: Point(80, 40))!
        #expect(r.x >= 110 && r.y <= 60)
        #expect(s.place(width: 190, height: 95, near: Point(0, 0)) == nil)
        #expect(FreeSpace(columns: 4, rows: 4, cell: 10, taken: Array(repeating: true, count: 16))!.place(width: 5, height: 5, near: Point(0, 0)) == nil)
    }
    @Test func questionIsOneLine() {
        #expect(AskWords.question(" why\n this? ", isCircled: false) == "why this?")
        #expect(AskWords.question("why?", isCircled: true).contains("orange box"))
        #expect(AskPreset.read(nil).count == 5 && AskPreset.read(Data("[]".utf8)).isEmpty && AskPreset.read(Data("x".utf8)).count == 5)
        #expect(AskWords.label(.chatGPT, isSummary: true, date: Date(timeIntervalSince1970: 1_798_540_000), locale: Locale(identifier: "en_GB"), zone: .gmt) == "AI summary, ChatGPT, 29 Dec")
    }
}

@Suite struct AskPagesTests {
    private let order = (0..<4).map { _ in PageID() }
    @Test func countsBackFromTheOpenPage() {
        #expect(AskPages.pick(1, of: order, from: order[2]) == [order[2]])
        #expect(AskPages.pick(2, of: order, from: order[2]) == [order[1], order[2]])
        #expect(AskPages.pick(5, of: order, from: order[2]) == Array(order[0...2]), "Never more than there are, and never a later one")
        #expect(AskPages.pick(0, of: order, from: order[2]).isEmpty && AskPages.pick(2, of: order, from: PageID()).isEmpty)
    }
    @Test func aNewEmptyPageDoesNotCount() {
        #expect(AskPages.pick(2, of: order, from: order[3], isBlank: true) == [order[1], order[2]])
        #expect(AskPages.pick(1, of: order, from: order[3], isBlank: true) == [order[3]], "This page means this page")
        #expect(AskPages.pick(3, of: order, from: order[0], isBlank: true) == [order[0]])
    }
    @Test func theWordsSayHowManyPages() {
        #expect(AskWords.question("why?", isCircled: false, pages: 3).contains("3 pictures"))
        #expect(AskWords.question("why?", isCircled: false, pages: 0) == "why?")
        #expect(AskWords.question(" \n", isCircled: false, pages: 2).isEmpty)
    }
}

/// Found on December 29, 2026.
@Suite struct AnswerMathTests {
    @Test func fractionsKeepTheirMeaning() {
        for (l, t) in [("\\frac{1}{2}x", "(1/2)x"), ("2\\frac{1}{2}", "2 1/2"), ("\\frac{a}{b}\\frac{c}{d}", "(a/b)(c/d)"), ("\\frac{1}{2} + \\frac{3}{4}", "1/2 + 3/4")] { #expect(PlainMath.text(l) == t, "\(l)") }
        #expect(PlainMath.text("\\frac{1}{2x}") != PlainMath.text("\\frac{1}{2}x"))
    }
    @Test func aProgramWithoutANameStaysAProgram() {
        #expect(Answer("```\nfor i in x:\n    # sum it\n    - y\n```").blocks == [.code("for i in x:\n    # sum it\n    - y")])
    }
}
