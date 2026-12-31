import Foundation
import Testing
@testable import NotesCore
private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private typealias Ink = [String]
@MainActor private func model(_ d: any Disk) async -> NotesModel<Ink> {
    let codec = InkCodec<Ink>(decode: { String(decoding: $0, as: UTF8.self).components(separatedBy: "|") }, encode: { Data($0.joined(separator: "|").utf8) }, holds: { a, b in b.allSatisfy(a.contains) })
    let m = NotesModel(disk: d, codec: codec); m.indexDelay = 0.01; await m.start(); return m
}
private func st(_ d: any Disk, _ id: DocumentID) -> DocumentStore { DocumentStore(disk: d, id: id) }
private func put(_ d: any Disk, _ ink: String, _ m: Manifest, _ p: Page) throws -> Manifest {
    try st(d, m.id).save(m, changed: [p.id: PageContent(page: p, ink: Data(ink.utf8))], inkChanged: [p.id], now: t0 + Double(m.revision))
}
private func ink(_ d: any Disk, _ id: DocumentID) throws -> String {
    guard case .ready(let c) = st(d, id).load(try st(d, id).open().manifest.pages[0]) else { return "bad" }
    return String(decoding: c.ink ?? Data(), as: UTF8.self)
}
private func fresh(_ p: Page, _ title: String = "n") -> Manifest { var m = Manifest(title: title, date: t0); m.pages = [PageRef(id: p.id)]; return m }
/// Fails writes to matching paths, or runs something at a write.
private final class Trick: Disk, @unchecked Sendable {
    let base: MemoryDisk; var failing: ((String) -> Bool)?; var before: ((String) -> Void)?
    var isShared: Bool { base.isShared }
    init(_ b: MemoryDisk) { base = b }
    func read(_ p: String) throws -> Data { try base.read(p) }
    func write(_ d: Data, to p: String) throws { before?(p); if failing?(p) == true { throw DiskError.failed("full") }; try base.write(d, to: p) }
    func replace(_ p: String, with t: String) throws { try base.replace(p, with: t) }
    func list(_ f: String) throws -> [String] { try base.list(f) }
    func remove(_ p: String) throws { try base.remove(p) }
    func move(_ f: String, to n: String) throws { try base.move(f, to: n) }
}
/// Ways that writing could get lost, found on December 29, 2026.
@MainActor @Suite(.serialized) struct AuditTests {
    @Test func aBackupHasWhatWasWrittenAfterTheFolderWasLost() throws {
        let app = MemoryDisk(), box = MemoryDisk(), p = Page()
        let m = try put(app, "one", fresh(p), p)
        let folder = MemoryDisk(app.files)
        _ = try put(folder, "folder two", m, p)
        _ = try BackupEngine(library: folder, backup: box, writer: "a").run(now: t0)
        _ = try put(app, "app two NEW", m, p)
        let s = try BackupEngine(library: app, backup: box, writer: "a").run(now: t0 + 86_400)
        let out = MemoryDisk(); _ = try BackupEngine(library: out, backup: box).restore(s)
        #expect(try ink(out, m.id) == "app two NEW")
    }
    @Test func aBackupHasWhatWasRestoredFromAnotherCopy() throws {
        let a = MemoryDisk(), box = MemoryDisk(), p = Page()
        var ma = try put(a, "one", fresh(p), p); let b = MemoryDisk(a.files); var mb = ma
        ma = try put(a, "A two", ma, p); mb = try put(b, "B two", mb, p)
        let ea = BackupEngine(library: a, backup: box, writer: "a"), eb = BackupEngine(library: b, backup: box, writer: "b")
        _ = try eb.run(now: t0); let sa = try ea.run(now: t0 + 10)
        try LibraryStore(disk: b).delete(mb.id); _ = try eb.restore(sa)
        #expect(try ink(b, mb.id) == "A two")
        let s = try eb.run(now: t0 + 86_400), out = MemoryDisk(); _ = try BackupEngine(library: out, backup: box).restore(s)
        #expect(try ink(out, mb.id) == "A two")
    }
    @Test func filesThatAreOnlyIniCloudAreNotThrownOut() throws {
        let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent("notes-\(UUID())"); try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let lib = MemoryDisk(), p = Page(), box = FolderDisk(root: root)
        var m = try put(lib, "good old", fresh(p), p)
        let e = BackupEngine(library: lib, backup: box, writer: "a"), first = try e.run(now: t0)
        let old = first.files.first { $0.key.hasSuffix("/1.ink") }!.value.hash
        func off(_ path: String) throws { let u = root.appendingPathComponent(path); try fm.moveItem(at: u, to: u.deletingLastPathComponent().appendingPathComponent(".\(u.lastPathComponent).icloud")) }
        // Case A: only an object of a visible, kept snapshot is offloaded.
        try off("objects/\(old.prefix(2))/\(old)")
        for i in 0..<3 { m = try put(lib, "v\(i)", m, p) }
        try st(lib, m.id).cleanUp()
        _ = try? e.run(now: t0 + 86_400)
        let names = { (try? fm.contentsOfDirectory(atPath: root.appendingPathComponent("objects/\(old.prefix(2))").path)) ?? [] }
        #expect(names().contains { $0.contains(old) }, "offloaded object needed by a visible snapshot is gone")
        #expect(try fm.contentsOfDirectory(atPath: root.appendingPathComponent("snapshots").path).count >= 1)
    }
    @Test func aNoteThatArrivesLateKeepsItsFolderAndStar() async throws {
        let d = MemoryDisk(); d.isShared = true
        let p = Page(), q = Page(), a = try put(d, "a", fresh(p, "A"), p), b = try put(d, "b", fresh(q, "B"), q)
        var l = try LibraryStore(disk: d).open().library; let f = Folder(name: "School", color: RGBA(hex: 1))
        l.add(f); l.move(a.id, to: f.id); l.setFavorite(a.id, true); try LibraryStore(disk: d).save(l)
        let late = d.files.filter { $0.key.contains("\(a.id)") }; for k in late.keys { d.files[k] = nil }
        #expect(try !FolderContents.isMissingItsNotes(d))
        let m = await model(d); m.changeLibrary { $0.setFavorite(b.id, true) }
        try await Task.sleep(for: .milliseconds(200)); await m.saveAll()
        for (k, v) in late { d.files[k] = v }
        await m.refresh()
        let e = try LibraryStore(disk: d).open().library.entries[a.id]
        #expect(e?.folder == f.id && e?.isFavorite == true)
    }
    @Test func aSaveThatFailsMakesOnlyOneCopy() async throws {
        let base = MemoryDisk(); base.isShared = true; let d = Trick(base), m = await model(d)
        let s = try #require(await m.create(title: "x")), p = s.current; s.setDrawing(["mine"], on: p); await s.save()
        let o = try st(base, s.id).open().manifest; _ = try st(base, s.id).save(o, changed: [:], inkChanged: [], now: t0)
        d.failing = { $0.hasPrefix("Documents/\(s.id)/pages") }
        s.setDrawing(["mine", "more"], on: p); for _ in 0..<3 { await s.save() }
        d.failing = nil; #expect(await s.save())
        let n = try base.list("Documents").count; #expect(n == 2)
        #expect(try ink(base, s.id) == "mine|more")
    }
    @Test func aPictureAddedWhileClosingIsKept() async throws {
        let d = MemoryDisk(), m = await model(d), s = try #require(await m.create(title: "x"))
        s.setDrawing(["i"], on: s.current); await s.save(); try await Task.sleep(for: .milliseconds(300))
        d.hold(writesTo: "/files/")
        let add = Task { await s.addFile(Data("photo".utf8), type: "png", name: "p") }
        while !d.isHolding { try await Task.sleep(for: .milliseconds(2)) }
        let close = Task { await m.close(s.id) }
        try await Task.sleep(for: .milliseconds(100)); d.letGo()
        let f = try #require(await add.value); _ = await close.value; await s.save()
        let l = try st(d, s.id).open().manifest
        #expect(l.files.contains(f)); #expect(d.files[st(d, s.id).filePath(f)] != nil, "listed, but the file is gone")
    }
    @Test func oneDamagedPageDoesNotKeepTheOthersFromComingBack() throws {
        let d = MemoryDisk(), box = MemoryDisk(), p = Page(), q = Page(); var m = fresh(p); m.pages.append(PageRef(id: q.id))
        m = try st(d, m.id).save(m, changed: [p.id: .init(page: p, ink: Data("P".utf8)), q.id: .init(page: q, ink: Data("Q".utf8))], inkChanged: [p.id, q.id], now: t0)
        let e = BackupEngine(library: d, backup: box, writer: "a"), s1 = try e.run(now: t0)
        m = try put(d, "P2", m, p); let s2 = try e.run(now: t0 + 86_400)
        let h = s1.files.first { $0.key.contains("\(q.id)") && $0.key.hasSuffix(".ink") }!.value.hash
        box.files["objects/\(h.prefix(2))/\(h)"] = Data("rot".utf8)
        let out = MemoryDisk(), r = BackupEngine(library: out, backup: box)
        let a = try r.restore(s2), b = try r.restore(s1)
        #expect(try ink(out, m.id) == "P2")
    }
    @Test func twoCopiesCanBackUpAtOnce() throws {
        let a = MemoryDisk(), b = MemoryDisk(), box = MemoryDisk(), p = Page(), q = Page()
        _ = try put(a, "a", fresh(p), p); _ = try put(b, "b", fresh(q), q)
        let t = Trick(box); var did = false
        t.before = { path in if path.hasPrefix("snapshots/"), !did { did = true; _ = try! BackupEngine(library: b, backup: box, writer: "b").run(now: t0 + 5) } }
        let s = try BackupEngine(library: a, backup: t, writer: "a").run(now: t0)
        t.before = nil
        let ea = BackupEngine(library: a, backup: box, writer: "a")
; #expect(try ea.check(s).isEmpty)
        _ = try ea.run(now: t0 + 86_400)
    }
    @Test func aFolderWhoseLastNoteWasDeletedStillOpens() throws {
        let d = MemoryDisk(), p = Page(), m = try put(d, "a", fresh(p), p); d.isShared = true
        var l = try LibraryStore(disk: d).open().library; l.trash(m.id, date: t0); try LibraryStore(disk: d).save(l)
        try LibraryStore(disk: d).delete(m.id)
        #expect(try !FolderContents.isMissingItsNotes(d))
    }
    @Test func aVersionWithErasedWritingIsKept() async throws {
        let d = MemoryDisk(), m = await model(d), s = try #require(await m.create(title: "x")), p = s.current
        s.setDrawing(["precious"], on: p); await m.goHome()
        _ = await m.open(s.id); s.setDrawing(["something else entirely"], on: p); await m.goHome()
        let kept = try s.store.versions().compactMap { try s.store.version($0) }.map { s.store.load($0.pages[0]) }
        #expect(kept.contains { if case .ready(let c) = $0 { c.ink == Data("precious".utf8) } else { false } })
    }
    @Test func soundNotYetInTheNoteIsKept() throws {
        let app = MemoryDisk(), folder = MemoryDisk(), p = Page(), m = try put(app, "one", fresh(p), p)
        try LibraryStore(disk: app).save(try LibraryStore(disk: app).open().library)
        let r = try LibraryMerge(from: app, to: folder).run(base: .init(folder: UUID()))
        let rec = Recording(name: "Lecture"); try st(app, m.id).writeAbout(rec); try st(app, m.id).writeBit(Data("sound".utf8), 1, of: rec.id)
        let box = MemoryDisk(), s = try BackupEngine(library: app, backup: box).run(now: t0)
        #expect(s.files.keys.contains { $0.contains("/recording/") })
        // unchanged list, sound only at the source
        let same = MemoryDisk(folder.files); _ = try LibraryMerge(from: app, to: same).run(base: r.base)
        #expect(same.files.keys.contains { $0.contains("/recording/") }, "left behind")
        _ = try put(folder, "two", try st(folder, m.id).open().manifest, p)
        let out = try LibraryMerge(from: folder, to: app).run(base: r.base)
        #expect(out.updated == 1 && app.files.keys.contains { $0.contains("/recording/") }, "deleted")
    }

