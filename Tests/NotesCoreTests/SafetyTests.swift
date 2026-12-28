/// Ways to lose notes that a review found. Each of these failed once.
import Foundation
import Testing
@testable import NotesCore
private typealias Ink = [String]
@MainActor private func model(_ d: any Disk) async -> NotesModel<Ink> {
    let codec = InkCodec<Ink>(decode: { String(decoding: $0, as: UTF8.self).components(separatedBy: "|") }, encode: { Data($0.joined(separator: "|").utf8) })
    let m = NotesModel(disk: d, codec: codec); m.indexDelay = 0.01; await m.start(); return m
}
@MainActor private func until(_ what: () -> Bool) async -> Bool {
    for _ in 0..<1500 { if what() { return true }; try? await Task.sleep(for: .milliseconds(10)) }
    return false
}
private let day = 86400.0
/// One at a time: a held disk blocks a thread, and several at once can block them all on a small machine.
@MainActor @Suite(.serialized) struct SafetyTests {
  // cleanUp at open removes the only good older copy
  @Test func openingNeverDeletesTheLastGoodInk() async throws {
    let d = MemoryDisk(), m = await model(d)
    let s = try #require(await m.create(title: "x")), p = s.current
    s.setDrawing(["old good"], on: p); await s.save()
    s.setDrawing(["old good", "new"], on: p); await s.save()
    s.change { $0.rename("y") }; await s.save()          // app is killed here: no history yet
    let newest = d.files.keys.filter { $0.hasSuffix(".ink") }.sorted().last!
    d.files[newest] = Data("rot".utf8)
    let ref = s.editor.ref(p)!
    let t = try #require(await model(d).open(s.id))
    #expect(t.states[p] == .older && t.drawing(p) == ["old good"])
  }
  @Test func aNoteLeftOpenDoesNotFillTheDisk() async throws {
    let d = MemoryDisk(), m = await model(d)
    let s = try #require(await m.create(title: "long evening")), p = s.current, picture = try #require(await s.addFile(Data("photo".utf8), type: "png", name: "p"))
    let extra = Page()
    s.change { $0.insert([extra], at: 1) }; await s.save()
    s.undo(); await s.save()          // redo can still bring this page back
    s.redo(); await s.save()
    for i in 0..<130 { s.setDrawing(["ink \(i)"], on: p); await s.save() }
    // The clean-up runs after a save, so let it finish.
    for _ in 0..<200 where d.files.keys.filter({ $0.hasSuffix(".ink") }).count > 60 { try await Task.sleep(for: .milliseconds(5)) }
    #expect(d.files.keys.filter { $0.hasSuffix(".ink") }.count <= 60)
    #expect(d.files.keys.contains { $0.contains(picture.id.description) }, "a picture that undo can bring back stays")
    for _ in 0..<3 { s.undo() }
    await s.save()
    let t = try #require(await model(d).open(s.id))
    #expect(t.states[p] == .ready && t.drawing(p) == ["ink 126"])
    #expect(t.editor.order.contains(extra.id))
    _ = await m.close(s.id)
    #expect(d.files.keys.filter { $0.hasSuffix(".ink") }.count <= 4)
  }
  @Test func aBackupAfterARestoreHoldsTheNewInk() async throws {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let d = MemoryDisk(), box = MemoryDisk(), e = BackupEngine(library: d, backup: box)
    var m = Manifest(title: "x", date: t0); let p = Page(); m.pages = [PageRef(id: p.id)]
    let s = DocumentStore(disk: d, id: m.id), lib = LibraryStore(disk: d)
    func ink(_ x: String, _ m: Manifest) throws -> Manifest { try s.save(m, changed: [p.id: PageContent(page: p, ink: Data(x.utf8))], inkChanged: [p.id], now: t0) }
    m = try ink("monday", m); let monday = try e.run(now: t0)
    m = try ink("tuesday mistake", m); _ = try e.run(now: t0 + day)
    try lib.delete(m.id)
    _ = try e.restore(monday)
    m = try ink("monday + precious new", try s.open().manifest)
    let last = try e.run(now: t0 + 2 * day)
    let badFiles = try e.check(last)
    let empty = MemoryDisk(); _ = try BackupEngine(library: empty, backup: box).restore(last)
    let o = DocumentStore(disk: empty, id: m.id); let got = o.load(try o.open().manifest.pages[0])
    #expect(badFiles.isEmpty)
    guard case .ready(let c) = got else { Issue.record("\(got)"); return }
    #expect(c.ink == Data("monday + precious new".utf8))
  }
  // one damaged object blocks the restore of all others
  @Test func oneDamagedFileDoesNotStopARestore() async throws {
    let d = MemoryDisk(), box = MemoryDisk(), m = await model(d)
    for i in 0..<10 { let s = try #require(await m.create(title: "n\(i)")); s.setDrawing(["ink\(i)"], on: s.current) }
    await m.backUp(to: box)
    let snap = await m.readBackups(in: box).last!
    let ids = snap.titles.keys.sorted { $0.description < $1.description }
    let bad = snap.files.first { $0.key.contains(ids[4].description) && $0.key.hasSuffix(".ink") }!
    box.files[box.files.keys.first { $0.hasSuffix(bad.value.hash) }!] = Data("rot".utf8)
    let fd = MemoryDisk(), fresh = await model(fd)
    await fresh.restore(snap, from: box)
    #expect(fresh.library.entries.count > 0)
    await fresh.restore(snap, from: box)
    #expect(fresh.library.entries.count == 9)
  }
  // rename then open at once
  @Test func aRenameSurvivesOpeningAtOnce() async throws {
    var lost = 0
    for _ in 0..<50 {
      let d = MemoryDisk(), m = await model(d)
      let s = try #require(await m.create(title: "old")); _ = await m.close(s.id)
      async let r: Void = m.rename(s.id, "new")
      async let o = m.open(s.id)
      _ = await (r, o?.id)
      let t = m.sessions[s.id]!
      t.setDrawing(["a"], on: t.current); _ = await m.close(s.id)
      if try DocumentStore(disk: d, id: s.id).open().manifest.title != "new" { lost += 1 }
    }
    #expect(lost == 0)
  }
  @Test func theNewestLibraryIsSavedLast() async throws {
    var same = 0, mixed = 0
    for i in 0..<60 {
      let d = MemoryDisk(), m = await model(d)
      let s = try #require(await m.create(title: "x")); _ = await m.close(s.id)
      try? await Task.sleep(for: .milliseconds(20))
      let mix = i % 2 == 1
      d.hold(writesTo: "library.json")
      m.changeLibrary { $0.setFavorite(s.id, false) }
      _ = await until { d.isHolding }
      let a = Task(priority: mix ? .background : .userInitiated) { m.changeLibrary { $0.setFavorite(s.id, true) } }
      await a.value
      let b = Task(priority: .userInitiated) { m.changeLibrary { $0.trash(s.id, date: Date()) } }
      await b.value
      try? await Task.sleep(for: .milliseconds(20))
      d.letGo(); try? await Task.sleep(for: .milliseconds(40))
      let e = try LibraryStore(disk: d).open().library.entries[s.id]!; if !(e.isFavorite && e.trashed != nil) { if mix { mixed += 1 } else { same += 1 } }
    }
    #expect(same == 0 && mixed == 0, "\(same) and \(mixed) of 30 lost the newest change")
  }
  @Test func leavingWaitsForFoldersAndStars() async throws {
    let d = MemoryDisk(), m = await model(d)
    let s = try #require(await m.create(title: "x")); _ = await m.close(s.id); try? await Task.sleep(for: .milliseconds(50))
    m.changeLibrary { $0.add(Folder(name: "School", color: RGBA(hex: 1))); $0.trash(s.id, date: Date()) }
    await m.saveAll()
    let atSuspend = MemoryDisk(d.files)      // iOS suspends then kills the app now
    let l = try LibraryStore(disk: atSuspend).open().library
    #expect(l.folders == m.library.folders && l.documents(on: .trash).map(\.id) == [s.id])
    // failed library write never retried
    d.failWrites = true; m.changeLibrary { $0.add(Folder(name: "B", color: RGBA(hex: 1))) }; try? await Task.sleep(for: .milliseconds(50))
    d.failWrites = false; try? await Task.sleep(for: .seconds(3)); await m.saveAll()
    #expect(try LibraryStore(disk: d).open().library.folders.count == 2)
  }
  @Test(arguments: [0, 5, 9, 10, 11, 12, 15, 20]) func closingDuringAFailedSaveLosesNothing(wait: Int) async throws {
    let d = MemoryDisk(), m = await model(d)
    var s: DocumentSession<Ink>? = try #require(await m.create(title: "x")); let id = s!.id, p = s!.current
    s!.setDrawing(["first"], on: p)
    d.hold(writesTo: "history")
    let c = Task { await m.close(id) }
    _ = await until { d.isHolding }
    s!.setDrawing(["first", "late"], on: p)
    try? await Task.sleep(for: .milliseconds(wait * 40))   // autosave may start by itself and wait for the disk
    s = nil
    d.failWrites = true; d.letGo()
    let closed = await c.value
    d.failWrites = false
    // Either it refused to close and saves later, or it closed with everything on disk.
    if !closed { #expect(await until { m.sessions[id]?.saveState == .saved }) } else { #expect(m.sessions[id] == nil) }
    let t = try #require(await model(d).open(id))
    #expect(t.drawing(p) == ["first", "late"], "closed: \(closed)")
  }
  @Test func aChangedDigitOnDiskIsNoticed() async throws {
    let d = MemoryDisk(); var m = Manifest(title: "T", date: Date(timeIntervalSince1970: 1)); var p = Page()
    p.items = [.text(TextBox(frame: Rect(x: 0, y: 0, width: 1, height: 1), text: "dose 5 mg"))]; m.pages = [PageRef(id: p.id)]
    let s = DocumentStore(disk: d, id: m.id)
    m = try s.save(m, changed: [p.id: PageContent(page: p)], inkChanged: [], now: Date(timeIntervalSince1970: 1))
    let k = d.files.keys.first { $0.contains("/pages/") }!
    d.files[k] = Data(String(decoding: d.files[k]!, as: UTF8.self).replacingOccurrences(of: "dose 5", with: "dose 7").utf8)
    #expect(s.load(m.pages[0]) == .damaged)
    // A whole number past 2^53, from a newer version, comes through unchanged.
    let raw = #"{"type":"hologram","value":{"seed":9007199254740993}}"#
    let kept = String(decoding: try Coding.encode(try Coding.decode(Item.self, Data(raw.utf8))), as: UTF8.self)
    #expect(kept == raw)
  }
  @Test func theLibraryCatchesUpAfterACrash() async throws {
    let d = MemoryDisk(), m = await model(d)
    let s = try #require(await m.create(title: "old")); _ = await m.close(s.id); try? await Task.sleep(for: .milliseconds(50))
    let lib = d.files["library.json"]
    await m.rename(s.id, "new"); try? await Task.sleep(for: .milliseconds(50)); d.files["library.json"] = lib
    let n = await model(d)
    #expect(await until { n.library.entries[s.id]?.title == "new" })
  }
  // random power cut + reopen + undo through session
  @Test func randomEditingWithFailedSaves() async throws {
    var g = SeededRandom(seed: 99), bad = 0
    for round in 0..<150 {
      let d = MemoryDisk(), m = await model(d)
      let s = try #require(await m.create(title: "f", pages: (0..<4).map { _ in Page() }))
      for k in 0..<40 {
        let o = s.editor.order, p = o.randomElement(using: &g)!
        switch Int.random(in: 0..<12, using: &g) {
        case 0...3: await s.show(p); s.setDrawing(["\(round).\(k)"], on: p)
        case 4: s.undo()
        case 5: s.redo()
        case 6: s.change { $0.trash(p, date: Date()) }
        case 7: if let t = s.editor.trashed.first { s.change { Bool.random(using: &g) ? $0.putBack(t) : $0.deleteForever(t) } }
        case 8: s.change { $0.insert([Page()], at: 1) }
        case 9: d.failWrites = true; Task { await s.save() }; if Bool.random(using: &g) { await Task.yield() }
        case 10: Task { await s.save() }
        default: await s.save()
        }
        if Bool.random(using: &g) { d.failWrites = false }
      }
      d.failWrites = false
      let ok = await s.finish(); if !ok { bad += 1 ; continue }
      var want: [PageID: Ink?] = [:]
      for p in s.editor.order { await s.show(p); want[p] = s.drawing(p) }
      let order = s.editor.order
      let t = try #require(await model(d).open(s.id))
      if t.editor.order != order { bad += 1 }
      for p in order { await t.show(p); if t.states[p] != .ready || t.drawing(p) != want[p]! { bad += 1 } }
    }
    #expect(bad == 0)
  }
}
