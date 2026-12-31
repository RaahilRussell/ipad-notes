import NotesCore
import SwiftUI

/// The page, with the sidebar beside it, or below it when the iPad is upright. Closed, only the page is there.
/// A video goes above all of it, or beside it. Then the chat covers the page while it is wanted, because three things would be too small.
struct AskBeside<Content: View>: View {
    @Environment(AppState.self) private var app
    let session: Session
    /// Room for the floating bar of compact mode.
    let top: CGFloat
    /// Gets the width that is left for the page.
    @ViewBuilder let content: (_ width: CGFloat, _ isUnderVideo: Bool) -> Content
    /// The whole window. The keyboard does not change it, so typing never turns the layout around.
    @State private var window = CGSize.zero
    @State private var line = DragLine()
    @State private var videoLine = DragLine()
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        @Bindable var ask = app.ask
        GeometryReader { g in
            let all = window == .zero ? g.size : window, hasVideo = app.video.isOpen, isSmall = all.width < 700 || hasVideo, isBelow = all.height > all.width
            let now = ask.isOpen && !isSmall ? size(g.size, all, isBelow) : 0
            let place = hasVideo ? VideoLayout(room: (g.size.width, g.size.height - top), window: (all.width, all.height), wantsBeside: app.video.isBeside, isWide: app.video.isWide, hasChat: ask.isOpen, share: app.video.isBeside && VideoLayout.mayBeBeside(all.width, all.height) ? app.video.sideShare : app.video.share) : nil
            let isCovered = ask.isOpen && isSmall && place?.isBeside != true
            let outer = place?.isBeside == true ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            outer {
                if let place {
                    VideoPane(session: session, place: place, mayBeBeside: VideoLayout.mayBeBeside(all.width, all.height), window: all, line: videoLine, barsAreShown: app.barsAreShown)
                        .frame(width: place.isBeside ? place.width + VideoLayout.strip : nil)
                        .padding(.top, top)
                        .zIndex(1)
                        .transition(isCalm ? .opacity : .move(edge: place.isBeside ? .leading : .top).combined(with: .opacity))
                }
                // One layout for both, so that the page is never made again.
                let row = isBelow ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
                row {
                    // The page changes size once. Only the sidebar slides.
                    content(pageWidth(g.size.width, now, isBelow, place), place?.isBeside == false).accessibilityHidden(isCovered)
                    if now > 0 {
                        let part = isBelow ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
                        part {
                            bar(isBelow, now, g.size, all)
                            AskSidebar(session: session, isWide: isBelow).frame(width: isBelow ? nil : now, height: isBelow ? now : nil)
                        }
                        .padding(.top, isBelow ? 0 : top)
                        .transition(isCalm ? .opacity : .move(edge: isBelow ? .bottom : .trailing))
                    }
                }
                .overlay { if isCovered { AskSidebar(session: session, isWide: hasVideo && all.width >= 700, isCover: true).padding(.top, hasVideo ? 0 : top).transition(isCalm ? .opacity : .move(edge: .trailing)) } }
                .overlay(alignment: isBelow ? .bottom : .trailing) {
                    // Only this line follows the finger. The page and the website change once, on letting go.
                    DragLineView(line: line, edge: isBelow ? .bottom : .trailing)
                }
            }
            .overlay(alignment: place?.isBeside == true ? .leading : .top) {
                DragLineView(line: videoLine, edge: place?.isBeside == true ? .leading : .top).padding(.top, place?.isBeside == true ? 0 : top)
            }
        }
        .background { Color.clear.onGeometryChange(for: CGSize.self) { $0.size } action: { window = $0 }.ignoresSafeArea() }
        .sheet(item: $ask.sheet) { s in
            switch s {
            case .agree(let q): AskAgree(question: q)
            case .answer(let a): AnswerScreen(session: session, answer: a) { if window.width < 700 { ask.close() } else if app.video.isOpen { ask.tuck(true) } }
            case .preset(let p, let isNew): PresetScreen(preset: p, isNew: isNew)
            }
        }
        .onAppear { ask.shows(session.id) }
        .onDisappear { if app.model.session == nil, ask.isBusy { ask.dismiss() } }
        .onDisappear { if app.model.session == nil { app.video.leave() } }
        .onDisappear { if ask.sheet != nil { ask.sheet = nil } }
    }
    private func pageWidth(_ all: CGFloat, _ sidebar: CGFloat, _ isBelow: Bool, _ video: VideoLayout?) -> CGFloat {
        if let video { return video.isBeside ? all - video.width - VideoLayout.strip : all }
        return isBelow || sidebar == 0 ? all : all - sidebar - 20
    }
    private func size(_ room: CGSize, _ all: CGSize, _ isBelow: Bool) -> CGFloat {
        isBelow ? min(max(all.height * app.ask.share, 330), max(room.height - 200, 150)) : min(max(app.ask.width, 340), all.width / 2)
    }
    private func bar(_ isBelow: Bool, _ now: CGFloat, _ room: CGSize, _ all: CGSize) -> some View {
        Theme.panel.frame(width: isBelow ? nil : 20, height: isBelow ? 20 : nil)
            .overlay { Capsule().fill(Theme.small.opacity(0.55)).frame(width: isBelow ? 36 : 5, height: isBelow ? 5 : 36) }
            .contentShape(Rectangle())
            .modifier(DragsLine(line: line, at: { limited(now - (isBelow ? $0.translation.height : $0.translation.width), isBelow, all) }, ended: { v in
                let n = now - (isBelow ? v.translation.height : v.translation.width)
                // Dragged to the edge, it closes.
                if n < 160 { app.ask.close() } else { resize(limited(n, isBelow, all), isBelow, all) }
            }))
            .modifier(NotWhileWriting())
            .accessibilityElement().accessibilityLabel("Sidebar Size").accessibilityValue("\(Int(100 * now / max(isBelow ? all.height : all.width, 1))) percent").accessibilityAdjustableAction { d in resize(limited(now + (d == .increment ? 40 : -40), isBelow, all), isBelow, all) }
    }
    private func resize(_ n: CGFloat, _ isBelow: Bool, _ all: CGSize) {
        Task {
            await app.ask.strokeEnds()
            if isBelow { app.ask.share = n / all.height } else { app.ask.width = n }
        }
    }
    private func limited(_ n: CGFloat, _ isBelow: Bool, _ all: CGSize) -> CGFloat { isBelow ? min(max(n, 330), all.height * 0.6) : min(max(n, 340), all.width / 2) }
}

