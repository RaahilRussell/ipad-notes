import NotesCore
import SwiftUI

/// Starts and stops recording, in the editor's bar and in the Options menu.
struct RecordButton: View {
    @Environment(AppState.self) private var app
    let session: Session, inMenu: Bool
    /// With a word beside it, where there is room.
    var isWide = false
    var tint = Theme.barIcon
    var body: some View {
        let on = app.recorder.isOn(in: session), name = on ? "Stop Recording" : "Record Sound"
        if inMenu {
            Button(name, systemImage: on ? "stop.circle" : "mic") { tap(on) }.disabled(session.isReadOnly)
        } else if isWide {
            Button { tap(on) } label: {
                HStack(spacing: 6) {
                    Image(systemName: on ? "stop.fill" : "mic.fill").font(.system(size: 14, weight: .semibold))
                    Text(on ? "Stop" : "Record").font(.footnote.weight(.semibold))
                }
                .foregroundStyle(on ? .white : tint).padding(.horizontal, 12).frame(height: 34).background(on ? Theme.danger : tint.opacity(0.16), in: Capsule())
                .padding(.horizontal, 4).frame(height: Theme.button).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : []).disabled(session.isReadOnly).opacity(session.isReadOnly ? 0.35 : 1)
        } else {
            IconButton(name: name, symbol: on ? "stop.fill" : "mic", selected: on, tint: tint) { tap(on) }.disabled(session.isReadOnly).opacity(session.isReadOnly ? 0.35 : 1)
        }
    }
    private func tap(_ on: Bool) {
        Task {
            if on { await app.finishRecording(); return }
            // One microphone, so one recording. The other one is saved first.
            if app.recorder.isOn { await app.recorder.stop() }
            await app.recorder.start(in: session)
            if app.recorder.isOn(in: session) { app.tell("Recording. Keep writing, and tap Stop when you are done") }
        }
    }
}

/// Whatever there is to show about sound in this note: recording, playing, or a way to its recordings.
struct SoundStrip: View {
    @Environment(AppState.self) private var app
    let session: Session
    var body: some View {
        if app.recorder.isOn(in: session) { RecordingStrip() }
        else if app.player.isOpen(in: session) { PlayingStrip(session: session) }
        else if !session.recordings.isEmpty { 
            HStack(spacing: 0) {
                Button { if let r = session.recordings.last { Task { await app.player.open(r, in: session, plays: true) } } } label: {
                    Label("Play Recording", systemImage: "play.fill").font(.callout).foregroundStyle(Theme.text).padding(.leading, 16).padding(.trailing, 8).frame(height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                RecordingsButton(session: session)
            }.card()
        }
    }
}

/// What an open note needs for sound, apart from the strip.
struct SoundCare: ViewModifier {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    let session: Session
    func body(content: Content) -> some View {
        @Bindable var recorder = app.recorder
        content.task { await app.recorder.rescue(session); app.transcripts.look(at: session) }
        .onDisappear { if app.player.isOpen(in: session) { app.player.close() } }
        .alert("The microphone is off for Notes", isPresented: $recorder.isRefused) {
            Button("Not Now", role: .cancel) {}
            Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }
        } message: { Text("To record sound, open Settings, choose Notes, and turn on Microphone.") }
    }
}

func clock(_ s: Double) -> String {
    let n = Int(max(0, s)), rest = String(format: "%02d", n % 60)
    return n < 3600 ? "\(n / 60):\(rest)" : "\(n / 3600):\(String(format: "%02d", n / 60 % 60)):\(rest)"
}
/// For VoiceOver.
private func spoken(_ s: Double) -> String { Duration.seconds(Int(s)).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)) }

