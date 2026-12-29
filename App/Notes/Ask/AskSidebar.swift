import NotesCore
import SwiftUI

/// The page, with the sidebar beside it, or below it when the iPad is upright. Closed, only the page is there.
struct AskBeside<Content: View>: View {
    @Environment(AppState.self) private var app
    let session: Session
    /// Room for the floating bar of compact mode.
    let top: CGFloat
    @ViewBuilder let content: Content
    /// The whole window. The keyboard does not change it, so typing never turns the layout around.
    @State private var window = CGSize.zero
    /// Goes away by itself if the system ends the drag.
    @GestureState private var pull: CGFloat?

    var body: some View {
        @Bindable var ask = app.ask
        GeometryReader { g in
            let all = window == .zero ? g.size : window, isSmall = all.width < 700, isBelow = all.height > all.width
            let now = ask.isOpen && !isSmall ? size(g.size, all, isBelow) : 0
            // One layout for both, so that the page is never made again.
            let row = isBelow ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            row {
                content.accessibilityHidden(ask.isOpen && isSmall)
                if now > 0 {
                    bar(isBelow, now, g.size, all)
                    AskSidebar(session: session, isWide: isBelow).padding(.top, isBelow ? 0 : top).frame(width: isBelow ? nil : now, height: isBelow ? now : nil)
                }
            }
            .overlay { if ask.isOpen, isSmall { AskSidebar(session: session, isWide: false).padding(.top, top) } }
            .overlay(alignment: isBelow ? .bottom : .trailing) {
                // Only this line follows the finger. The page and the website change once, on letting go.
                if let pull { Rectangle().fill(Theme.accent).frame(width: isBelow ? nil : 3, height: isBelow ? 3 : nil).padding(isBelow ? .bottom : .trailing, pull).allowsHitTesting(false) }
            }
        }
        .background { Color.clear.onGeometryChange(for: CGSize.self) { $0.size } action: { window = $0 }.ignoresSafeArea() }
        .sheet(item: $ask.sheet) { s in
            switch s {
            case .agree(let q): AskAgree(question: q)
            case .answer(let a): AnswerScreen(session: session, answer: a) { if window.width < 700 { ask.close() } }
            case .preset(let p, let isNew): PresetScreen(preset: p, isNew: isNew)
            }
        }
        .onAppear { ask.shows(session.id) }
        .onDisappear { if app.model.session == nil, ask.isBusy { ask.dismiss() } }
        .onDisappear { if ask.sheet != nil { ask.sheet = nil } }
    }
    private func size(_ room: CGSize, _ all: CGSize, _ isBelow: Bool) -> CGFloat {
        isBelow ? min(max(all.height * app.ask.share, 280), max(room.height - 200, 120)) : min(max(app.ask.width, 340), all.width / 2)
    }
    private func bar(_ isBelow: Bool, _ now: CGFloat, _ room: CGSize, _ all: CGSize) -> some View {
        Theme.panel.frame(width: isBelow ? nil : 20, height: isBelow ? 20 : nil)
            .overlay { Capsule().fill(Theme.small.opacity(0.55)).frame(width: isBelow ? 36 : 5, height: isBelow ? 5 : 36) }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .updating($pull) { v, pull, _ in pull = limited(now - (isBelow ? v.translation.height : v.translation.width), isBelow, all) }
                .onEnded { v in
                    let n = now - (isBelow ? v.translation.height : v.translation.width)
                    // Dragged to the edge, it closes.
                    if n < 160 { app.ask.close() } else { resize(limited(n, isBelow, all), isBelow, all) }
                })
            .modifier(NotWhileWriting())
            .accessibilityElement().accessibilityLabel("Sidebar Size").accessibilityAdjustableAction { d in resize(limited(now + (d == .increment ? 40 : -40), isBelow, all), isBelow, all) }
    }
    private func resize(_ n: CGFloat, _ isBelow: Bool, _ all: CGSize) {
        Task {
            await app.ask.strokeEnds()
            if isBelow { app.ask.share = n / all.height } else { app.ask.width = n }
        }
    }
    private func limited(_ n: CGFloat, _ isBelow: Bool, _ all: CGSize) -> CGFloat { isBelow ? min(max(n, 280), all.height * 0.6) : min(max(n, 340), all.width / 2) }
}

/// The hand rests here while the Pencil writes beside it. Its own small view, so that a stroke never draws the sidebar again.
private struct NotWhileWriting: ViewModifier {
    @Environment(AppState.self) private var app
    func body(content: Content) -> some View { content.allowsHitTesting(!app.ask.isWriting) }
}

struct AskSidebar: View {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    let session: Session
    /// Below the page there is room for everything in one row.
    let isWide: Bool

