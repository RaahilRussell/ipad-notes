import Foundation
import Testing
@testable import NotesCore

// Generated tests for PLAN-library.md: patterns P1, P2, P5 and P6, and its cases that need no screen (numbers in the names).
// What should happen comes from the plan, through the simple model below. If one of these fails, the app is wrong.

private typealias Ink = [String]
@MainActor private let codec = InkCodec<Ink>(decode: { d in
    let s = String(decoding: d, as: UTF8.self)
    return s.hasPrefix("ink:") ? s.dropFirst(4).components(separatedBy: "|") : nil
}, encode: { Data(("ink:" + $0.joined(separator: "|")).utf8) })
@MainActor private func launch(_ d: any Disk, index: Double = 1000) async -> NotesModel<Ink> {
    let m = NotesModel(disk: d, codec: codec, pdfText: { _, p in "zephyrfour page\(p)" })
    m.indexDelay = index
    await m.start()
    return m
}
@MainActor private func until(_ what: () -> Bool) async -> Bool {
    for _ in 0..<1000 { if what() { return true }; try? await Task.sleep(for: .milliseconds(10)) }
    return false
}
private func text(_ s: String) -> Item { .text(TextBox(frame: Rect(x: 40, y: 40, width: 200, height: 40), text: s)) }

/// What a person would see in one document, read straight from the disk.
private struct Seen: Equatable {
    struct Sheet: Equatable { var ink: Ink, items: [Item], paper: Paper }
    var title: String, pages: [Sheet], trash: [Sheet], marks: [String?], whole = true
}
@MainActor private func read(_ d: any Disk, _ id: DocumentID) -> Seen? {
    let s = DocumentStore(disk: d, id: id)
    guard let o = try? s.open() else { return nil }
    var whole = o.source == .current
    func sheet(_ r: PageRef) -> Seen.Sheet {
        guard case .ready(let c) = s.load(r) else { whole = false; return .init(ink: ["damaged"], items: [], paper: Paper()) }
        return .init(ink: c.ink.flatMap(codec.decode) ?? [], items: c.page.items, paper: c.page.paper)
    }
    let pages = o.manifest.pages.map(sheet), trash = o.manifest.trashed.map { sheet($0.page) }
    return Seen(title: o.manifest.title, pages: pages, trash: trash, marks: o.manifest.pages.map(\.bookmark), whole: whole)
}

// MARK: - P1, P2, P5, P6: any sequence

private enum Do: String, CaseIterable, Sendable {
    case quick, notebook, folder, rename, star, unstar, move, moveFolder, renameFolder, trash, putBack, deleteForever, removeFolder
    case open, write, type, eraseAll, addPage, trashPage, putPageBack, close, home, relaunch, backUp, restore
}
private struct Act: Sendable, CustomStringConvertible {
    var kind: Do, a: Int, b: Int
    var description: String { "\(kind.rawValue)(\(a),\(b))" }
    static func random(_ r: inout SeededRandom) -> Act {
        let often: [Do] = [.quick, .notebook, .notebook, .folder, .folder, .write, .write, .type, .open, .open, .move, .moveFolder, .trash, .putBack]
        return Act(kind: (Do.allCases + often).randomElement(using: &r)!, a: Int.random(in: 0..<1000, using: &r), b: Int.random(in: 0..<1000, using: &r))
    }
}
private let names = ["a", "A", "a", "Week 2", "é", "👩‍👩‍👧", "a/b\\c:d", "..", ".hidden", "مرحبا", "\"quotes\" & <b>", String(repeating: "a", count: 300)]

private struct Note: Equatable {
    var seen: Seen, starred = false, folder: FolderID?, inTrash = false, isQuick = false, isNamed = false, isUsed = false, edited: Int, made: Int
    var isBlank: Bool { seen.pages.count == 1 && seen.trash.isEmpty && seen.pages[0].ink.isEmpty && seen.pages[0].items.isEmpty }
}
private struct Shelf0: Equatable { var name: String, parent: FolderID? }

/// Drives the real app and the model side by side.
@MainActor private final class Both {
    let disk = MemoryDisk(), box = MemoryDisk()
    var app: NotesModel<Ink>
    var notes: [DocumentID: Note] = [:], folders: [FolderID: Shelf0] = [:], order: [DocumentID] = [], folderOrder: [FolderID] = []
    var saved: [DocumentID: Note] = [:], hasBackup = false, clock = 0, stroke = 0

    init() async { app = await launch(disk) }

    func inside(_ f: FolderID) -> Set<FolderID> {
        var out: Set<FolderID> = [f]
        while true {
            let more = folders.filter { k, v in !out.contains(k) && v.parent.map(out.contains) == true }.keys
            if more.isEmpty { return out }
            out.formUnion(more)
        }
    }
    /// A quick note that holds nothing and was never named goes when it is left.
    private func left(_ id: DocumentID) { if let n = notes[id], n.isQuick, !n.isNamed, n.isBlank { notes[id] = nil; order.removeAll { $0 == id } } }