    // MARK: Files that iCloud took off this iPad

    private func cloud() throws -> FolderDisk {
        let r = FileManager.default.temporaryDirectory.appendingPathComponent("audit-\(UUID())")
        try FileManager.default.createDirectory(at: r, withIntermediateDirectories: true)
        return FolderDisk(root: r)
    }
    private func takeOff(_ d: FolderDisk, _ path: String) throws {
        let u = d.root.appendingPathComponent(path)
        try FileManager.default.moveItem(at: u, to: u.deletingLastPathComponent().appendingPathComponent(".\(u.lastPathComponent).icloud"))
    }
    @Test func oneFileThatIsAwayDoesNotStopTheRestore() throws {
        let d = MemoryDisk(), b = try cloud()
        defer { try? FileManager.default.removeItem(at: b.root) }
        var l = try LibraryStore(disk: d).open().library, ids: [DocumentID] = []
        let f = Folder(name: "School", color: RGBA(hex: 1)); l.add(f)
        for n in 0..<4 { let p = Page(), m = try put(d, "ink\(n)", fresh(p), p); ids.append(m.id); l.update(m); l.move(m.id, to: f.id) }
        try LibraryStore(disk: d).save(l)
        let e = BackupEngine(library: d, backup: b), s = try e.run(now: t0), away = ids.max { $0.description < $1.description }!
        let h = s.files.first { $0.key.contains("\(away)") && $0.key.hasSuffix(".ink") }!.value.hash, path = "objects/\(h.prefix(2))/\(h)", bytes = try b.read(path)
        try takeOff(b, path)
        let out = MemoryDisk(), again = BackupEngine(library: out, backup: b), r = try again.restore(s)
        #expect(r.added == Set(ids).subtracting([away]))
        #expect(r.library.folders.count == 1 && r.away == [away] && r.damaged.isEmpty)
        // It comes in once it is there again.
        try b.write(bytes, to: path)
        #expect(try again.restore(s).added == [away])
    }
    @Test func anOldBackupThatIsAwayDoesNotStopTheNext() throws {
        let d = MemoryDisk(), b = try cloud(), p = Page()
        defer { try? FileManager.default.removeItem(at: b.root) }
        _ = try put(d, "x", fresh(p), p)
        let e = BackupEngine(library: d, backup: b)
        _ = try e.run(now: t0)
        try takeOff(b, "snapshots/\(Int(t0.timeIntervalSince1970)).json")
        let s = try e.run(now: t0 + 86_400)
        #expect(try e.check(s).isEmpty)
        #expect(try b.list("snapshots").count == 2)
        #expect(try e.list().count == 1)
    }
    /// The good copy may be in the backup that is away.
    @Test func aDamagedPageIsNotBackedUpWhileABackupIsAway() throws {
        let d = MemoryDisk(), b = try cloud(), p = Page()
        defer { try? FileManager.default.removeItem(at: b.root) }
        let m = try put(d, "good", fresh(p), p), e = BackupEngine(library: d, backup: b, writer: "a"), first = try e.run(now: t0)
        let path = first.files.keys.first { $0.hasSuffix(".ink") }!, list = "snapshots/\(Int(t0.timeIntervalSince1970)).json", bytes = try b.read(list)
        try d.write(Data("damaged".utf8), to: path)
        try takeOff(b, list)
        #expect(throws: BackupError.self) { try e.run(now: t0 + 86_400) }
        try b.write(bytes, to: list)
        for n in 1..<40 { _ = try e.run(now: t0 + Double(n) * 86_400) }
        let out = MemoryDisk()
        _ = try BackupEngine(library: out, backup: b).restore(try #require(try e.list().last))
        #expect(try ink(out, m.id) == "good")
    }
}