    var body: some View {
        @Bindable var ask = app.ask
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                sites.frame(maxWidth: isWide ? 280 : .infinity)
                if isWide { AskPresets().padding(.leading, 8) }
                Menu {
                    Button(ask.site.sendsByItself ? "Reload" : "Start \(ask.site.name) Again", systemImage: "arrow.clockwise") { ask.reload() }
                    Button("Open \(ask.site.name) Outside Notes", systemImage: "arrow.up.forward.app") { ask.takeOutside { openURL(ask.site.address) } }
                    if ask.site.sendsByItself { Toggle("Send in One Tap", isOn: $ask.sendsAtOnce) }
                    Button("Add Copied Answer", systemImage: "doc.on.clipboard") { ask.offerCopy() }
                    Divider()
                    Button("New Button…", systemImage: "plus") { ask.sheet = .preset(AskPreset(name: "", words: ""), isNew: true) }
                    Button("Bring Back the Usual Buttons") { ask.presets += AskPreset.usual.filter { u in !ask.presets.contains { $0.name == u.name } } }
                } label: { Image(systemName: "ellipsis").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.text).frame(width: Theme.button, height: Theme.button).contentShape(Rectangle()) }
                    .accessibilityLabel("Sidebar Options")
                IconButton(name: "Close Ask AI", symbol: "xmark", tint: Theme.text) { ask.close() }
            }
            .padding(.leading, 12).padding(.trailing, 4).frame(height: 48)
            if !isWide { AskPresets().padding(.horizontal, 12).padding(.bottom, 6) }
            AskStrip()
            AskSiteView(ask: ask, site: ask.site, reloads: ask.reloads, session: session)
        }
        .modifier(NotWhileWriting())
        .background { Theme.panel.ignoresSafeArea(edges: .bottom) }
        .task { await ask.watchCopies() }
    }
    private var sites: some View {
        let ask = app.ask
        return Picker("Website", selection: Binding { ask.site } set: { ask.site = $0 }) { ForEach(AskSite.allCases, id: \.self) { Text($0.name).tag($0) } }.pickerStyle(.segmented).labelsHidden()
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
                    let b = Button { if let pick { pick(p) } else { ask.ask(p.words) } } label: {
                        Text(p.name).font(.footnote.weight(.medium)).foregroundStyle(Theme.text).padding(.horizontal, 11).frame(height: 32).background(Theme.background, in: Capsule()).frame(height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if pick != nil { b } else {
                        b.accessibilityHint("Asks about this page").contextMenu {
                            Button("Edit…", systemImage: "pencil") { ask.sheet = .preset(p, isNew: false) }
                            Button("Move Left", systemImage: "arrow.left") { ask.move(p, by: -1) }.disabled(p == ask.presets.first)
                            Button("Move Right", systemImage: "arrow.right") { ask.move(p, by: 1) }.disabled(p == ask.presets.last)
                            Button("Delete", systemImage: "trash", role: .destructive) { ask.remove(p) }
                        }
                    }
                }
            }
        }
        .frame(height: 44).disabled(ask.isBusy)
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
                if ask.hasCopy, [.none, .sent].contains(ask.phase) {
                    Text("Copied. Add it to your note?").frame(maxWidth: .infinity, alignment: .leading)
                    PasteButton(payloadType: String.self) { all in Task { @MainActor in ask.pasted(all.first) } }.buttonBorderShape(.capsule).tint(Theme.accent)
                    IconButton(name: "Dismiss", symbol: "xmark", tint: Theme.small) { ask.forgetCopy() }
                } else {
                    if let q = ask.question {
                        Button { isLarge = true } label: { Image(uiImage: q.picture).resizable().scaledToFit().frame(height: 44).clipShape(RoundedRectangle(cornerRadius: 3)) }
                            .buttonStyle(.plain).accessibilityLabel("See what goes along")
                            .popover(isPresented: $isLarge) { AskPicture(question: q).frame(width: 420, height: 560) }
                    }
                    says(ask).frame(maxWidth: .infinity, alignment: .leading)
                    IconButton(name: ask.phase == .sending ? "Stop" : "Dismiss", symbol: "xmark", tint: Theme.small) { ask.dismiss() }
                }
            }
            .font(.footnote).foregroundStyle(Theme.text).padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 6).background(Theme.background).onChange(of: ask.question?.id) { isLarge = false }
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
            Text(name).font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent).padding(.horizontal, 12).frame(height: 32).background(Theme.accent.opacity(0.14), in: Capsule()).frame(height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

private struct AskPicture: View {
    let question: AskAI.Question
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(question.words).font(.callout).foregroundStyle(Theme.text)
                Image(uiImage: question.picture).resizable().scaledToFit().border(Theme.small.opacity(0.3)).accessibilityLabel("A picture of the page")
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
                Text("This picture and question go to ChatGPT, and nothing else from your notes. From now on, the buttons send at once.").font(.callout).foregroundStyle(Theme.small).padding(.horizontal, 16).padding(.top, 8)
                AskPicture(question: question)
            }
            .navigationTitle("Send this page to ChatGPT?").navigationBarTitleDisplayMode(.inline)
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
                Section { TextField("What it asks about the page", text: $preset.words, axis: .vertical).lineLimit(4...12) } header: { Text("Question") } footer: { Text("A picture of the page goes along.") }
            }
            .navigationTitle(isNew ? "New Button" : "Edit Button").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { app.ask.save(preset) }.disabled(!isDone) }
            }
        }
    }
}

/// Beside what was circled: a question, or one of the buttons.
struct AskBox: View {
    @Environment(AppState.self) private var app
    @FocusState private var isTyping: Bool
    @State private var words = ""
    let ask: (String) -> Void
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                TextField("Ask about this part", text: $words, axis: .vertical).lineLimit(1...4).focused($isTyping).padding(.horizontal, 12).padding(.vertical, 9).background(Theme.background, in: RoundedRectangle(cornerRadius: Theme.corner))
                Button("Ask") { ask(words) }.buttonStyle(.borderedProminent).disabled(app.ask.isBusy || words.allSatisfy(\.isWhitespace))
            }
            // What was typed goes along with a button.
            AskPresets { ask($0.words + " " + words) }
            if app.ask.isBusy { Text("The last question is still on its way").font(.footnote).foregroundStyle(Theme.small) }
        }
        .padding(12).frame(width: 400).foregroundStyle(Theme.text).onAppear { isTyping = true }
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
