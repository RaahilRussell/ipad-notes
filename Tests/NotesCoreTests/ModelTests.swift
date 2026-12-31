import Foundation
import Testing
@testable import NotesCore

/// Stands in for Apple's ink: a list of strokes as text.
private typealias Ink = [String]
@MainActor private func model(_ d: MemoryDisk) async -> NotesModel<Ink> {
    let codec = InkCodec<Ink>(decode: { $0.first == 0 ? nil : String(decoding: $0, as: UTF8.self).components(separatedBy: "|") },
                              encode: { Data($0.joined(separator: "|").utf8) })
    let m = NotesModel(disk: d, codec: codec, pdfText: { _, page in "pdf words \(page)" })
    m.indexDelay = 0.01
    await m.start()
    return m
}
@MainActor private func until(_ what: () -> Bool) async -> Bool {
    for _ in 0..<400 { if what() { return true }; try? await Task.sleep(for: .milliseconds(10)) }
    return false
}

@MainActor @Suite struct ModelTests {
    @Test func writeLeaveAndReopen() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "Bio")), p = s.current
        s.setDrawing(["one"], on: p)
        s.setDrawing(["one", "two"], on: p)
        #expect(s.saveState == .waiting)
        // It saves by itself.
        #expect(await until { s.saveState == .saved })
        let again = await model(d)
        #expect(again.library.documents(on: .all).map(\.title) == ["Bio"])
        let t = try #require(await again.open(s.id))
        #expect(t.drawing(p) == ["one", "two"] && t.states[p] == .ready)
    }

    @Test func leavingAtOnceStillSaves() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "x"))
        s.setDrawing(["last stroke"], on: s.current)
        await m.saveAll()
        let t = try #require(await model(d).open(s.id))
        #expect(t.drawing(s.current) == ["last stroke"])
    }

    @Test func changesDuringASaveAreSavedToo() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "x"))
        for i in 0..<30 {
            s.setDrawing(["\(i)"], on: s.current)
            async let a = s.save()
            async let b = s.save()
            s.change { $0.rename("\(i)") }
            _ = await (a, b)
        }
        #expect(await s.finish())
        let t = try #require(await model(d).open(s.id))
        #expect(t.drawing(s.current) == ["29"] && t.editor.title == "29")
    }

    @Test func aFullDiskKeepsTheTabOpenAndTriesAgain() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "x"))
        d.failWrites = true
        s.setDrawing(["precious"], on: s.current)
        let closed = await m.close(s.id)
        #expect(!closed && m.tabs == [s.id] && m.notice != nil)
        guard case .failed = s.saveState else { Issue.record("should show the failure"); return }
        d.failWrites = false
        #expect(await until { s.saveState == .saved })
        #expect(await m.close(s.id) && m.tabs.isEmpty)
        let t = try #require(await m.open(s.id))
        #expect(t.drawing(s.current) == ["precious"])
    }

    @Test func unusedQuickNotesGoAwayAndUsedOnesStay() async throws {
        let d = MemoryDisk(), m = await model(d)
        _ = await m.create(title: "a", quick: true)
        await m.goHome()
        #expect(m.library.entries.isEmpty && m.tabs.isEmpty)
        #expect(try LibraryStore(disk: d).open().library.entries.isEmpty)
        let s = try #require(await m.create(title: "b", quick: true))
        s.setDrawing(["x"], on: s.current)
        await m.goHome()
        #expect(m.library.entries.count == 1 && m.tabs == [s.id] && m.current == nil)
    }

    /// Decided on 28 December 2026: a one-tap note left blank by quitting goes at the next start. Nothing else may.
    @Test func quittingOnABlankQuickNoteRemovesOnlyThat() async throws {
        let d = MemoryDisk(), m = await model(d)
        let blank = try #require(await m.create(title: "blank", quick: true)).id
        let book = try #require(await m.create(title: "book")).id
        let written = try #require(await m.create(title: "written", quick: true)); written.setDrawing(["x"], on: written.current)
        let undone = try #require(await m.create(title: "undone", quick: true)); undone.setDrawing(["x"], on: undone.current); _ = await undone.save(); undone.undo()
        let named = try #require(await m.create(title: "named", quick: true)).id; await m.rename(named, "Keep")
        let star = try #require(await m.create(title: "star", quick: true)).id; m.changeLibrary { $0.setFavorite(star, true) }
        // Ink reached the disk, but the app was killed before the page list did. The ink can still be rescued.
        let half = try #require(await m.create(title: "half", quick: true)), folder = "Documents/\(half.id)/pages/\(half.current)"
        await m.saveAll()
        d.files[folder + "/2.ink"] = Sealed.close(Data("saved".utf8))
        // The newest list is damaged, and the one before it says "blank".
        let hurt = try #require(await m.create(title: "hurt", quick: true)); hurt.setDrawing(["y"], on: hurt.current); await m.saveAll()
        d.files["Documents/\(hurt.id)/manifest.json"] = Data("{".utf8)
        let again = await model(d)
        #expect(Set(again.library.entries.keys) == [book, written.id, undone.id, named, star, half.id, hurt.id])
        #expect(!d.files.keys.contains { $0.contains("\(blank)") })
        #expect(try LibraryStore(disk: d).open().library.entries[blank] == nil)
        let more = await model(d)
        #expect(more.library.entries.count == 7)
    }

    /// Decided on 28 December 2026: an older version opens as a copy, and the document itself does not change.
    @Test func anOlderVersionOpensAsACopy() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "Bio")), id = s.id, p = s.current
        s.setDrawing(["one"], on: p)
        let f = try #require(await s.addFile(Data("picture".utf8), type: "png", name: "pic"))
        #expect(await m.close(id))
        var t = try #require(await m.open(id))
        #expect(await m.versions(of: id).isEmpty)      // the only one is the same as now
        t.setDrawing(["two"], on: p); let q = Page(); t.change { $0.insert([q], at: 1) }
        #expect(await m.close(id))
        t = try #require(await m.open(id))
        t.setDrawing(["three"], on: p); _ = await t.save()
        let list = await m.versions(of: id)
        #expect(list.map(\.pages) == [2, 1])
        let before = d.files.filter { $0.key.contains("\(id)") }
        let copy = try #require(await m.openCopy(of: id, version: list[1].id))
        #expect(copy.id != id && copy.drawing(copy.current) == ["one"] && copy.editor.order.count == 1 && copy.editor.title.hasPrefix("Bio ("))
        #expect(try copy.store.readFile(f) == Data("picture".utf8))
        #expect(d.files.filter { $0.key.contains("\(id)") } == before)
        copy.setDrawing(["changed"], on: copy.current)
        await m.saveAll()
        let again = await model(d)
        #expect(again.library.entries.count == 2)
        #expect(try #require(await again.open(id)).drawing(p) == ["three"])
        #expect(try #require(await again.open(copy.id)).drawing(copy.current) == ["changed"])
        // A damaged page is said, and nothing half made is left.
        for k in d.files.keys where k.contains("\(id)/pages/\(p)/") && k.hasSuffix(".ink") { d.files[k] = Data([1]) }
        let n = again.library.entries.count
        #expect(await again.openCopy(of: id, version: list[1].id) == nil && again.notice != nil)
        let folders = try d.list("Documents")
        #expect(again.library.entries.count == n && folders.count == n)
    }
    /// Versions are also kept on leaving, but not every time.
    @Test func leavingKeepsAVersionAtMostOnceAnHour() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "x"))
        for i in 0..<5 { s.setDrawing(["\(i)"], on: s.current); await m.saveAll() }
        #expect(try s.store.versions().count == 1)
    }

    /// An evening of notes, cleared by mistake: the state with the most in it must be among the versions.
    @Test func theFullestStateIsKept() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "x")), p = s.current
        for ink: Ink? in [["heading"], ["heading", "50 minutes of notes"], nil] { s.setDrawing(ink, on: p); await m.saveAll() }
        s.setDrawing(["stray"], on: p)
        #expect(await m.close(s.id))
        let seen = try s.store.versions().map { n -> Data? in
            let r = try #require(try s.store.version(n)).pages[0]
            guard case .ready(let c) = s.store.load(r) else { return nil }
            return c.ink
        }
        #expect(seen.contains { $0.map { String(decoding: $0, as: UTF8.self).contains("50 minutes") } ?? false })
    }
    private func withVersions(_ d: MemoryDisk) async throws -> (NotesModel<Ink>, DocumentID, Int) {
        let m = await model(d)
        let s = try #require(await m.create(title: "Bio")), id = s.id
        s.setDrawing(["one"], on: s.current)
        let q = Page(); s.change { $0.insert([q], at: 1) }; await s.show(q.id); s.setDrawing(["p2"], on: q.id)
        _ = await s.addFile(Data("picture".utf8), type: "png", name: "pic")
        #expect(await m.close(id))
        let t = try #require(await m.open(id)); t.setDrawing(["two"], on: t.current); _ = await t.save()
        return (m, id, try #require(await m.versions(of: id).first).id)
    }
    /// The app is ended at every moment of making the copy. Nothing half made may show, and backups must stay clean.
    @Test func aCopyCutOffLeavesNothing() async throws {
        var cuts = 0
        for cut in 0..<60 {
            let d = MemoryDisk(), (m, id, v) = try await withVersions(d)
            d.cutAfter = cut
            _ = await m.openCopy(of: id, version: v)
            let left = d.cutAfter!; d.cutAfter = nil
            if left >= 0 { break }
            cuts += 1
            let disk = MemoryDisk(d.files), again = await model(disk)
            for e in again.library.entries.values where e.id != id { #expect(e.pages == 2 && e.title.hasPrefix("Bio ("), "cut \(cut): \(e.title)") }
            #expect(!disk.files.keys.contains { $0.hasPrefix("Making/") })
            let box = MemoryDisk(); await again.backUp(to: box)
            #expect(try #require(await again.readBackups(in: box).last).problems.isEmpty, "cut \(cut)")
        }
        #expect(cuts > 5)
    }
    @Test func aNewDocumentCutOffLeavesNothing() async throws {
        var cuts = 0
        for cut in 0..<60 {
            let d = MemoryDisk(), m = await model(d)
            await m.saveAll()
            d.cutAfter = cut
            _ = await m.create(title: "PDF", pages: [Page(), Page()], files: [(FileRef(type: "pdf", name: "a"), Data("pdf".utf8))])
            let left = d.cutAfter!; d.cutAfter = nil
            if left >= 0 { break }
            cuts += 1
            let again = await model(MemoryDisk(d.files))
            #expect(again.library.entries.values.allSatisfy { $0.title == "PDF" && $0.pages == 2 }, "cut \(cut)")
        }
        #expect(cuts > 5)
    }
    @Test func aMissingPictureDoesNotStopAVersion() async throws {
        let d = MemoryDisk(), (m, id, v) = try await withVersions(d)
        for k in d.files.keys where k.contains("/files/") { d.files[k] = nil }
        let s = try #require(await m.openCopy(of: id, version: v))
        #expect(s.editor.order.count == 2 && m.notice?.contains("picture") == true)
        #expect(await m.openCopy(of: id, version: 9999) == nil)
    }
    @Test func aDocumentOpensWhereItWasLeft() async throws {
        let d = MemoryDisk(), m = await model(d), pages = (0..<5).map { _ in Page() }
        let s = try #require(await m.create(title: "long", pages: pages)), id = s.id
        await s.show(pages[3].id)
        #expect(await m.close(id))
        #expect(await m.open(id)?.current == pages[3].id)
        await m.session?.show(pages[4].id)
        await m.saveAll()
        let again = await model(d)
        #expect(await again.open(id)?.current == pages[4].id)
        #expect(await again.close(id))
        #expect(await again.open(id, page: pages[1].id)?.current == pages[1].id)
        // The page it was left on can go.
        again.session?.change { $0.trash(pages[1].id, date: Date()) }
        #expect(await again.close(id))
        #expect(await again.open(id).map { $0.editor.order.contains($0.current) } == true)
    }
    /// Writing in the note goes on being saved while a big version is copied.
    @Test func savingGoesOnDuringACopy() async throws {
        let d = MemoryDisk(), (m, id, v) = try await withVersions(d), s = try #require(m.session)
        s.setDrawing(["not saved yet"], on: s.current)
        #expect(await m.versions(of: id).map(\.id) == [v] && s.saveState == .saved)
        let copy = Task { await m.openCopy(of: id, version: v)?.id }
        s.setDrawing(["two", "meanwhile"], on: s.current)
        #expect(await s.save())
        await m.goHome()
        let c = await copy.value
        #expect(m.library.entries.count == 2 && (c == nil || m.current == c))
    }

    @Test func badInkLocksThePage() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "x")), p = s.current
        s.setDrawing(["a"], on: p)
        #expect(await m.close(s.id))
        let ink = d.files.keys.first { $0.hasSuffix(".ink") }!, good = d.files[ink]!
        d.files[ink] = Sealed.close(Data([0]))     // whole, but not ink
        var t = try #require(await m.open(s.id))
        #expect(t.states[p] == .damaged)
        t.setDrawing(["over it"], on: p)
        #expect(!t.editor.hasUnsaved)
        #expect(await m.close(s.id))
        d.files[ink] = good
        d.unreadable = [ink]
        t = try #require(await m.open(s.id))
        guard case .unreadable = t.states[p] else { Issue.record("should offer to try again"); return }
        d.unreadable = []
        await t.retry(p)
        #expect(t.drawing(p) == ["a"])
    }

    @Test func undoAcrossManyPagesAndUnloading() async throws {
        let m = await model(MemoryDisk()), pages = (0..<12).map { _ in Page() }
        let s = try #require(await m.create(title: "long", pages: pages))
        for (i, p) in pages.enumerated() { await s.show(p.id); s.setDrawing(["\(i)"], on: p.id) }
        #expect(await s.finish())
        await s.show(pages[0].id)
        for _ in 0..<6 { s.undo() }
        #expect(await until { s.current == pages[6].id })
        #expect(await s.finish())
        #expect(await m.close(s.id))
        let t = try #require(await m.open(s.id))
        for (i, p) in pages.enumerated() {
            await t.show(p.id)
            #expect(t.drawing(p.id) == (i < 6 ? ["\(i)"] : nil))
        }
        #expect(t.states.count <= 3)
    }

    @Test func removingTheShownPageShowsAnother() async throws {
        let m = await model(MemoryDisk()), pages = (0..<3).map { _ in Page() }
        let s = try #require(await m.create(title: "x", pages: pages))
        await s.show(pages[1].id)
        s.change { $0.move(pages[1].id, to: 1) }
        s.change { $0.trash(pages[1].id, date: Date()) }
        #expect(s.editor.order.contains(s.current))
        s.undo()
        #expect(s.editor.order == pages.map(\.id))
    }

    @Test func removingAPageShowsTheOneInItsPlace() async throws {
        let m = await model(MemoryDisk()), pages = (0..<20).map { _ in Page() }
        let s = try #require(await m.create(title: "x", pages: pages))
        await s.show(pages[9].id)
        s.change { $0.trash(pages[9].id, date: Date()) }
        #expect(s.current == pages[10].id)
        #expect(await until { s.states[pages[10].id] == .ready })
        // Undoing an added page must show a page that is loaded.
        let extra = Page()
        s.change { $0.insert([extra], at: 19) }
        await s.show(extra.id)
        s.undo()
        #expect(s.current == pages[19].id)
        #expect(await until { s.editor.page(s.current) != nil })
    }

    @Test func writingWhileATabClosesIsKept() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "x"))
        s.setDrawing(["first"], on: s.current)
        d.hold(writesTo: "history")
        let closing = Task { await m.close(s.id) }
        #expect(await until { d.isHolding })
        s.setDrawing(["first", "late"], on: s.current)
        d.letGo()
        #expect(await closing.value)
        #expect(try #require(await model(d).open(s.id)).drawing(s.current) == ["first", "late"])
    }

    @Test func failedCloseOfBlankQuickNoteKeepsUndoAndHistory() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "Lecture", quick: true))
        s.setDrawing(["derivation"], on: s.current)
        await m.saveAll()
        s.setDrawing(nil, on: s.current)
        d.failWrites = true
        #expect(await m.close(s.id) == false)
        #expect(m.sessions[s.id] === s)
        d.failWrites = false
        s.undo()
        #expect(await m.close(s.id))
        let again = await model(d)
        let reopened = try #require(await again.open(s.id))
        #expect(reopened.drawing(reopened.current) == ["derivation"])
        let old = try #require(await again.versions(of: s.id).first)
        let copy = try #require(await again.openCopy(of: s.id, version: old.id))
        #expect(copy.drawing(copy.current) == ["derivation"])
    }

    @Test func aNamedBlankNoteIsKept() async throws {
        let m = await model(MemoryDisk())
        let s = try #require(await m.create(title: "Note", quick: true))
        s.change { $0.rename("Physics") }
        await m.goHome()
        #expect(m.library.documents(on: .all).map(\.title) == ["Physics"])
    }

    @Test func aChangeMayReadTheSession() async throws {
        let m = await model(MemoryDisk())
        let s = try #require(await m.create(title: "x"))
        s.change { $0.setBookmark(s.current, "Page \(s.pageNumber)") }
        #expect(s.editor.bookmark(s.current) == "Page 1")
        m.changeLibrary { $0.setFavorite(s.id, m.library.entries.count == 1) }
        #expect(m.library.entries[s.id]?.isFavorite == true)
    }

    @Test func searchTrashAndDelete() async throws {
        let d = MemoryDisk(), m = await model(d)
        var p = Page()
        p.items = [.text(TextBox(frame: Rect(x: 0, y: 0, width: 1, height: 1), text: "Photosynthesis"))]
        let f = FileRef(type: "pdf", name: "book")
        var q = Page()
        q.background = PDFBackground(file: f.id, page: 4)
        let s = try #require(await m.create(title: "Plants", pages: [p, q], files: [(f, Data("%PDF".utf8))]))
        #expect(await until { m.search("photo").count == 1 })
        #expect(m.search("words 4").first?.page == q.id)
        await m.rename(s.id, "Green things")
        #expect(await until { m.search("green").count == 1 })
        await m.trash(s.id)
        #expect(m.search("photo").isEmpty && m.tabs.isEmpty)
        await m.deleteForever(s.id)
        #expect(!d.files.keys.contains { $0.hasPrefix("Documents") })
    }

    @Test func backUpAndRestoreIntoANewApp() async throws {
        let m = await model(MemoryDisk()), box = MemoryDisk()
        let s = try #require(await m.create(title: "Keep me"))
        s.setDrawing(["ink"], on: s.current)
        await m.backUp(to: box)
        #expect(m.backupState == .idle && m.lastBackup != nil)
        let fresh = await model(MemoryDisk())
        let list = await fresh.readBackups(in: box)
        await fresh.restore(try #require(list.last), from: box)
        #expect(fresh.library.documents(on: .all).map(\.title) == ["Keep me"])
        #expect(try #require(await fresh.open(s.id)).drawing(s.current) == ["ink"])
    }

    @Test func anUnreadableLibraryIsNotShownAsEmpty() async throws {
        let d = MemoryDisk(), m = await model(d)
        _ = await m.create(title: "x")
        await m.saveAll()
        d.unreadable = ["Documents"]
        let n = await model(d)
        #expect(!n.isReady && n.notice != nil)
        #expect(await n.create(title: "y") == nil)
    }
}