private struct RecordingStrip: View {
    @Environment(AppState.self) private var app
    var body: some View {
        let r = app.recorder, paused = r.isPaused
        HStack(spacing: 0) {
            Circle().fill(paused ? Theme.small : Theme.danger).frame(width: 10, height: 10).padding(.horizontal, 14).accessibilityHidden(true)
            Text(clock(Double(r.seconds))).font(.callout.monospacedDigit()).accessibilityLabel("\(paused ? "Paused" : "Recording"), \(spoken(Double(r.seconds)))")
            if case .paused(let why) = r.phase { Text(why ?? "Paused").font(.footnote).foregroundStyle(Theme.small).lineLimit(1).padding(.leading, 10) }
            Group {
                if r.phase == .saving { ProgressView().frame(width: 88, height: 44) } else {
                    IconButton(name: paused ? "Go On Recording" : "Pause Recording", symbol: paused ? "mic" : "pause.fill", tint: Theme.text) { if paused { r.goOn() } else { r.pause() } }
                    Button { Task { await app.finishRecording() } } label: {
                        Label("Stop", systemImage: "stop.fill").font(.callout.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 34).background(Theme.danger, in: Capsule()).padding(.horizontal, 6).frame(height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Stop Recording")
                }
            }.padding(.leading, 6)
        }.foregroundStyle(Theme.text).frame(height: 48).card()
    }
}

private struct PlayingStrip: View {
    @Environment(AppState.self) private var app
    let session: Session
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { buttons; PlayingTime().frame(minWidth: 260, idealWidth: 300, maxWidth: 340); rest }
            VStack(spacing: 0) { PlayingTime().padding(.horizontal, 8); HStack(spacing: 0) { buttons; Spacer(minLength: 0); rest } }.frame(maxWidth: 340)
        }.padding(.horizontal, 4).card().padding(.horizontal, 12)
    }
    @ViewBuilder private var buttons: some View {
        let p = app.player
        IconButton(name: "Back 10 Seconds", symbol: "gobackward.10", tint: Theme.text) { p.skip(-10) }
        IconButton(name: p.isPlaying ? "Pause" : "Play", symbol: p.isPlaying ? "pause.fill" : "play.fill", tint: Theme.text) { p.toggle() }
        IconButton(name: "Forward 10 Seconds", symbol: "goforward.10", tint: Theme.text) { p.skip(10) }
    }
    @ViewBuilder private var rest: some View {
        @Bindable var p = app.player
        Menu {
            Picker("Speed", selection: $p.speed) { ForEach(Player.speeds, id: \.self) { Text(label($0)).tag($0) } }
        } label: { Text(label(p.speed)).font(.footnote.monospacedDigit().bold()).foregroundStyle(Theme.text).frame(width: 52, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel("Speed").accessibilityValue(label(p.speed))
        IconButton(name: "Transcript", symbol: "text.quote", selected: app.transcripts.isShown, tint: Theme.text) { withAnimation(.easeOut(duration: 0.2)) { app.transcripts.isShown.toggle() } }
        RecordingsButton(session: session)
        IconButton(name: "Close Recording", symbol: "xmark", tint: Theme.text) { p.close() }
    }
    private func label(_ s: Double) -> String { s.formatted(.number.precision(.fractionLength(0...2))) + "×" }
}

/// The only part that changes many times a second.
private struct PlayingTime: View {
    @Environment(AppState.self) private var app
    var body: some View {
        let p = app.player
        HStack(spacing: 8) {
            Text(clock(p.time)).frame(minWidth: 40, alignment: .trailing)
            Slider(value: Binding { p.time } set: { p.seek(to: $0) }, in: 0...max(p.length, 0.1)).accessibilityLabel("Place in the recording").accessibilityValue(spoken(p.time))
            Text(clock(p.length)).foregroundStyle(Theme.small).frame(minWidth: 40, alignment: .leading)
        }.font(.footnote.monospacedDigit()).foregroundStyle(Theme.text).frame(height: 44)
    }
}

private struct RecordingsButton: View {
    let session: Session
    @State private var isShown = false
    var body: some View {
        Button { isShown = true } label: {
            Image(systemName: "list.bullet").font(.system(size: 18, weight: .medium)).frame(width: 44).foregroundStyle(Theme.text).frame(height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("Recordings")
        .popover(isPresented: $isShown) { RecordingsList(session: session) { isShown = false }.frame(minWidth: 320, idealWidth: 380, minHeight: 200, idealHeight: 320) }
    }
}

private struct RecordingsList: View {
    @Environment(AppState.self) private var app
    let session: Session, done: () -> Void
    @State private var named: Recording?
    @State private var name = ""
    @State private var gone: Recording?
    var body: some View {
        List(session.recordings) { r in
            HStack(spacing: 0) {
                Button { Task { await app.player.open(r, in: session, plays: true) }; done() } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.name).font(.body).foregroundStyle(app.player.recording?.id == r.id ? Theme.accent : Theme.text)
                        Text([r.date?.formatted(date: .abbreviated, time: .shortened), clock(r.seconds)].compactMap { $0 }.joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.small)
                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint("Plays it")
                Menu {
                    Button("Rename", systemImage: "pencil") { name = r.name; named = r }
                    Button("Delete", systemImage: "trash", role: .destructive) { gone = r }
                } label: { Image(systemName: "ellipsis").foregroundStyle(Theme.text).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("More for \(r.name)").disabled(session.isReadOnly)
            }
        }
        .listStyle(.plain)
        .alert("Rename", isPresented: Binding { named != nil } set: { if !$0 { named = nil } }, presenting: named) { r in
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Done") { let n = name.trimmingCharacters(in: .whitespaces); if !n.isEmpty { app.player.rename(r, n, in: session) } }
        }
        .alert("Delete “\(gone?.name ?? "")”?", isPresented: Binding { gone != nil } set: { if !$0 { gone = nil } }, presenting: gone) { r in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { app.player.delete(r, in: session); if session.recordings.isEmpty { done() } }
        } message: { _ in Text("The sound is deleted. What you wrote stays.") }
    }
}

/// Shown anywhere else in the app while a note is being recorded, so that it is never forgotten.
struct RecordingElsewhere: View {
    @Environment(AppState.self) private var app
    var body: some View {
        if app.recorder.isOn, let s = app.recorder.session, app.model.session !== s {
            HStack(spacing: 0) {
                Circle().fill(app.recorder.isPaused ? Theme.small : Theme.danger).frame(width: 10, height: 10).padding(.horizontal, 14).accessibilityHidden(true)
                Button { app.canvas.finishEditing(); Task { await app.model.open(s.id) } } label: {
                    Text("\(app.recorder.isPaused ? "Paused" : "Recording") in “\(s.editor.title)”  \(clock(Double(app.recorder.seconds)))").font(.callout.monospacedDigit()).foregroundStyle(Theme.text).lineLimit(1).frame(height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint("Opens the note")
                IconButton(name: "Stop Recording", symbol: "stop.fill", tint: Theme.danger) { Task { await app.recorder.stop() } }
            }.card().frame(maxWidth: 480)
        }
    }
}
