import AVFoundation
import NotesCore
import SwiftUI
import UIKit

/// Has every recording written down, one after another, once it is over. The sound is kept whatever happens here.
@MainActor @Observable final class Transcripts {
    enum State: Equatable { case waiting, getting, working(Double), failed(String) }
    typealias Write = @Sendable (_ sound: AVAsset, _ told: @escaping @Sendable (State) -> Void) async throws -> Transcript
    private(set) var states: [RecordingID: State] = [:]
    /// Whether the panel beside the note is open.
    var isShown = false

    @ObservationIgnored weak var app: AppState?
    /// Nil if nothing is written down, as in most tests.
    @ObservationIgnored var write: Write?
    @ObservationIgnored private var queue: [(id: RecordingID, session: Session)] = []
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var work: (id: RecordingID, task: Task<Transcript, Error>)?
    /// Asked for although some of the sound is gone.
    @ObservationIgnored private var partial: Set<RecordingID> = []
    /// How often the app was left. The system can stop the work then, and that is not a failure.
    @ObservationIgnored private var leaves = 0
    @ObservationIgnored private var isCutOff = false

    init(isTest: Bool) { if !isTest, #available(iOS 26, *) { write = Self.system } }

    /// Finds what has no transcript yet in this note. What failed is only tried again when asked.
    func look(at s: Session) {
        guard write != nil, !s.isReadOnly, app?.recorder.isOn(in: s) != true else { return }
        let there = Set(s.editor.files.map(\.id))
        for r in s.recordings where r.transcript.map(there.contains) != true && r.seconds > 0.5 && states[r.id] == nil { add(r.id, s) }
    }
    private func add(_ id: RecordingID, _ s: Session) {
        states[id] = .waiting
        queue.append((id, s))
        go()
    }
    /// Also for a transcript that cannot be read. The new one takes its place.
    func tryAgain(_ r: Recording, in s: Session) {
        guard write != nil, !s.isReadOnly else { return }
        switch states[r.id] {
        case .failed(let why):
            if why == Self.isPart { partial.insert(r.id) }
            add(r.id, s)
        case nil: add(r.id, s)
        default: break
        }
    }
    /// The recording was deleted.
    func forget(_ id: RecordingID) {
        queue.removeAll { $0.id == id }
        states[id] = nil
        if work?.id == id { work?.task.cancel() }
    }
    func left() { leaves += 1 }
    /// Starts again what was cut off while the app was away.
    func comeBack() {
        guard isCutOff, let app else { return }
        isCutOff = false
        for s in app.model.sessions.values { look(at: s) }
    }

    private func go() {
        guard running == nil, !queue.isEmpty else { return }
        running = Task { [weak self] in
            // A little longer after leaving the app. What does not get done is started again when the note is opened.
            var more = UIBackgroundTaskIdentifier.invalid
            more = UIApplication.shared.beginBackgroundTask(withName: "Transcript") { UIApplication.shared.endBackgroundTask(more); more = .invalid }
            while let self, !self.queue.isEmpty { let next = self.queue.removeFirst(); await self.one(next.id, next.session) }
            if more != .invalid { UIApplication.shared.endBackgroundTask(more) }
            self?.running = nil
            self?.go()
        }
    }
    private func one(_ id: RecordingID, _ s: Session) async {
        guard isOpen(id, s), let app, let write, let r = s.recordings.first(where: { $0.id == id }) else { return drop(id, s) }
        let before = leaves, sound = await Player.join(app.player.files(r, s))
        guard isOpen(id, s) else { return drop(id, s) }
        guard sound.missing < r.pieces.count else { states[id] = .failed("The sound could not be read."); return }
        // It may only be on its way from iCloud. Kept now, the transcript would lack those minutes for good.
        guard sound.missing == 0 || partial.contains(id) else { states[id] = .failed(Self.isPart); return }
        states[id] = .working(0)
        let asset = sound.item.asset
        let t = Task { try await write(asset) { [weak self] now in Task { @MainActor in self?.told(now, id, s) } } }
        work = (id, t)
        let made = await t.result
        work = nil
        guard isOpen(id, s) else { return drop(id, s) }
        switch made {
        case .success(let t):
            // More of the sound came in meanwhile, so this is not all of it.
            guard s.recordings.first(where: { $0.id == id })?.pieces == r.pieces else { return add(id, s) }
            let isKept = await s.setTranscript(t, of: id)
            if isKept || !isOpen(id, s) { drop(id, s) } else { states[id] = .failed("The transcript could not be saved.") }
        case .failure where leaves != before:
            states[id] = nil
            if UIApplication.shared.applicationState == .active { look(at: s) } else { isCutOff = true }
        case .failure(let e): states[id] = .failed(Self.reason(e))
        }
    }
    private func isOpen(_ id: RecordingID, _ s: Session) -> Bool { app?.model.sessions[s.id] === s && s.recordings.contains { $0.id == id } }
    private func told(_ now: State, _ id: RecordingID, _ s: Session) {
        guard work?.id == id else { return }
        // Nobody would get it, and others may be waiting.
        if isOpen(id, s) { states[id] = now } else { work?.task.cancel() }
    }
    /// It is done, or its note was closed. The note may be open again by now, and then this one is made for that.
    private func drop(_ id: RecordingID, _ s: Session) {
        states[id] = nil
        if let now = app?.model.sessions[s.id], now !== s { look(at: now) }
    }
    private static let isPart = "Part of the sound can't be read now. Try Again writes down the rest."
    private static let noModel = "Apple's speech model could not be downloaded. Connect to the internet once and try again."
    private static func reason(_ e: Error) -> String {
        if #available(iOS 26, *), case Listener.Problem.language = e { return "This iPad can't write down speech in your language." }
        if #available(iOS 26, *), case Listener.Problem.model = e { return noModel }
        if e is URLError || (e as NSError).domain == NSURLErrorDomain { return noModel }
        return "It did not work this time. The recording is fine."
    }
    private static let system: Write = { sound, told in
        guard #available(iOS 26, *) else { throw CocoaError(.featureUnsupported) }
        guard let l = await Listener.language() else { throw Listener.Problem.language }
        return try await Listener.write(sound, language: l, getting: { told(.getting) }, done: { told(.working($0)) })
    }
}

/// What was said, beside the note. A tap on a line plays from there.
struct TranscriptPanel: View {
    @Environment(AppState.self) private var app
    let session: Session
    @State private var transcript: Transcript?
    @State private var isRead = false
    @State private var search = ""

