import Foundation
import Testing
@testable import NotesCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
@MainActor private let codec = InkCodec<String>(decode: { String(data: $0, encoding: .utf8) }, encode: { Data($0.utf8) })
/// Sound of so many frames. Each has its own number in it.
private func sound(_ frames: Range<Int>) -> Data { frames.reduce(Data()) { $0 + AACFrames.frame(Data([UInt8($1 & 255), UInt8($1 >> 8)] + Array(repeating: 7, count: 150 + $1 % 50))) } }

@MainActor private func note(_ d: MemoryDisk) async throws -> (NotesModel<String>, DocumentSession<String>) {
    let m = NotesModel<String>(disk: d, codec: codec)
    m.indexDelay = 1000
    await m.start()
    let made = await m.create(title: "Lecture")
    return (m, try #require(made))
}
private func record(_ n: Int, _ s: DocumentStore, id: RecordingID = RecordingID()) throws -> Recording {
    let r = Recording(id: id, name: "Recording 1", starts: [.init(date: t0, at: 0)])
    try s.writeAbout(r)
    for i in 1...n { try s.writeBit(sound((i - 1) * 100..<i * 100), i, of: r.id) }
    return r
}

@Suite struct RecordingTests {
    @Test func timesSkipPauses() {
        // 10 seconds, a pause of 100, 20 more.
        let r = Recording(name: "", starts: [.init(date: t0, at: 0), .init(date: t0 + 110, at: 10)], pieces: [.init(file: FileID(), seconds: 30, last: 1)])
        for (after, at) in [(-1.0, nil), (0, 0.0), (4, 4), (9.5, 9.5), (50, 10), (110, 10), (115, 15), (130, 30), (131, nil)] as [(Double, Double?)] {
            let t = r.time(of: t0 + after)
            #expect((t == nil) == (at == nil) && abs((t ?? 0) - (at ?? 0)) < 0.001, "\(after)")
        }
        #expect(Recording(name: "").time(of: t0) == nil)
    }

    @Test func framesAreCountedAndACutOneIsLeftOut() {
        let d = sound(0..<50)
        #expect(AACFrames.count(d) == (50, d.count))
        let cut = AACFrames.count(d.dropLast(20) as Data)
        #expect(cut.frames == 49)
        #expect(AACFrames.count(Data()).frames == 0 && AACFrames.count(Data([1, 2, 3, 4, 5, 6, 7, 8, 9])).frames == 0)
    }

    @Test func thePageFollowsUntilThePersonTurnsAway() {
        let a = PageID(), b = PageID(), c = PageID()
        var f = PageFollower(), shown = a
        func go(_ t: Double) -> PageID? { f.next(at: t) { $0 == shown } }
        f.set([.init(at: 20, page: b), .init(at: 5, page: a), .init(at: 30, page: c), .init(at: 40, page: a)])
        #expect(go(1) == nil)
        #expect(go(6) == nil)
        #expect(go(21) == b)
        shown = b
        #expect(go(22) == nil)
        shown = a      // the person looks back
        #expect(go(23) == nil && go(31) == nil)
        #expect(go(41) == nil, "already there")
        shown = c
        #expect(go(42) == nil)
        f.chosen()
        #expect(go(21) == b, "a place in the sound was chosen")
    }

    @Test func oldNotesOpenAndNotesWithoutRecordingsStayTheSame() throws {
        let m = Manifest(title: "Old", date: t0), d = try Coding.encode(m)
        #expect(!String(decoding: d, as: UTF8.self).contains("recordings"))
        #expect(try Coding.decode(Manifest.self, d) == m)
        var n = m
        n.recordings = [Recording(name: "R", starts: [.init(date: t0, at: 0)], pieces: [.init(file: FileID(), seconds: 3, last: 4)])]
        #expect(try Coding.decode(Manifest.self, try Coding.encode(n)) == n)
    }

    @MainActor @Test func soundIsJoinedAndTheWorkingFolderGoes() async throws {
        let d = MemoryDisk(), (m, s) = try await note(d), r = try record(5, s.store)
        #expect(await s.takeIn(r.id, isOver: false))
        #expect(s.recordings.count == 1 && s.recordings[0].pieces.map(\.last) == [5])
        let before = s.store.filePath(s.editor.files[0]), first = d.files[before]
        #expect(first == sound(0..<500))
        for i in 6...8 { try s.store.writeBit(sound((i - 1) * 100..<i * 100), i, of: r.id) }
        #expect(await s.takeIn(r.id, isOver: true))
        #expect(d.files[before] == first, "a lasting file never changes")
        #expect(s.recordings[0].pieces.map(\.last) == [5, 8] && abs(s.recordings[0].seconds - AACFrames.seconds(800)) < 0.001)
        #expect(!d.files.keys.contains { $0.contains("/recording/") })
        // Writing afterwards does not write the sound again.
        let changes = Set(s.editor.files.map(s.store.filePath))
        s.setDrawing("ink", on: s.current)
        #expect(await s.save())
        #expect(changes.isSubset(of: d.files.keys))
        #expect(await m.close(s.id))
        let again = await m.open(s.id)
        #expect(again?.recordings == s.recordings)
        #expect(try s.store.readFile(s.editor.files[1]) == sound(497..<800), "it begins with the end of the one before")
        #expect(s.recordings[0].pieces.map(\.lead) == [nil, 3])
    }

    /// Stopped at any step: everything recorded is there afterwards, once.
    @MainActor @Test func aCrashAtAnyStepLosesAndRepeatsNothing() async throws {
        let start = MemoryDisk(), (m, s) = try await note(start)
        _ = await m.close(s.id)
        let r = try record(6, s.store)
        var step = 0, finished = false
        while !finished, step < 60 {
            let d = MemoryDisk(start.files), one = NotesModel<String>(disk: d, codec: codec)
            one.indexDelay = 1000
            await one.start()
            let a = try #require(await one.open(s.id))
            d.cutAfter = step
            finished = await a.takeIn(r.id, isOver: true)
            d.cutAfter = nil
            let two = NotesModel<String>(disk: MemoryDisk(d.files), codec: codec)
            two.indexDelay = 1000
            await two.start()
            let b = try #require(await two.open(s.id))
            _ = await b.rescueRecordings(except: nil)
            #expect(b.recordings.count == 1 && b.recordings.first?.starts == r.starts, "step \(step)")
            let all = try b.recordings.flatMap(\.pieces).map { p in try b.store.readFile(try #require(b.editor.files.first { $0.id == p.file })) }.reduce(Data(), +)
            #expect(all == sound(0..<600), "step \(step)")
            step += 1
        }
        #expect(finished && step > 5)
    }

    @MainActor @Test func aCutOffBitAndALostAboutFileAreStillTakenIn() async throws {
        let d = MemoryDisk(), (_, s) = try await note(d), r = try record(3, s.store)
        for k in d.files.keys where k.hasSuffix("/3.aac") { d.files[k] = d.files[k]!.dropLast(1000) }
        for k in d.files.keys where k.hasSuffix("about.json") { d.files[k] = Data("no".utf8) }
        #expect(await s.rescueRecordings(except: r.id) == 0)
        #expect(await s.rescueRecordings(except: nil) == 1)
        #expect(s.recordings[0].seconds > AACFrames.seconds(290) && s.recordings[0].seconds < AACFrames.seconds(300))
        #expect(s.recordings[0].name == "Recovered recording" && s.recordings[0].time(of: t0) == nil)
    }

    @MainActor @Test func aBackupHoldsTheSoundAndADeletedOneGoes() async throws {
        let d = MemoryDisk(), (m, s) = try await note(d), r = try record(4, s.store)
        _ = await s.takeIn(r.id, isOver: true)
        s.renameRecording(r.id, "Cells")
        #expect(await s.save())
        let target = MemoryDisk(), snap = try BackupEngine(library: d, backup: target).run(now: t0)
        #expect(snap.problems.isEmpty)
        let new = MemoryDisk()
        _ = try BackupEngine(library: new, backup: target).restore(snap)
        let back = DocumentStore(disk: new, id: s.id), list = try back.open().manifest
        #expect(list.recordings?.map(\.name) == ["Cells"])
        #expect(try back.readFile(list.files[0]) == sound(0..<400))

        let path = s.store.filePath(s.editor.files[0])
        s.undo()
        #expect(s.recordings.count == 1, "undo does not take a recording away")
        s.removeRecording(r.id)
        #expect(s.recordings.isEmpty && s.editor.files.isEmpty)
        #expect(await s.save())
        #expect(d.files[path] != nil)
        #expect(try s.store.open().manifest.recordings == nil)
        _ = m
    }

    @MainActor @Test func aCopyOfAnEarlierVersionHasTheSound() async throws {
        let d = MemoryDisk(), (m, s) = try await note(d), r = try record(4, s.store)
        _ = await s.takeIn(r.id, isOver: true)
        _ = await m.close(s.id)
        let n = try #require(try s.store.versions().last)
        let copy = try #require(await m.openCopy(of: s.id, version: n))
        #expect(copy.recordings.count == 1)
        #expect(try copy.store.readFile(copy.editor.files[0]) == sound(0..<400))
    }

    /// What was said comes, goes and is made anew beside the sound, and never changes it.
    @MainActor @Test func aTranscriptNeverTouchesTheSound() async throws {
        let d = MemoryDisk(), (m, s) = try await note(d), r = try record(4, s.store), said = Transcript(lines: [.init(at: 1, end: 2, text: "Water is split.")])
        #expect(await s.takeIn(r.id, isOver: true))
        let path = s.store.filePath(s.editor.files[0])
        // The disk is full.
        d.cutAfter = 0
        #expect(await s.setTranscript(said, of: r.id) == false)
        d.cutAfter = nil
        #expect(s.recordings[0].transcript == nil && s.editor.files.count == 1)
        #expect(await s.setTranscript(said, of: r.id))
        s.renameRecording(r.id, "Cells")
        #expect(await m.close(s.id))
        let again = try #require(await m.open(s.id))
        #expect(await again.transcript(of: again.recordings[0]) == said)
        #expect(again.recordings[0].name == "Cells" && again.recordings[0].pieces == s.recordings[0].pieces)
        // It cannot be read any more, and a new one takes its place.
        let old = try #require(again.editor.files.first { $0.id == again.recordings[0].transcript })
        d.files[again.store.filePath(old)] = Data("no".utf8)
        #expect(await again.transcript(of: again.recordings[0]) == nil)
        #expect(await again.setTranscript(said, of: r.id))
        #expect(again.editor.files.count == 2 && !again.editor.files.contains(old))
        // Sound that was still in the working folder comes in, so what was written down is not all of it.
        for i in 5...6 { try again.store.writeBit(sound((i - 1) * 100..<i * 100), i, of: r.id) }
        #expect(await again.rescueRecordings(except: nil) == 1)
        #expect(again.recordings[0].transcript == nil && again.recordings[0].pieces.count == 2)
        #expect(d.files[path] == sound(0..<400))
        // Deleted while it is being written down.
        again.removeRecording(r.id)
        #expect(await again.setTranscript(said, of: r.id) == false)
        #expect(again.editor.files.isEmpty && again.recordings.isEmpty)
    }

    @MainActor @Test func closingWaitsForTheRecording() async throws {
        let d = MemoryDisk(), (m, s) = try await note(d), r = try record(2, s.store)
        s.isQuickNote = true
        s.onClose = { [weak s] in await s?.takeIn(r.id, isOver: true) }
        #expect(await m.close(s.id))
        #expect(try s.store.open().manifest.recordings?.count == 1, "a blank note with sound is not thrown away")
    }

    @MainActor @Test func lostListsStillFindTheSound() async throws {
        let d = MemoryDisk(), (_, s) = try await note(d), r = try record(4, s.store)
        _ = await s.takeIn(r.id, isOver: true)
        for k in d.files.keys where k.contains("manifest") { d.files[k] = nil }
        let o = try s.store.open()
        #expect(o.source == .rebuilt && abs((o.manifest.recordings?.first?.seconds ?? 0) - AACFrames.seconds(400)) < 0.001)
    }
}
