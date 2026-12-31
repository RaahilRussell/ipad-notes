import Foundation
import Testing
@testable import NotesCore

private let day = 86_400.0, t0 = Date(timeIntervalSince1970: 1_800_000_000)
@discardableResult
private func make(_ title: String, on disk: any Disk, text: String = "hello", at date: Date = t0) throws -> Manifest {
    var m = Manifest(title: title, date: date), p = Page()
    p.items = [.text(TextBox(frame: Rect(x: 0, y: 0, width: 9, height: 9), text: text))]
    m.pages = [PageRef(id: p.id)]
    return try DocumentStore(disk: disk, id: m.id).save(m, changed: [p.id: PageContent(page: p, ink: Data(title.utf8))], inkChanged: [p.id], now: date)
}

@Suite struct LibraryTests {
    @Test func foldersTrashAndPuttingBack() throws {
        var l = Library()
        let m = Manifest(title: "Note", date: t0), school = Folder(name: "School", color: RGBA(hex: 1))
        l.add(school)
        let bio = Folder(name: "Biology", color: RGBA(hex: 2), parent: school.id)
        l.add(bio)
        l.update(m)
        l.move(m.id, to: bio.id)
        l.setFavorite(m.id, true)
        #expect(l.documents(on: .folder(bio.id)).count == 1 && l.documents(on: .unfiled).isEmpty)
        #expect(!l.moveFolder(school.id, into: bio.id) && !l.moveFolder(school.id, into: school.id))
        l.removeFolder(school.id, date: t0)
        #expect(l.folders.isEmpty && l.documents(on: .all).isEmpty && l.documents(on: .favorites).isEmpty && l.documents(on: .trash).count == 1)
        l.update(m)
        #expect(l.documents(on: .trash).count == 1)
        l.putBack(m.id)
        #expect(l.documents(on: .unfiled).map(\.id) == [m.id] && l.documents(on: .favorites).count == 1)
    }

    @Test func aLostLibraryFileLosesNoDocuments() throws {
        let d = MemoryDisk(), s = LibraryStore(disk: d)
        #expect(try s.open().library.entries.isEmpty)
        let a = try make("A", on: d), b = try make("B", on: d)
        var l = try s.open().library
        l.add(Folder(name: "F", color: RGBA(hex: 0)))
        l.move(a.id, to: l.folders[0].id)
        try s.save(l)
        try s.save(l)
        d.files[LibraryStore.main] = Data("oops".utf8)
        #expect(try s.open().library == l)
        d.files[LibraryStore.spare] = nil
        #expect(Set(try s.open().library.documents(on: .unfiled).map(\.id)) == [a.id, b.id])
        d.unreadable = [LibraryStore.main]
        #expect(throws: StoreError.self) { try s.open() }
        // One document that cannot be read is reported, not hidden.
        d.unreadable = [DocumentStore(disk: d, id: b.id).manifestPath]
        #expect(try s.open().problems.map(\.document) == [b.id])
    }

    @Test func search() throws {
        let d = MemoryDisk()
        var x = SearchIndex()
        func index(_ m: Manifest) {
            for r in x.update(m) { if case .ready(let c) = DocumentStore(disk: d, id: m.id).load(r) { x.add(c.page, ref: r, extra: [.handwriting: "mitosis"], in: m.id) } }
        }
        let a = try make("Biology", on: d, text: "Crème brûlée\nCell Respiration in the mitochondria"), b = try make("Cell plans", on: d, text: "nothing", at: t0 + 5)
        index(a); index(b)
        #expect(x.update(a).isEmpty)
        #expect(x.search("cell").map(\.document) == [b.id, a.id])
        #expect(x.search("cell")[0].page == nil && x.search("CELL")[1].snippet.hasPrefix("Cell Respiration"))
        #expect(x.search("creme BRULEE").count == 1)
        #expect(x.search("mitosis respiration").map(\.document) == [a.id])
        #expect(x.search("respiration nothing").isEmpty && x.search("  ").isEmpty)
        #expect(x.search("cell", in: [a.id]).map(\.document) == [a.id])
        var moved = a
        moved.pages = []
        #expect(x.update(moved).isEmpty && x.search("respiration").isEmpty)
    }
}