/// Where a bar is being dragged to. Only `DragLineView` reads it, so the page and the bars are not made again for every movement.
@MainActor @Observable final class DragLine { var at: CGFloat? }

struct DragLineView: View {
    let line: DragLine, edge: Edge
    var body: some View {
        let isFlat = edge == .top || edge == .bottom
        if let at = line.at { Rectangle().fill(Theme.accent).frame(width: isFlat ? nil : 3, height: isFlat ? 3 : nil).padding(Edge.Set(edge), at).allowsHitTesting(false) }
    }
}

struct DragsLine: ViewModifier {
    let line: DragLine
    var isOn = true
    let at: (DragGesture.Value) -> CGFloat, ended: (DragGesture.Value) -> Void
    /// Goes away by itself if the system ends the drag.
    @GestureState private var pull: CGFloat?
    func body(content: Content) -> some View {
        content.gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).updating($pull) { v, pull, _ in pull = at(v) }.onEnded(ended), including: isOn ? .all : .subviews)
            .onChange(of: pull) { _, new in line.at = new }
    }
}

/// The hand rests here while the Pencil writes beside it. Its own small view, so that a stroke never draws the sidebar again.
struct NotWhileWriting: ViewModifier {
    @Environment(AppState.self) private var app
    func body(content: Content) -> some View { content.allowsHitTesting(!app.ask.isWriting && !app.ask.isInBox) }
}

struct AskSidebar: View {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    let session: Session
    /// Below the page there is room for everything in one row.
    let isWide: Bool
    /// It lies over the page, in a narrow window.
    var isCover = false

