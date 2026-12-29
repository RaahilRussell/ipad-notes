import AVFoundation
import NotesCore
import PencilKit

/// One piece of a recording, ready to be played.
struct SoundFile: Sendable { let url: URL?, seconds: Double, lead: Double }

/// Plays a note's recordings, and tells the page which ink was there at each moment.
@MainActor @Observable final class Player {
    static let speeds: [Double] = [1, 1.25, 1.5, 2]
    private(set) var recording: Recording?
    private(set) var session: Session?
    private(set) var isPlaying = false
    private(set) var time = 0.0
    var speed = 1.0 { didSet { player.defaultRate = Float(speed); if isPlaying { player.rate = Float(speed) } } }
    /// Before the first Play, all the ink is shown as it is.
    private(set) var hasBegun = false

    @ObservationIgnored weak var app: AppState?
    @ObservationIgnored private let root: URL
    @ObservationIgnored private let isTest: Bool
    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var follower = PageFollower()
    @ObservationIgnored private var looking: Task<Void, Never>?
    @ObservationIgnored private var seeks = 0
    @ObservationIgnored private var opened = 0
    /// Play was tapped while the sound was still being opened.
    @ObservationIgnored private var waitsToPlay = false
    @ObservationIgnored private var ticks: Any?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(root: URL, isTest: Bool) {
        self.root = root
        self.isTest = isTest
        // Tests make no noise.
        player.isMuted = isTest
        player.automaticallyWaitsToMinimizeStalling = false
        ticks = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] t in MainActor.assumeIsolated { self?.tick(t.seconds) } }
        // Also hears of a call or headphones that were pulled out: the system pauses then.
        observers.append(NotificationCenter.default.addObserver(forName: AVPlayer.rateDidChangeNotification, object: player, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.rateChanged() } })
    }

    func isOpen(in s: Session) -> Bool { recording != nil && session === s }
    /// The recording that the ink on a page is compared with now. Nil if all of it is shown.
    func replay(in s: Session) -> Recording? { hasBegun && session === s ? recording : nil }
    var length: Double { recording?.seconds ?? 0 }

    func open(_ r: Recording, in s: Session, at t: Double = 0, plays: Bool = false) async {
        guard app?.recorder.isOn != true else { app?.tell("Stop recording first"); return }
        close()
        opened += 1
        let mine = opened, paths = files(r, s)
        (recording, session, time) = (r, s, t)
        let made = await Self.join(paths)
        guard mine == opened, recording?.id == r.id else { return }
        if made.missing > 0 { app?.model.notice = made.missing == r.pieces.count ? "This recording could not be read." : "A part of this recording could not be read. It is silent there." }
        player.replaceCurrentItem(with: made.item)
        lookThrough(r, s)
        // The person can have chosen a place or tapped Play already.
        if time > 0 { seek(to: time) }
        if plays || waitsToPlay { play() }
    }
    func files(_ r: Recording, _ s: Session) -> [SoundFile] {
        r.pieces.map { p in SoundFile(url: s.editor.files.first { $0.id == p.file }.map { root.appendingPathComponent(s.store.filePath($0)) }, seconds: p.seconds, lead: AACFrames.seconds(p.lead ?? 0)) }
    }
    /// One sound from all the files. They are read from disk as they are played, so the length does not matter.
    nonisolated static func join(_ files: [SoundFile]) async -> (item: AVPlayerItem, missing: Int) {
        let c = AVMutableComposition(), track = c.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var at = 0.0, missing = 0
        func time(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: CMTimeScale(AACFrames.rate)) }
        for (n, f) in files.enumerated() {
            // Each piece goes on a little into the next one, which takes over there.
            let start = time(at - f.lead)
            at += f.seconds
            let end = time(at - (n + 1 < files.count ? files[n + 1].lead : 0)), wanted = end - start
            var there = CMTime.zero
            if let u = f.url, case let a = AVURLAsset(url: u, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]),
               let sound = try? await a.loadTracks(withMediaType: .audio).first, let d = try? await a.load(.duration),
               (try? track?.insertTimeRange(CMTimeRange(start: .zero, duration: min(d, wanted)), of: sound, at: start)) != nil { there = min(d, wanted) } else { missing += 1 }
            if there < wanted { track?.insertEmptyTimeRange(CMTimeRange(start: start + there, duration: wanted - there)) }
        }
        let i = AVPlayerItem(asset: c)
        i.audioTimePitchAlgorithm = .timeDomain      // voices stay natural when faster
        return (i, missing)
    }
    func close() {
        guard recording != nil else { return }
        opened += 1
        (seeks, waitsToPlay) = (0, false)
        looking?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        (recording, session, isPlaying, hasBegun, time) = (nil, nil, false, false, 0)
        if !isTest { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        app?.canvas.replayChanged()
    }

    func play() {
        guard recording != nil, app?.recorder.isOn != true else { return }
        app?.video.quiet()
        if !isTest {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        guard player.currentItem != nil else { waitsToPlay = true; return }
        hasBegun = true
        follower.chosen()
        if time > length - 0.2 { seek(to: 0) }
        player.defaultRate = Float(speed)
        player.play()
        moved()
    }
    func pause() { waitsToPlay = false; player.pause() }
    func toggle() { if isPlaying { pause() } else { play() } }
    func skip(_ by: Double) { seek(to: time + by) }
    func seek(to t: Double) {
        guard recording != nil else { return }
        time = min(max(t, 0), length)
        hasBegun = true
        follower.chosen()
        guard player.currentItem != nil else { return moved() }
        seeks += 1
        let mine = seeks
        player.seek(to: CMTime(seconds: time, preferredTimescale: CMTimeScale(AACFrames.rate)), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in if let self, self.seeks == mine { self.seeks = 0 } }
        }
        moved()
    }
    private func tick(_ t: Double) {
        // The old place is still reported for a moment after choosing a new one.
        guard recording != nil, player.currentItem != nil, seeks == 0, t.isFinite else { return }
        // The very end is a little earlier or later than what was counted.
        let now = min(max(t, 0), length)
        if abs(now - time) > 0.01 { time = now; moved() }
    }
    private func rateChanged() {
        let on = player.rate != 0
        if isPlaying != on { isPlaying = on }
        // At the end, everything is there again.
        if !on, recording != nil, let i = player.currentItem, i.duration.isNumeric, player.currentTime() >= i.duration - CMTime(value: 1, timescale: 10) { time = length; moved() }
    }

    // MARK: The page

    private func moved() {
        guard let app, let s = session else { return }
        app.canvas.replayChanged()
        guard app.model.session === s, !s.isDrawing, !app.canvas.isEditing else { return }
        guard let p = follower.next(at: time, isShown: { $0 == s.current || s.seen.contains($0) }), s.editor.order.contains(p) else { return }
        app.canvas.finishEditing()
        Task { await s.show(p) }
    }
    /// Finds out which page was written on when. Pages that are not in memory are read, one at a time.
    private func lookThrough(_ r: Recording, _ s: Session) {
        looking = Task { [weak self] in
            var all: [PageFollower.Written] = []
            for p in s.editor.order {
                if Task.isCancelled { return }
                let isHere = s.editor.page(p) != nil, ink = s.drawing(p), ref = s.editor.ref(p), store = s.store
                all += await Task.detached(priority: .userInitiated) {
                    autoreleasepool { () -> [PageFollower.Written] in
                        var d = ink
                        if !isHere, let ref, ref.ink != nil, case .ready(let c) = store.load(ref) { d = c.ink.flatMap { try? PKDrawing(data: $0) } }
                        return (d?.strokes ?? []).compactMap { r.time(of: $0.path.creationDate) }.map { .init(at: $0, page: p) }
                    }
                }.value
            }
            guard let self, !Task.isCancelled else { return }
            self.follower.set(all)
            if self.isPlaying { self.moved() }
        }
    }

    /// The person tapped the page: goes to where the nearest ink was written. False if there is none, or it was not written during a recording.
    func hear(at p: CGPoint, on d: PKDrawing, in s: Session, reach: CGFloat) -> Bool {
        guard isOpen(in: s) else { return false }
        var best: (stroke: PKStroke, far: CGFloat)?
        for k in d.strokes where k.renderBounds.insetBy(dx: -reach, dy: -reach).contains(p) {
            let far = k.visiblePoints(every: 3).map { hypot(CGFloat($0.x) - p.x, CGFloat($0.y) - p.y) }.min() ?? .infinity
            if far <= reach, far < best?.far ?? .infinity { best = (k, far) }
        }
        guard let date = best?.stroke.path.creationDate else { return false }
        if let t = recording?.time(of: date) { seek(to: t); play(); return true }
        guard let other = s.recordings.last(where: { $0.time(of: date) != nil }), let t = other.time(of: date) else { app?.tell("Nothing was recorded when this was written"); return true }
        Task { await open(other, in: s, at: t, plays: true) }
        return true
    }

    func rename(_ r: Recording, _ name: String, in s: Session) {
        s.renameRecording(r.id, name)
        if recording?.id == r.id { recording?.name = name }
    }
    func delete(_ r: Recording, in s: Session) {
        if recording?.id == r.id { close() }
        s.removeRecording(r.id)
        app?.transcripts.forget(r.id)
    }
}
