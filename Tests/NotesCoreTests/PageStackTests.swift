import Foundation
import Testing
@testable import NotesCore

/// Three pages of 100 x 200, 60 x 100 and 100 x 200, with 24 between them.
/// By hand: they begin at 0, 224 and 348, and the last ends at 548.
@Suite struct PageStackTests {
    let a = PageID(), b = PageID(), c = PageID()
    var stack: PageStack { PageStack([.init(a, PageSize(width: 100, height: 200)), .init(b, PageSize(width: 60, height: 100)), .init(c, PageSize(width: 100, height: 200))]) }

    @Test func placesPagesUnderOneAnother() {
        #expect(stack.width == 100 && stack.height == 548)
        #expect(stack.frame(a) == Rect(x: 0, y: 0, width: 100, height: 200))
        #expect(stack.frame(b) == Rect(x: 20, y: 224, width: 60, height: 100))
        #expect(stack.frame(c) == Rect(x: 0, y: 348, width: 100, height: 200))
        #expect(PageStack([]).height == 0 && PageStack([]).page(at: 5) == nil && PageStack([]).near(from: 0, to: 9).isEmpty)
    }
    @Test func knowsWhatIsOnScreen() {
        #expect(stack.visible(from: -50, to: 100) == [a])
        #expect(stack.visible(from: 199, to: 225) == [a, b])
        // Exactly the gap: no page.
        #expect(stack.visible(from: 200, to: 224) == [])
        #expect(stack.visible(from: 190, to: 400) == [a, b, c])
        #expect(stack.near(from: 0, to: 100) == [a, b])
        #expect(stack.page(at: -9) == a && stack.page(at: 211) == a && stack.page(at: 213) == b && stack.page(at: 900) == c)
        // 190 to 400 shows 10 of a, all of b and 52 of c. Half would be 100, 50 and 100.
        #expect(stack.clear(from: 190, to: 400) == [b])
        // Zoomed in, 40 high: a fills all of it.
        #expect(stack.clear(from: 50, to: 90) == [a])
    }
    @Test func aPageBeingWrittenOnKeepsItsCanvas() {
        #expect(stack.canvases(from: 0, to: 100, now: [], busy: []) == [a], "none for a page off the screen")
        #expect(stack.canvases(from: 0, to: 100, now: [b, c], busy: []) == [a, b], "one that just left may stay, a far one may not")
        #expect(stack.canvases(from: 0, to: 100, now: [c], busy: [c]) == [a, c])
        #expect(stack.canvases(from: 0, to: 100, now: [], busy: [PageID()]) == [a], "a trashed page has no place")
        let many = (0..<10).map { _ in PageID() }, small = PageStack(many.map { .init($0, PageSize(width: 10, height: 10)) })
        // Pages begin every 34. 0 to 300 shows nine of them.
        let some = small.canvases(from: 0, to: 300, now: [], busy: [many[8]])
        #expect(some.count == 4 && some.contains(many[8]))
    }
    @Test func aCanvasCoversOnlyThePartOnScreen() {
        let page = Rect(x: 20, y: 1000, width: 500, height: 2000)
        #expect(PageStack.window(of: page, in: Rect(x: 0, y: 900, width: 800, height: 600)) == Rect(x: 0, y: 0, width: 500, height: 600))
        #expect(PageStack.window(of: page, in: Rect(x: 0, y: 1500, width: 800, height: 600)) == Rect(x: 0, y: 500, width: 500, height: 600))
        #expect(PageStack.window(of: page, in: Rect(x: 120, y: 2900, width: 300, height: 600)) == Rect(x: 100, y: 1400, width: 300, height: 600))
    }
    @Test func onlyADeliberatePullAsksForAPage() {
        #expect(PageStack.asksForPage(pulled: 90, beganAtEnd: true) && !PageStack.asksForPage(pulled: 89, beganAtEnd: true) && !PageStack.asksForPage(pulled: 300, beganAtEnd: false))
    }
}

private typealias Ink = [String]
@MainActor private func open(_ d: MemoryDisk) async -> NotesModel<Ink> {
    let m = NotesModel(disk: d, codec: InkCodec<Ink>(decode: { String(decoding: $0, as: UTF8.self).components(separatedBy: "|") }, encode: { Data($0.joined(separator: "|").utf8) }))
    await m.start()
    return m
}
@MainActor private func until(_ what: () -> Bool) async -> Bool {
    for _ in 0..<400 { if what() { return true }; try? await Task.sleep(for: .milliseconds(10)) }
    return false
}