    var body: some View {
        let ask = app.ask
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                title
                if isWide { AskPresets().padding(.leading, 8) } else { Spacer(minLength: 8) }
                // Claude and Gemini show in Safari's own view, which has a close button already.
                if ask.site.sendsByItself || isCover { IconButton(name: "Close Ask AI", symbol: "xmark", tint: Theme.text) { ask.close() } }
            }
            .padding(.leading, 14).padding(.trailing, 4).frame(minHeight: 48).modifier(NotWhileWriting())
            if !isWide { AskPresets().padding(.leading, 12).padding(.bottom, 6).modifier(NotWhileWriting()) }
            // Outside of that, because the Pencil may come here straight from the page.
            AskQuestion(isWide: isWide).padding(.horizontal, 12).padding(.bottom, 8)
            AskStrip().modifier(NotWhileWriting())
            AskSiteView(ask: ask, site: ask.site, reloads: ask.reloads, session: session)
                .overlay { if ask.site.sendsByItself { waiting } }
                .modifier(NotWhileWriting())
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .background { Theme.panel.ignoresSafeArea(edges: .bottom) }
        .animation(.easeOut(duration: 0.2), value: ask.phase)
        .animation(.easeOut(duration: 0.2), value: ask.hasCopy)
        .task { await ask.watchCopies() }
    }
    /// The website's name. It chooses another one, and has what is needed less often.
    private var title: some View {
        @Bindable var ask = app.ask
        return Menu {
            Picker("Website", selection: $ask.site) { ForEach(AskSite.allCases, id: \.self) { Text($0.name).tag($0) } }.pickerStyle(.inline).labelsHidden()
            if ask.site.sendsByItself { Toggle("Send in One Tap", isOn: $ask.sendsAtOnce) }
            Button("Add Copied Answer", systemImage: "doc.on.clipboard") { ask.offerCopy() }
            Button("New Button…", systemImage: "plus") { ask.sheet = .preset(AskPreset(name: "", words: ""), isNew: true) }
            let gone = AskPreset.usual.filter { u in !ask.presets.contains { $0.name == u.name } }
            if !gone.isEmpty { Button("Bring Back the Usual Buttons", systemImage: "arrow.uturn.backward") { ask.presets += gone } }
            Divider()
            Button(ask.site.sendsByItself ? "Reload" : "Start \(ask.site.name) Again", systemImage: "arrow.clockwise") { ask.reload() }
            Button("Open \(ask.site.name) Outside Notes", systemImage: "arrow.up.forward.app") { ask.takeOutside { openURL(ask.site.address) } }
        } label: {
            HStack(spacing: 4) { Text(ask.site.name).font(.headline); Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(Theme.small) }
                .foregroundStyle(Theme.text).frame(minHeight: Theme.button).contentShape(Rectangle())
        }
        .fixedSize().accessibilityLabel("Website and Options").accessibilityValue(ask.site.name)
    }
    /// Instead of an empty panel.
    @ViewBuilder private var waiting: some View {
        switch app.ask.load {
        case .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.panel).allowsHitTesting(false)
        case .failed:
            VStack(spacing: 12) {
                Text("\(app.ask.site.name) did not load. Your notes are fine.").font(.callout).foregroundStyle(Theme.small).multilineTextAlignment(.center)
                Button("Try Again") { app.ask.reload() }.mainButton()
            }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.panel)
        case .shown: EmptyView()
        }
    }
}

/// Your own question, typed or written by hand, and how many pages go along.
private struct AskQuestion: View {
    @Environment(AppState.self) private var app
    let isWide: Bool
    var body: some View {
        let now = app.ask
        @Bindable var ask = now
        let row = isWide ? AnyLayout(HStackLayout(alignment: .bottom, spacing: 10)) : AnyLayout(VStackLayout(spacing: 4))
        row {
            WritingBox(text: $ask.draft, hint: "Ask your own question", focus: ask.draftFocus, isBlocked: { [weak now] in now?.isWriting == true })
            HStack(spacing: 8) {
                Menu {
                    Picker("Pages That Go Along", selection: $ask.pages) { ForEach(AskPages.choices, id: \.self) { Text(AskPages.name($0)).tag($0) } }.pickerStyle(.inline)
                } label: {
                    HStack(spacing: 5) { Image(systemName: "doc"); Text(AskPages.name(ask.pages)); Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(Theme.small) }
                        .font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).frame(minHeight: Theme.button).contentShape(Rectangle())
                }
                .fixedSize().accessibilityLabel("Pages That Go Along").accessibilityValue(AskPages.name(ask.pages))
                if !isWide { Spacer(minLength: 0) }
                Button(name(ask)) {
                    // The keyboard goes, so that the answer can be seen.
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    ask.askDraft()
                }
                .mainButton().disabled(ask.isBusy || ask.isInBox || ask.draftIsEmpty && ask.pages == 0)
            }
            .modifier(NotWhileWriting())
        }
    }
    /// Says what the tap does. Without a question nothing is sent.
    private func name(_ ask: AskAI) -> String {
        guard ask.draftIsEmpty, ask.pages > 0 else { return ask.oneTap ? "Ask" : "Copy" }
        return (ask.oneTap ? "Add " : "Copy ") + (ask.pages > 1 ? "Pictures" : "Picture")
    }
}

