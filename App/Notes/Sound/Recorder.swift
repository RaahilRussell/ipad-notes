import AVFoundation
import NotesCore
import UIKit

/// Records sound for one note. It goes on in other notes, in the library and with the screen locked, until it is stopped or the note's tab is closed.
@MainActor @Observable final class Recorder {
    enum Phase: Equatable { case off, starting, recording, paused(String?), saving }
    private(set) var phase = Phase.off
    private(set) var session: Session?
    private(set) var seconds = 0
    /// The microphone may not be used. The screen says how to change that.
    var isRefused = false

    @ObservationIgnored weak var app: AppState?
    @ObservationIgnored var source: any SoundSource
    @ObservationIgnored private var id: RecordingID?
    @ObservationIgnored private var writer: SoundWriter?
    @ObservationIgnored private var joining: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var rescuing: Task<Void, Never>?
    @ObservationIgnored private var joined = 0
    @ObservationIgnored private var run = 0
    @ObservationIgnored private var heard = Date()
    @ObservationIgnored private var wasInterrupted = false
    /// A call is still going on, so the microphone is not asked for.
    @ObservationIgnored private var isHeld = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// About 5 minutes. Then the bits are joined into one file, and the note's list gets one more line.
    @ObservationIgnored var bitsInPiece = 100

    init(source: any SoundSource) {
        self.source = source
        observe(AVAudioSession.interruptionNotification) { [weak self] n in
            let i = n.userInfo ?? [:], began = i[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            // Also if the system does not suggest it: a lecture goes on after a declined call.
            Task { @MainActor in if began { self?.interrupted() } else { self?.comeBack() } }
        }
        observe(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in Task { @MainActor in self?.startAgain() } }
    }
    private func observe(_ n: Notification.Name, _ f: @escaping @Sendable (Notification) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: nil, using: f))
    }

    var isOn: Bool { phase != .off }
    func isOn(in s: Session) -> Bool { isOn && session === s }

    func start(in s: Session) async {
        guard phase == .off, !s.isReadOnly else { return }
        phase = .starting
        // Or it could take this recording for one that was cut off.
        await rescuing?.value
        guard await source.mayRecord() else { phase = .off; isRefused = true; return }
        // The note may have been closed during the question.
        guard let app, app.model.sessions[s.id] === s else { phase = .off; return }
        app.player.close()
        app.ask.quiet()
        app.video.hold(true)
        let numbers = s.recordings.compactMap { $0.name.hasPrefix("Recording ") ? Int($0.name.dropFirst(10)) : nil }
        let r = Recording(name: "Recording \((numbers.max() ?? 0) + 1)")
        do {
            let w = try SoundWriter(store: s.store, about: r)
            w.told = { [weak self] t, bits in Task { @MainActor in self?.told(t, bits, r.id) } }
            w.failed = { [weak self] in Task { @MainActor in self?.couldNotSave(r.id) } }
            (writer, id, session, seconds, joined, run, wasInterrupted) = (w, r.id, s, 0, 0, 0, false)
            isHeld = false
            source.changed = { [weak self] in Task { @MainActor in self?.startAgain() } }
            try listen()
        } catch {
            source.stop()
            source.letGo()
            (writer, id, session, phase) = (nil, nil, nil, .off)
            app.model.notice = "Recording could not start. Another app may be using the microphone."
            return
        }
        // It is wanted now, even if nothing is written.
        s.isQuickNote = false
        s.onClose = { [weak self, weak s] in if let self, let s, self.isOn(in: s) { await self.stop() } }
        phase = .recording
        UIAccessibility.post(notification: .announcement, argument: "Recording")
        watch()
    }
    private func listen() throws {
        guard let writer else { return }
        heard = Date()
        let run = run
        try source.start { writer.add($0, at: $1, run: run) }
    }
    private func rest() {
        source.stop()
        run += 1
        writer?.pause(next: run)
    }
    private func told(_ t: Double, _ bits: Int, _ r: RecordingID) {
        guard r == id else { return }
        heard = Date()
        if seconds != Int(t) { seconds = Int(t) }
        guard bits - joined >= bitsInPiece, phase == .recording, let session else { return }
        joined = bits
        join(session, r)
    }
    private func join(_ s: Session, _ r: RecordingID) {
        let before = joining
        joining = Task { await before?.value; await s.takeIn(r, isOver: false) }
    }

    func pause(_ why: String? = nil) {
        guard phase == .recording else { return }
        rest()
        phase = .paused(why)
    }
    func goOn() {
        guard case .paused = phase else { return }
        wasInterrupted = false
        do { try listen(); phase = .recording } catch {
            source.stop()
            phase = .paused("The microphone is busy")
            wasInterrupted = true      // it is tried again when the person comes back
        }
    }
    /// Returns once the sound is in the note, with what was recorded. Nil if nothing was, or someone else stopped it.
    @discardableResult func stop() async -> Recording? {
        guard phase == .recording || isPaused, let s = session, let r = id, let w = writer else {
            while phase == .saving { try? await Task.sleep(for: .milliseconds(20)) }
            return nil
        }
        phase = .saving
        watching?.cancel()
        source.stop()
        source.letGo()
        let isWritten = await w.finish()
        await joining?.value
        let isIn = await s.takeIn(r, isOver: isWritten)
        if !isWritten { app?.model.notice = "Some of the recording could not be saved. Your iPad may be full." }
        else if !isIn { app?.model.notice = "The recording is on this iPad but not in the note yet. It is added when you open the note again." }
        else if s.recordings.contains(where: { $0.id == r }) { UIAccessibility.post(notification: .announcement, argument: "Recording saved") }
        s.onClose = nil
        (writer, id, session, joining, phase) = (nil, nil, nil, nil, .off)
        app?.transcripts.look(at: s)
        return s.recordings.first { $0.id == r }
    }
    var isPaused: Bool { if case .paused = phase { true } else { false } }

    /// A phone call, Siri, or another app that takes the microphone.
    func interrupted() {
        guard phase == .recording else { return }
        pause("Paused by a call or another app")
        wasInterrupted = true
        isHeld = true
    }
    /// The interruption is over, or the person is back in the app.
    func comeBack() { isHeld = false; if wasInterrupted, isPaused { goOn() } }
    /// Headphones came or went: the same recording goes on with the microphone there is now.
    func startAgain() {
        guard phase == .recording else { return }
        rest()
        do { try listen() } catch { phase = .paused("The microphone is busy"); wasInterrupted = true }
    }
    private func couldNotSave(_ r: RecordingID) {
        guard r == id, phase == .recording else { return }
        pause("Paused. It can't be saved")
        app?.model.notice = "The recording is paused because it can't be saved. Your iPad may be full. Tap the microphone to go on."
    }
    /// The system does not always say that the microphone has stopped.
    private func watch() {
        watching?.cancel()
        watching = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled else { return }
                if self.phase == .recording, Date().timeIntervalSince(self.heard) > 4 { self.startAgain() }
                else if self.wasInterrupted, self.isPaused, !self.isHeld { self.goOn() }
            }
        }
    }

    /// Sound from before a crash.
    func rescue(_ s: Session) async {
        let before = rescuing, t = Task { await before?.value; await lookForLost(s) }
        rescuing = t
        await t.value
    }
    private func lookForLost(_ s: Session) async {
        if await s.rescueRecordings(except: isOn(in: s) ? id : nil) > 0 { app?.model.notice = "A recording was cut off when the app stopped. What was recorded is in this note." }
    }
}
