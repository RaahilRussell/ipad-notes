import Foundation
import Testing
@testable import NotesCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private typealias Ink = [String]
@MainActor private func model(_ d: any Disk) async -> NotesModel<Ink> {
    let codec = InkCodec<Ink>(decode: { $0.first == 0 ? nil : String(decoding: $0, as: UTF8.self).components(separatedBy: "|") }, encode: { Data($0.joined(separator: "|").utf8) })
    let m = NotesModel(disk: d, codec: codec)
    m.indexDelay = 0.01
    await m.start()
    return m
}
private func store(_ d: any Disk, _ id: DocumentID) -> DocumentStore { DocumentStore(disk: d, id: id) }
/// Makes a note, or a newer state of one, as another app would: straight in the files.
@discardableResult private func write(_ title: String, _ ink: String, on d: any Disk, id: DocumentID? = nil) throws -> DocumentID {
    var m = Manifest(title: title, date: t0), p = PageContent(page: Page())
    if let id {
        m = try store(d, id).open().manifest
        guard case .ready(let c) = store(d, id).load(m.pages[0]) else { throw StoreError.notFound }
        p = c
        m.title = title
    } else { m.pages = [PageRef(id: p.page.id)] }
    p.ink = Data(ink.utf8)
    _ = try store(d, m.id).save(m, changed: [p.page.id: p], inkChanged: [p.page.id], now: t0 + Double(m.revision))
    return m.id
}
private func ink(_ d: any Disk, _ id: DocumentID) throws -> String {
    guard case .ready(let c) = store(d, id).load(try store(d, id).open().manifest.pages[0]) else { return "damaged" }
    return String(decoding: c.ink ?? Data(), as: UTF8.self)
}
/// What each note in a library says, by title.
private func notes(_ d: any Disk) throws -> [String: String] {
    let l = try LibraryStore(disk: d).open()
    #expect(l.problems.isEmpty)
    return Dictionary(try l.library.entries.values.map { ($0.title, try ink(d, $0.id)) }, uniquingKeysWith: { $0 + "+" + $1 })
}
private func saveList(_ d: any Disk, _ change: (inout Library) -> Void = { _ in }) throws {
    var l = try LibraryStore(disk: d).open().library
    change(&l)
    try LibraryStore(disk: d).save(l)
}

@Suite struct FolderMoveTests {
    private let id = UUID()
    private func filled() throws -> MemoryDisk {
        let d = MemoryDisk()
        for i in 0..<3 { try write("Note \(i)", "ink \(i)", on: d) }
        try saveList(d) { l in let f = Folder(name: "School", color: RGBA(hex: 1)); l.add(f); l.move(l.entries.keys.min { "\($0)" < "\($1)" }!, to: f.id) }
        return d
    }