/// The buttons that ask. Holding one changes it.
struct AskPresets: View {
    @Environment(AppState.self) private var app
    /// Set for a circled part. Then there is nothing to edit here.
    var pick: ((AskPreset) -> Void)?
    var body: some View {
        let ask = app.ask
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(ask.presets) { p in
                    let b = Button { if let pick { pick(p) } else { ask.ask(p) } } label: {
                        Pill(name: p.name)
                    }.buttonStyle(.plain)
                    if pick != nil { b } else {
                        b.accessibilityHint("Asks about this page").contextMenu {
                            Button("Change Before Asking", systemImage: "square.and.pencil") { ask.write(p) }
                            Button("Edit…", systemImage: "pencil") { ask.sheet = .preset(p, isNew: false) }
                            Button("Move Left", systemImage: "arrow.left") { ask.move(p, by: -1) }.disabled(p == ask.presets.first)
                            Button("Move Right", systemImage: "arrow.right") { ask.move(p, by: 1) }.disabled(p == ask.presets.last)
                            Button("Delete", systemImage: "trash", role: .destructive) { ask.remove(p) }
                        }
                    }
                }
            }.padding(.trailing, 12)
        }
        .frame(minHeight: Theme.button).fixedSize(horizontal: false, vertical: true).disabled(ask.isBusy)
    }
}

/// What is on its way, or what can be added. It is there only when there is something to say.
private struct AskStrip: View {
    @Environment(AppState.self) private var app
    @State private var isLarge = false
    var body: some View {
        let ask = app.ask
        if ask.phase != .none || ask.hasCopy {
            HStack(spacing: 10) {
                if ask.hasCopy, [.none, .sent, .attached].contains(ask.phase) {
                    Text(ask.copyIsLink ? "Copied a link. Paste a video to play it with your notes." : "Copied. Add it to your note?").frame(maxWidth: .infinity, alignment: .leading)
                    PasteButton(payloadType: String.self) { all in Task { @MainActor in ask.pasted(all.first) } }.buttonBorderShape(.capsule).tint(Theme.accent)
                    IconButton(name: "Dismiss", symbol: "xmark", tint: Theme.small) { ask.forgetCopy() }
                } else {
                    if let q = ask.question, let first = q.pictures.last, ask.phase != .sent {
                        Button { isLarge = true } label: { Image(uiImage: first).resizable().scaledToFit().frame(height: 40).clipShape(RoundedRectangle(cornerRadius: 4)).overlay { RoundedRectangle(cornerRadius: 4).stroke(Theme.small.opacity(0.3), lineWidth: 1) } }
                            .buttonStyle(.plain).accessibilityLabel("See what goes along")
                            .popover(isPresented: $isLarge) { AskPicture(question: q).frame(width: 420, height: 560) }
                    }
                    says(ask).frame(maxWidth: .infinity, alignment: .leading)
                    if ask.phase != .sent { IconButton(name: ask.phase == .sending ? "Stop" : "Dismiss", symbol: ask.phase == .sending ? "stop.fill" : "xmark", tint: Theme.small) { ask.dismiss() } }
                }
            }
            .font(.footnote).foregroundStyle(Theme.text).padding(.leading, 10).padding(.vertical, 4).frame(minHeight: 52).background(Theme.background, in: RoundedRectangle(cornerRadius: Theme.corner)).padding(.horizontal, 12).padding(.bottom, 8).transition(.opacity).onChange(of: ask.question?.id) { isLarge = false }
        }
    }
    private func says(_ ask: AskAI) -> some View {
        HStack(spacing: 8) {
            if ask.isBusy { ProgressView() }
            Text(ask.says ?? "").frame(maxWidth: .infinity, alignment: .leading)
            switch ask.phase {
            case .ready: button(ask.oneTap ? "Send" : "Copy") { ask.again() }
            case .copied: button("Copy Again") { ask.copy() }
            case .stopped(_, mayRetry: true): button(ask.isGap ? "Continue Anyway" : "Try Again") { ask.again() }
            default: EmptyView()
            }
        }
    }
    private func button(_ name: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Pill(name: name, tint: Theme.accent, fill: Theme.accent.opacity(0.14))
        }.buttonStyle(.plain)
    }
}