@MainActor @Suite struct ScrollingSessionTests {
    /// Six pages, each with its own ink, saved and opened again.
    private func six() async throws -> (MemoryDisk, DocumentSession<Ink>, [PageID]) {
        let d = MemoryDisk(), m = await open(d), s = try #require(await m.create(title: "x"))
        s.change { $0.insert((0..<5).map { _ in Page(size: PageSize(width: 50, height: 70)) }, at: 1) }
        for (i, p) in s.editor.order.enumerated() { s.setDrawing(["ink \(i)"], on: p) }
        #expect(await s.finish())
        let t = try #require(await open(d).open(s.id))
        return (d, t, t.editor.order)
    }

    @Test func pagesOnScreenStayLoadedAndFarOnesGo() async throws {
        let (_, s, o) = try await six()
        await s.show(o[0])
        s.scrolled(to: o[3], showing: [o[2], o[3], o[4]], clearly: [o[3]])
        #expect(await until { s.states[o[4]] == .ready && s.states[o[0]] == nil })
        #expect(s.current == o[3] && s.pageNumber == 4)
        #expect((2...4).allSatisfy { s.drawing(o[$0]) == ["ink \($0)"] })
        // Its size is remembered after it has gone.
        s.scrolled(to: o[0], showing: [o[0]], clearly: [o[0]])
        #expect(await until { s.states[o[4]] == nil })
        #expect(s.size(of: o[4]) == PageSize(width: 50, height: 70))
    }
    @Test func inkGoesToThePageItWasDrawnOn() async throws {
        let (d, s, o) = try await six()
        s.scrolled(to: o[1], showing: [o[1], o[2]], clearly: [o[1], o[2]])
        #expect(await until { s.states[o[1]] == .ready && s.states[o[2]] == .ready })
        s.setDrawing(["ink 2", "new"], on: o[2])
        // The page before it goes to the trash, and one comes in between, while its next stroke is on the way.
        s.change { $0.trash(o[1], date: Date()) }
        s.change { $0.insert([Page()], at: 1) }
        s.setDrawing(["ink 2", "new", "late"], on: o[2])
        // Not loaded, so it cannot be written on.
        s.scrolled(to: o[2], showing: [o[2]], clearly: [o[2]])
        #expect(s.states[o[5]] == nil)
        s.setDrawing(["wrong"], on: o[5])
        #expect(await s.finish())
        let t = try #require(await open(d).open(s.id))
        for p in t.editor.order { await t.show(p); #expect(t.states[p] == .ready) }
        await t.show(o[2])
        #expect(t.drawing(o[2]) == ["ink 2", "new", "late"])
        await t.show(o[5])
        #expect(t.drawing(o[5]) == ["ink 5"])
        await t.show(o[0])
        #expect(t.drawing(o[0]) == ["ink 0"])
    }
    @Test func undoScrollsOnlyToPagesOutOfSight() async throws {
        let (_, s, o) = try await six()
        s.scrolled(to: o[0], showing: [o[0], o[1]], clearly: [o[0], o[1]])
        #expect(await until { s.states[o[1]] == .ready })
        s.touched(o[1])
        #expect(s.current == o[1])
        s.setDrawing(["ink 1", "more"], on: o[1])
        s.touched(o[0])
        s.setDrawing(["ink 0", "more"], on: o[0])
        let before = s.jumps
        s.undo(); s.undo()
        #expect(s.jumps == before && s.current == o[1] && s.drawing(o[1]) == ["ink 1"] && s.drawing(o[0]) == ["ink 0"])
        // Far away, redo of the first step goes back to page 2.
        s.scrolled(to: o[4], showing: [o[4]], clearly: [o[4]])
        s.redo()
        #expect(s.jumps == before + 1 && s.current == o[1])
        #expect(await until { s.drawing(o[1]) == ["ink 1", "more"] })
        // A page that is not on screen cannot be touched.
        s.touched(o[5])
        #expect(s.current == o[1])
    }
}