    @Test func everythingArrivesAndTheOriginalsStay() throws {
        let app = try filled(), folder = MemoryDisk(), before = app.files
        let r = try LibraryMerge(from: app, to: folder).run(base: .init(folder: id))
        #expect(r.added == 3 && r.keptBoth == 0 && app.files == before)
        #expect(try notes(folder) == notes(app))
        #expect(try LibraryStore(disk: folder).open().library == LibraryStore(disk: app).open().library)
        for (k, v) in before where k.hasPrefix("Documents/") { #expect(folder.files[k] == v) }
        #expect(!folder.files.keys.contains { $0.hasPrefix("Moving/") })
    }

    /// The app is ended at every moment of the move. The app's own library is whole, and a second try finishes without doubles.
    @Test func aCutAtAnyMomentLosesNothing() throws {
        let app = try filled(), old = try write("Both", "one", on: app), before = MemoryDisk(app.files)
        try saveList(before)
        // The folder has a note of its own, and an older state of one of ours.
        let start = MemoryDisk()
        let first = try LibraryMerge(from: before, to: start).run(base: .init(folder: id))
        try write("Folder's own", "own", on: start)
        try write("Both", "one, two", on: before, id: old)
        try saveList(before)
        let source = before.files
        var cuts = 0
        for cut in 0..<400 {
            let to = MemoryDisk(start.files)
            to.cutAfter = cut
            let done = (try? LibraryMerge(from: before, to: to).run(base: first.base)) != nil
            to.cutAfter = nil
            #expect(before.files == source)
            if done { break }
            cuts += 1
            _ = try LibraryMerge(from: before, to: to).run(base: first.base)
            #expect(try notes(to) == ["Note 0": "ink 0", "Note 1": "ink 1", "Note 2": "ink 2", "Both": "one, two", "Folder's own": "own"], "cut \(cut)")
        }
        #expect(cuts > 5)
    }

    /// The whole move to an empty folder, cut at every moment.
    @Test func aCutFirstMoveCanBeRunAgain() throws {
        let app = try filled(), want = try notes(app)
        var cuts = 0
        for cut in 0..<400 {
            let to = MemoryDisk()
            to.cutAfter = cut
            let done = (try? LibraryMerge(from: app, to: to).run(base: .init(folder: id))) != nil
            to.cutAfter = nil
            if done { break }
            cuts += 1
            // Half a folder must not be opened as if it were the library.
            #expect(try LibraryStore(disk: app).open().library.entries.count == 3)
            _ = try LibraryMerge(from: app, to: to).run(base: .init(folder: id))
            #expect(try notes(to) == want, "cut \(cut)")
        }
        #expect(cuts > 15)
    }

    @Test func aFileThatDoesNotArriveWholeStopsTheMove() throws {
        final class Bad: Disk, @unchecked Sendable {
            let d = MemoryDisk()
            func read(_ p: String) throws -> Data { try d.read(p) }
            func write(_ x: Data, to p: String) throws { try d.write(p.hasSuffix(".ink") ? x.dropLast() : x, to: p) }
            func replace(_ p: String, with t: String) throws { try d.replace(p, with: t) }
            func list(_ f: String) throws -> [String] { try d.list(f) }
            func remove(_ p: String) throws { try d.remove(p) }
            func move(_ f: String, to n: String) throws { try d.move(f, to: n) }
        }
        let bad = Bad()
        #expect(throws: DiskError.self) { try LibraryMerge(from: try filled(), to: bad).run(base: .init(folder: id)) }
        #expect(!bad.d.files.keys.contains { $0.hasPrefix("Documents/") || $0 == LibraryStore.main })
    }

    /// The app was deleted and installed again. Its library is empty, or has one new note.
    /// Stars, folders and the trash too, not only what is written.
    @Test func aCutMoveKeepsStarsFoldersAndTheTrash() throws {
        let app = try filled(), ids = try LibraryStore(disk: app).open().library.entries.values.sorted { $0.title < $1.title }.map(\.id)
        try saveList(app) { $0.setFavorite(ids[0], true); $0.trash(ids[1], date: t0); $0.move(ids[2], to: $0.folders[0].id) }
        let want = try LibraryStore(disk: app).open().library
        var cuts = 0
        for cut in 0..<400 {
            let to = MemoryDisk()
            to.cutAfter = cut
            let done = (try? LibraryMerge(from: app, to: to).run(base: .init(folder: id))) != nil
            to.cutAfter = nil
            if done { break }
            cuts += 1
            _ = try LibraryMerge(from: app, to: to).run(base: .init(folder: id))
            let l = try LibraryStore(disk: to).open().library
            #expect(l.entries == want.entries && l.folders == want.folders, "cut \(cut)")
        }
        #expect(cuts > 15)
    }

    /// What was starred in the folder since is right, also if its list is damaged and the one before is used.
    @Test func runningAgainKeepsTheFoldersOwnStars() throws {
        let app = try filled(), folder = MemoryDisk(), some = try LibraryStore(disk: app).open().library.entries.keys.first!
        _ = try LibraryMerge(from: app, to: folder).run(base: .init(folder: id))
        try saveList(folder) { $0.setFavorite(some, true) }
        try saveList(folder) { $0.add(Folder(name: "Extra", color: RGBA(hex: 2))) }
        folder.files["library.json"] = Data("{".utf8)
        _ = try LibraryMerge(from: app, to: folder).run(base: .init(folder: id))
        #expect(try LibraryStore(disk: folder).open().library.entries[some]?.isFavorite == true)
    }

    /// With a single note, the moment when it is swapped for the newer one leaves the folder without any.
    @Test func aCutWhileTheOnlyNoteIsReplacedCanBeRunAgain() throws {
        let app = MemoryDisk(), start = MemoryDisk(), note = try write("Only", "one", on: app)
        try saveList(app)
        let base = try LibraryMerge(from: app, to: start).run(base: .init(folder: id)).base
        try write("Only", "one, two", on: app, id: note)
        try saveList(app)
        var cuts = 0
        for cut in 0..<400 {
            let to = MemoryDisk(start.files)
            to.cutAfter = cut
            let done = (try? LibraryMerge(from: app, to: to).run(base: base)) != nil
            to.cutAfter = nil
            if done { break }
            cuts += 1
            _ = try LibraryMerge(from: app, to: to).run(base: base)
            #expect(try notes(to) == ["Only": "one, two"], "cut \(cut)")
        }
        #expect(cuts > 5)
    }

    @Test func aFolderRemovedThereDoesNotComeBack() throws {
        let app = try filled(), folder = MemoryDisk()
        let base = try LibraryMerge(from: app, to: folder).run(base: .init(folder: id)).base
        try saveList(folder) { $0.removeFolder($0.folders[0].id, date: t0) }
        _ = try LibraryMerge(from: folder, to: app).run(base: base)
        let l = try LibraryStore(disk: app).open().library
        #expect(l.folders.isEmpty && l.entries.count == 3 && l.entries.values.filter { $0.trashed != nil }.count == 1)
    }

    /// Deleted for good in the folder, but put back from the trash in the app. That was the last word.
    @Test func aNotePutBackIsNotTakenAway() throws {
        let app = try filled(), folder = MemoryDisk(), some = try LibraryStore(disk: app).open().library.entries.keys.first!
        var base = try LibraryMerge(from: app, to: folder).run(base: .init(folder: id)).base
        let words = try ink(app, some)
        try LibraryStore(disk: folder).delete(some)
        try saveList(folder) { $0.forget(some) }
        base = try LibraryMerge(from: folder, to: app).run(base: base).base
        try saveList(app) { $0.putBack(some) }
        base = try LibraryMerge(from: app, to: folder).run(base: base).base
        for d in [folder, app] {
            let e = try LibraryStore(disk: d).open().library.entries[some]
            #expect(e != nil && e?.trashed == nil)
            #expect(try ink(d, some) == words)
        }
        // And it is still there after going back once more.
        _ = try LibraryMerge(from: folder, to: app).run(base: base)
        #expect(try LibraryStore(disk: app).open().library.entries[some]?.trashed == nil)
    }

    @Test func afterInstallingAgainTheFolderIsOpened() throws {
        let folder = try filled(), want = try notes(folder), files = folder.files
        #expect(try LibraryMerge(from: MemoryDisk(), to: folder).run(base: .init(folder: id)).already == 3)
        #expect(folder.files == files)
        let app = MemoryDisk()
        try write("New", "new", on: app)
        #expect(try LibraryMerge(from: app, to: folder).run(base: .init(folder: id)).added == 1)
        #expect(try notes(folder) == want.merging(["New": "new"]) { a, _ in a })
        #expect(try LibraryStore(disk: folder).open().library.folders.count == 1)
    }

    @Test func thereAndBackBringsEveryChange() throws {
        let app = try filled(), folder = MemoryDisk()
        var ids = try LibraryStore(disk: app).open().library.entries.values.sorted { $0.title < $1.title }.map(\.id)
        var base = try LibraryMerge(from: app, to: folder).run(base: .init(folder: id)).base
        // In the folder: one is changed, one thrown away, one deleted for good, one new.
        try write("Note 0 changed", "ink 0, more", on: folder, id: ids[0])
        try LibraryStore(disk: folder).delete(ids[2])
        ids.append(try write("New", "new", on: folder))
        try saveList(folder) { $0.trash(ids[1], date: t0); $0.forget(ids[2]); $0.setFavorite(ids[0], true) }
        var r = try LibraryMerge(from: folder, to: app).run(base: base)
        #expect(r.keptBoth == 0 && r.updated == 1 && r.added == 1)
        #expect(try ink(app, ids[0]) == "ink 0, more")
        var l = try LibraryStore(disk: app).open().library
        #expect(l.entries[ids[0]]?.title == "Note 0 changed" && l.entries[ids[0]]?.isFavorite == true && l.entries[ids[1]]?.trashed != nil && l.entries[ids[3]] != nil)
        // Deleted there on purpose. Here the trash is far enough.
        #expect(l.entries[ids[2]]?.trashed != nil)
        base = r.base
        // And to the folder again, with a change made in the app.
        try write("Note 0 changed", "ink 0, more, and more", on: app, id: ids[0])
        r = try LibraryMerge(from: app, to: folder).run(base: base)
        #expect(r.keptBoth == 0 && r.updated == 1)
        l = try LibraryStore(disk: folder).open().library
        #expect(try ink(folder, ids[0]) == "ink 0, more, and more" && l.entries.count == 3)
    }

    /// The stale originals in the app never come back over newer notes, or as doubles.
    @Test func oldOriginalsDoNotComeBack() throws {
        let app = try filled(), folder = MemoryDisk(), some = try LibraryStore(disk: app).open().library.entries.keys.first!
        let base = try LibraryMerge(from: app, to: folder).run(base: .init(folder: id)).base
        try write("Newer", "newer", on: folder, id: some)
        let files = folder.files
        let r = try LibraryMerge(from: app, to: folder).run(base: base)
        #expect(r.added + r.updated + r.keptBoth == 0)
        #expect(folder.files.filter { $0.key.hasPrefix("Documents/") } == files.filter { $0.key.hasPrefix("Documents/") })
        #expect(try LibraryStore(disk: folder).open().library.entries[some]?.title == "Newer")
    }

    @Test func bothSidesChangedKeepsBoth() throws {
        let app = MemoryDisk(), folder = MemoryDisk(), note = try write("Bio", "one", on: app)
        try saveList(app)
        let base = try LibraryMerge(from: app, to: folder).run(base: .init(folder: id)).base
        try write("Bio", "one, app", on: app, id: note)
        try write("Bio", "one, folder", on: folder, id: note)
        for _ in 0..<2 {      // a second time adds nothing
            #expect(try LibraryMerge(from: app, to: folder).run(base: base).keptBoth == 1)
            #expect(try notes(folder) == ["Bio": "one, folder", "Bio (other version)": "one, app"])
        }
    }

    /// Another app wrote over a page file without touching the list.
    @Test func aPageChangedInPlaceComesBackToo() throws {
        let app = try filled(), folder = MemoryDisk(), some = try LibraryStore(disk: app).open().library.entries.keys.first!
        let base = try LibraryMerge(from: app, to: folder).run(base: .init(folder: id)).base
        let file = folder.files.keys.first { $0.contains("\(some)") && $0.hasSuffix(".ink") }!
        folder.files[file] = Sealed.close(Data("from outside".utf8))
        #expect(try LibraryMerge(from: folder, to: app).run(base: base).updated == 1)
        #expect(try ink(app, some) == "from outside")
        // A damaged one does not win.
        folder.files[file] = Data("SEAL1 half".utf8)
        _ = try LibraryMerge(from: app, to: folder).run(base: base)
        #expect(try ink(app, some) == "from outside")
    }

    @Test func aLibraryThatCannotBeReadStopsTheMove() throws {
        let app = try filled(), folder = MemoryDisk()
        app.unreadable = [app.files.keys.first { $0.hasSuffix(".ink") }!]
        #expect(throws: (any Error).self) { try LibraryMerge(from: app, to: folder).run(base: .init(folder: id)) }
        #expect(folder.files[LibraryStore.main] == nil)
    }

    @Test func foldersAreToldApart() throws {
        #expect(try FolderContents.look(MemoryDisk()) == .empty)
        #expect(try FolderContents.look(MemoryDisk([".DS_Store": Data()])) == .empty)
        #expect(try FolderContents.look(MemoryDisk(["photo.jpg": Data(), "Documents/taxes.txt": Data()])) == .other)
        #expect(try FolderContents.look(MemoryDisk(["library.json": Data("{\"books\":[]}".utf8)])) == .other)
        #expect(try FolderContents.look(MemoryDisk(["objects/a/b": Data(), "snapshots/1.json": Data()])) == .backup)
        let d = try filled(), mark = FolderMark()
        #expect(try FolderContents.look(d) == .ours(nil))
        try mark.write(to: d)
        #expect(try FolderContents.look(d) == .ours(mark))
        // Both lists half written: still ours, because of the notes in it.
        d.files["library.json"] = d.files["library.json"]!.prefix(50)
        d.files["library.previous.json"] = nil
        d.files[FolderMark.path] = nil
        #expect(try FolderContents.look(d) == .ours(nil))
        d.files["library.json"] = Data("{\"format\":99,\"entries\":[]}".utf8)
        #expect(try FolderContents.look(d) == .newer)
        d.unreadable = [""]
        #expect(throws: (any Error).self) { try FolderContents.look(d) }
    }

    @Test func aFolderWithoutItsNotesIsNoticed() throws {
        let d = try filled()
        #expect(try !FolderContents.isMissingItsNotes(d))
        d.files = d.files.filter { !$0.key.hasPrefix("Documents/") }
        #expect(try FolderContents.isMissingItsNotes(d))
        #expect(throws: (any Error).self) { try LibraryMerge(from: MemoryDisk(), to: d).run(base: .init(folder: id)) }
        #expect(try FolderContents.isMissingItsNotes(MemoryDisk([FolderMark.path: Data()])))
        let empty = MemoryDisk()
        try LibraryStore(disk: empty).save(Library())
        #expect(try !FolderContents.isMissingItsNotes(empty))
    }
}

/// Another app changes notes while the app is open.
@MainActor @Suite struct OutsideTests {
    private func open() async throws -> (MemoryDisk, NotesModel<Ink>, DocumentSession<Ink>) {
        let d = MemoryDisk()
        d.isShared = true
        let m = await model(d), s = try #require(await m.create(title: "Bio"))
        s.setDrawing(["mine"], on: s.current)
        #expect(await s.save())
        await m.saveAll()
        return (d, m, s)
    }