private struct AskPicture: View {
    let question: AskAI.Question
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !question.words.isEmpty { Text(question.words).font(.callout).foregroundStyle(Theme.text) }
                ForEach(Array(question.pictures.enumerated()), id: \.offset) { Image(uiImage: $0.element).resizable().scaledToFit().border(Theme.small.opacity(0.3)).accessibilityLabel("A picture of the page") }
            }.padding(16)
        }
    }
}

/// Before the first time something is sent by itself.
private struct AskAgree: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let question: AskAI.Question
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                Text("What you see here goes to ChatGPT, and nothing else from your notes. From now on, the buttons send at once.").font(.callout).foregroundStyle(Theme.small).padding(.horizontal, 16).padding(.top, 8)
                AskPicture(question: question)
            }
            .background(Theme.background)
            .navigationTitle("Send this to ChatGPT?").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Send") { app.ask.agreed() } }
            }
        }
    }
}

private struct PresetScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State var preset: AskPreset
    let isNew: Bool
    var body: some View {
        let isDone = ![preset.name, preset.words].contains { $0.allSatisfy(\.isWhitespace) }
        NavigationStack {
            Form {
                Section("Name") { TextField("Such as Explain simply", text: $preset.name) }
                Section { WritingBox(text: $preset.words, hint: "What it asks about the page", height: 150).listRowInsets(EdgeInsets()) } header: { Text("Question") } footer: { Text("The pages you chose go along, at least the open one.") }
            }
            .navigationTitle(isNew ? "New Button" : "Edit Button").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { app.ask.save(preset) }.disabled(!isDone || app.ask.isInBox) }
            }
        }
    }
}

/// Beside what was circled: a question, or one of the buttons.
struct AskBox: View {
    @Environment(AppState.self) private var app
    @State private var words = ""
    let ask: (String) -> Void
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                WritingBox(text: $words, hint: "Ask about this part", startsFocused: true)
                Button("Ask") { ask(words) }.buttonStyle(.borderedProminent).disabled(app.ask.isBusy || app.ask.isInBox || words.allSatisfy(\.isWhitespace))
            }
            // What was typed goes along with a button.
            AskPresets { ask($0.words + " " + words) }.modifier(NotWhileWriting())
            if app.ask.isBusy { Text("The last question is still on its way").font(.footnote).foregroundStyle(Theme.small) }
        }
        .padding(12).frame(width: 400).foregroundStyle(Theme.text)
    }
}

extension AppState {
    /// Opens the question box beside something circled on a page.
    func askBox(about r: CGRect, on p: PageID, in c: UIView, at place: CGRect) {
        var top = c.window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        guard let top else { return }
        let v = UIHostingController(rootView: AnyView(EmptyView()))
        v.rootView = AnyView(AskBox { [weak self, weak v] words in v?.dismiss(animated: true) { self?.ask.ask(words, circled: r, on: p) } }.environment(self).tint(Theme.accent))
        v.sizingOptions = .preferredContentSize
        v.modalPresentationStyle = .popover
        v.view.backgroundColor = Theme.panelUI
        v.popoverPresentationController?.sourceView = c
        v.popoverPresentationController?.sourceRect = place
        top.present(v, animated: true)
    }
}
