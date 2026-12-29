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

    init(isTest: Bool) { if !isTest { write = Self.system } }

    /// Finds what has no transcript yet in this note. What failed is only tried again when asked.
    func look(at s: Session) {
        guard write != nil, !s.isReadOnly, app?.recorder.isOn(in: s) != true else { return }
        for r in s.recordings where r.transcript == nil && r.seconds > 0.5 && states[r.id] == nil {
            states[r.id] = .waiting
            queue.append((r.id, s))
        }
        go()
    }
    func tryAgain(_ r: Recording, in s: Session) { if case .failed = states[r.id] { states[r.id] = nil; look(at: s) } }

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
        func isOpen() -> Bool { app?.model.sessions[s.id] === s && s.recordings.contains { $0.id == id } }
        guard isOpen(), let app, let write, let r = s.recordings.first(where: { $0.id == id }) else { states[id] = nil; return }
        let sound = await Player.join(app.player.files(r, s))
        guard sound.missing < r.pieces.count else { states[id] = .failed("The sound could not be read."); return }
        states[id] = .working(0)
        do {
            let t = try await write(sound.item.asset) { [weak self] now in Task { @MainActor in if let self, self.states[id] != nil { self.states[id] = now } } }
            guard isOpen() else { states[id] = nil; return }
            let isKept = await s.setTranscript(t, of: id)
            states[id] = isKept || !isOpen() ? nil : .failed("The transcript could not be saved.")
        } catch { states[id] = isOpen() ? .failed(Self.reason(error)) : nil }
    }
    private static func reason(_ e: Error) -> String {
        if #available(iOS 26, *), case Listener.Problem.language = e { return "This iPad can't write down speech in your language." }
        if e is URLError || (e as NSError).domain == NSURLErrorDomain { return "Apple's speech model could not be downloaded. Connect to the internet once and try again." }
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
                    IconButton(name: "Copy Transcript", symbol: "doc.on.doc", tint: Theme.text) { UIPasteboard.general.string = transcript.text; app.tell("Transcript copied") }
                }
                IconButton(name: "Close Transcript", symbol: "xmark", tint: Theme.text) { app.transcripts.isShown = false }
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
        } else if r.transcript != nil {
            if isRead { message("The transcript could not be read. The recording is fine.") } else { ProgressView().padding(.top, 40) }
        } else {
            switch app.transcripts.states[r.id] {
            case .waiting: working("Waiting to start", nil)
            case .getting: working("Getting Apple's speech model. This happens once.", nil)
            case .working(let d): working("Writing down what was said", d)
            case .failed(let why):
                message(why)
                Button("Try Again") { app.transcripts.tryAgain(r, in: session) }.buttonStyle(.borderedProminent)
            case nil: message(app.recorder.isOn(in: session) ? "It is made when you stop recording." : "There is no transcript of this recording.")
            }
        }
    }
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
        if shown.isEmpty { Text("Not found").font(.callout).foregroundStyle(Theme.small).padding(.top, 40) }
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
                            .background(i == now ? Theme.tile.opacity(0.6) : .clear, in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityHint("Plays from here").accessibilityAddTraits(i == now ? .isSelected : [])
                        .contextMenu { Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = l.text } }
                    }
                }.padding(.bottom, 80)
            }
            .onChange(of: now) { _, n in if let n, !isSearching, app.player.isPlaying { withAnimation { reader.scrollTo(n, anchor: .center) } } }
        }
    }
}
