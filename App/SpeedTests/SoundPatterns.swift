import AVFoundation
import NotesCore
import PencilKit
import SwiftUI
import XCTest
@testable import Notes

/// Recording and playing, in the real screens, with a made-up tone in place of the microphone and no sound from the Mac.
/// The tone is 300 Hz in its first second and 50 Hz higher in each second after that, so any moment of a recording can be recognized.
@MainActor final class SoundPatterns: XCTestCase {
    private var window: UIWindow?, app: AppState!, library = ""

    override func setUp() async throws {
        library = UUID().uuidString
        app = await makeApp()
        show(app)
    }
    override func tearDown() async throws {
        await app.recorder.stop()
        app.player.close()
        window?.isHidden = true
        window = nil
    }
    private func makeApp() async -> AppState {
        setenv("NOTES_TEST_LIBRARY", library, 1)
        let a = AppState()
        a.model.indexDelay = 1000
        a.checksSpelling = false
        await a.start()
        return a
    }
    private func show(_ a: AppState, width: CGFloat? = nil) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        window?.isHidden = true
        window = UIWindow(windowScene: scene)
        if let width { window!.frame.size.width = width }
        window!.rootViewController = UIHostingController(rootView: RootView().environment(a))
        window!.makeKeyAndVisible()
    }
    private var root: URL { URL.applicationSupportDirectory.appendingPathComponent("Tests/\(library)") }
    private func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    private func until(_ s: Double = 5, _ what: () -> Bool) async -> Bool {
        for _ in 0..<Int(s * 50) { if what() { return true }; await pause(0.02) }
        return what()
    }
    private func picture(_ name: String) {
        guard let w = window else { return }
        let i = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
        let a = XCTAttachment(image: i)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        let to = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../build/sound").standardizedFileURL
        try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
        try? i.pngData()?.write(to: to.appending(path: "\(name).png"))
    }
    private func word(_ x: CGFloat, _ y: CGFloat, _ date: Date, marker: Bool = false) -> PKStroke {
        let w: CGFloat = marker ? 26 : 5
        let p = (0..<40).map { i in PKStrokePoint(location: CGPoint(x: x + CGFloat(i) * 4, y: y + (marker ? 0 : 14 * sin(CGFloat(i) * 0.7))), timeOffset: Double(i) * 0.01, size: CGSize(width: w, height: w), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2) }
        return PKStroke(ink: PKInk(marker ? .marker : .pen, color: marker ? .systemYellow : .black), path: PKStrokePath(controlPoints: p, creationDate: date))
    }
    /// Counts how often the sound goes up and down around a moment.
    private func pitch(_ files: [SoundFile], at t: Double) async throws -> Double {
        let i = await Player.join(files).item, track = try await i.asset.loadTracks(withMediaType: .audio)[0]
        let r = try AVAssetReader(asset: i.asset), out = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
        r.add(out)
        r.timeRange = CMTimeRange(start: CMTime(seconds: t - 0.2, preferredTimescale: 44_100), duration: CMTime(seconds: 0.4, preferredTimescale: 44_100))
        r.startReading()
        var all: [Int16] = []
        while let b = out.copyNextSampleBuffer(), let d = b.dataBuffer { var x = [Int16](repeating: 0, count: d.dataLength / 2); _ = x.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(d, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }; all += x }
        XCTAssertNil(r.error)
        guard all.count > 4000 else { return 0 }
        return Double(zip(all, all.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count) * 44_100 / Double(all.count)
    }
    private func tone(_ second: Int) -> Double { 300 + 50 * Double(second % 20) }
    private func files(_ r: Recording, _ s: Session) -> [SoundFile] { app.player.files(r, s) }

    // MARK: Recording

    func testRecordWritePauseAndPlay() async throws {
        await app.quickNote(in: nil)
        let s = try XCTUnwrap(app.model.session), first = s.current
        let early = word(80, 80, Date().addingTimeInterval(-60))
        s.setDrawing(PKDrawing(strokes: [early]), on: first)
        app.recorder.bitsInPiece = 1      // joins every 3 seconds instead of every 5 minutes
        await app.recorder.start(in: s)
        XCTAssertEqual(app.recorder.phase, .recording)
        let began = Date()
        await pause(1.2)
        let a = word(80, 200, Date())
        s.setDrawing(PKDrawing(strokes: [early, a]), on: first)
        app.undo(s); app.redo(s)
        XCTAssertEqual(s.drawing(first)?.strokes.count, 2, "undo works while recording")
        picture("recording")
        await pause(3)
        app.addPage(to: s, at: 1)
        let turned = await until { s.current != first && s.states[s.current]?.canEdit == true }
        XCTAssertTrue(turned)
        let second = s.current, b = word(80, 300, Date())
        s.setDrawing(PKDrawing(strokes: [b]), on: second)
        await pause(0.5)
        app.recorder.pause()
        let atPause = Date()
        picture("paused")
        await pause(1.5)
        let inPause = word(80, 400, Date())
        s.setDrawing(PKDrawing(strokes: [b, inPause]), on: second)
        app.recorder.goOn()
        let wentOn = Date()
        await pause(1.5)
        let c = word(80, 500, Date())
        s.setDrawing(PKDrawing(strokes: [b, inPause, c]), on: second)
        await pause(1)
        let ended = Date()
        await app.recorder.stop()
        XCTAssertEqual(app.recorder.phase, .off)

        XCTAssertEqual(s.recordings.count, 1)
        let r = try XCTUnwrap(s.recordings.first)
        // How long it really went on, by the clock. A busy Mac makes the waits above longer.
        let clock = atPause.timeIntervalSince(began) + ended.timeIntervalSince(wentOn)
        print("PATTERN | recorded \(r.seconds) s, by the clock \(clock) s")
        XCTAssertEqual(r.seconds, clock, accuracy: 0.5)
        XCTAssertEqual(r.starts.count, 2)
        XCTAssertGreaterThan(r.pieces.count, 1)
        XCTAssertEqual(r.seconds, 7.2, accuracy: 0.9)
        XCTAssertNil(r.time(of: early.path.creationDate))
        let ta = try XCTUnwrap(r.time(of: a.path.creationDate)), tb = try XCTUnwrap(r.time(of: b.path.creationDate)), tc = try XCTUnwrap(r.time(of: c.path.creationDate))
        XCTAssertEqual(ta, 1.2, accuracy: 0.3)
        XCTAssertEqual(tc - tb, 2, accuracy: 0.4, "the pause does not count")
        XCTAssertEqual(try XCTUnwrap(r.time(of: inPause.path.creationDate)), r.starts[1].at, accuracy: 0.01)
        XCTAssertGreaterThan(atPause, r.starts[0].date)
        // The tone tells which second it is, on both sides of each seam and of the pause.
        for t in [0.5, 1.5, 2.5, 3.5, 4.5, 5.5] { let p = try await pitch(files(r, s), at: t); XCTAssertEqual(p, tone(Int(t)), accuracy: 20, "at \(t)") }
        let left = try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Documents/\(s.id)").path)
        XCTAssertEqual(left?.contains("recording"), false)

        // Playing: later ink is faint, the page turns by itself, and nothing in the note changes.
        await s.show(first)
        await app.model.saveAll()
        let was = [first, second].map { s.drawing($0)?.dataRepresentation() }, revision = s.editor.currentManifest.revision
        _ = await until { self.app.canvas.canvas?.drawing.strokes.count == 2 }
        await app.player.open(r, in: s)
        XCTAssertEqual(app.canvas.canvas?.replay.isHidden, true, "nothing is faint before Play")
        app.player.play()
        let faint = await until { self.app.canvas.canvas?.replay.hiddenCount == 1 }
        XCTAssertTrue(faint, "the ink from before the recording stays, the other is faint")
        picture("playing-first")
        let clear = await until { self.app.player.time > ta && self.app.canvas.canvas?.replay.hiddenCount == 0 }
        XCTAssertTrue(clear)
        XCTAssertEqual(app.player.time, ta, accuracy: 0.4)
        let went = await until(8) { s.current == second }
        XCTAssertTrue(went, "the page follows")
        XCTAssertEqual(app.player.time, tb, accuracy: 0.5)
        // Looking back at the first page stays there.
        await s.show(first)
        app.player.speed = 2
        await pause(1)
        XCTAssertEqual(s.current, first)
        let over = await until(8) { !self.app.player.isPlaying }
        XCTAssertTrue(over)
        XCTAssertEqual(app.player.time, r.seconds, accuracy: 0.1)
        app.player.close()
        await app.model.saveAll()
        XCTAssertEqual([first, second].map { s.drawing($0)?.dataRepresentation() }, was)
        XCTAssertEqual(s.editor.currentManifest.revision, revision, "playing saves nothing")
    }

    func testReplayLooksRightAndATapGoesToTheWord() async throws {
        await app.model.create(title: "Look", paper: Paper(style: .lined))
        let s = try XCTUnwrap(app.model.session), p = s.current, t0 = Date().addingTimeInterval(-100)
        let ink = PKDrawing(strokes: [word(80, 200, t0 + 1), word(80, 300, t0 + 3), word(80, 300, t0 + 7, marker: true), word(80, 400, t0 + 9), word(80, 500, t0 - 50)])
        s.setDrawing(ink, on: p)
        let r = try await makeRecording(12, in: s, began: t0)
        _ = await until { self.app.canvas.canvas?.drawing.strokes.count == 5 }
        await pause(0.8)
        picture("replay-before")
        await app.player.open(r, in: s)
        for (t, n) in [(0.5, 4), (5.0, 2), (8.0, 1), (12.0, 0)] {
            app.player.seek(to: t)
            let right = await until { self.app.canvas.canvas?.replay.hiddenCount == n }
            XCTAssertTrue(right, "\(n) faint at \(t), not \(app.canvas.canvas?.replay.hiddenCount ?? -1)")
            await pause(0.5)
            picture("replay-\(Int(t))")
        }
        XCTAssertTrue(app.player.hear(at: CGPoint(x: 120, y: 300), on: ink, in: s, reach: 14))
        XCTAssertTrue([3.0, 7.0].contains { abs(app.player.time - $0) < 0.1 })
        XCTAssertTrue(app.player.hear(at: CGPoint(x: 120, y: 200), on: ink, in: s, reach: 14))
        XCTAssertEqual(app.player.time, 1, accuracy: 0.1)
        XCTAssertFalse(app.player.hear(at: CGPoint(x: 600, y: 900), on: ink, in: s, reach: 14))
        // Undo and new writing while it plays.
        app.player.seek(to: 5)
        s.setDrawing(PKDrawing(strokes: Array(ink.strokes.dropLast(2)) + [word(300, 600, Date())]), on: p)
        let one = await until { self.app.canvas.canvas?.replay.hiddenCount == 1 }
        XCTAssertTrue(one, "new writing is not faint")
        XCTAssertEqual(app.canvas.canvas?.drawing.strokes.count, 4)
        s.change { $0.edit(p) { $0.paper.color = .dark } }
        await pause(0.6)
        picture("dark")
        XCTAssertEqual(app.canvas.canvas?.replay.hiddenCount, 1)
        // Narrow window.
        show(app, width: 500)
        await pause(0.5)
        await app.player.open(r, in: s, at: 5)
        await pause(0.5)
        picture("narrow")
        // Through several pages under one another.
        app.scrollsPages = true
        show(app)
        let there = await until { (self.app.canvas.stack?.canvases.first?.drawing.strokes.count ?? 0) == 4 }
        XCTAssertTrue(there)
        await app.player.open(r, in: s)
        app.player.seek(to: 5)
        let both = await until { self.app.canvas.stack?.canvases.first?.replay.hiddenCount == 1 }
        XCTAssertTrue(both)
        picture("scrolling")
        app.scrollsPages = false
    }
    /// Sound made without waiting for it.
    private func makeRecording(_ seconds: Int, in s: Session, began: Date) async throws -> Recording {
        await pause(0.5)      // the note looks for lost recordings when it opens
        let r = Recording(name: "Recording 1"), w = try SoundWriter(store: s.store, about: r)
        for i in 0..<seconds { w.add(ToneSource.tone(from: i * 48_000, count: 48_000, rate: 48_000), at: began + Double(i)) }
        let done = await w.finish(), isIn = await s.takeIn(r.id, isOver: true)
        XCTAssertTrue(done && isIn)
        return try XCTUnwrap(s.recordings.first { $0.id == r.id })
    }

    func testAnHour() async throws {
        await app.quickNote(in: nil)
        let s = try XCTUnwrap(app.model.session), began = Date().addingTimeInterval(-3600)
        let r = try await makeRecording(3600, in: s, began: began)
        XCTAssertEqual(r.seconds, 3600, accuracy: 0.2)
        XCTAssertLessThan(r.pieces.count, 14)
        let sizes = s.editor.files.map { f in (try? root.appendingPathComponent(s.store.filePath(f)).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        print("PATTERN | an hour: \(sizes.reduce(0, +) / 1_000_000) MB in \(sizes.count) files, largest \(sizes.max() ?? 0)")
        XCTAssertEqual(Double(sizes.reduce(0, +)) * 8 / 3600, 64_000, accuracy: 8_000)
        XCTAssertLessThan(sizes.max() ?? 0, 5_000_000)
        for t in [10.5, 599.5, 1800.5, 3590.5] { let p = try await pitch(files(r, s), at: t); XCTAssertEqual(p, tone(Int(t)), accuracy: 20, "at \(t)") }
        let start = Date()
        await app.player.open(r, in: s, at: 3300, plays: true)
        let plays = await until { self.app.player.time > 3300.3 }
        XCTAssertTrue(plays)
        print("PATTERN | an hour opens and plays from 55:00 after \(String(format: "%.2f", Date().timeIntervalSince(start))) s")
        app.player.close()
        // A stroke later does not write the sound again.
        func dates() -> [Date?] { s.editor.files.map { f in try? root.appendingPathComponent(s.store.filePath(f)).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate } }
        let before = dates()
        s.setDrawing(PKDrawing(strokes: [word(80, 80, Date())]), on: s.current)
        let saved = await s.save()
        XCTAssertTrue(saved)
        XCTAssertEqual(dates(), before)
    }

    // MARK: What can go wrong

    func testCallsHeadphonesAndARefusal() async throws {
        await app.quickNote(in: nil)
        let s = try XCTUnwrap(app.model.session), source = try XCTUnwrap(app.recorder.source as? ToneSource)
        source.isAllowed = false
        await app.recorder.start(in: s)
        XCTAssertTrue(app.recorder.isRefused && app.recorder.phase == .off)
        await pause(0.6)
        picture("refused")
        app.recorder.isRefused = false
        source.isAllowed = true
        source.isBroken = true
        await app.recorder.start(in: s)
        XCTAssertEqual(app.recorder.phase, .off)
        XCTAssertNotNil(app.model.notice)
        app.model.notice = nil
        source.isBroken = false
        await app.recorder.start(in: s)
        await pause(1)
        func call(_ type: AVAudioSession.InterruptionType, _ o: AVAudioSession.InterruptionOptions = []) {
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(), userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue, AVAudioSessionInterruptionOptionKey: o.rawValue])
        }
        call(.began)
        let paused = await until { self.app.recorder.isPaused }
        XCTAssertTrue(paused)
        picture("call")
        await pause(0.5)
        call(.ended, .shouldResume)
        let on = await until { self.app.recorder.phase == .recording }
        XCTAssertTrue(on)
        await pause(1)
        source.changed?()      // other headphones
        await pause(1)
        XCTAssertEqual(app.recorder.phase, .recording)
        // A pause by the person is not ended by coming back to the app.
        app.recorder.pause()
        app.recorder.comeBack()
        XCTAssertTrue(app.recorder.isPaused)
        await app.recorder.stop()
        let r = try XCTUnwrap(s.recordings.first)
        XCTAssertEqual(r.starts.count, 3)
        XCTAssertEqual(r.seconds, 3, accuracy: 0.6)
    }

    func testACrashInTheMiddle() async throws {
        await app.quickNote(in: nil)
        let s = try XCTUnwrap(app.model.session)
        await app.recorder.start(in: s)
        await pause(7.5)
        // Another app on the same files sees what a restart would.
        let copy = library + "-after"
        try FileManager.default.copyItem(at: root, to: root.deletingLastPathComponent().appendingPathComponent(copy))
        await app.recorder.stop()
        let old = library
        library = copy
        let again = await makeApp()
        XCTAssertNotNil(again.model.library.entries[s.id], "a blank note with a recording stays")
        app = again
        show(again)
        await again.model.open(s.id)
        let found = await until { again.model.session?.recordings.isEmpty == false }
        XCTAssertTrue(found)
        let r = try XCTUnwrap(again.model.session?.recordings.first)
        XCTAssertGreaterThan(r.seconds, 7.5 - 3.6)
        print("PATTERN | crash at 7.5 s kept \(r.seconds) s")
        XCTAssertEqual(r.name, "Recording 1")
        let told = await until { again.model.notice != nil }
        XCTAssertTrue(told)
        library = old
    }

    func testOtherNotesClosingAndTheList() async throws {
        await app.model.create(title: "Biology")
        let s = try XCTUnwrap(app.model.session)
        await app.recorder.start(in: s)
        await pause(0.8)
        await app.model.goHome()
        await pause(0.5)
        XCTAssertEqual(app.recorder.phase, .recording, "it goes on in the library")
        picture("library")
        await app.model.create(title: "Other")
        await pause(0.5)
        picture("other-note")
        let closed = await app.model.close(s.id)
        XCTAssertTrue(closed)
        XCTAssertEqual(app.recorder.phase, .off)
        await app.model.open(s.id)
        let back = try XCTUnwrap(app.model.session)
        XCTAssertEqual(back.recordings.count, 1)
        await pause(0.5)
        picture("has-recordings")
        await app.recorder.start(in: back)
        await pause(0.5)
        await app.recorder.stop()
        XCTAssertEqual(back.recordings.map(\.name), ["Recording 1", "Recording 2"])
        app.player.rename(back.recordings[0], "Cells", in: back)
        await app.player.open(back.recordings[1], in: back)
        app.player.delete(back.recordings[1], in: back)
        XCTAssertNil(app.player.recording)
        XCTAssertEqual(back.recordings.map(\.name), ["Cells"])
        XCTAssertEqual(back.editor.files.count, 1)
    }

    /// Each recording is written down by itself. A failure, a deletion or closing the note never touches the sound.
    func testTranscripts() async throws {
        let lines = [Transcript.Line(at: 0.5, end: 2, text: "Good morning everyone."), .init(at: 3, end: 5, text: "Water is split, and oxygen is released."), .init(at: 8, end: 10, text: "This will be on the exam.")]
        var fails = true
        let asked = expectation(description: "asked"); asked.assertForOverFulfill = false
        app.transcripts.write = { sound, told in
            told(.getting)
            let d = try await sound.load(.duration).seconds
            XCTAssertEqual(d, 12, accuracy: 0.3)
            asked.fulfill()
            try await Task.sleep(for: .milliseconds(200))
            if await MainActor.run(body: { fails }) { throw URLError(.notConnectedToInternet) }
            return Transcript(lines: lines, language: "en_US")
        }
        await app.model.create(title: "Biology", paper: Paper(style: .lined))
        let s = try XCTUnwrap(app.model.session), t0 = Date().addingTimeInterval(-60)
        s.setDrawing(PKDrawing(strokes: [word(80, 300, t0 + 3.5), word(80, 500, t0 + 9)]), on: s.current)
        let r = try await makeRecording(12, in: s, began: t0)
        app.transcripts.look(at: s)
        await fulfillment(of: [asked], timeout: 10)
        let failed = await until { if case .failed(let w)? = self.app.transcripts.states[r.id] { w.contains("internet") } else { false } }
        XCTAssertTrue(failed)
        await app.player.open(r, in: s)
        XCTAssertEqual(app.player.length, 12, accuracy: 0.2, "the sound still plays")
        app.transcripts.isShown = true
        await pause(0.5); picture("transcript-failed")
        fails = false
        app.transcripts.tryAgain(r, in: s)
        let made = await until { s.recordings.first?.transcript != nil }
        XCTAssertTrue(made)
        app.player.seek(to: 4); await pause(0.6); picture("transcript")
        let read = await s.transcript(of: s.recordings[0])
        XCTAssertEqual(read?.lines, lines)
        XCTAssertEqual(s.editor.files.count, 2)
        // A tap on a word plays what was said then.
        XCTAssertTrue(app.player.hear(at: CGPoint(x: 120, y: 300), on: s.drawing(s.current)!, in: s, reach: 14))
        XCTAssertEqual(app.player.time, 3.5, accuracy: 0.2)
        let plays = await until { self.app.player.isPlaying }
        XCTAssertTrue(plays)
        app.player.rename(s.recordings[0], "Cells", in: s)
        XCTAssertNotNil(s.recordings[0].transcript)
        // Closed and opened again.
        app.player.close()
        let closed = await app.model.close(s.id); XCTAssertTrue(closed)
        await app.model.open(s.id)
        let back = try XCTUnwrap(app.model.session), again = await back.transcript(of: back.recordings[0])
        XCTAssertEqual(again?.lines, lines)
        await pause(0.4); picture("play-button")
        app.player.delete(back.recordings[0], in: back)
        XCTAssertEqual(back.editor.files.count, 0, "the transcript goes with its recording")
    }
    /// Start and stop with the buttons' own code: the recording is ready to play right away.
    func testStoppingOffersTheRecording() async throws {
        app.transcripts.write = { _, _ in Transcript(lines: []) }
        await app.model.create(title: "Lecture")
        let s = try XCTUnwrap(app.model.session)
        await pause(0.6); picture("record-button")
        await app.recorder.start(in: s)
        await pause(1.5); picture("recording")
        XCTAssertNil(app.transcripts.states.first, "not before it is over")
        await app.finishRecording()
        XCTAssertTrue(app.player.isOpen(in: s))
        XCTAssertFalse(app.player.isPlaying)
        let made = await until { s.recordings.first?.transcript != nil }
        XCTAssertTrue(made)
        app.transcripts.isShown = true
        await pause(0.5); picture("stopped")
        // The note is closed while a second one is being written down.
        app.transcripts.write = { _, _ in try await Task.sleep(for: .seconds(1)); return Transcript(lines: []) }
        await app.recorder.start(in: s); await pause(1.2); await app.finishRecording()
        app.player.close()
        let closed = await app.model.close(s.id); XCTAssertTrue(closed)
        await pause(1.5)
        XCTAssertTrue(app.transcripts.states.isEmpty)
        await app.model.open(s.id)
        let back = try XCTUnwrap(app.model.session)
        XCTAssertEqual(back.recordings.count, 2)
        let both = await until { back.recordings.allSatisfy { $0.transcript != nil } }
        XCTAssertTrue(both, "it is made when the note is opened again")
    }
}
