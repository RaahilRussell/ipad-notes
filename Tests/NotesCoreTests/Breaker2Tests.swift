import Foundation
import Testing
@testable import NotesCore
private typealias Ink = [String]
@MainActor @Suite struct Breaker2Tests {
    @Test func anEveningThenCleared() async throws {
        let codec = InkCodec<Ink>(decode: { String(decoding: $0, as: UTF8.self).components(separatedBy: "|") }, encode: { Data($0.joined(separator: "|").utf8) })
        let d = MemoryDisk(), m = NotesModel(disk: d, codec: codec); m.indexDelay = 1000; await m.start()
        let s = try #require(await m.create(title: "x")), p = s.current
        s.setDrawing(["heading"], on: p); await m.saveAll()
        s.setDrawing(["heading", "50 minutes of notes"], on: p); await m.saveAll()
        s.setDrawing(nil, on: p); await m.saveAll()
        s.setDrawing(["stray"], on: p); #expect(await m.close(s.id))
        _ = await m.open(s.id)
        var seen: [Ink] = []
        for v in try s.store.versions() { let r = try #require(try s.store.version(v)).pages[0]
            if case .ready(let c) = s.store.load(r) { seen.append(c.ink.flatMap(codec.decode) ?? []) } }
        print("VERSIONS", seen, "on disk anywhere:", d.files.contains { Sealed.open($0.value).map { String(decoding: $0, as: UTF8.self).contains("50 minutes") } ?? false })
    }
}
