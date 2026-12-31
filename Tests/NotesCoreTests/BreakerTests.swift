import Foundation
import Testing
@testable import NotesCore
private typealias Ink = [String]
@MainActor private func model(_ d: MemoryDisk) async -> NotesModel<Ink> {
    let codec = InkCodec<Ink>(decode: { $0.first == 0 ? nil : String(decoding: $0, as: UTF8.self).components(separatedBy: "|") }, encode: { Data($0.joined(separator: "|").utf8) })
    let m = NotesModel(disk: d, codec: codec); m.indexDelay = 1000
    await m.start(); return m
}
@MainActor private func base(_ d: MemoryDisk) async throws -> (NotesModel<Ink>, DocumentID, Int) {
    let m = await model(d)
    let s = try #require(await m.create(title: "Bio")), id = s.id
    s.setDrawing(["one"], on: s.current); let q = Page(); s.change { $0.insert([q], at: 1) }; await s.show(q.id); s.setDrawing(["p2"], on: q.id)
    _ = await s.addFile(Data("picture".utf8), type: "png", name: "pic")
    #expect(await m.close(id))
    let t = try #require(await m.open(id)); t.setDrawing(["two"], on: t.current); _ = await t.save()
    let v = try #require(await m.versions(of: id).first)
    return (m, id, v.id)
}
@MainActor @Suite struct BreakerTests {
    /// Power goes at every moment of openCopy.
    @Test func cutDuringCopy() async throws {
        for cut in 0..<40 {
            let d = MemoryDisk(); let (m, id, v) = try await base(d)
            d.cutAfter = cut
            _ = await m.openCopy(of: id, version: v)
            let was = d.cutAfter!; d.cutAfter = nil
            guard was < 0 else { print("COPY done at", cut); break }
            let disk = MemoryDisk(d.files), again = await model(disk)
            let others = again.library.entries.values.filter { $0.id != id }
            let box = MemoryDisk(); await again.backUp(to: box); let one = again.backupState; await again.backUp(to: box)
            print("COPY cut", cut, "extra notes:", others.map { "\($0.title)/\($0.pages)p/\($0.created.timeIntervalSince1970)" }, "folders", try disk.list("Documents").count, "backup", one, again.backupState)
        }
    }
    /// A picture lost from the disk: the note itself opens, do its versions?
    @Test func missingPictureBlocksVersions() async throws {
        let d = MemoryDisk(); let (m, id, v) = try await base(d)
        for k in d.files.keys where k.contains("/files/") { d.files[k] = nil }
        #expect(await m.open(id) != nil)
        let c = await m.openCopy(of: id, version: v)
        print("PICTURE copy", c as Any, m.notice ?? "")
        #expect(c != nil)
    }
    /// The person closes the sheet and goes on writing while a big copy is made.
    @Test func writingDuringCopy() async throws {
        let d = MemoryDisk(); let (m, id, v) = try await base(d)
        let s = try #require(m.session)
        d.hold(writesTo: ".png")
        let t = Task { await m.openCopy(of: id, version: v)?.id }
        while !d.isHolding { try await Task.sleep(for: .milliseconds(5)) }
        s.setDrawing(["two", "written meanwhile"], on: s.current)
        try await Task.sleep(for: .seconds(3))
        print("DURING state after 3 s:", s.saveState, "unsaved", s.editor.hasUnsaved, "current is original", m.current == id)
        d.letGo(); let c = await t.value
        print("AFTER current is copy", m.current == c)
    }
    /// Quick note, power cut at every moment of the first writing, then two launches. Ink that was readable must stay.
    @Test func quickNoteCuts() async throws {
        for cut in 0..<60 {
            let d = MemoryDisk(), m = await model(d)
            let s = try #require(await m.create(title: "q", quick: true))
            await m.saveAll()
            s.setDrawing(["ink"], on: s.current)
            d.cutAfter = cut; _ = await s.save(); await m.saveAll(); let left = d.cutAfter!; d.cutAfter = nil
            let disk = MemoryDisk(d.files)
            let hadInk = disk.files.contains { $0.key.hasSuffix(".ink") && Sealed.open($0.value) != nil }
            let again = await model(disk)
            #expect(!hadInk || again.library.entries[s.id] != nil, "cut \(cut)")
            if hadInk { #expect(disk.files.contains { $0.key.hasSuffix(".ink") }) }
            if left >= 0 { break }
        }
    }
    /// Unreadable at each path: never deleted.
    @Test func quickNoteUnreadable() async throws {
        let d = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "q", quick: true)); await m.saveAll()
        let f = "Documents/\(s.id)"
        for p in ["\(f)/manifest.json", f, "\(f)/pages", "\(f)/pages/\(s.current)", "\(f)/pages/\(s.current)/1.json"] {
            let disk = MemoryDisk(d.files); disk.unreadable = [p]; _ = await model(disk)
            #expect(disk.files.keys.contains("\(f)/manifest.json"), "\(p)")
        }
    }
    /// Restored blank one-tap note, and one with its folder.
    @Test func restoredBlankStays() async throws {
        let d = MemoryDisk(), box = MemoryDisk(), m = await model(d)
        let s = try #require(await m.create(title: "q", quick: true)); await m.backUp(to: box)
        let again = await model(d); #expect(again.library.entries[s.id] == nil)
        let snap = try #require(await again.readBackups(in: box).last); await again.restore(snap, from: box); await again.saveAll()
        let third = await model(d); #expect(third.library.entries[s.id] != nil)
    }
    /// 31 versions: the list was shown, the app was left and came back.
    @Test func versionListGoesStale() async throws {
        let d = MemoryDisk(); let (m, id, _) = try await base(d); let store = DocumentStore(disk: d, id: id)
        for i in 0..<31 { let s = try #require(m.session); s.setDrawing(["n\(i)"], on: s.current); _ = await s.save(); try store.keepVersion() }
        print("VERSIONS kept", try store.versions().count)
        let s = try #require(m.session); s.setDrawing([], on: s.current)
        let list = await m.versions(of: id)
        print("UNSAVED newest kept", try store.versions().last!, "main", s.editor.currentManifest.revision, "listed newest", list.first!.id)
    }
}
