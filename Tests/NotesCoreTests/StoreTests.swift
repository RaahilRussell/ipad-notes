import Foundation
import Testing
@testable import NotesCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func content(_ id: PageID, _ text: String, ink: String?) -> PageContent {
    var p = Page()
    p.id = id
    var box = TextBox(frame: Rect(x: 1, y: 2, width: 3, height: 4), text: text)
    box.id = ItemID(id.raw)
    p.items = [.text(box)]
    return PageContent(page: p, ink: ink.map { Data($0.utf8) })
}
/// A two-page document, saved once.
private func saved(_ disk: MemoryDisk) throws -> (DocumentStore, Manifest, PageID, PageID) {
    var m = Manifest(title: "Biology", date: t0)
    let a = PageID(), b = PageID()
    m.pages = [PageRef(id: a), PageRef(id: b)]
    let s = DocumentStore(disk: disk, id: m.id)
    m = try s.save(m, changed: [a: content(a, "one", ink: "ink one"), b: content(b, "two", ink: nil)], inkChanged: [a, b], now: t0)
    return (s, m, a, b)
}
private func everything(_ s: DocumentStore) throws -> [PageLoad] { try s.open().manifest.pages.map(s.load) }

@Suite struct StoreTests {
    @Test func savesAndOpens() throws {
        let (s, m, a, b) = try saved(MemoryDisk())
        let o = try s.open()
        #expect(o.manifest == m && o.source == .current && !o.isReadOnly)
        #expect(try everything(s) == [.ready(content(a, "one", ink: "ink one")), .ready(content(b, "two", ink: nil))])
    }

    @Test func onlyChangedFilesAreWritten() throws {
        let d = MemoryDisk()
        let (s, m, a, _) = try saved(d)
        let before = Set(d.files.keys)
        let n = try s.save(m, changed: [a: content(a, "one!", ink: "ink one")], inkChanged: [], now: t0)
        #expect(Set(d.files.keys).subtracting(before).filter { !$0.contains("manifest") }.count == 1)
        #expect(n.pages[0].ink == m.pages[0].ink && n.pages[1] == m.pages[1])
    }

    /// The main promise: lose power at any step, and get exactly the old or the new version.
    @Test func aPowerCutAtAnyStepNeverMixesVersions() throws {
        let start = MemoryDisk()
        let (_, m, a, b) = try saved(start)
        let old: [PageLoad] = [.ready(content(a, "one", ink: "ink one")), .ready(content(b, "two", ink: nil))]
        let new: [PageLoad] = [.ready(content(a, "ONE", ink: "INK ONE")), .ready(content(b, "TWO", ink: "INK TWO"))]
        var sawOld = 0, sawNew = 0, finished = false, step = 0
        while !finished {
            let d = MemoryDisk(start.files), s = DocumentStore(disk: d, id: m.id)
            d.cutAfter = step
            do {
                _ = try s.save(m, changed: [a: content(a, "ONE", ink: "INK ONE"), b: content(b, "TWO", ink: "INK TWO")], inkChanged: [a, b], now: t0)
                finished = true
            } catch is PowerCut {}
            d.cutAfter = nil
            let got = try everything(s)
            #expect(got == old || got == new, "step \(step)")
            if got == old { sawOld += 1 } else { sawNew += 1 }

            // It must also be possible to carry on from there.
            let next = try s.save(try s.open().manifest, changed: [a: content(a, "later", ink: "later")], inkChanged: [a], now: t0)
            #expect(s.load(next.pages[0]) == .ready(content(a, "later", ink: "later")), "step \(step)")
            #expect(s.load(next.pages[1]) == got[1], "step \(step)")
            step += 1
        }
        #expect(sawOld >= 8 && sawNew >= 1)
    }