    func act(_ x: Act) async -> String? {
        clock += 1
        let live = order.filter { notes[$0]?.inTrash == false }, gone = order.filter { notes[$0]?.inTrash == true }
        func one<T>(_ l: [T]) -> T? { l.isEmpty ? nil : l[x.a % l.count] }
        let place: FolderID? = folderOrder.isEmpty || x.b % 4 == 0 ? nil : folderOrder[x.b % folderOrder.count]
        let blank = Seen.Sheet(ink: [], items: [], paper: Paper())
        switch x.kind {
        case .quick, .notebook:
            let name = names[x.b % names.count]
            guard let s = await app.create(title: name, folder: x.kind == .quick ? nil : place, quick: x.kind == .quick) else { return "could not make a note" }
            notes[s.id] = Note(seen: Seen(title: name, pages: [blank], trash: [], marks: [nil]), folder: x.kind == .quick ? nil : place, isQuick: x.kind == .quick, edited: clock, made: clock)
            order.append(s.id)
        case .folder:
            let f = Folder(name: names[x.a % names.count], color: RGBA(hex: 1), parent: place)
            app.changeLibrary { $0.add(f) }
            folders[f.id] = Shelf0(name: f.name, parent: place); folderOrder.append(f.id)
        case .renameFolder:
            guard let f = one(folderOrder) else { return nil }
            let n = names[x.b % names.count]
            app.changeLibrary { $0.renameFolder(f, n) }
            folders[f]!.name = n
        case .moveFolder:
            guard let f = one(folderOrder) else { return nil }
            app.changeLibrary { $0.moveFolder(f, into: place) }
            if place.map({ !inside(f).contains($0) }) ?? true { folders[f]!.parent = place }
        case .removeFolder:
            guard let f = one(folderOrder) else { return nil }
            let all = inside(f)
            app.changeLibrary { $0.removeFolder(f, date: Date()) }
            // The plan allows the trash or the parent folder. The app uses the trash.
            for id in live where notes[id]!.folder.map(all.contains) == true { notes[id]!.inTrash = true }
            for g in all { folders[g] = nil }
            folderOrder.removeAll(where: all.contains)
        case .rename:
            guard let id = one(live) else { return nil }
            let n = names[x.b % names.count]
            await app.rename(id, n)
            notes[id]!.edited = clock      // choosing a name counts as an edit, even the same one
            notes[id]!.seen.title = n; notes[id]!.isNamed = true
        case .star, .unstar:
            guard let id = one(live) else { return nil }
            app.changeLibrary { $0.setFavorite(id, x.kind == .star) }
            notes[id]!.starred = x.kind == .star
        case .move:
            guard let id = one(live) else { return nil }
            app.changeLibrary { $0.move(id, to: place) }
            notes[id]!.folder = place
        case .trash:
            guard let id = one(live) else { return nil }
            await app.trash(id)
            notes[id]!.inTrash = true; left(id)
            if app.sessions[id] != nil { return "a trashed note is still open in a tab" }
        case .putBack:
            guard let id = one(gone) else { return nil }
            app.changeLibrary { $0.putBack(id) }
            notes[id]!.inTrash = false
            // Back to its folder, or to the top level if that is gone.
            if let f = notes[id]!.folder, folders[f] == nil { notes[id]!.folder = nil }
        case .deleteForever:
            guard let id = one(gone) else { return nil }
            await app.deleteForever(id)
            notes[id] = nil; order.removeAll { $0 == id }
        case .open:
            guard let id = one(live) else { return nil }
            guard await app.open(id) != nil else { return "a note does not open: \(app.notice ?? "")" }
        case .write, .type, .eraseAll, .addPage, .trashPage, .putPageBack:
            guard let s = app.session, let n = notes[s.id], let i = s.editor.order.firstIndex(of: s.current) else { return nil }
            let p = s.current
            var d = n.seen
            stroke += 1
            switch x.kind {
            case .write: d.pages[i].ink.append("s\(stroke)"); s.setDrawing(d.pages[i].ink, on: p)
            case .type: let t = text("w\(stroke)w"); d.pages[i].items.append(t); s.change { $0.edit(p) { $0.items.append(t) } }
            case .eraseAll: d.pages[i].ink = []; d.pages[i].items = []; s.setDrawing(nil, on: p) { $0.items = [] }
            case .addPage: d.pages.insert(blank, at: i + 1); d.marks.insert(nil, at: i + 1); let new = Page(); s.change { $0.insert([new], at: i + 1) }; if x.b % 2 == 0 { await s.show(new.id) }
            case .trashPage:
                if d.pages.count > 1 { d.trash.append(d.pages.remove(at: i)); d.marks.remove(at: i) }
                s.change { $0.trash(p, date: Date()) }
                await s.show(s.current)
            default:
                guard let t = s.editor.trashed.last, let back = d.trash.last else { return nil }
                s.change { $0.putBack(t) }
                guard let k = s.editor.order.firstIndex(of: t) else { return "a page put back is not there" }
                d.trash.removeLast(); d.pages.insert(back, at: k); d.marks.insert(nil, at: k)
            }
            if d != n.seen { notes[s.id]!.seen = d; notes[s.id]!.isUsed = true; notes[s.id]!.edited = clock }
        case .close:
            guard let id = app.tabs.isEmpty ? nil : app.tabs[x.a % app.tabs.count] else { return nil }
            guard await app.close(id) else { return "a tab does not close" }
            left(id)
            notes[id]?.isQuick = false      // an old note that is emptied later is not a one-tap blank
        case .home:
            let id = app.current
            await app.goHome()
            if let id { left(id) }
        case .relaunch:
            await app.saveAll()
            app = await launch(disk)
            // The owner decided: a one-tap note that was never changed goes at the next start. A star says that it is wanted.
            for (id, n) in notes where n.isQuick && !n.isNamed && !n.isUsed && !n.starred && !n.inTrash { notes[id] = nil; order.removeAll { $0 == id } }
            for id in notes.keys { notes[id]!.isQuick = false }
        case .backUp:
            await app.backUp(to: box)
            guard app.backupState == .idle else { return "the backup failed: \(app.backupState)" }
            saved = notes; hasBackup = true
        case .restore:
            guard hasBackup, let snap = await app.readBackups(in: box).last else { return hasBackup ? "the backup is gone" : nil }
            let before = app.library
            await app.restore(snap, from: box)
            for (id, n) in saved where notes[id] == nil {
                guard let e = app.library.entries[id] else { return "a deleted note did not come back" }
                notes[id] = n; notes[id]!.isQuick = false      // brought back on purpose
                // It may come back to its folder or to the top level, but it must be somewhere.
                if n.folder != nil, e.folder != n.folder, e.folder != nil { return "a note came back to another folder" }
                notes[id]!.folder = e.folder
                order.append(id)
            }
            for f in before.folders where app.library.folder(f.id) != f { return "restoring changed a folder" }
            for f in app.library.folders where folders[f.id] == nil { folders[f.id] = Shelf0(name: f.name, parent: f.parent); folderOrder.append(f.id) }
        }
        await app.saveAll()
        return check()
    }

