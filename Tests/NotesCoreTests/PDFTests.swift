import Foundation
import Testing
@testable import NotesCore

private typealias Ink = [String]
@MainActor private func model(_ d: MemoryDisk) async -> NotesModel<Ink> {
    let codec = InkCodec<Ink>(decode: { String(decoding: $0, as: UTF8.self).components(separatedBy: "|") }, encode: { Data($0.joined(separator: "|").utf8) })
    let m = NotesModel(disk: d, codec: codec)
    await m.start()
    return m
}
private let pdf = Data("%PDF".utf8), sizes = [PageSize.a4, .a5, .letter]

@MainActor @Suite struct PDFTests {
    @Test func addingIsOneStepAndRedoFindsTheFile() async throws {
        let d = MemoryDisk(), m = await model(d), old = [Page(), Page()]
        let s = try #require(await m.create(title: "x", pages: old))
        let first = try #require(await s.addPDF(pdf, name: "book", sizes: sizes, after: old[0].id))
        let all = s.editor.order
        #expect(all.count == 5 && all[0] == old[0].id && all[1] == first && all[4] == old[1].id)
        #expect((1...3).map { s.editor.page(all[$0])?.background?.page } == [0, 1, 2])
        #expect((1...3).map { s.editor.page(all[$0])?.size } == sizes)
        _ = await s.save()
        s.undo()
        #expect(s.editor.order == old.map(\.id) && !s.editor.canUndo && s.pdfsInUse.isEmpty)
        _ = await s.save()
        try s.store.cleanUp(whileOpen: true)
        try s.store.cleanUp()
        s.redo()
        #expect(s.editor.order == all)
        #expect(await m.close(s.id))
        let t = try #require(await model(d).open(s.id)), f = try #require(t.editor.files.first)
        #expect(t.editor.order == all && t.editor.files.count == 1)
        #expect(try t.store.readFile(f) == pdf)
        for p in all { await t.show(p); #expect(t.states[p] == .ready) }
    }

    @Test func withoutAPlaceItGoesAtTheEnd() async throws {
        let m = await model(MemoryDisk()), old = [Page(), Page()]
        let s = try #require(await m.create(title: "x", pages: old))
        _ = await s.addPDF(pdf, name: "a", sizes: [.a4], after: nil)
        #expect(s.editor.order.count == 3 && Array(s.editor.order.prefix(2)) == old.map(\.id))
    }

    /// The app is ended at every moment of adding. The note has all of the PDF or none of it, and its ink.
    @Test func cutOffAnywhereLeavesTheNoteWhole() async throws {
        var cuts = 0, seen: Set<Int> = []
        for cut in 0..<80 {
            let d = MemoryDisk(), m = await model(d)
            let s = try #require(await m.create(title: "x"))
            s.setDrawing(["mine"], on: s.current)
            await m.saveAll()
            d.cutAfter = cut
            _ = await s.addPDF(pdf, name: "a", sizes: sizes, after: s.current)
            _ = await s.save()
            let left = d.cutAfter!; d.cutAfter = nil
            if left >= 0 { break }
            cuts += 1
            let t = try #require(await model(MemoryDisk(d.files)).open(s.id))
            seen.insert(t.editor.order.count)
            #expect(t.drawing(t.editor.order[0]) == ["mine"], "cut \(cut)")
            if t.editor.order.count > 1 { #expect(try t.store.readFile(try #require(t.editor.files.first)) == pdf, "cut \(cut)") }
        }
        #expect(cuts > 5 && seen.isSubset(of: [1, 4]) && seen.contains(1))
    }

    @Test func aFullDiskAddsNothing() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "x"))
        d.failWrites = true
        #expect(await s.addPDF(pdf, name: "a", sizes: sizes, after: nil) == nil)
        #expect(s.editor.order.count == 1 && s.editor.files.isEmpty && !s.isAddingPDF)
    }

    @Test func closingWaitsForThePDF() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "x"))
        d.hold(writesTo: "/files/")
        let adding = Task { await s.addPDF(pdf, name: "a", sizes: sizes, after: nil) }
        for _ in 0..<400 where !d.isHolding { try await Task.sleep(for: .milliseconds(10)) }
        #expect(d.isHolding)
        let closing = Task { await m.close(s.id) }
        try await Task.sleep(for: .milliseconds(30))
        d.letGo()
        #expect(await closing.value)
        #expect(await adding.value != nil)
        let t = try #require(await model(d).open(s.id))
        #expect(t.editor.order.count == 4)
        #expect(try t.store.readFile(try #require(t.editor.files.first)) == pdf)
    }

    /// PDF pages 0 to 4 in a reopened note. Page 0 is moved to the end and page 2 trashed.
    @Test func pagesAreFoundWhereTheyAreNow() async throws {
        let d = MemoryDisk(), m = await model(d), f = FileRef(type: "pdf", name: "a")
        let pages = (0..<5).map { Page(background: PDFBackground(file: f.id, page: $0)) }
        let made = try #require(await m.create(title: "x", pages: pages, files: [(f, pdf)]))
        #expect(await m.close(made.id))
        let s = try #require(await model(d).open(made.id))
        #expect(s.editor.page(pages[4].id) == nil)      // not loaded, so it must be read from disk
        s.change { $0.move(pages[0].id, to: 4) }
        s.change { $0.trash(pages[2].id, date: Date()) }
        await s.readBackgrounds()
        func number(_ n: Int) -> Int? { s.pdfPlaces[PDFBackground(file: f.id, page: n)].flatMap { s.editor.order.firstIndex(of: $0) } }
        #expect((0..<5).map(number) == [3, 0, nil, 1, 2])
        s.change { $0.putBack(pages[2].id) }
        #expect(number(2) == 1)
        #expect(s.pdfPlaces[PDFBackground(file: FileID(), page: 0)] == nil)
    }

    @Test func onlyWebAndEmailLinksOpen() throws {
        for (link, may) in [("https://a.org/b?c=d", true), ("HTTP://a.org", true), ("mailto:a@b.org", true), ("file:///etc/hosts", false),
                            ("tel:123", false), ("javascript:alert(1)", false), ("shortcuts://run", false), ("page.html", false), ("https:", false)] {
            #expect(PDFLinks.mayOpen(try #require(URL(string: link))) == may, "\(link)")
        }
    }
}