    @Test func aBadListFallsBackAndKeepsNewerFilesSafe() throws {
        let d = MemoryDisk()
        let (s, m1, a, _) = try saved(d)
        let m2 = try s.save(m1, changed: [a: content(a, "newer", ink: "newer")], inkChanged: [a], now: t0)
        d.files[s.manifestPath] = Data("{broken".utf8)
        let o = try s.open()
        #expect(o.source == .previous && o.manifest.pages == m1.pages)
        let newest = d.files.filter { $0.key.contains("/\(m2.revision).") }
        _ = try s.save(o.manifest, changed: [a: content(a, "again", ink: "again")], inkChanged: [a], now: t0)
        for (path, data) in newest { #expect(d.files[path] == data) }
        // The broken list must not have replaced the good spare.
        d.files[s.manifestPath] = nil
        #expect(try s.open().source == .previous)
    }

    @Test func bothListsLostIsRebuilt() throws {
        let d = MemoryDisk()
        let (s, m, a, _) = try saved(d)
        _ = try s.addFile(Data("pdf".utf8), type: "pdf", name: "x")
        d.files = d.files.filter { !$0.key.contains("manifest") }
        let o = try s.open()
        #expect(o.source == .rebuilt && Set(o.manifest.pages.map(\.id)) == Set(m.pages.map(\.id)) && o.manifest.files.count == 1)
        #expect(o.manifest.pages.map(s.load).contains(.ready(content(a, "one", ink: "ink one"))))
    }

    @Test func unreadableIsNeverTreatedAsMissing() throws {
        let d = MemoryDisk()
        let (s, m, a, _) = try saved(d)
        let before = d.files
        d.unreadable = [s.manifestPath]
        #expect(throws: StoreError.self) { try s.open() }
        #expect(throws: (any Error).self) { try s.save(m, changed: [a: content(a, "x", ink: nil)], inkChanged: [a], now: t0) }
        #expect(d.files[s.manifestPath] == before[s.manifestPath])
        d.unreadable = Set(d.files.keys.filter { $0.hasSuffix(".ink") })
        guard case .unreadable = s.load(m.pages[0]) else { Issue.record("should offer to try again"); return }
        #expect(throws: StoreError.notFound) { try DocumentStore(disk: d, id: DocumentID()).open() }
    }

    @Test func damagedPagesAreSetAsideNotBlanked() throws {
        let d = MemoryDisk()
        let (s, m1, a, _) = try saved(d)
        let m2 = try s.save(m1, changed: [a: content(a, "newer", ink: "newer ink")], inkChanged: [a], now: t0)
        let ink = d.files.keys.first { $0.hasSuffix("/\(m2.revision).ink") }!
        var bytes = d.files[ink]!
        bytes[bytes.count - 1] ^= 1       // one flipped bit
        d.files[ink] = bytes
        #expect(s.load(m2.pages[0]) == .older(content(a, "newer", ink: "ink one")))
        for k in d.files.keys where k.hasSuffix(".ink") { d.files[k] = Data() }
        #expect(s.load(m2.pages[0]) == .damaged)
        // Saving another page leaves the damaged one's files alone.
        let other = m2.pages[1].id
        let m3 = try s.save(m2, changed: [other: content(other, "ok", ink: nil)], inkChanged: [], now: t0)
        #expect(m3.pages[0] == m2.pages[0])
    }

    @Test func newerFormatsAreReadOnly() throws {
        let d = MemoryDisk()
        var (s, m, _, _) = try saved(d)
        m.format = 99
        d.files[s.manifestPath] = try Coding.encode(m)
        #expect(try s.open().isReadOnly)
        #expect(throws: StoreError.readOnly) { try s.save(m, changed: [:], inkChanged: [], now: t0) }
        m.format = 1
        #expect(throws: StoreError.readOnly) { try s.save(m, changed: [:], inkChanged: [], now: t0) }
        d.files[s.manifestPath] = Data(#"{"format":99,"different":true}"#.utf8)
        #expect(throws: StoreError.readOnly) { try s.open() }
    }

    @Test func unknownItemsSurvive() throws {
        let raw = #"{"type":"hologram","value":{"id":"7C5B6D3A-0000-4000-8000-000000000001","depth":3.5,"on":true,"tags":["a",null]}}"#
        let item = try Coding.decode(Item.self, Data(raw.utf8))
        guard case .unknown = item else { Issue.record("should be unknown"); return }
        #expect(item.id.description == "7C5B6D3A-0000-4000-8000-000000000001")
        #expect(try Coding.decode(JSONValue.self, Coding.encode(item)) == Coding.decode(JSONValue.self, Data(raw.utf8)))
    }

    @Test func cleaningUpKeepsWhatVersionsNeed() throws {
        let d = MemoryDisk()
        var (s, m, a, _) = try saved(d)
        try s.keepVersion()
        let first = m.revision
        for i in 0..<5 { m = try s.save(m, changed: [a: content(a, "\(i)", ink: "\(i)")], inkChanged: [a], now: t0) }
        m.trashed = [TrashedPage(page: m.pages.remove(at: 1), position: 1, date: t0)]
        m = try s.save(m, changed: [:], inkChanged: [], now: t0)
        #expect(!(try s.cleanUp()).isEmpty)
        for v in [m, try #require(try s.version(first))] {
            for ref in v.pages + v.trashed.map(\.page) {
                guard case .ready = s.load(ref) else { Issue.record("lost a needed page"); return }
            }
        }
        #expect(try s.cleanUp().isEmpty)
        // If a version cannot be understood, nothing is removed.
        m = try s.save(m, changed: [a: content(a, "x", ink: "x")], inkChanged: [a], now: t0)
        m = try s.save(m, changed: [a: content(a, "y", ink: "y")], inkChanged: [a], now: t0)
        m = try s.save(m, changed: [a: content(a, "z", ink: "z")], inkChanged: [a], now: t0)
        d.files["\(s.folder)/history/\(first).json"] = Data("?".utf8)
        #expect(try s.cleanUp().isEmpty)
    }

    @Test func onlyTheNewestVersionsStay() throws {
        var (s, m, _, _) = try saved(MemoryDisk())
        for _ in 0..<5 { m = try s.save(m, changed: [:], inkChanged: [], now: t0); try s.keepVersion(limit: 3); try s.keepVersion(limit: 3) }
        #expect(try s.versions() == [m.revision - 2, m.revision - 1, m.revision])
    }

    @Test func worksOnARealFolder() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("notes-test-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let d = FolderDisk(root: root)
        #expect(throws: DiskError.missing("a/b")) { try d.read("a/b") }
        #expect(throws: DiskError.missing("a")) { try d.list("a") }
        try d.remove("a")
        var m = Manifest(title: "Real", date: t0)
        let a = PageID()
        m.pages = [PageRef(id: a)]
        let s = DocumentStore(disk: d, id: m.id)
        for i in 0..<3 { m = try s.save(m, changed: [a: content(a, "\(i)", ink: "\(i)")], inkChanged: [a], now: t0) }
        #expect(try s.open().manifest == m)
        #expect(s.load(m.pages[0]) == .ready(content(a, "2", ink: "2")))
        // If the whole folder is out of reach, that is not "missing".
        guard case .some(DiskError.unreadable) = (#expect(throws: DiskError.self) { try FolderDisk(root: root.appendingPathComponent("gone")).read("x") }) else {
            Issue.record("an unreachable folder must not look empty"); return
        }
    }

    @Test func checksumMatchesTheStandard() {
        #expect(SHA256.text(Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(SHA256.text(Data("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(SHA256.text(Data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
        #expect(SHA256.text(Data(repeating: 97, count: 100_000)) == SHA256.text(Data(Array(repeating: 97, count: 100_001)).dropFirst()))
    }
}

@Suite struct SaveClockTests {
    @Test func steadyWritingSavesAtLeastEverySecond() {
        var c = SaveClock(), unsavedSince: Double?, worst = 0.0, saves = 0
        for i in 0..<6000 {
            let t = Double(i) / 100
            if i % 5 == 0 { c.changed(at: t); unsavedSince = unsavedSince ?? t }
            if let due = c.due, t >= due - 1e-9, c.begin() {
                worst = max(worst, t - unsavedSince!)
                unsavedSince = nil
                saves += 1
                c.succeeded()
            }
        }
        #expect(worst <= 1.011 && saves >= 55)
    }
    @Test func waitsForAPause() {
        var c = SaveClock()
        var began = c.begin()
        #expect(c.due == nil && !began)
        c.changed(at: 10)
        #expect(c.due == 10.4 && c.state == .waiting)
        began = c.begin()
        #expect(began && c.due == nil && c.hasUnsaved)
        began = c.begin()
        #expect(!began)
        c.changed(at: 10.5)
        c.succeeded()
        #expect(c.state == .waiting && c.due == 10.9 && c.hasUnsaved)
        began = c.begin()
        #expect(began)
        c.succeeded()
        #expect(c.state == .saved && !c.hasUnsaved)
    }
    @Test func failuresStayVisibleAndAreRetried() {
        var c = SaveClock()
        c.changed(at: 0)
        var began = c.begin()
        #expect(began)
        c.failed("full", at: 0.5)
        #expect(c.state == .failed("full") && c.hasUnsaved && c.due == 2.5)
        c.changed(at: 0.6)
        #expect(c.state == .failed("full"))
        began = c.begin()
        #expect(began)
        c.failed("full", at: 3)
        #expect(c.due == 7)
        began = c.begin()
        #expect(began)
        c.succeeded()
        #expect(c.state == .saved)
    }
}