    /// P1 and P2: everything is in one place, and every view agrees.
    func check() -> String? {
        let l = app.library
        func ids(_ s: Shelf) -> [DocumentID] { l.documents(on: s).map(\.id) }
        let live = notes.filter { !$0.value.inTrash }
        if Set(ids(.all)) != Set(live.keys) { return "All shows \(ids(.all).count) notes, should be \(live.count)" }
        if ids(.all).count != live.count { return "a note is shown twice" }
        if Set(ids(.trash)) != Set(notes.filter(\.value.inTrash).keys) { return "the trash shows \(ids(.trash).count), should be \(notes.count - live.count)" }
        if Set(ids(.favorites)) != Set(live.filter(\.value.starred).keys) { return "Favorites is wrong" }
        if Set(ids(.unfiled)) != Set(live.filter { $0.value.folder == nil }.keys) { return "the top level is wrong" }
        if Set(l.folders.map(\.id)) != Set(folders.keys) { return "\(l.folders.count) folders, should be \(folders.count)" }
        var reached: Set<FolderID> = [], next: [FolderID?] = [nil]
        while let f = next.popLast() { for g in l.folders(in: f) where reached.insert(g.id).inserted { next.append(g.id) } }
        if reached != Set(folders.keys) { return "a folder cannot be reached from the top" }
        for (f, v) in folders {
            if l.folder(f)?.name != v.name || l.folder(f)?.parent != v.parent { return "a folder has the wrong name or place" }
            if Set(ids(.folder(f))) != Set(live.filter { $0.value.folder == f }.keys) { return "a folder holds the wrong notes" }
        }
        for (id, n) in notes where l.entries[id]?.title != n.seen.title { return "the name shown is \(l.entries[id]?.title ?? "none"), should be \(n.seen.title.prefix(20))" }
        for s in SortOrder.allCases where Set(l.documents(on: .all, by: s).map(\.id)) != Set(live.keys) { return "sorting by \(s) changes what is there" }
        let edited = l.documents(on: .all, by: .edited).map { notes[$0.id]!.edited }
        if edited != edited.sorted(by: >) { return "last edited is out of order" }
        let made = l.documents(on: .all, by: .created).map { notes[$0.id]!.made }
        if made != made.sorted(by: >) { return "created is out of order" }
        return nil
    }
    /// P5: quit, open again, and compare everything.
    func finish() async -> String? {
        await app.saveAll()
        for id in app.tabs { left(id); _ = await app.close(id) }
        await app.saveAll()
        app = await launch(disk)
        if let w = check() { return "after opening the app again: " + w }
        for (id, n) in notes {
            guard let s = read(disk, id) else { return "a note cannot be read" }
            if s != n.seen { return "a note came back different" }
        }
        let there = Set((try? disk.list("Documents")) ?? []), should = Set(notes.keys.map(\.description))
        return there == should ? nil : "files of \(there.subtracting(should).count) deleted notes are left"
    }
}

@MainActor @Suite struct LibraryPatterns {
    @Test func anySequenceInTheLibrary() async {
        await forEverySeed("P1, P2, P5, P6 library", count: 250, make: { r in (0..<Int.random(in: 1...70, using: &r)).map { _ in Act.random(&r) } }) { acts in
            let b = await Both()
            for a in acts { if let why = await b.act(a) { return "\(a): \(why)" } }
            return await b.finish()
        }
    }

    // MARK: P5 and case 42: killed at any moment

    /// Numbered actions, and a copy of the disk after every single write. Opening any of those copies must show the state after
    /// some action, never go backwards, and hold every action finished 1.5 s before.
    @Test(arguments: 0..<6) func killedAtAnyMoment(seed: Int) async throws {
        let d = JournalDisk(), app = await launch(d)
        var rng = SeededRandom(seed: UInt64(4200 + seed))
        let old = try #require(await app.create(title: "old", pages: [Page(), Page()]))
        old.setDrawing(["precious"], on: old.current); #expect(await app.close(old.id))
        let s = try #require(await app.create(title: "0"))
        _ = await s.save()
        func state(_ e: DocumentEditor) -> Seen {
            func sheet(_ p: PageID) -> Seen.Sheet { .init(ink: s.drawing(p) ?? [], items: e.page(p)?.items ?? [], paper: e.page(p)?.paper ?? Paper()) }
            return Seen(title: e.title, pages: e.order.map(sheet), trash: e.trashed.map(sheet), marks: e.order.map(e.bookmark))
        }
        d.start()
        let clock = ContinuousClock(), begin = clock.now
        var states = [state(s.editor)], times = [clock.now]
        for i in 1...40 {
            let p = s.editor.order.randomElement(using: &rng)!
            // Pages far from the one shown may be let go, so show it first, as a person would.
            await s.show(p)
            switch Int.random(in: 0..<9, using: &rng) {
            case 0, 1, 2: s.setDrawing((s.drawing(p) ?? []) + ["\(i)"], on: p)
            case 3: s.change { $0.edit(p) { $0.items.append(text("\(i)")) } }
            case 4: s.change { $0.insert([Page()], at: 1) }
            case 5: s.change { $0.move(p, to: 0) }
            case 6: s.change { $0.trash(p, date: Date()) }
            case 7: s.change { $0.rename("\(i)") }
            default: s.undo()
            }
            states.append(state(s.editor)); times.append(clock.now)
            try? await Task.sleep(for: .milliseconds(Int.random(in: 1...250, using: &rng)))
        }
        #expect(await until { s.saveState == .saved && !s.editor.hasUnsaved })
        let copies = d.copies
        #expect(copies.count > 20)
        var last = 0
        for (i, c) in copies.enumerated() {
            let m = MemoryDisk(c.files)
            // Read as the app does after a kill: the whole library first.
            let l = try LibraryStore(disk: m).open().library
            #expect(l.entries.count == 2, "seed \(seed), write \(i): \(l.entries.count) documents")
            #expect(read(m, old.id)?.pages.first?.ink == ["precious"])
            guard let got = read(m, s.id), let k = states.lastIndex(of: got) else { Issue.record("seed \(seed), write \(i): a state nobody saw: \(String(describing: read(m, s.id)))"); return }
            // Undo makes some states equal, so take the last one it could be.
            #expect(k >= last || states[last] == got, "seed \(seed), write \(i): went back from \(last) to \(k)")
            last = max(last, k)
            let due = times.lastIndex { $0 + .milliseconds(1500) <= c.time && $0 >= begin } ?? 0
            #expect(k >= due || states[due...].contains(got), "seed \(seed), write \(i): action \(due) was finished 1.5 s before and is not there")
        }
        #expect(read(MemoryDisk(copies.last!.files), s.id) == states.last)
    }

