import Foundation
import Synchronization
import Testing
@testable import NotesCore

private typealias Ink = [String]
/// Counts what was read, and can take its time over a page.
private final class Reader: Sendable {
    let read = Mutex<[Int]>([]), stopped = Mutex(0), most = Mutex((now: 0, ever: 0)), wait: Duration
    init(wait: Duration = .zero) { self.wait = wait }
    func text(_ page: Int) async -> String? {
        most.withLock { $0.now += 1; $0.ever = max($0.ever, $0.now) }
        defer { most.withLock { $0.now -= 1 } }
        do { try await Task.sleep(for: wait) } catch { stopped.withLock { $0 += 1 }; return nil }
        read.withLock { $0.append(page) }
        return page == 3 ? nil : page == 2 ? "" : "scanned zephyr\(page)"
    }
}
@MainActor private func model(_ d: MemoryDisk, _ r: Reader) async -> NotesModel<Ink> {
    let codec = InkCodec<Ink>(decode: { String(decoding: $0, as: UTF8.self).components(separatedBy: "|") }, encode: { Data($0.joined(separator: "|").utf8) })
    // Page 0 has words of its own. The others are pictures.
    let m = NotesModel(disk: d, codec: codec, pdfText: { _, p in p == 0 ? "typed words" : " \n" }, scanText: { _, p in await r.text(p) })
    m.indexDelay = 0.01
    m.scanRest = 0.05
    await m.start()
    return m
}
@MainActor private func until(_ what: () -> Bool) async -> Bool {
    for _ in 0..<400 { if what() { return true }; try? await Task.sleep(for: .milliseconds(10)) }
    return false
}
@MainActor private func scan(_ m: NotesModel<Ink>, pages: Int) async throws -> NotesModel<Ink>.Session {
    let f = FileRef(type: "pdf", name: "Scan")
    return try #require(await m.create(title: "Scan", pages: (0..<pages).map { Page(background: PDFBackground(file: f.id, page: $0)) }, files: [(f, Data([1]))]))
}

@MainActor @Suite struct ScanTests {
    @Test func scannedPagesAreReadOnce() async throws {
        let d = MemoryDisk(), r = Reader(), m = await model(d, r), s = try await scan(m, pages: 6)
        #expect(await until { m.search("zephyr5").count == 1 && r.read.withLock(\.count) == 5 })
        #expect(r.read.withLock { $0 } == [1, 2, 3, 4, 5], "in order, and not the page with words")
        #expect(r.most.withLock(\.ever) == 1, "one at a time")
        #expect(m.search("zephyr4").first?.page == s.editor.order[4] && m.search("zephyr4").first?.source == .pdf)
        #expect(m.pages(with: "scanned", in: s.id, similar: false).count == 3)
        // Writing on a page, or copying it, does not read it again.
        await s.show(s.editor.order[4])
        s.setDrawing(["ink"], on: s.current)
        _ = await s.save()
        try await Task.sleep(for: .milliseconds(300))
        #expect(r.read.withLock(\.count) == 5 && m.search("zephyr4").count == 1)
        #expect(await until { d.files["search-2.json"] != nil })
        await m.saveAll()
        try await Task.sleep(for: .milliseconds(200))
        // Neither does starting again. Only the page that failed gets another try.
        let again = Reader(), n = await model(d, again)
        #expect(n.search("zephyr1").count == 1)
        #expect(await until { again.read.withLock { !$0.isEmpty } })
        try await Task.sleep(for: .milliseconds(200))
        #expect(again.read.withLock { $0 } == [3])
    }

    @Test func nothingIsReadWhileSomeoneWrites() async throws {
        let d = MemoryDisk(), r = Reader(wait: .milliseconds(400)), m = await model(d, r), s = try await scan(m, pages: 3)
        #expect(await until { r.most.withLock(\.now) == 1 })
        s.isDrawing = true
        #expect(await until { r.stopped.withLock { $0 } == 1 }, "it stops half way")
        try await Task.sleep(for: .milliseconds(600))
        #expect(r.read.withLock(\.isEmpty) && r.most.withLock(\.now) == 0)
        s.isDrawing = false
        #expect(await until { m.search("zephyr1").count == 1 }, "and goes on afterwards")
    }

    /// An index from before scans were read keeps what it knows, and finds out which pages are scans.
    @Test func anOlderIndexLearnsAboutScans() async throws {
        let d = MemoryDisk(), r = Reader(), m = await model(d, r)
        _ = try await scan(m, pages: 3)
        #expect(await until { m.search("zephyr1").count == 1 && r.read.withLock(\.count) == 2 && d.files["search-2.json"] != nil })
        try await Task.sleep(for: .milliseconds(200))
        func strip(_ x: Any) -> Any {
            if var o = x as? [String: Any] { o["bare"] = nil; o["scans"] = nil; return o.mapValues(strip) }
            return (x as? [Any])?.map(strip) ?? x
        }
        let old = try Coding.encode(try Coding.decode(SearchIndex.self, d.files["search-2.json"]!))
        // The older one had no words for the scanned page either.
        let text = String(decoding: try JSONSerialization.data(withJSONObject: strip(try JSONSerialization.jsonObject(with: old))), as: UTF8.self).replacingOccurrences(of: "scanned zephyr1", with: "")
        d.files["search-2.json"] = Data(text.utf8)
        let again = Reader(), n = await model(d, again)
        #expect(n.search("typed").count == 1)
        #expect(await until { n.search("zephyr1").count == 1 })
        #expect(again.read.withLock { $0 }.first == 1)
    }
}