    var body: some View {
        let id = app.player.recording?.id, r = session.recordings.first { $0.id == id }
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Transcript").font(.headline)
                    if let r { Text(r.name).font(.footnote).foregroundStyle(Theme.small).lineLimit(1) }
                }
                Spacer(minLength: 8)
                if let transcript, !transcript.lines.isEmpty {
                    IconButton(name: "Copy Transcript", symbol: "doc.on.doc", tint: Theme.text) { AskAI.copyOut(transcript.text); app.tell("Transcript copied") }
                }
                IconButton(name: "Close Transcript", symbol: "xmark", tint: Theme.text) { withAnimation(.easeOut(duration: 0.2)) { app.transcripts.isShown = false } }
            }
            if let r { content(r) }
        }
        .padding(14).frame(width: 340).frame(maxHeight: .infinity, alignment: .top).background(Theme.panel).foregroundStyle(Theme.text)
        .task(id: r?.transcript) {
            (transcript, isRead) = (nil, false)
            if let r { transcript = await session.transcript(of: r) }
            isRead = true
        }
    }
    @ViewBuilder private func content(_ r: Recording) -> some View {
        if let t = transcript {
            if t.lines.isEmpty { message("No words were heard in this recording.") } else {
                TextField("Search transcript", text: $search).textFieldStyle(.roundedBorder).autocorrectionDisabled()
                TranscriptLines(transcript: t, shown: t.matches(search), isSearching: !search.isEmpty)
            }
        } else if r.transcript != nil, app.transcripts.states[r.id] == nil {
            if isRead {
                message("The transcript could not be read. The recording is fine.")
                if app.transcripts.write != nil, !session.isReadOnly { again(r) }
            } else { ProgressView().padding(.top, 40) }
        } else {
            switch app.transcripts.states[r.id] {
            case .waiting: working("Waiting to start", nil)
            case .getting: working("Getting Apple's speech model. This happens once.", nil)
            case .working(let d): working("Writing down what was said", d)
            case .failed(let why):
                message(why)
                again(r)
            case nil: message(app.transcripts.write == nil ? "Transcripts need iPadOS 26. The recording is fine." : "There is no transcript of this recording.")
            }
        }
    }
    private func again(_ r: Recording) -> some View { Button("Try Again") { app.transcripts.tryAgain(r, in: session) }.mainButton() }
    private func message(_ s: String) -> some View { Text(s).font(.callout).foregroundStyle(Theme.small).multilineTextAlignment(.center).padding(.top, 40).padding(.horizontal, 8) }
    private func working(_ s: String, _ d: Double?) -> some View {
        VStack(spacing: 12) {
            if let d { ProgressView(value: d) } else { ProgressView() }
            Text(s).font(.callout).foregroundStyle(Theme.small).multilineTextAlignment(.center)
        }.padding(.top, 40).padding(.horizontal, 8)
    }
}

private struct TranscriptLines: View {
    @Environment(AppState.self) private var app
    let transcript: Transcript, shown: [Int], isSearching: Bool
    var body: some View {
        let now = app.player.hasBegun ? transcript.line(at: app.player.time) : nil
        if shown.isEmpty { Text("Nothing found").font(.callout).foregroundStyle(Theme.small).padding(.top, 40) }
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(shown, id: \.self) { i in
                        let l = transcript.lines[i]
                        Button { app.player.seek(to: l.at); app.player.play() } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(clock(l.at)).font(.footnote.monospacedDigit()).foregroundStyle(Theme.small).frame(minWidth: 38, alignment: .trailing)
                                Text(l.text).font(.callout).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 8).padding(.horizontal, 6).frame(minHeight: 44)
                            .background(i == now ? Theme.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: Theme.corner)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityHint("Plays from here").accessibilityAddTraits(i == now ? .isSelected : [])
                        .contextMenu { Button("Copy", systemImage: "doc.on.doc") { AskAI.copyOut(l.text) } }
                    }
                }.padding(.bottom, 80)
            }
            .onChange(of: now) { _, n in if let n, !isSearching, app.player.isPlaying { withAnimation { reader.scrollTo(n, anchor: .center) } } }
        }
    }
}