    // MARK: Case 43 and the skeptic's cases: damage

    enum Harm: String, CaseIterable, Sendable { case half, empty, garbage, gone }
    /// Every kind of damage to every file, one at a time.
    @Test(arguments: Harm.allCases) func damageToAnyFile(harm: Harm) async throws {
        let whole = MemoryDisk(), first = await launch(whole)
        first.changeLibrary { $0.add(Folder(name: "School", color: RGBA(hex: 1))) }
        var ids: [DocumentID] = []
        for i in 0..<3 {
            let s = try #require(await first.create(title: "note \(i)", pages: [Page(), Page()]))
            s.setDrawing(["old \(i)"], on: s.current); _ = await s.save()
            s.setDrawing(["old \(i)", "new \(i)"], on: s.current); s.change { [p = s.current] in $0.edit(p) { $0.items = [text("typed \(i)")] } }
            #expect(await first.close(s.id)); ids.append(s.id)
        }
        first.changeLibrary { $0.setFavorite(ids[0], true); $0.move(ids[0], to: $0.folders[0].id) }
        await first.saveAll()
        let inUse = try Set(ids.flatMap { let s = DocumentStore(disk: whole, id: $0); return s.files(of: try s.open().manifest) })
        for path in whole.files.keys.sorted() {
            let d = MemoryDisk(whole.files), good = d.files[path]!
            let rot: Data? = switch harm {
            case .half: good.prefix(good.count / 2)
            case .empty: Data()
            case .garbage: good.prefix(good.count / 3) + Data([7, 0, 255, 3, 9]) + good.dropFirst(good.count / 3 + 5)
            case .gone: nil
            }
            d.files[path] = rot
            let app = await launch(d), name = path.replacingOccurrences(of: ids.map(\.description).first { path.contains($0) } ?? "-", with: "ID")
            #expect(app.isReady && app.library.entries.count == 3, "\(harm) \(name): \(app.library.entries.count) notes shown")
            for id in ids {
                let hurt = path.contains(id.description), i = ids.firstIndex(of: id)!
                app.notice = nil
                guard let s = await app.open(id) else { #expect(hurt, "\(harm) \(name): another note does not open"); continue }
                let p = s.current, ink = s.drawing(p) ?? [], state = s.states[p]
                if !hurt { #expect(ink == ["old \(i)", "new \(i)"] && state == .ready, "\(harm) \(name): another note changed") }
                // Never shown as an ordinary note with less in it and nothing said.
                let isSame = ink == ["old \(i)", "new \(i)"] && s.editor.page(p)?.items.isEmpty == false
                #expect(isSame || state != .ready || app.notice != nil, "\(harm) \(name): shown as an ordinary note with \(ink)")
                s.setDrawing(ink + ["after"], on: p)
                await app.rename(id, "renamed \(i)")
                _ = await app.close(id)
                app.changeLibrary { $0.setFavorite(id, true); $0.trash(id, date: Date()); $0.putBack(id) }
            }
            _ = app.search("old"); await app.backUp(to: MemoryDisk()); await app.saveAll()
            // "Damaged files are never overwritten": as it was, or as a copy.
            if let rot, !rot.isEmpty, !path.hasSuffix("search-2.json"), !path.contains("previous"), !path.contains("/pages/") || inUse.contains(path) {
                let isKept = d.files.values.contains(rot)
                #expect(isKept, "\(harm) \(name): the damaged file was written over and no copy is left")
            }
            let again = await launch(d)
            #expect(again.library.documents(on: .all).count == 3, "\(harm) \(name): a note is missing at the end")
        }
    }

    // MARK: Backup

    /// Case 41 and the skeptic's first two: a stop or a fault at every step of a backup and of a restore.
    @Test func aStopAtAnyStepOfABackupOrRestore() async throws {
        let d = MemoryDisk(), app = await launch(d), box = MemoryDisk()
        var ids: [DocumentID] = []
        for i in 0..<4 { let s = try #require(await app.create(title: "n\(i)")); s.setDrawing(["ink \(i)"], on: s.current); _ = await app.close(s.id); ids.append(s.id) }
        await app.backUp(to: box)
        let want = ids.map { read(d, $0) }
        let e = try #require(await app.open(ids[0])); e.setDrawing(["ink 0", "more"], on: e.current); _ = await app.close(ids[0])
        for full in [false, true] { for step in 0..<400 {
            let b = MemoryDisk(box.files); b.cutAfter = step
            let done = (try? BackupEngine(library: d, backup: b).run(now: Date() + 90_000, full: full)) != nil
            b.cutAfter = nil
            let fresh = MemoryDisk(), engine = BackupEngine(library: fresh, backup: b)
            let last = try #require(try engine.list().last)
            let r = try engine.restore(last)
            #expect(r.added.count == 4 && r.damaged.isEmpty, "stopped at step \(step): only \(r.added.count) of 4 come back")
            #expect(ids.dropFirst().map { read(fresh, $0) } == Array(want.dropFirst()))
            if done { break }
        } }
        let snap = try #require(try BackupEngine(library: d, backup: box).list().last)
        for step in 0..<400 {
            // One note is still here, and has newer ink.
            let live = MemoryDisk(d.files.filter { $0.key.contains(ids[0].description) })
            let mine = read(live, ids[0])
            live.cutAfter = step
            let done = (try? BackupEngine(library: live, backup: box).restore(snap)) != nil
            live.cutAfter = nil
            let after = await launch(live)
            #expect(after.isReady && read(live, ids[0]) == mine, "stopped at step \(step): a note already here changed")
            for (id, w) in zip(ids, want).dropFirst() where after.library.entries[id] != nil { #expect(read(live, id) == w, "stopped at step \(step): half a note") }
            _ = try BackupEngine(library: live, backup: box).restore(snap)
            #expect(zip(ids, want).dropFirst().allSatisfy { read(live, $0) == $1 }, "stopped at step \(step): trying again does not finish")
            if done { break }
        }
    }
    @Test func anEmptyLibraryDoesNotWipeTheBackup() async throws {
        let d = MemoryDisk(), app = await launch(d), box = MemoryDisk()
        var ids: [DocumentID] = []
        for i in 0..<3 { let s = try #require(await app.create(title: "n\(i)")); s.setDrawing(["\(i)"], on: s.current); _ = await app.close(s.id); ids.append(s.id) }
        await app.backUp(to: box)
        let want = ids.map { read(d, $0) }
        let new = MemoryDisk(), fresh = await launch(new)
        let n = try #require(await fresh.create(title: "N")); n.setDrawing(["n"], on: n.current)
        await fresh.backUp(to: box)
        for s in await fresh.readBackups(in: box) { await fresh.restore(s, from: box) }
        let came = ids.map { read(new, $0) }
        #expect(came == want, "the notes in the older backup are gone")
        #expect(read(new, n.id)?.pages[0].ink == ["n"])
    }
    @Test func aDamagedNoteDoesNotReplaceItsGoodBackup() async throws {
        let d = MemoryDisk(), app = await launch(d), box = MemoryDisk()
        let s = try #require(await app.create(title: "N")); s.setDrawing(["good"], on: s.current); _ = await app.close(s.id)
        await app.backUp(to: box)
        for k in d.files.keys where k.contains("/pages/") { d.files[k] = Data("rot".utf8) }
        await app.backUp(to: box); await app.backUp(to: box)
        let new = MemoryDisk(), fresh = await launch(new)
        for b in await fresh.readBackups(in: box).reversed() { await fresh.restore(b, from: box) }
        #expect(read(new, s.id)?.pages[0].ink == ["good"], "got \(String(describing: read(new, s.id)))")
    }
    /// A library with one note, backed up day after day, using the app's rule for the weekly full check.
    private func days(_ n: Int, from start: Int = 1, _ e: BackupEngine, _ each: (Int) throws -> Void = { _ in }) throws -> [Snapshot] {
        try (start..<start + n).map { i in
            try each(i)
            return try e.run(now: Date(timeIntervalSince1970: 1_800_000_000 + Double(i) * 86_400), full: i % 7 == 0)
        }
    }
    private func write(_ d: MemoryDisk, _ m: Manifest, _ ink: String, _ page: Page) throws -> Manifest {
        try DocumentStore(disk: d, id: m.id).save(m, changed: [page.id: PageContent(page: page, ink: Data("ink:\(ink)".utf8))], inkChanged: [page.id], now: Date())
    }
    private func fresh(_ page: Page) -> Manifest { var m = Manifest(title: "N", date: Date()); m.pages = [PageRef(id: page.id)]; return m }

    /// The app installed twice: restore into the second, write in both, back both up to the same folder.
    @Test func twoCopiesOfTheAppShareABackupFolder() throws {
        let one = MemoryDisk(), two = MemoryDisk(), box = MemoryDisk(), p = Page(), day = 86_400.0, t = Date(timeIntervalSince1970: 1_800_000_000)
        let a = BackupEngine(library: one, backup: box, writer: "a"), b = BackupEngine(library: two, backup: box, writer: "b")
        var mine = try write(one, fresh(p), "start", p)
        _ = try b.restore(try a.run(now: t))
        var its = try DocumentStore(disk: two, id: mine.id).open().manifest
        for n in 1...40 {
            mine = try write(one, mine, "one \(n)", p)
            its = try write(two, its, "two \(n)", p)
            for (e, ink) in [(a, "one \(n)"), (b, "two \(n)")] {
                let s = try e.run(now: t + Double(n) * day + (ink.hasPrefix("two") ? 60 : 0), full: n % 7 == 0), new = MemoryDisk()
                #expect(s.problems.isEmpty)
                _ = try BackupEngine(library: new, backup: box).restore(s)
                #expect(read(new, mine.id)?.pages[0].ink == [ink])
            }
        }
        // Neither pushes the other's out.
        for w in ["a", "b"] { #expect(try a.list().filter { $0.writer == w }.count >= 7) }
        #expect(try a.list().allSatisfy { try a.check($0).isEmpty })
    }
    /// The first backup by an app that names itself, over older ones that have no name.
    @Test(arguments: [true, false]) func anOlderBackupStillHelps(isLost: Bool) throws {
        let d = MemoryDisk(), box = MemoryDisk(), p = Page(), t = Date(timeIntervalSince1970: 1_800_000_000)
        let m = try write(d, fresh(p), "good", p)
        _ = try BackupEngine(library: d, backup: box).run(now: t)
        for k in d.files.keys where k.contains("/pages/") { d.files[k] = isLost ? nil : Data("rot".utf8) }
        let s = try BackupEngine(library: d, backup: box, writer: "a").run(now: t + 90_000), new = MemoryDisk()
        #expect(!s.problems.isEmpty)
        _ = try BackupEngine(library: new, backup: box).restore(s)
        #expect(read(new, m.id)?.pages[0].ink == ["good"])
    }

    /// An iPad put back to an earlier state gives new pages names that its backups already hold.
    @Test func newWritingAfterGoingBackIsBackedUp() throws {
        let d = MemoryDisk(), box = MemoryDisk(), p = Page(), t = Date(timeIntervalSince1970: 1_800_000_000), e = BackupEngine(library: d, backup: box, writer: "a")
        let m = try write(d, fresh(p), "start", p), before = d.files
        _ = try write(d, m, "old way", p); _ = try e.run(now: t)
        d.files = before
        _ = try write(d, m, "new writing", p)
        let new = MemoryDisk()
        _ = try BackupEngine(library: new, backup: box).restore(try e.run(now: t + 90_000, full: true))
        #expect(read(new, m.id)?.pages[0].ink == ["new writing"])
    }
    /// One copy loses a note that the other has too, with other writing.
    @Test func theLastBackupOfEachCopyStays() throws {
        let one = MemoryDisk(), two = MemoryDisk(), box = MemoryDisk(), p = Page(), day = 86_400.0, t = Date(timeIntervalSince1970: 1_800_000_000)
        let a = BackupEngine(library: one, backup: box, writer: "a"), b = BackupEngine(library: two, backup: box, writer: "b")
        let mine = try write(one, fresh(p), "start", p)
        _ = try b.restore(try a.run(now: t))
        _ = try write(two, try DocumentStore(disk: two, id: mine.id).open().manifest, "only in b", p)
        _ = try b.run(now: t + 60)
        two.files = [:]
        let q = Page()
        _ = try write(two, fresh(q), "other", q)
        for n in 1...45 { for (e, late) in [(a, 0.0), (b, 60)] { _ = try e.run(now: t + Double(n) * day + late) } }
        #expect(try a.list().contains { s in
            let new = MemoryDisk()
            _ = try BackupEngine(library: new, backup: box).restore(s)
            return read(new, mine.id)?.pages[0].ink == ["only in b"]
        })
    }
    /// A PDF has no seal of its own, so only its checksum in older backups shows that it is damaged.
    @Test func aRottenPDFNeverReplacesTheGoodOne() throws {
        let d = MemoryDisk(), box = MemoryDisk(), p = Page(), t = Date(timeIntervalSince1970: 1_800_000_000), r = FileRef(type: "pdf", name: "x")
        var m = fresh(p); m.files = [r]
        let path = DocumentStore(disk: d, id: m.id).filePath(r)
        d.files[path] = Data("good".utf8)
        _ = try write(d, m, "x", p)
        _ = try BackupEngine(library: d, backup: box).run(now: t)
        d.files[path] = Data("rotten".utf8)
        let s = try BackupEngine(library: d, backup: box, writer: "a").run(now: t + 90_000, full: true), new = MemoryDisk()
        #expect(s.problems == [path])
        _ = try BackupEngine(library: new, backup: box).restore(s)
        #expect(new.files[path] == Data("good".utf8))
    }

    @Test(arguments: [true, false]) func rotOrLossNeverPushesTheGoodCopyOut(isLost: Bool) throws {
        let d = MemoryDisk(), box = MemoryDisk(), e = BackupEngine(library: d, backup: box), p = Page()
        let m = try write(d, fresh(p), "good", p)
        _ = try days(2, e)
        for k in d.files.keys where k.contains("/pages/") { d.files[k] = isLost ? nil : Data("rot".utf8) }
        let after = try days(60, from: 3, e)
        #expect(after.contains { !$0.problems.isEmpty }, "the damage was never reported")
        let count = try e.list().count
        #expect(count <= 12, "\(count) backups are kept")
        let new = MemoryDisk()
        _ = try BackupEngine(library: new, backup: box).restore(try #require(try e.list().last))
        #expect(read(new, m.id)?.pages[0].ink == ["good"])
    }
    @Test func deletedNotesDoNotKeepBackupsForever() throws {
        let d = MemoryDisk(), box = MemoryDisk(), e = BackupEngine(library: d, backup: box), store = LibraryStore(disk: d)
        var l = Library(), last: DocumentID?
        _ = try days(60, e) { _ in
            if let last { try store.delete(last); l.forget(last) }
            let p = Page(), m = try write(d, fresh(p), "x", p)
            l.update(m); last = m.id; try store.save(l)
        }
        let count = try e.list().count
        #expect(count <= 12, "\(count) backups are kept")
    }
    @Test func theNewestBackupOfEachDayAndWeekIsKept() throws {
        let d = MemoryDisk(), box = MemoryDisk(), e = BackupEngine(library: d, backup: box), p = Page(), day0 = 1_800_000_000 / 86_400 * 86_400
        _ = try write(d, fresh(p), "x", p)
        for i in 0..<20 { for hour in [1, 12, 23] { _ = try e.run(now: Date(timeIntervalSince1970: Double(day0 + i * 86_400 + hour * 3600))) } }
        let kept = try e.list().map { Int($0.date.timeIntervalSince1970) - day0 }
        let want: [Int] = (13..<20).map { (i: Int) -> Int in i * 86_400 + 82_800 }
        #expect(Array(kept.suffix(7)) == want, "kept \(kept)")
        #expect(kept.allSatisfy { $0 % 86_400 == 82_800 })
    }
    @Test func aFlippedBitInABackupIsNoticed() throws {
        let d = MemoryDisk(), box = MemoryDisk(), p = Page(), m = try write(d, fresh(p), "good", p)
        let s = try BackupEngine(library: d, backup: box).run(now: Date())
        for f in s.files.values {
            let k = try #require(box.files.keys.first { $0.hasSuffix(f.hash) }), good = box.files[k]!
            var bad = good; bad[bad.count - 1] ^= 1; box.files[k] = bad
            let new = MemoryDisk(), r = try BackupEngine(library: new, backup: box).restore(s)
            #expect(r.added.isEmpty && !r.damaged.isEmpty && read(new, m.id) == nil)
            box.files[k] = good
        }
    }
    @Test func aNoteDamagedBeyondReadingCanBeRestored() async throws {
        let d = MemoryDisk(), box = MemoryDisk(), p = Page(), m = try write(d, fresh(p), "good", p), e = BackupEngine(library: d, backup: box)
        let s = try e.run(now: Date())
        for k in d.files.keys { d.files[k] = Data("rot".utf8) }
        #expect(try e.restore(s).added == [m.id])
        #expect(read(d, m.id)?.pages[0].ink == ["good"] && d.files.values.contains(Data("rot".utf8)))
    }
    @Test func inkWrittenAfterARestoreIsInTheNextBackup() throws {
        let d = MemoryDisk(), box = MemoryDisk(), p = Page(), e = BackupEngine(library: d, backup: box), t = Date(timeIntervalSince1970: 1_800_000_000)
        var m = try write(d, fresh(p), "one", p)
        let first = try e.run(now: t)
        m = try write(d, m, "two", p); _ = try e.run(now: t + 86_400)
        try LibraryStore(disk: d).delete(m.id); _ = try e.restore(first)
        _ = try write(d, try DocumentStore(disk: d, id: m.id).open().manifest, "three", p)
        let last = try e.run(now: t + 2 * 86_400), new = MemoryDisk()
        _ = try BackupEngine(library: new, backup: box).restore(last)
        #expect(read(new, m.id)?.pages[0].ink == ["three"])
    }
    /// The skeptic's 12: everything about the library comes back, not only the notes.
    @Test func aWholeLibraryComesBack() async throws {
        let d = MemoryDisk(), app = await launch(d), box = MemoryDisk()
        let a = Folder(name: "A", color: RGBA(hex: 1)), b = Folder(name: "B", color: RGBA(hex: 2), parent: a.id), empty = Folder(name: "Empty", color: RGBA(hex: 3), parent: b.id)
        app.changeLibrary { l in [a, b, empty].forEach { l.add($0) } }
        let file = FileRef(type: "pdf", name: "x")
        let s = try #require(await app.create(title: "deep", folder: b.id, pages: [Page(paper: Paper(style: .music, color: .dark)), Page(background: PDFBackground(file: file.id, page: 1)), Page()], files: [(file, Data("pdf bytes".utf8))]))
        let p = s.editor.order
        await s.show(p[1]); s.setDrawing(["on the pdf"], on: p[1])
        s.change { $0.setBookmark(p[1], "here"); $0.trash(p[2], date: Date()) }
        let t = try #require(await app.create(title: "thrown away")); t.setDrawing(["t"], on: t.current)
        for id in [s.id, t.id] { _ = await app.close(id) }
        await app.trash(t.id); app.changeLibrary { $0.setFavorite(s.id, true) }
        await app.backUp(to: box)
        let new = MemoryDisk(), fresh = await launch(new)
        await fresh.restore(try #require(await fresh.readBackups(in: box).last), from: box)
        await fresh.saveAll()
        let again = await launch(new)
        // Dates move by less than a millionth of a second on the way through a file.
        func plain(_ l: Library) -> [String] {
            l.folders.map { "\($0)" }.sorted() + l.entries.values.map { "\($0.id) \($0.title) \($0.cover) \($0.pages) \($0.folder?.description ?? "") \($0.isFavorite) \($0.trashed.map { Int($0.timeIntervalSince1970 * 1000) } ?? 0)" }.sorted()
        }
        #expect(plain(again.library) == plain(app.library))
        #expect(read(new, s.id) == read(d, s.id) && read(new, t.id) == read(d, t.id))
        #expect(try DocumentStore(disk: new, id: s.id).readFile(file) == Data("pdf bytes".utf8))
    }

    // MARK: Library cases

    @Test func case3And4FoldersMoveWhole() {
        var l = Library(), made: [String: Folder] = [:], parent: FolderID?, notes: [String: Manifest] = [:]
        for n in ["A", "B", "C", "D", "E"] {
            let f = Folder(name: n, color: RGBA(hex: 0), parent: parent); l.add(f); made[n] = f; parent = f.id
            let m = Manifest(title: "in \(n)", date: Date()); l.update(m); l.move(m.id, to: f.id); notes[n] = m
        }
        let before = l
        for to in ["A", "B", "C", "E"] { let did = l.moveFolder(made["A"]!.id, into: made[to]!.id); #expect(!did) }
        l.moveFolder(made["B"]!.id, into: made["A"]!.id)
        #expect(l == before)
        l.moveFolder(made["C"]!.id, into: nil); l.renameFolder(made["C"]!.id, "C2"); l.setFavorite(notes["E"]!.id, true)
        let second = Folder(name: "B", color: RGBA(hex: 0), parent: made["C"]!.id); l.add(second)
        #expect(l.folders(in: nil).map(\.name) == ["A", "C2"])
        #expect(l.folders(in: made["C"]!.id).map(\.name) == ["B", "D"] && l.folders(in: made["D"]!.id).map(\.name) == ["E"])
        #expect(l.folders(in: made["A"]!.id).map(\.id) == [made["B"]!.id])
        for (n, m) in notes { #expect(l.documents(on: .folder(made[n]!.id)).map(\.id) == [m.id]) }
        #expect(l.documents(on: .favorites).map(\.id) == [notes["E"]!.id] && l.documents(on: .folder(second.id)).isEmpty)
    }
    @Test func case9ThreeSorts() async throws {
        let app = await launch(MemoryDisk())
        var ids: [String: DocumentID] = [:]
        for n in ["banana", "Apple", "cherry"] { let s = try #require(await app.create(title: n)); s.setDrawing(["x"], on: s.current); _ = await app.close(s.id); ids[n] = s.id }
        let b = try #require(await app.open(ids["banana"]!)); b.setDrawing(["x", "y"], on: b.current); _ = await app.close(b.id)
        _ = await app.open(ids["cherry"]!); await app.goHome(); _ = await app.close(ids["cherry"]!)
        #expect(app.library.documents(on: .all, by: .name).map(\.title) == ["Apple", "banana", "cherry"])
        #expect(app.library.documents(on: .all, by: .edited).map(\.title) == ["banana", "cherry", "Apple"])
        #expect(app.library.documents(on: .all, by: .created).map(\.title) == ["cherry", "Apple", "banana"])
    }
    @Test func case10HostileNames() async throws {
        let d = MemoryDisk(), app = await launch(d, index: 0.01)
        let typed = ["a/b\\c:d", "..", ".hidden", "con", "👩‍👩‍👧 é e\u{301} ßÅ", "مرحبا", String(repeating: "a", count: 300), "\"quotes\" & <b>", "same", "same"]
        var ids: [DocumentID] = []
        for n in typed { let s = try #require(await app.create(title: "before")); s.setDrawing(["x"], on: s.current); _ = await app.close(s.id); await app.rename(s.id, n); ids.append(s.id) }
        await app.saveAll()
        let again = await launch(d, index: 0.01)
        #expect(ids.map { again.library.entries[$0]?.title } == typed)
        for (id, n) in zip(ids, typed) { #expect(await until { again.search(n).contains { $0.document == id } }, "\(n.prefix(12)) is not found") }
        // Empty names are refused by the two screens that ask for one, so they never get this far.
    }
    /// Cases 11 and 12, and the skeptic's 15.
    @Test func searchFindsWhatIsThereNow() async throws {
        let app = await launch(MemoryDisk(), index: 0.01)
        func hits(_ q: String) -> Set<DocumentID> { Set(app.search(q).map(\.document)) }
        let one = try #require(await app.create(title: "zephyrone")), two = try #require(await app.create(title: "b")), three = try #require(await app.create(title: "c"))
        two.change { [p = two.current] in $0.edit(p) { $0.items = [text("zephyrtwo")] } }
        three.change { [p = three.current] in $0.edit(p) { $0.items = [.math(MathLine(frame: Rect(x: 0, y: 0, width: 9, height: 9), source: "zephyrthree = 5"))] } }
        let f = FileRef(type: "pdf", name: "x")
        let four = try #require(await app.create(title: "d", pages: (0..<9).map { Page(background: PDFBackground(file: f.id, page: $0)) }, files: [(f, Data("p".utf8))]))
        let none = try #require(await app.create(title: "e"))
        none.setDrawing(["x"], on: none.current)
        await app.saveAll()
        #expect(await until { hits("zephyr") == [one.id, two.id, three.id, four.id] })
        #expect(hits("ZEPHYR").count == 4 && hits("zephyrone") == [one.id] && hits("zephyrtwo") == [two.id] && hits("zephyrthree") == [three.id] && hits("zephyrfour") == [four.id])
        #expect(hits("zephyrnine").isEmpty && hits("").isEmpty)
        #expect(app.search("page7").map(\.page) == [four.editor.order[7]])

        let q = two.current
        two.change { $0.insert([Page()], at: 1) }
        two.change { $0.edit(q) { $0.items = [text("quokka")] } }; _ = await two.save()
        #expect(await until { hits("quokka") == [two.id] && hits("zephyrtwo").isEmpty })
        two.change { $0.edit(q) { $0.items = [text("wombat")] } }; _ = await two.save()
        #expect(await until { hits("wombat") == [two.id] && hits("quokka").isEmpty })
        two.undo(); _ = await two.save()
        #expect(await until { hits("quokka") == [two.id] && hits("wombat").isEmpty })
        two.change { $0.trash(q, date: Date()) }; _ = await two.save()
        #expect(await until { hits("quokka").isEmpty })
        two.change { $0.putBack(q) }; _ = await two.save()
        #expect(await until { hits("quokka") == [two.id] })
        app.changeLibrary { l in let a = Folder(name: "a", color: RGBA(hex: 0)), b = Folder(name: "b", color: RGBA(hex: 0), parent: a.id); l.add(a); l.add(b); l.move(two.id, to: b.id) }
        #expect(hits("quokka") == [two.id])
        await app.trash(two.id); #expect(hits("quokka").isEmpty)
        app.changeLibrary { $0.putBack(two.id) }; #expect(hits("quokka") == [two.id])

        for (s, t) in [(one, "100% sure"), (three, "100 cats"), (none, "a*b \"c\"")] { s.change { [p = s.current] in $0.edit(p) { $0.items = [text(t)] } } }
        await app.saveAll()
        #expect(await until { hits("100").count == 2 && hits("*") == [none.id] })
        #expect(hits("100%") == [one.id] && hits("\"") == [none.id] && hits(".").isEmpty && hits("\\").isEmpty)
    }
    /// Case 14: eight tabs, written in turn with no pause.
    @Test func case14EightTabs() async throws {
        let d = MemoryDisk(), app = await launch(d)
        var ids: [DocumentID] = []
        for i in 0..<8 { ids.append(try #require(await app.create(title: "\(i)")).id) }
        for round in 1...5 { for id in ids { let s = try #require(await app.open(id)); s.setDrawing((s.drawing(s.current) ?? []) + ["\(id) \(round)"], on: s.current) } }
        for id in ids.enumerated().filter({ $0.offset % 2 == 1 }).map(\.element) { #expect(await app.close(id)) }
        await app.saveAll()
        for id in ids { #expect(read(d, id)?.pages[0].ink == (1...5).map { "\(id) \($0)" }) }
    }
    /// The skeptic's 14: a page in the trash outlives the 100 steps.
    @Test func aTrashedPageOutlivesUndo() async throws {
        let d = MemoryDisk(), app = await launch(d)
        let s = try #require(await app.create(title: "x", pages: [Page(), Page()])), p = s.editor.order
        await s.show(p[1]); s.setDrawing(["two"], on: p[1]); s.change { $0.trash(p[1], date: Date()) }
        await s.show(p[0])
        for i in 1...101 { s.setDrawing((1...i).map(String.init), on: p[0]) }
        _ = await app.close(s.id); await app.saveAll()
        let again = await launch(d), t = try #require(await again.open(s.id))
        t.change { $0.putBack(p[1]) }; _ = await again.close(s.id)
        #expect(read(d, s.id)?.pages.map(\.ink) == [(1...101).map(String.init), ["two"]])
    }
    /// Case 45, smaller: 200 documents and one of 300 pages.
    @Test func case45ManyNotes() async throws {
        let d = MemoryDisk(), app = await launch(d, index: 0.01)
        for i in 0..<200 { let s = try #require(await app.create(title: "note \(i)")); s.change { [p = s.current] in $0.edit(p) { $0.items = [text("word\(i)x")] } }; _ = await app.close(s.id) }
        let big = try #require(await app.create(title: "big", pages: (0..<300).map { _ in Page() })), last = big.editor.order.last!
        let order = app.library.documents(on: .all, by: .edited).map(\.id).filter { $0 != big.id }
        await big.show(last); big.setDrawing(["the end"], on: last)
        await app.saveAll()
        let again = await launch(d, index: 0.01)
        #expect(again.library.entries.count == 201 && read(d, big.id)?.pages.last?.ink == ["the end"])
        #expect(again.library.documents(on: .all, by: .edited).map(\.id).filter { $0 != big.id } == order)
        #expect(await until { again.search("word137x").count == 1 })
        #expect(again.library.entries[again.search("word137x")[0].document]?.title == "note 137")
    }
}

/// Keeps a copy of everything after each write, as if the app were killed right then.
private final class JournalDisk: Disk, @unchecked Sendable {
    private let inner = MemoryDisk(), lock = NSLock()
    private var kept: [(files: [String: Data], time: ContinuousClock.Instant)] = [], isOn = false
    var copies: [(files: [String: Data], time: ContinuousClock.Instant)] { lock.withLock { kept } }
    func start() { lock.withLock { isOn = true } }
    private func note() { lock.withLock { if isOn { kept.append((inner.files, .now)) } } }
    func read(_ path: String) throws -> Data { try inner.read(path) }
    func write(_ data: Data, to path: String) throws {
        // Killed half way through writing.
        if lock.withLock({ isOn }) { try inner.write(data.prefix(data.count / 2), to: path); note() }
        try inner.write(data, to: path); note()
    }
    func replace(_ path: String, with temporary: String) throws { try inner.replace(path, with: temporary); note() }
    func list(_ folder: String) throws -> [String] { try inner.list(folder) }
    func remove(_ path: String) throws { try inner.remove(path); note() }
    func move(_ folder: String, to new: String) throws { try inner.move(folder, to: new); note() }
}