@Suite struct BackupTests {
    @Test func backUpWipeRestoreCompare() throws {
        let lib = MemoryDisk(), box = MemoryDisk()
        let a = try make("A", on: lib), b = try make("B", on: lib)
        try DocumentStore(disk: lib, id: a.id).keepVersion()
        var l = try LibraryStore(disk: lib).open().library
        l.add(Folder(name: "F", color: RGBA(hex: 0)))
        l.move(a.id, to: l.folders[0].id)
        try LibraryStore(disk: lib).save(l)
        let snap = try BackupEngine(library: lib, backup: box).run(now: t0)
        #expect(snap.problems.isEmpty && snap.titles.count == 2)

        let empty = MemoryDisk(), engine = BackupEngine(library: empty, backup: box)
        #expect(try engine.check(snap).isEmpty)
        let r = try engine.restore(try engine.list()[0])
        #expect(r.added == [a.id, b.id])
        for (path, data) in empty.files where !path.contains("manifest") { #expect(lib.files[path] == data) }
        for m in [a, b] {
            let s = DocumentStore(disk: empty, id: m.id)
            #expect(try s.open().manifest == m && s.load(m.pages[0]) == DocumentStore(disk: lib, id: m.id).load(m.pages[0]))
        }
        var back = try LibraryStore(disk: empty).open().library
        back.forget(a.id); back.forget(b.id)
        back.addMissing(from: r.library, documents: r.added)
        #expect(back == l)
        #expect(try engine.restore(snap).alreadyHere == [a.id, b.id])
        #expect(!empty.files.keys.contains { $0.hasPrefix("Restoring") })
    }

    @Test func aProblemAtAnyStepLeavesTheLastBackupWhole() throws {
        let lib = MemoryDisk(), box = MemoryDisk()
        let a = try make("A", on: lib)
        let good = try BackupEngine(library: lib, backup: box).run(now: t0)
        let before = box.files
        try make("B", on: lib)
        var step = 0, done = false
        while !done {
            let target = MemoryDisk(before), e = BackupEngine(library: lib, backup: target)
            target.cutAfter = step
            do { _ = try e.run(now: t0 + day); done = true } catch {}
            target.cutAfter = nil
            #expect(try e.check(good).isEmpty, "step \(step)")
            let r = try BackupEngine(library: MemoryDisk(), backup: target).restore(try #require(try e.list().last))
            #expect(r.added.contains(a.id), "step \(step)")
            _ = try e.run(now: t0 + 2 * day)
            #expect(try e.check(try #require(try e.list().last)).isEmpty, "step \(step)")
            step += 1
        }
        #expect(step > 5)
        // Anything that cannot be read stops the backup before it changes the list.
        for path in lib.files.keys.filter({ !$0.contains("previous") }) + ["Documents"] {
            let target = MemoryDisk(before)
            lib.unreadable = [path]
            #expect(throws: BackupError.self, "\(path)") { try BackupEngine(library: lib, backup: target).run(now: t0 + day, full: true) }
            #expect(target.files.keys.filter { $0.hasPrefix("snapshots") }.count == 1)
        }
    }

    @Test func oldBackupsAreThinnedAndContentsShared() throws {
        let lib = MemoryDisk(), box = MemoryDisk(), e = BackupEngine(library: lib, backup: box)
        try make("A", on: lib)
        for i in 0..<60 {
            _ = try e.run(now: t0 + Double(i) * day)
            if i == 30 { try make("B", on: lib) }
        }
        let all = try e.list()
        #expect(all.count >= 8 && all.count <= 11 && all.last?.date == t0 + 59 * day)
        #expect(try all.allSatisfy { try e.check($0).isEmpty })
        #expect(box.files.keys.filter { $0.hasPrefix("objects") }.count == Set(all.flatMap { $0.files.values.map(\.hash) }).count)
        #expect(BackupEngine.kept([]).isEmpty)
    }

    @Test func lostFilesAreReportedAndNothingOldIsRemoved() throws {
        let lib = MemoryDisk(), box = MemoryDisk(), e = BackupEngine(library: lib, backup: box)
        try make("A", on: lib)
        for i in 0..<20 { _ = try e.run(now: t0 + Double(i) * 3600) }
        let before = try e.list().count
        let ink = lib.files.keys.first { $0.hasSuffix(".ink") }!
        lib.files[ink] = nil
        let s = try e.run(now: t0 + 30 * day, full: true)
        let after = try e.list().count
        #expect(s.problems == [ink] && after == before + 1)
        #expect(try e.check(try e.list()[0]).isEmpty)
    }

    @Test func damageInTheBackupIsFoundAndRepaired() throws {
        let lib = MemoryDisk(), box = MemoryDisk(), e = BackupEngine(library: lib, backup: box)
        try make("A", on: lib)
        let s = try e.run(now: t0)
        let ink = s.files.first { $0.key.hasSuffix(".ink") }!, object = box.files.keys.first { $0.hasSuffix(ink.value.hash) }!
        box.files[object] = Data("bad".utf8)
        #expect(try e.check(s) == [ink.key])
        let empty = MemoryDisk()
        let r = try BackupEngine(library: empty, backup: box).restore(s)
        #expect(r.damaged == [ink.key] && r.added.isEmpty)
        #expect(empty.files.isEmpty)
        _ = try e.run(now: t0 + day, full: true)
        #expect(try e.check(s).isEmpty)
    }
}