    @Test func aChangeOutsideShowsOnComingBack() async throws {
        let (d, m, s) = try await open()
        await m.refresh()
        #expect(m.session === s)       // nothing changed, so nothing is read again
        try write("Bio 2", "theirs", on: d, id: s.id)
        let other = try write("Brought in", "x", on: d)
        await m.refresh()
        let now = try #require(m.session)
        #expect(now !== s && now.drawing(now.current) == ["theirs"] && now.editor.title == "Bio 2" && m.tabs == [s.id])
        #expect(m.library.entries[other] != nil && m.library.entries[s.id]?.title == "Bio 2")
        now.setDrawing(["theirs", "mine"], on: now.current)
        #expect(await now.save())
        #expect(m.library.entries.count == 2)
    }
    /// The recording puts its sound into the note as it is open now.
    @Test func aNoteBeingRecordedIsNotReadAgainUntilItIsOver() async throws {
        let (d, m, s) = try await open(), r = Recording(name: "Recording 1", starts: [.init(date: Date(), at: 0)])
        try s.store.writeAbout(r)
        try s.store.writeBit(AACFrames.frame(Data(repeating: 7, count: 100)), 1, of: r.id)
        s.onClose = {}
        try write("Bio", "theirs", on: d, id: s.id)
        await m.refresh()
        #expect(m.session === s)
        #expect(await s.takeIn(r.id, isOver: true))
        s.onClose = nil
        await m.refresh()
        #expect(m.session?.recordings.map(\.id) == [r.id])
        #expect(try notes(d) == ["Bio": "mine", "Bio (changed outside)": "theirs"], "both are kept")
    }
    @Test func aPageWrittenOverInPlaceShowsToo() async throws {
        let (d, m, s) = try await open()
        let file = d.files.keys.filter { $0.hasSuffix(".ink") }.max()!
        d.files[file] = Sealed.close(Data("in place".utf8))
        await m.refresh()
        #expect(m.session?.drawing(s.current) == ["in place"])
    }
    @Test func bothChangedKeepsBoth() async throws {
        let (d, m, s) = try await open()
        try write("Bio", "theirs", on: d, id: s.id)
        s.setDrawing(["mine", "more"], on: s.current)
        #expect(await s.save())
        #expect(m.session === s && s.drawing(s.current) == ["mine", "more"])
        #expect(try notes(d) == ["Bio": "mine|more", "Bio (changed outside)": "theirs"])
        #expect(m.library.entries.count == 2 && m.notice?.contains("Both") == true)
        // Only once.
        s.setDrawing(["mine", "more", "and more"], on: s.current)
        #expect(await s.save())
        #expect(try notes(d).count == 2)
    }
    @Test func bothChangedTheSamePageFile() async throws {
        let (d, _, s) = try await open()
        let file = d.files.keys.filter { $0.hasSuffix(".ink") }.max()!
        d.files[file] = Sealed.close(Data("in place".utf8))
        s.setDrawing(["mine", "more"], on: s.current)
        #expect(await s.save())
        #expect(try notes(d) == ["Bio": "mine|more", "Bio (changed outside)": "in place"])
    }
    @Test func halfWrittenFilesHarmNothing() async throws {
        let (d, m, s) = try await open(), list = store(d, s.id).manifestPath
        for bad in [Data(), Data("SEAL1".utf8), d.files[list]!.prefix(60), Data("{\"format\":1".utf8), Data([0xFF, 0xFE, 0])] {
            d.files[list] = bad
            d.files["library.json"] = bad
            d.files["Documents/\(s.id)/pages/junk"] = bad
            d.files["Documents/not a note/x"] = bad
            await m.refresh()
            #expect(m.session === s && s.drawing(s.current)?.first == "mine" && m.library.entries.count == 1)
            s.setDrawing(["mine", "\(bad.count)"], on: s.current)
            #expect(await s.save())
            #expect(try ink(d, s.id) == "mine|\(bad.count)")
            await m.saveAll()
        }
        // The same when starting.
        d.files[list] = Data("SEAL1 half".utf8)
        d.files["library.json"] = Data("[1,".utf8)
        let again = await model(d)
        #expect(again.library.entries.count == 1)
        #expect(await again.open(s.id) != nil)
    }
    /// Page files that another app has written, with its list still to come, are not cleaned away.
    @Test func filesOfASaveInProgressStay() async throws {
        let (d, m, s) = try await open(), theirs = "Documents/\(s.id)/pages/\(s.current)/900.json"
        d.files[theirs] = Data("{}".utf8)
        #expect(await m.close(s.id))
        #expect(d.files[theirs] != nil)
    }
    @Test func aNoteDeletedOutsideCloses() async throws {
        let (d, m, s) = try await open()
        _ = try write("Other", "x", on: d)
        d.files = d.files.filter { !$0.key.contains("\(s.id)") }
        await m.refresh()
        #expect(m.session == nil && m.library.entries.count == 1 && m.notice?.contains("no longer") == true)
        // All of them at once is something else.
        d.files = d.files.filter { !$0.key.hasPrefix("Documents/") }
        await m.refresh()
        #expect(m.library.entries.count == 1)
    }
    @Test func renamingAnOpenNoteIsNotAChangeFromOutside() async throws {
        let (d, m, s) = try await open()
        await m.rename(s.id, "Biology")
        await m.goHome()
        #expect(await m.close(s.id))
        await m.rename(s.id, "Biology 1")
        #expect(await m.open(s.id) != nil)
        await m.refresh()
        #expect(try notes(d) == ["Biology 1": "mine"])
    }
    @Test func stoppedMeansNothingMoreIsWritten() async throws {
        let (d, m, s) = try await open()
        s.setDrawing(["last words"], on: s.current)
        #expect(await m.stop())
        #expect(try ink(d, s.id) == "last words" && m.sessions.isEmpty)
        let files = d.files["library.json"]
        m.changeLibrary { $0.setFavorite(s.id, true) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(d.files["library.json"] == files)
        let failing = try await open()
        failing.0.failWrites = true
        failing.2.setDrawing(["unsaved"], on: failing.2.current)
        #expect(await !failing.1.stop())
        #expect(failing.1.isReady && failing.1.sessions.count == 1)
    }
}

@Suite struct PDFShelfTests {
    private func entry(_ title: String, _ i: Double, folder: FolderID? = nil, in l: inout Library) -> DocumentID {
        let m = Manifest(title: title, date: t0 + i)
        l.update(m); l.move(m.id, to: folder)
        return m.id
    }
    @Test func oddTitles() {
        for (title, name) in [("Biology", "Biology"), ("a/b\\c:d", "a b c d"), ("", "Untitled"), ("   ", "Untitled"), ("..", "Untitled"), (".hidden", "hidden"), ("../../etc/passwd", "etc passwd"),
                              ("What?* \"yes\" <no>|", "What yes no"), ("line\nbreak\ttab", "line break tab"), ("end. ", "end"), ("nul\u{0}l", "nul l"), ("数学 📐", "数学 📐"), ("Cafe\u{301}", "Caf\u{e9}"), ("100%", "100")] {
            #expect(PDFShelf.name(title) == name, "\(title)")
        }
        let long = PDFShelf.name(String(repeating: "👩‍👩‍👧", count: 300))
        #expect(long.utf8.count <= 180 && long.allSatisfy { $0 == "👩‍👩‍👧" })
    }
    @Test func namesAreUniqueAndStay() {
        var l = Library()
        let school = Folder(name: "School", color: RGBA(hex: 1)), bio = Folder(name: "Bio/Chem", color: RGBA(hex: 1), parent: school.id), odd = Folder(name: "note.pdf", color: RGBA(hex: 1))
        for f in [school, bio, odd] { l.add(f) }
        let a = entry("Note", 0, in: &l), b = entry("NOTE", 1, in: &l), c = entry("Note", 2, folder: bio.id, in: &l), d = entry("Note: 1", 3, folder: bio.id, in: &l), e = entry("Note? 1", 4, folder: bio.id, in: &l)
        let p = PDFShelf.places(l)
        #expect(p == [a: "PDFs/Note 2.pdf", b: "PDFs/NOTE 3.pdf", c: "PDFs/School/Bio Chem/Note.pdf", d: "PDFs/School/Bio Chem/Note 1.pdf", e: "PDFs/School/Bio Chem/Note 1 2.pdf"])
        l.trash(a, date: t0)
        #expect(PDFShelf.places(l, now: p)[b] == p[b])
        #expect(PDFShelf.places(l, taken: ["PDFs/NOTE 2.PDF"])[b] == "PDFs/NOTE 3.pdf")
    }
    @Test func followsRenamingTrashAndPuttingBack() throws {
        let d = MemoryDisk(), s = PDFShelf(disk: d)
        var l = Library()
        let f = Folder(name: "School", color: RGBA(hex: 1))
        l.add(f)
        let a = entry("A", 0, folder: f.id, in: &l), b = entry("B", 1, in: &l)
        func pdfs() -> [String: String] { d.files.filter { $0.key.hasPrefix("PDFs/") }.mapValues { String(decoding: $0, as: UTF8.self) } }
        #expect(try s.tidy(l) == [b, a])
        for (id, t) in [(a, "pdf a"), (b, "pdf b")] { try s.put(Data(t.utf8), for: id, modified: l.entries[id]!.modified, in: l) }
        #expect(pdfs() == ["PDFs/School/A.pdf": "pdf a", "PDFs/B.pdf": "pdf b"])
        #expect(try s.tidy(l) == [])
        // Swapped names, and a file of someone else's that is in the way.
        d.files["PDFs/C.pdf"] = Data("not ours".utf8)
        var ma = Manifest(title: "B", date: t0), mb = Manifest(title: "C", date: t0 + 1)
        ma.id = a; mb.id = b
        l.update(ma); l.update(mb); l.move(a, to: nil)
        #expect(try s.tidy(l) == [])
        #expect(pdfs() == ["PDFs/B.pdf": "pdf a", "PDFs/C 2.pdf": "pdf b", "PDFs/C.pdf": "not ours"])
        l.trash(a, date: t0)
        #expect(try s.tidy(l) == [])
        #expect(pdfs() == ["PDFs/C 2.pdf": "pdf b", "PDFs/C.pdf": "not ours"])
        l.putBack(a)
        #expect(try s.tidy(l) == [a])
    }
    /// A PDF that someone wrote on in another app is never replaced or removed.
    @Test func aPDFWithSomeonesWritingStays() throws {
        let d = MemoryDisk(), s = PDFShelf(disk: d)
        var l = Library()
        let a = entry("A", 0, in: &l)
        try s.put(Data("one".utf8), for: a, modified: t0, in: l)
        d.files["PDFs/A.pdf"] = Data("one, marked".utf8)
        try s.put(Data("two".utf8), for: a, modified: t0 + 1, in: l)
        #expect(d.files["PDFs/A.pdf"] == Data("one, marked".utf8) && d.files["PDFs/A 2.pdf"] == Data("two".utf8))
        l.trash(a, date: t0)
        _ = try s.tidy(l)
        #expect(d.files["PDFs/A.pdf"] != nil && d.files["PDFs/A 2.pdf"] == nil)
    }
    @Test func aCutLeavesNoLostFiles() throws {
        for cut in 0..<8 {
            let d = MemoryDisk(), s = PDFShelf(disk: d)
            var l = Library()
            let a = entry("A", 0, in: &l)
            d.cutAfter = cut
            try? s.put(Data("one".utf8), for: a, modified: t0, in: l)
            d.cutAfter = nil
            if try s.tidy(l) == [a] { try s.put(Data("one".utf8), for: a, modified: l.entries[a]!.modified, in: l) }
            #expect(try s.tidy(l) == [])
        }
    }
}

#if canImport(Darwin)
/// The real thing: a folder on disk.
@Suite struct SharedDiskTests {
    private func folder() throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("shared-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    @Test func aFolderThatIsGoneIsNeverMadeAgain() throws {
        let u = try folder(), d = SharedDisk(root: u)
        #expect(throws: DiskError.self) { try d.write(Data("x".utf8), to: "library.json") }
        try FolderMark().write(to: FolderDisk(root: u))
        let id = try write("A", "one", on: d)
        try saveList(d)
        #expect(try notes(d) == ["A": "one"])
        // Moved away, as the person can do in Files.
        let new = u.deletingLastPathComponent().appendingPathComponent("moved-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: u, to: new)
        for body in [{ _ = try d.read("library.json") }, { _ = try d.list("Documents") }, { try d.write(Data(), to: "library.json") }] as [() throws -> Void] {
            do { try body(); Issue.record("should fail") } catch DiskError.missing { Issue.record("gone is not the same as missing") } catch {}
        }
        #expect(throws: StoreError.self) { try LibraryStore(disk: d).open() }
        #expect(!FileManager.default.fileExists(atPath: u.path))
        d.root = new
        #expect(try ink(d, id) == "one")
        // An empty folder in its place is not ours either.
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        d.root = u
        #expect(throws: DiskError.self) { try d.write(Data(), to: "library.json") }
        d.root = nil
        #expect(throws: DiskError.self) { try d.list("") }
        try? FileManager.default.removeItem(at: u); try? FileManager.default.removeItem(at: new)
    }
    @Test func aFileStillInICloudIsNotMissing() throws {
        let u = try folder(), d = SharedDisk(root: u)
        defer { try? FileManager.default.removeItem(at: u) }
        try FolderMark().write(to: FolderDisk(root: u))
        try Data().write(to: u.appendingPathComponent(".library.json.icloud"))
        #expect(try d.list("") == ["library.json", FolderMark.path])
        do { _ = try d.read("library.json"); Issue.record("should fail") } catch DiskError.unreadable {} 
        do { _ = try d.read("library.previous.json"); Issue.record("should fail") } catch DiskError.missing {}
    }
    @Test func theFormatIsAsDescribed() throws {
        let u = try folder(), d = SharedDisk(root: u)
        defer { try? FileManager.default.removeItem(at: u) }
        try FolderMark().write(to: FolderDisk(root: u))
        try FormatText.write(to: d)
        let id = try write("A", "one", on: d), data = try d.read("Documents/\(id)/manifest.json")
        #expect(data.prefix(5) == Data("SEAL1".utf8) && data[5..<37] == SHA256.hash(data.dropFirst(37)))
        let m = try #require(try JSONSerialization.jsonObject(with: data.dropFirst(37)) as? [String: Any]), p = try #require((m["pages"] as? [[String: Any]])?.first)
        let ink = try d.read("Documents/\(id)/pages/\(p["id"]!)/\(p["ink"]!).ink")
        #expect(ink.dropFirst(37) == Data("one".utf8) && FormatText.text.contains("37 bytes"))
    }
}
#endif
