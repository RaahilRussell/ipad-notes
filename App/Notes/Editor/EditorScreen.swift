import NotesCore
import PencilKit
import SwiftUI

struct EditorScreen: View {
    @Environment(AppState.self) private var app
    let session: Session
    @State private var showsPages = false
    @State private var showsFind = false
    @State private var shared: URL?
    @State private var showsSettings = false
    @State private var asksName = false
    @State private var name = ""
    @State private var showsVersions = false
    @State private var picksPDF = false
    @State private var pdfAfter: PageID?

    var body: some View {
        GeometryReader { g in
            if app.tools.isCompact { compact(g.size.width) } else if app.hidesBars { tucking(g.size.width) } else { full(g.size.width) }
        }
        .sheet(item: $shared) { ShareSheet(url: $0) }
        .sheet(isPresented: $showsSettings) { SettingsScreen() }
        .sheet(isPresented: $showsVersions) { VersionsScreen(session: session) }
        .alert("Rename", isPresented: $asksName) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Done") { let n = name.trimmingCharacters(in: .whitespaces); if !n.isEmpty { session.change { $0.rename(n) } } }
        }
        .fileImporter(isPresented: $picksPDF, allowedContentTypes: [.pdf]) { r in
            if case .success(let u) = r { Task { await app.addPDF(u, to: session, after: pdfAfter) } }
        }
        .alert("Open this link?", isPresented: Binding { app.askedLink != nil } set: { if !$0 { app.askedLink = nil } }, presenting: app.askedLink) { u in
            Button("Cancel", role: .cancel) {}
            Button("Open") { UIApplication.shared.open(u) }
        } message: { Text($0.absoluteString) }
        .background { shortcuts }
        .modifier(SoundCare(session: session))
        .task { await session.show(session.current) }
        .task(id: app.finder.key(session)) { await app.finder.look(in: session, app) }
        .onDisappear { app.finder.end(session.id) }
    }

    // MARK: Three layouts

    private func full(_ width: CGFloat) -> some View {
        VStack(spacing: 0) {
            bars(width)
            page(topRoom: app.isReading ? 20 : 72, width)      // the same for every tool, so the page never jumps
        }
        .background(Theme.strip.ignoresSafeArea(edges: .top))
    }

    /// The page has the whole screen. The bars lie over it, so that it stays where it is when they come and go.
    private func tucking(_ width: CGFloat) -> some View { page(topRoom: barsHeight + (app.isReading ? BarsHandle.height : 72), width) }
    /// The tabs show only when there is more than one note to choose from.
    private func bars(_ width: CGFloat) -> some View {
        let hasTabs = app.model.tabs.count > 1, bar = BarLayout(width: Double(width), hasHome: !hasTabs)
        return VStack(spacing: 0) {
            if hasTabs { TabStrip() }
            HStack(spacing: 0) {
                group(bar.left, missing: missing(bar))
                Spacer(minLength: 0)
                group(bar.center, hidden: bar.hidden)
                Spacer(minLength: 0)
                group(bar.right, missing: missing(bar), saysRecord: Double(width) - bar.neededWidth > 130)
            }
            .padding(.horizontal, BarLayout.margin)
            .frame(height: 48)
            .background(Theme.bar)
        }
    }

    private func compact(_ width: CGFloat) -> some View {
        // Three cards, so there is less room than in one bar.
        let bar = BarLayout(width: Double(width) - 130)
        return page(topRoom: cardRoom + 64, width)
            .overlay(alignment: .top) {
                VStack(spacing: 6) {
                HStack(spacing: 10) {
                    HStack(spacing: 0) {
                        IconButton(name: "Library", symbol: "chevron.left", tint: Theme.text) { goHome() }
                        group(bar.left, tint: Theme.text)
                    }.card()
                    Spacer(minLength: 0)
                    group(bar.center, hidden: bar.hidden, tint: Theme.text).card()
                    Spacer(minLength: 0)
                    group(bar.right, missing: missing(bar), tint: Theme.text).card()
                }
                if app.model.tabs.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) { ForEach(app.model.tabs, id: \.self) { EditorTab(id: $0) } }.padding(.horizontal, 6)
                    }.frame(height: 38).background(Theme.strip, in: RoundedRectangle(cornerRadius: Theme.corner))
                }
                }
                .padding(.horizontal, 12).padding(.top, 8)
            }
    }

    private func group(_ buttons: [BarLayout.Button], hidden: [Tool] = [], missing: [BarLayout.Button] = [], saysRecord: Bool = false, tint: Color = Theme.barIcon) -> some View {
        HStack(spacing: 0) { ForEach(buttons, id: \.self) { b in if saysRecord, b == .record { RecordButton(session: session, inMenu: false, isWide: true, tint: tint) } else { button(b, hidden, missing, tint) } } }
    }
    /// Buttons that do not fit in a narrow window. They go in the Options menu.
    private func missing(_ bar: BarLayout) -> [BarLayout.Button] { bar.missing }
    private var locked: Bool { session.isReadOnly || app.isReading }

    @ViewBuilder private func button(_ b: BarLayout.Button, _ hidden: [Tool], _ missing: [BarLayout.Button], _ tint: Color) -> some View {
        switch b {
        case .home: IconButton(name: "Library", symbol: "house", tint: tint) { goHome() }
        case .pages: IconButton(name: "Pages", symbol: "sidebar.left", selected: showsPages, tint: tint) { withAnimation(.easeOut(duration: 0.2)) { showsPages.toggle() } }
        case .search:
            IconButton(name: "Search", symbol: "magnifyingglass", tint: tint) { showsFind = true }
                .popover(isPresented: $showsFind) { FindPanel { showsFind = false }.frame(width: 360, height: 420) }
        case .readOnly: IconButton(name: "Read Only", symbol: app.isReading ? "pencil.slash" : "book", selected: app.isReading, tint: tint) { app.isReading.toggle() }
        case .tool(let t): IconButton(name: t.name, symbol: t.symbol, selected: app.tools.tool == t && !app.isReading, tint: tint) {
            // Tapping the chosen pen or eraser again pops out its colors and thickness.
            if t == app.tools.tool, !app.isReading, t == .writing || t == .eraser { app.canvas.showsStyle = app.tools.palette.isTucked || !app.canvas.showsStyle; app.tools.palette.isTucked = false; return }
            app.isReading = false; app.tools.pick(t)
        }
        case .more:
            Menu {
                ForEach(hidden, id: \.self) { t in Button(t.name, systemImage: t.symbol) { app.isReading = false; app.tools.pick(t) } }
            } label: { MenuIcon("chevron.down", tint: tint) }.accessibilityLabel("More tools")
        case .record: RecordButton(session: session, inMenu: false, tint: tint)
        case .addPage:
            // A tap adds the next page at once. Holding it gives the other places, and PDFs.
            Menu { addPageButtons } label: { MenuIcon("doc.badge.plus", tint: tint) } primaryAction: { addPage(at: session.pageNumber) }
                .accessibilityLabel("Add Page").accessibilityHint("Adds a page after this one. Hold for more.").disabled(locked)
        case .share:
            Menu { shareButtons } label: { MenuIcon("square.and.arrow.up", tint: tint) }.accessibilityLabel("Share")
        case .ask: AskButton(tint: tint)
        case .options: options(missing, tint)
        }
    }
    @ViewBuilder private var addPageButtons: some View {
                Button("Before This Page") { addPage(at: session.pageNumber - 1) }
                Button("After This Page") { addPage(at: session.pageNumber) }
                Button("At the End") { addPage(at: session.editor.order.count) }
                Divider()
                Button("PDF After This Page…") { pickPDF(after: session.current) }.disabled(session.isAddingPDF)
                Button("PDF at the End…") { pickPDF(after: nil) }.disabled(session.isAddingPDF)
    }
    @ViewBuilder private var shareButtons: some View {
                Button("This Page as PDF") { share([session.current]) }
                Button("Whole Document as PDF") { share(session.editor.order) }
    }
    private func options(_ missing: [BarLayout.Button], _ tint: Color) -> some View {
        Menu {
            if missing.contains(.pages) { Button("Pages", systemImage: "sidebar.left") { withAnimation(.easeOut(duration: 0.2)) { showsPages.toggle() } } }
            if missing.contains(.search) { Button("Search", systemImage: "magnifyingglass") { showsFind = true } }
            if missing.contains(.readOnly) { Toggle("Read Only", systemImage: "book", isOn: Binding { app.isReading } set: { app.isReading = $0 }) }
            if missing.contains(.record) { RecordButton(session: session, inMenu: true) }
            if missing.contains(.addPage) {
                Button("Add Page", systemImage: "doc.badge.plus") { addPage(at: session.pageNumber) }.disabled(locked)
                Menu("Add Page Elsewhere or PDF") { addPageButtons }.disabled(locked)
            }
            if missing.contains(.share) { Menu("Share", systemImage: "square.and.arrow.up") { shareButtons } }
            if missing.contains(.ask) { Button("Ask AI", systemImage: "sparkles") { app.ask.toggle() } }
            if !missing.isEmpty { Divider() }
            Button("Rename", systemImage: "pencil") { name = session.editor.title; asksName = true }.disabled(locked)
            BookmarkButton(session: session, locked: locked)
            PaperMenu(session: session, locked: locked)
            Toggle("Move Up While Writing", isOn: Binding { app.followsWriting } set: { app.followsWriting = $0 })
            Toggle("Scroll Through Pages", isOn: Binding { app.scrollsPages } set: { app.scrollsPages = $0 })
            Menu("Answer Handwritten Math") {
                Picker("Answer Handwritten Math", selection: Binding { app.tools.inkAnswerMode } set: { app.tools.inkAnswerMode = $0 }) {
                    Text("Auto").tag(InkAnswerMode.auto)
                    Text("Suggest").tag(InkAnswerMode.suggest)
                    Text("Off").tag(InkAnswerMode.off)
                }.pickerStyle(.inline)
                Text("In Suggest mode, tap a faint answer to keep it and include it in PDFs.")
            }
            Toggle("Tidy My Handwriting", isOn: Binding { app.tidiesWriting } set: { app.tidiesWriting = $0 })
            Toggle("Check Handwritten Spelling", isOn: Binding { app.checksSpelling } set: { app.checksSpelling = $0 })
            Toggle("Fix Obvious Misspellings", isOn: Binding { app.fixesSpelling } set: { app.fixesSpelling = $0 }).disabled(!app.checksSpelling)
            Toggle("Angles in Degrees", isOn: Binding { app.tools.degrees } set: { app.tools.degrees = $0 })
            Toggle("Hide Toolbar While Writing", isOn: Binding { app.hidesBars } set: { app.canvas.finishEditing(); app.hidesBars = $0 }).disabled(app.tools.isCompact)
            Toggle("Compact Mode", isOn: Binding { app.tools.isCompact } set: { app.tools.isCompact = $0 })
            Divider()
            TrashPageButton(session: session, locked: locked)
            Divider()
            Button("Earlier Versions", systemImage: "clock.arrow.circlepath") { app.canvas.finishEditing(); showsVersions = true }
            Button("Settings", systemImage: "gearshape") { showsSettings = true }
        } label: { MenuIcon("ellipsis", tint: tint) }.accessibilityLabel("Options")
            .popover(isPresented: Binding { showsFind && missing.contains(.search) } set: { showsFind = $0 }) { FindPanel { showsFind = false }.frame(minWidth: 300, idealWidth: 360, minHeight: 420) }
    }

    private var shortcuts: some View {
        Group {
            Button("Undo") { app.undo(session) }.keyboardShortcut("z")
            Button("Redo") { app.redo(session) }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("Zoom In") { app.canvas.step(0.25) }.keyboardShortcut("=")
            Button("Zoom Out") { app.canvas.step(-0.25) }.keyboardShortcut("-")
            Button("Fit Page") { app.canvas.fit() }.keyboardShortcut("0")
            Button("Type") { app.isReading = false; app.tools.pick(.text) }.keyboardShortcut("t")
        }.opacity(0).accessibilityHidden(true)
    }

    // MARK: Page area

    /// What the floating bar of compact mode covers.
    private var cardRoom: CGFloat { !app.tools.isCompact ? 0 : app.model.tabs.count > 1 ? 116 : 72 }
    /// What lies over the page at the top now.
    /// The cards of compact mode are above a video, so the page below it needs no room for them.
    private func barRoom(_ isUnderVideo: Bool) -> CGFloat { !app.barsMayHide ? (isUnderVideo ? 0 : cardRoom) : app.barsAreShown ? barsHeight : 0 }
    private var barsHeight: CGFloat { app.model.tabs.count > 1 ? 88 : 48 }
    /// Only a palette along the top makes way for the bars. One at the side stays where the hand knows it.
    private func paletteTop(_ isUnderVideo: Bool) -> CGFloat {
        guard app.barsMayHide else { return max(barRoom(isUnderVideo), 8) }
        let p = app.tools.palette, isOnTop = p.isTucked ? !p.isLow : p.edge == .top
        return (isOnTop ? barRoom(isUnderVideo) : 0) + (isUnderVideo ? 8 : BarsHandle.height)
    }
    /// The transcript lies beside the tools, not over them, where there is room.
    private func roomForTranscript(_ width: CGFloat) -> CGFloat { app.transcripts.isShown && app.player.isOpen(in: session) && width > 700 ? 340 : 0 }
    private func page(topRoom: CGFloat, _ width: CGFloat) -> some View {
        AskBeside(session: session, top: cardRoom) { w, isUnder in
            // Under a video every point counts, so nothing is kept free for bars that are away.
            pageAlone(topRoom: isUnder ? (app.isReading ? 20 : 72) : topRoom, besideTranscript: roomForTranscript(w), paletteTop: paletteTop(isUnder), panelTop: barRoom(isUnder))
                .overlay(alignment: .top) {
                    if app.barsMayHide {
                        ZStack(alignment: .top) {
                            BarsHover(app: app, session: session, isUnderVideo: isUnder).allowsHitTesting(false)
                            VStack(spacing: 0) {
                                if app.barsAreShown { bars(w).background { Theme.strip.ignoresSafeArea(edges: .top) }.transition(.move(edge: .top).combined(with: .opacity)) }
                                if !isUnder { BarsHandle() }
                            }
                        }
                    }
                }
        }
    }
    /// No `onGeometryChange` on the page: with it, or with the tools in `ViewThatFits`, the screen tests could no longer put two fingers on the page.
    private func pageAlone(topRoom: CGFloat, besideTranscript: CGFloat, paletteTop: CGFloat, panelTop: CGFloat) -> some View {
        PageArea(session: session, topRoom: topRoom)
            .overlay {
                if !app.isReading, !session.isReadOnly { Palette(session: session).padding(.top, paletteTop).padding(.trailing, besideTranscript) }
            }
            .overlay(alignment: .bottomLeading) { ZoomControl().padding(16) }
            .overlay(alignment: .bottomTrailing) { PageCount(session: session).padding(16).padding(.trailing, besideTranscript) }
            .overlay(alignment: .bottom) { VStack(spacing: 8) { WayBack(session: session); SoundStrip(session: session); if app.finder.document == session.id { FindBar(session: session) } }.padding(.bottom, 72).padding(.trailing, besideTranscript).animation(.easeOut(duration: 0.2), value: app.recorder.isOn(in: session)) }
            .overlay { if let tip = app.canvas.tip, !app.isReading, !session.isReadOnly { TipPalette(session: session, tip: tip, isLeftHanded: app.canvas.isLeftHanded) } }
            .overlay(alignment: .leading) {
                if showsPages { PagesPanel(session: session).transition(.move(edge: .leading)).padding(.top, panelTop) }
            }
            .overlay(alignment: .trailing) {
                if app.transcripts.isShown, app.player.isOpen(in: session) { TranscriptPanel(session: session).transition(.move(edge: .trailing)).padding(.top, panelTop) }
            }
            .clipped()
            .ignoresSafeArea(.container, edges: .bottom)      // the keyboard still makes room
    }
    private func addPage(at i: Int) {
        app.addPage(to: session, at: i)
    }
    private func pickPDF(after p: PageID?) {
        app.canvas.finishEditing()
        pdfAfter = p
        picksPDF = true
    }
    private func share(_ pages: [PageID]) {
        Task {
            if let u = await app.makePDF(session, pages: pages) { shared = u } else if app.model.notice == nil { app.model.notice = "The PDF could not be made." }
        }
    }
    private func goHome() {
        app.canvas.finishEditing()
        Task { await app.model.goHome() }
    }
}

extension Tool {
    var symbol: String {
        switch self {
        case .lasso: "lasso"
        case .writing: "pencil.tip"
        case .eraser: "eraser"
        case .text: "textformat"
        case .math: "function"
        case .image: "photo"
        case .shape: "square.on.circle"
        case .sticky: "note.text"
        case .laser: "rays"
        }
    }
}

/// Versions kept on closing or leaving a document. One opens as a copy, so nothing can be lost by looking.
struct VersionsScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    let session: Session
    @State private var list: [NotesModel<PKDrawing>.Version]?
    @State private var isOpening = false

    var body: some View {
        NavigationStack {
            List {
                if let list, list.isEmpty { Text("No earlier versions yet. One is kept when you close or leave a note you have changed.").foregroundStyle(Theme.small) }
                if let list, !list.isEmpty {
                    Section {
                        ForEach(list) { v in
                            Button { open(v) } label: { LabeledContent(v.date.formatted(date: .abbreviated, time: .shortened), value: "\(v.pages) page\(v.pages == 1 ? "" : "s")") }
                        }
                    } footer: { Text("Opens as a new note. This one stays as it is.") }
                }
                if list == nil || isOpening { ProgressView() }
            }
            .disabled(isOpening)
            .navigationTitle("Earlier Versions").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.disabled(isOpening) } }
            .interactiveDismissDisabled(isOpening)
            // Again on coming back, because leaving the app can keep a new version and drop the oldest.
            .task(id: phase) { if phase == .active { list = await app.model.versions(of: session.id) } }
        }
    }
    private func open(_ v: NotesModel<PKDrawing>.Version) {
        isOpening = true
        Task {
            _ = await session.save()
            _ = await app.model.openCopy(of: session.id, version: v.id)
            dismiss()
        }
    }
}

// MARK: - Pieces

// The document changes with every stroke, and then every view that reads it is made again.
// So the views below read it themselves, and the bars and menus around them stay as they are.

/// The page, or why it cannot be shown.
struct PageArea: View {
    @Environment(AppState.self) private var app
    let session: Session, topRoom: CGFloat
    var body: some View {
        let p = session.current, state = session.states[p]
        ZStack {
            Theme.background
            if app.scrollsPages {
                StackView(app: app, session: session, order: session.editor.order, current: p, jumps: session.jumps,
                          shown: session.seen.map { .init(id: $0, page: session.editor.page($0), ink: session.editor.ink($0), state: session.states[$0]) },
                          tools: app.tools, isReading: app.isReading, topRoom: topRoom, found: session.seen.map { app.finder.found(on: $0) })
            } else {
                PageView(app: app, session: session, pageID: p, page: session.editor.page(p), ink: session.editor.ink(p), state: state,
                         tools: app.tools, isReading: app.isReading, topRoom: topRoom, found: app.finder.found(on: p))
                    .opacity(session.editor.page(p) == nil ? 0 : 1)
                if app.showsHandle { PageHandle(app: app, page: p, topRoom: topRoom, isOnLeft: app.handleIsOnLeft).frame(width: ScrollHandle.wide).frame(maxWidth: .infinity, alignment: app.handleIsOnLeft ? .leading : .trailing) }
                if let state { PageProblem(session: session, page: p, state: state) }
            }
        }
    }
}

struct PageCount: View {
    @Environment(AppState.self) private var app
    let session: Session
    @State private var asksPage = false
    @State private var number = ""
    var body: some View {
        HStack(spacing: 0) {
            SaveProblem(session: session).id(session.id)
            IconButton(name: "Previous Page", symbol: "chevron.left", tint: Theme.text) { turn(-1) }.disabled(session.neighbor(-1) == nil)
            Button { number = ""; asksPage = true } label: {
                Text("\(session.pageNumber) of \(session.editor.order.count)").font(.footnote.monospacedDigit()).foregroundStyle(Theme.text).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("Goes to a page number")
            IconButton(name: "Next Page", symbol: "chevron.right", tint: Theme.text) { turn(1) }.disabled(session.neighbor(1) == nil)
            IconButton(name: "Scrolling", symbol: "scroll", selected: app.scrollsPages, tint: Theme.text) {
                app.scrollsPages.toggle()
                app.tell(app.scrollsPages ? "Scroll through all pages" : "One page at a time")
            }
        }.card()
        .alert("Go to Page", isPresented: $asksPage) {
            TextField("1 to \(session.editor.order.count)", text: $number).keyboardType(.numberPad)
            Button("Cancel", role: .cancel) {}
            Button("Go") {
                guard let n = Int(number) else { return }
                app.canvas.finishEditing()
                let p = session.editor.order[min(max(n, 1), session.editor.order.count) - 1]
                Task { await session.show(p) }
            }
        }
    }
    private func turn(_ n: Int) {
        app.canvas.finishEditing()
        if let p = session.neighbor(n) { Task { await session.show(p) } }
    }
}

/// Brings the bars and puts them away. Small, because it is always there. A tap, because swipes from the edge belong to the iPad.
struct BarsHandle: View {
    static let height: CGFloat = 24
    @Environment(AppState.self) private var app
    var body: some View {
        let on = app.barsAreShown
        Button { app.showBars(!on) } label: {
            Capsule().fill(Theme.small.opacity(0.45)).frame(width: 44, height: 5).frame(width: 110, height: Self.height)
                .contentShape(Rectangle().size(width: 110, height: Self.height + (on ? 0 : 20)).offset(y: on ? 0 : -20))
        }.buttonStyle(.plain).accessibilityLabel(on ? "Hide Toolbar" : "Show Toolbar")
    }
}

/// The Pencil or the pointer held near the top edge brings the bars. It only listens and never takes a touch.
private struct BarsHover: UIViewRepresentable {
    let app: AppState, session: Session, isUnderVideo: Bool
    func makeUIView(context: Context) -> Listener { let v = Listener(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: Listener, context: Context) { (v.app, v.session, v.above) = (app, session, isUnderVideo ? 0 : 40) }
    static func dismantleUIView(_ v: Listener, coordinator: ()) { v.stop() }

    final class Listener: UIView, UIGestureRecognizerDelegate {
        weak var app: AppState?, session: Session?
        /// How far over its own edge it listens. Under a video, not at all.
        var above: CGFloat = 40
        private var hover: UIHoverGestureRecognizer?, waiting: Task<Void, Never>?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            stop()
            guard let window else { return }
            let h = UIHoverGestureRecognizer(target: self, action: #selector(moved))
            h.cancelsTouchesInView = false
            h.delegate = self
            window.addGestureRecognizer(h)
            hover = h
        }
        func stop() {
            waiting?.cancel()
            waiting = nil
            if let h = hover { h.view?.removeGestureRecognizer(h) }
            hover = nil
        }
        @objc private func moved(_ h: UIHoverGestureRecognizer) {
            guard let app, app.barsMayHide, !app.barsAreShown else { return }
            let p = h.location(in: self), isNear = [.began, .changed].contains(h.state) && p.x >= 0 && p.x <= bounds.width && p.y > -above && p.y < 10
            guard isNear else { waiting?.cancel(); waiting = nil; return }
            guard waiting == nil else { return }
            // Not on the way past it, nor between two strokes on a line up there.
            waiting = Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.2))
                guard !Task.isCancelled, let self else { return }
                self.waiting = nil
                if self.session?.isDrawing != true, Date().timeIntervalSince(app.penLifted) > 1 { app.showBars(true) }
            }
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}

/// Reads the sidebar itself, so that opening it does not make the whole bar again.
struct AskButton: View {
    @Environment(AppState.self) private var app
    let tint: Color
    var body: some View { IconButton(name: "Ask AI", symbol: "sparkles", selected: app.ask.isOpen, tint: tint) { app.ask.toggle() } }
}

struct BookmarkButton: View {
    let session: Session, locked: Bool
    var body: some View {
        let marked = session.editor.bookmark(session.current) != nil
        Button(marked ? "Remove Bookmark" : "Bookmark This Page", systemImage: marked ? "bookmark.slash" : "bookmark") {
            let label = marked ? nil : "Page \(session.pageNumber)"
            session.change { $0.setBookmark(session.current, label) }
        }.disabled(locked)
    }
}

struct PaperMenu: View {
    let session: Session, locked: Bool
    var body: some View {
        if let page = session.editor.page(session.current), page.background == nil {
            Menu("Change Paper", systemImage: "doc.plaintext") {
                Picker("Lines", selection: paper(\.style, page)) { ForEach(PaperStyle.allCases, id: \.self) { Text($0.rawValue.capitalized) } }
                Picker("Color", selection: Binding { page.paper.color } set: { session.setPaperColor($0, on: page.id) }) { ForEach(PaperColor.allCases, id: \.self) { Text($0.rawValue.capitalized) } }
            }.disabled(locked)
        }
    }
    private func paper<T>(_ key: WritableKeyPath<Paper, T>, _ page: Page) -> Binding<T> {
        Binding { page.paper[keyPath: key] } set: { v in session.change { $0.edit(page.id) { $0.paper[keyPath: key] = v } } }
    }
}

struct TrashPageButton: View {
    let session: Session, locked: Bool
    var body: some View {
        Button("Move Page to Trash", systemImage: "trash", role: .destructive) {
            session.change { $0.trash(session.current, date: Date()) }
            Task { await session.show(session.current) }
        }.disabled(locked || session.editor.order.count < 2)
    }
}

struct UndoButtons: View {
    @Environment(AppState.self) private var app
    let session: Session
    var isUpright = false
    private var row: AnyLayout { isUpright ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0)) }
    var body: some View {
        row {
            IconButton(name: "Undo", symbol: "arrow.uturn.backward", tint: Theme.text) { app.undo(session) }.disabled(!session.editor.canUndo).opacity(session.editor.canUndo ? 1 : 0.35)
            IconButton(name: "Redo", symbol: "arrow.uturn.forward", tint: Theme.text) { app.redo(session) }.disabled(!session.editor.canRedo).opacity(session.editor.canRedo ? 1 : 0.35)
        }.card()
    }
}

/// Saving is silent. Only a failure shows: a message once, and a sign that stays until everything is saved.
struct SaveProblem: View {
    @Environment(AppState.self) private var app
    let session: Session      // read here, so that saving does not redraw the whole editor
    @State private var why: String?
    static let message = "Your latest changes are not saved yet. The app keeps trying, so leave it open."
    var body: some View {
        HStack(spacing: 0) {
            if let why {
                Label("Not saved", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.danger).help(why).accessibilityHint(why).padding(.leading, 12)
            }
        }
        .onChange(of: session.saveState, initial: true) { _, now in
            switch now {
            case .failed(let reason):
                if why == nil { app.model.notice = Self.message }
                why = reason
            case .saved:
                why = nil
                if app.model.notice == Self.message { app.model.notice = nil }
            case .waiting, .saving: break      // it stays while the app tries again
            }
        }
    }
}

/// Covers a page that cannot be shown safely.
struct PageProblem: View {
    let session: Session, page: PageID, state: PageState
    var body: some View {
        switch state {
        case .ready: EmptyView()
        case .loading: ProgressView()
        case .older:
            VStack {
                Spacer()
                Text("The newest copy of this page was damaged. This is the one before it.").font(.footnote).foregroundStyle(Theme.text).padding(12).card().padding(.bottom, 76)
            }.allowsHitTesting(false)
        case .damaged: box("This page is damaged", "It is locked so that nothing writes over it. A backup may have a good copy.", nil)
        case .unreadable: box("This page could not be read just now", "Nothing was changed.") { Task { await session.retry(page) } }
        }
    }
    private func box(_ title: String, _ text: String, _ retry: (() -> Void)?) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.doc").font(.largeTitle).foregroundStyle(Theme.danger)
            Text(title).font(.headline)
            Text(text).font(.callout).foregroundStyle(Theme.small).multilineTextAlignment(.center)
            if let retry { Button("Try Again", action: retry).mainButton() }
        }
        .foregroundStyle(Theme.text).padding(28).frame(maxWidth: 380).card()
    }
}

struct TabStrip: View {
    @Environment(AppState.self) private var app
    var body: some View {
        HStack(spacing: 4) {
            IconButton(name: "Library", symbol: "house") { app.canvas.finishEditing(); Task { await app.model.goHome() } }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) { ForEach(app.model.tabs, id: \.self) { EditorTab(id: $0) } }
            }
        }
        .padding(.horizontal, 8).frame(height: 40).background(Theme.strip)
    }
}

struct EditorTab: View {
    @Environment(AppState.self) private var app
    let id: DocumentID
    var body: some View {
        let on = id == app.model.current, title = app.model.sessions[id]?.editor.title ?? ""
        return HStack(spacing: 4) {
            Button { app.canvas.finishEditing(); Task { await app.model.open(id) } } label: {
                Text(title).font(.footnote.weight(on ? .semibold : .regular)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).frame(height: 34).contentShape(Rectangle())
            }.accessibilityAddTraits(on ? .isSelected : [])
            Button { app.canvas.finishEditing(); Task { await app.model.close(id) } } label: {
                Image(systemName: "xmark").font(.caption2.bold()).frame(width: 30, height: 34).contentShape(Rectangle())
            }.accessibilityLabel("Close \(title)")
        }
        .buttonStyle(.plain).foregroundStyle(Theme.barIcon).padding(.leading, 12)
        .frame(minWidth: 120, maxWidth: 220)
        .background(on ? Theme.bar : .clear, in: UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8))
    }
}

struct ZoomControl: View {
    @Environment(AppState.self) private var app
    var body: some View {
        HStack(spacing: 0) {
            IconButton(name: "Zoom Out", symbol: "minus", tint: Theme.text) { app.canvas.step(-0.25) }
            Button { app.canvas.fit() } label: {
                Text("\(Int((app.canvas.zoom * 100).rounded()))%").font(.footnote.monospacedDigit()).foregroundStyle(Theme.text).frame(width: 48, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("Fits the page")
            IconButton(name: "Zoom In", symbol: "plus", tint: Theme.text) { app.canvas.step(0.25) }
        }.card()
    }
}

/// The floating menu: undo, writing types, sizes and colors, or the eraser's choices.
struct Palette: View {
    @Environment(AppState.self) private var app
    let session: Session
    @State private var drag: CGSize?

    var body: some View {
        let place = app.tools.palette
        GeometryReader { g in
            Group {
                if place.isTucked { tucked(g) } else { open(g, place) }
            }
            .offset(drag ?? .zero)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment(place))
        }
        .coordinateSpace(name: "palette")
        .animation(.spring(duration: 0.3), value: place)
    }
    private func alignment(_ p: PalettePlace) -> Alignment {
        if p.isTucked { return p.isLow ? (p.isRight ? .bottomTrailing : .bottomLeading) : (p.isRight ? .topTrailing : .topLeading) }
        return switch p.edge { case .top: .top; case .bottom: .bottom; case .left: .leading; case .right: .trailing }
    }
    private func open(_ g: GeometryProxy, _ p: PalettePlace) -> some View {
        let row = p.isUpright ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        return row {
            Button { tuck() } label: {
                Capsule().fill(Theme.small.opacity(0.55)).frame(width: p.isUpright ? 28 : 5, height: p.isUpright ? 5 : 28)
                    .frame(width: p.isUpright ? 48 : 26, height: p.isUpright ? 26 : 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("Tuck Away Palette").accessibilityHint("Drag to another edge or into a corner")
            .highPriorityGesture(moving(g))
            ToolMenu(session: session, isUpright: p.isUpright)
        }
        .modifier(PopOut(edge: p.edge, isOn: app.canvas.showsStyle && (app.tools.tool == .writing || app.tools.tool == .eraser)) { StyleCard(session: session) })
        .padding(p.edge == .bottom ? .bottom : [], 72)
        .padding(.horizontal, p.isUpright ? 6 : 0)
    }
    private func tucked(_ g: GeometryProxy) -> some View {
        Button { app.tools.palette.isTucked = false } label: {
            Image(systemName: app.tools.tool == .writing ? app.tools.kind.symbol : app.tools.tool.symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(Theme.text)
                .frame(width: 54, height: 54).background(Theme.panel, in: Circle()).shadow(color: .black.opacity(0.18), radius: 8, y: 3).contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel("Show Palette")
        .highPriorityGesture(moving(g))
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 72)
    }
    private func tuck() {
        var p = app.tools.palette
        p.isRight = p.edge != .left
        p.isLow = p.edge != .top
        p.isTucked = true
        app.tools.palette = p
    }
    private func moving(_ g: GeometryProxy) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("palette"))
            .onChanged { drag = $0.translation }
            .onEnded { v in
                // A flick carries it on, but not off the page.
                let at = CGPoint(x: v.location.x + (v.predictedEndLocation.x - v.location.x) * 0.4, y: v.location.y + (v.predictedEndLocation.y - v.location.y) * 0.4)
                let w = max(g.size.width, 1), h = max(g.size.height, 1)
                var new = PalettePlace.dropped(x: min(max(at.x / w, 0), 1), y: min(max(at.y / h, 0), 1))
                // It keeps its edge for when it comes back.
                if new.isTucked { new.edge = app.tools.palette.edge }
                withAnimation(.spring(duration: 0.3)) { drag = nil; app.tools.palette = new }
            }
    }
}

/// Puts something beside the palette, on the side of the page.
private struct PopOut<Card: View>: ViewModifier {
    let edge: PalettePlace.Edge, isOn: Bool
    @ViewBuilder let card: () -> Card
    func body(content: Content) -> some View {
        let isUpright = edge == .left || edge == .right
        let stack = isUpright ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 8))
        stack {
            if isOn, edge == .bottom || edge == .right { card().transition(.scale(scale: 0.9).combined(with: .opacity)) }
            content
            if isOn, edge == .top || edge == .left { card().transition(.scale(scale: 0.9).combined(with: .opacity)) }
        }.animation(.spring(duration: 0.25), value: isOn)
    }
}

/// Pops out of the chosen pen or eraser: its colors and thickness. Writing goes on beside it, and closes it.
struct StyleCard: View {
    @Environment(AppState.self) private var app
    @Environment(\.colorScheme) private var scheme
    let session: Session
    var body: some View {
        @Bindable var app = app
        let s = app.tools.style, i = s.widthIndex, dark = session.editor.page(session.current)?.isDark(app: scheme == .dark) ?? false
        VStack(alignment: .leading, spacing: 12) {
            if app.tools.tool == .eraser {
                Picker("Eraser Type", selection: $app.tools.eraser) { Text("Precise").tag(EraserMode.precise); Text("Whole Stroke").tag(EraserMode.stroke) }.pickerStyle(.segmented)
                if app.tools.eraser == .precise {
                    Text("Size \(Int(app.tools.eraserWidth))").font(.footnote)
                    Slider(value: $app.tools.eraserWidth, in: 4...60).accessibilityLabel("Size")
                }
            } else {
                if app.tools.kind == .pen { Picker("Pen Type", selection: $app.tools.penType) { ForEach(PenType.allCases, id: \.self) { Text($0.rawValue.capitalized) } }.pickerStyle(.segmented) }
                if s.widths.indices.contains(i) {
                    let c = Color(uiColor: s.colors.indices.contains(s.colorIndex) ? s.colors[s.colorIndex].ui(dark: dark) : .label)
                    HStack {
                        Text("Thickness \(s.widths[i], format: .number.precision(.fractionLength(1)))").font(.footnote)
                        Spacer()
                        Capsule().fill(c).frame(width: 70, height: min(s.widths[i], 24))
                    }.frame(height: 24)
                    Slider(value: $app.tools.style.widths[i], in: app.tools.kind == .highlighter ? 6...40 : 0.8...16).accessibilityLabel("Thickness")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 0), count: 6), alignment: .leading, spacing: 0) {
                    ForEach(s.colors.indices, id: \.self) { i in
                        Button { app.tools.style.pickColor(i) } label: {
                            Circle().fill(Color(uiColor: s.colors[i].ui(dark: dark))).frame(width: 30, height: 30).overlay { Circle().stroke(Theme.small.opacity(0.4), lineWidth: 0.5) }
                                .padding(3).overlay { Circle().stroke(i == s.colorIndex ? Theme.accent : .clear, lineWidth: 2) }.frame(width: 44, height: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("Pick Color \(i + 1)").accessibilityAddTraits(i == s.colorIndex ? .isSelected : [])
                    }
                }
            }
        }.foregroundStyle(Theme.text).padding(14).frame(width: 296).card()
    }
}

/// Every pen with its colors and thickness, beside the tip of the Pencil. It comes from More in `TipPalette`.
struct TipMenu: View {
    @Environment(AppState.self) private var app
    let session: Session, tip: CGPoint
    @State private var size = CGSize(width: 300, height: 260)
    var body: some View {
        GeometryReader { g in
            let area = g.frame(in: .global), x = tip.x - area.minX, y = tip.y - area.minY
            // Above the tip, where the hand is not. Below it if there is no room.
            let top = y - size.height - 24 > 8 ? y - size.height - 24 : y + 24
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    ForEach(WritingKind.allCases, id: \.self) { k in
                        IconButton(name: "Quick " + k.rawValue.capitalized, symbol: k.symbol, selected: app.tools.tool == .writing && app.tools.kind == k, tint: Theme.text) { app.tools.kind = k }
                    }
                    IconButton(name: "Quick Eraser", symbol: Tool.eraser.symbol, selected: app.tools.tool == .eraser, tint: Theme.text) { app.tools.pick(.eraser) }
                    IconButton(name: "Quick Lasso", symbol: Tool.lasso.symbol, selected: app.tools.tool == .lasso, tint: Theme.text) { app.tools.pick(.lasso); app.canvas.tip = nil }
                }.padding(.horizontal, 6).card()
                if app.tools.tool == .writing || app.tools.tool == .eraser { StyleCard(session: session) }
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .offset(x: min(max(x - size.width / 2, 8), max(8, g.size.width - size.width - 8)), y: min(max(top, 8), max(8, g.size.height - size.height - 8)))
        }.transition(.opacity)
    }
}

private extension WritingKind {
    var symbol: String { self == .pen ? "pencil.tip" : self == .pencil ? "pencil" : "highlighter" }
}

struct ToolMenu: View {
    @Environment(AppState.self) private var app
    @Environment(\.colorScheme) private var scheme
    let session: Session
    var isUpright = false
    @State private var showsStyle = false
    @State private var showsEraser = false
    @State private var picked = Color.blue
    @State private var showsColor = false

    var body: some View {
        if isUpright { upright } else { flat }
    }
    private var row: AnyLayout { isUpright ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0)) }
    /// Along the side of the page. It scrolls only if it does not fit.
    private var upright: some View {
        VStack(spacing: 10) {
            UndoButtons(session: session, isUpright: true)
            if app.barsMayHide, !app.barsAreShown { mainTools.transition(.opacity) }
            Group {
                switch app.tools.tool {
                case .writing: tall(writing)
                case .eraser: tall(eraser)
                case .image: PictureMenu(session: session, isUpright: true).card()
                case .lasso: tall(lassoTools)
                case .text: tall(typing)
                default: EmptyView()
                }
            }
        }
        .frame(width: 48).padding(.vertical, 4)
        .onChange(of: app.tools.tool) { app.canvas.addsSpace = false; app.canvas.showsStyle = false }
    }
    /// While the bars are away, the three tools one changes between are here. Pens and eraser have the eraser and pens beside them already.
    private var mainTools: some View {
        let tools: [Tool] = [.writing, .eraser].contains(app.tools.tool) ? [.lasso] : [.lasso, .writing, .eraser]
        return row { ForEach(tools, id: \.self) { t in IconButton(name: t.name, symbol: t.symbol, selected: app.tools.tool == t, tint: Theme.text) { app.tools.pick(t) } } }.card()
    }
    private func tall(_ v: some View) -> some View {
        ViewThatFits(in: .vertical) { v; ScrollView(showsIndicators: false) { v } }.card()
    }
    /// As wide as its buttons. It scrolls only if they do not fit.
    private func wide(_ v: some View, _ most: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { v }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: most).card()
    }
    private var flat: some View {
        HStack(spacing: 10) {
            UndoButtons(session: session)
            if app.barsMayHide, !app.barsAreShown { mainTools.transition(.opacity) }
            if app.tools.tool == .writing {
                let n = app.tools.style.colors.count
                wide(writing, 387 + 38 * CGFloat(n) + (n < WritingStyle.mostColors ? Theme.button : 0))
            } else if app.tools.tool == .eraser {
                wide(eraser, app.tools.eraser == .precise ? 610 : 494)
            } else if app.tools.tool == .image { PictureMenu(session: session).card() }
            else if app.tools.tool == .lasso { lassoTools.card() }
            else if app.tools.tool == .text { wide(typing, 520) }
        }
        .frame(height: 48).padding(.horizontal, 12)
        .onChange(of: app.tools.tool) { app.canvas.addsSpace = false; app.canvas.showsStyle = false }
    }

    /// How typed text looks. It changes the text being typed or chosen, and what is typed next.
    private var typing: some View {
        let s = app.tools.typing
        func set(_ body: (inout TypingStyle) -> Void) {
            var new = s
            body(&new)
            app.tools.typing = new
            app.canvas.canvas?.items.restyleText(new)
        }
        return row {
            IconButton(name: "Smaller Text", symbol: "textformat.size.smaller", tint: Theme.text) { if let n = s.next(bigger: false) { set { $0.size = n } } }
            Text("\(Int(s.size.rounded()))").font(.footnote.monospacedDigit().weight(.medium)).foregroundStyle(Theme.text).frame(width: 28).accessibilityLabel("Text size \(Int(s.size.rounded()))")
            IconButton(name: "Bigger Text", symbol: "textformat.size.larger", tint: Theme.text) { if let n = s.next(bigger: true) { set { $0.size = n } } }
            IconButton(name: "Bold", symbol: "bold", selected: s.bold, tint: Theme.text) { set { $0.bold.toggle() } }
            line
            let colors = app.tools.styles[.pen]?.colors ?? []
            ForEach(colors.indices, id: \.self) { i in
                Button { set { $0.color = colors[i] } } label: {
                    Circle().fill(Color(uiColor: colors[i].ui(dark: isDark))).frame(width: 22, height: 22).overlay { Circle().stroke(Theme.small.opacity(0.4), lineWidth: 0.5) }
                        .padding(3).overlay { Circle().stroke(colors[i] == s.color ? Theme.accent : .clear, lineWidth: 2) }.frame(width: 38, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Text Color \(i + 1)").accessibilityAddTraits(colors[i] == s.color ? .isSelected : [])
            }
        }
    }

    private var lassoTools: some View {
        row {
            Button {
                guard let l = app.canvas.lasso else { return app.tell("Circle something first, then tap Erase Selected") }
                l.deletePicked()
            } label: {
                Group { if isUpright { Image(systemName: "trash") } else { Label("Erase Selected", systemImage: "trash") } }.font(.footnote.weight(.medium)).foregroundStyle(Theme.text)
                    .padding(.horizontal, 14).frame(height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Erase Selected")
            if app.canvas.canColor {
                line
                ForEach(Array((app.tools.styles[.pen]?.colors ?? []).enumerated()), id: \.offset) { i, c in
                    Button { app.canvas.lasso?.color(c) } label: {
                        Circle().fill(Color(uiColor: c.ui(dark: isDark))).frame(width: 22, height: 22).overlay { Circle().stroke(Theme.small.opacity(0.4), lineWidth: 0.5) }.frame(width: 38, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Color \(i + 1)").accessibilityHint("Changes what is selected")
                }
                IconButton(name: "Other Color for Selected", symbol: "paintpalette", tint: Theme.text) { app.canvas.lasso?.chooseColor() }
            }
            line
            insertSpace
        }
    }

    private var insertSpace: some View {
        let on = app.canvas.addsSpace
        return Button {
            app.canvas.canvas?.lasso.clear()
            app.canvas.canvas?.items.select(nil)
            app.canvas.addsSpace = !on
            if !on { app.tell("Drag down to add space, or up to take it out") }
        } label: {
            Group { if isUpright { Image(systemName: "arrow.up.and.down").accessibilityLabel("Insert Space") } else { Label("Insert Space", systemImage: "arrow.up.and.down") } }.font(.footnote.weight(.medium)).foregroundStyle(on ? Theme.tileIcon : Theme.text)
                .padding(.horizontal, 10).frame(height: 36).background(on ? Theme.tile : .clear, in: RoundedRectangle(cornerRadius: Theme.corner))
                .padding(.horizontal, 4).frame(height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    /// On dark paper, PencilKit turns dark ink light and light ink dark. The buttons show what will be drawn.
    private var isDark: Bool { session.editor.page(session.current)?.isDark(app: scheme == .dark) ?? false }

    private var writing: some View {
        row {
            kinds
            line
            let s = app.tools.style
            ForEach(s.widths.indices, id: \.self) { i in
                Button { app.tools.style.pickWidth(i) } label: {
                    Capsule().fill(Theme.text).frame(width: 18, height: [2, 4, 7][min(i, 2)])
                        .frame(width: 34, height: 34).background(i == s.widthIndex ? Theme.tile.opacity(0.6) : .clear, in: RoundedRectangle(cornerRadius: 8)).frame(width: 40, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(["Thin", "Medium", "Thick"][min(i, 2)]).accessibilityAddTraits(i == s.widthIndex ? .isSelected : [])
            }
            line
            ForEach(s.colors.indices, id: \.self) { i in
                Button { app.tools.style.pickColor(i) } label: {
                    Circle().fill(Color(uiColor: s.colors[i].ui(dark: isDark))).frame(width: 22, height: 22).overlay { Circle().stroke(Theme.small.opacity(0.4), lineWidth: 0.5) }
                        .padding(3).overlay { Circle().stroke(i == s.colorIndex ? Theme.accent : .clear, lineWidth: 2) }.frame(width: 38, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Color \(i + 1)").accessibilityAddTraits(i == s.colorIndex ? .isSelected : [])
                .contextMenu { if s.colors.count > 1 { Button("Remove Color", role: .destructive) { app.tools.style.removeColor(i) } } }
            }
            if s.colors.count < WritingStyle.mostColors {
                IconButton(name: "Add Color", symbol: "plus", tint: Theme.text) { showsColor = true }
                    .popover(isPresented: $showsColor) {
                        VStack(spacing: 16) {
                            ColorPicker("New color", selection: $picked, supportsOpacity: false)
                            Button("Add") { _ = app.tools.style.add(RGBA(Color(uiColor: isDark ? PKInkingTool.convertColor(UIColor(picked), from: .dark, to: .light) : UIColor(picked)))); showsColor = false }.mainButton()
                        }.padding(20).frame(width: 260)
                    }
            }
            line
            IconButton(name: "Style", symbol: "slider.horizontal.3", tint: Theme.text) { showsStyle = true }.popover(isPresented: $showsStyle) { style }
        }.padding(isUpright ? .vertical : .horizontal, 4)
    }
    private var line: some View { Rectangle().fill(Theme.small.opacity(0.25)).frame(width: isUpright ? 24 : 1, height: isUpright ? 1 : 24).padding(isUpright ? .vertical : .horizontal, 6) }
    /// Pens and the eraser side by side, so changing between them never needs the bar above.
    @ViewBuilder private var kinds: some View {
        let writes = app.tools.tool == .writing
        ForEach(WritingKind.allCases, id: \.self) { k in
            IconButton(name: k.rawValue.capitalized, symbol: k.symbol, selected: writes && app.tools.kind == k, tint: Theme.text) {
                // Tapping the chosen one again pops out its colors and thickness.
                if writes, app.tools.kind == k { app.canvas.showsStyle.toggle() } else { app.tools.kind = k }
            }
        }
        IconButton(name: "Erase", symbol: Tool.eraser.symbol, selected: !writes, tint: Theme.text) { if writes { app.tools.pick(.eraser) } else { app.canvas.showsStyle.toggle() } }
    }

    private var style: some View {
        @Bindable var app = app
        let s = app.tools.style, i = s.widthIndex
        return Form {
            if app.tools.kind == .pen { Picker("Pen", selection: $app.tools.penType) { ForEach(PenType.allCases, id: \.self) { Text($0.rawValue.capitalized) } } }
            if s.widths.indices.contains(i) {
                VStack(alignment: .leading) {
                    Text("Thickness \(s.widths[i], format: .number.precision(.fractionLength(1)))")
                    Slider(value: $app.tools.style.widths[i], in: app.tools.kind == .highlighter ? 6...40 : 0.8...16)
                }
            }
            Toggle("Hold for a clean shape", isOn: $app.tools.holdMakesShapes)
            Toggle("Scribble to erase", isOn: $app.tools.scribbleErases)
        }.frame(width: 330, height: 300)
    }

    private var eraser: some View {
        @Bindable var app = app
        return row {
            kinds
            line
            if isUpright {
                IconButton(name: "Precise", symbol: "circle.dotted", selected: app.tools.eraser == .precise, tint: Theme.text) { app.tools.eraser = .precise }
                IconButton(name: "Whole Stroke", symbol: "scribble", selected: app.tools.eraser == .stroke, tint: Theme.text) { app.tools.eraser = .stroke }
            } else {
            Picker("Eraser", selection: $app.tools.eraser) {
                Text("Precise").tag(EraserMode.precise)
                Text("Whole Stroke").tag(EraserMode.stroke)
            }.pickerStyle(.segmented).frame(width: 220)
            if app.tools.eraser == .precise { Slider(value: $app.tools.eraserWidth, in: 4...60).frame(width: 110).padding(.leading, 8).accessibilityLabel("Eraser size") }
            }
            IconButton(name: "Eraser Options", symbol: "slider.horizontal.3", tint: Theme.text) { showsEraser = true }.popover(isPresented: $showsEraser) {
                Form {
                    Section("Erases") { ForEach(WritingKind.allCases, id: \.self) { k in Toggle(k.rawValue.capitalized, isOn: erases(k)) } }
                    if isUpright, app.tools.eraser == .precise { Slider(value: $app.tools.eraserWidth, in: 4...60) { Text("Eraser size") } minimumValueLabel: { Text("Size") } maximumValueLabel: { Text("") } }
                    Toggle("Go back to the last tool after erasing", isOn: $app.tools.returnsAfterErasing)
                }.frame(width: 330, height: 330)
            }
        }.padding(isUpright ? .vertical : .horizontal, 4).frame(height: isUpright ? nil : 48)
    }
    private func erases(_ k: WritingKind) -> Binding<Bool> {
        Binding { app.tools.erases.contains(k) } set: { on in if on { app.tools.erases.insert(k) } else if app.tools.erases.count > 1 { app.tools.erases.remove(k) } }
    }
}

struct PagesPanel: View {
    @Environment(AppState.self) private var app
    @Environment(\.colorScheme) private var scheme
    let session: Session
    @State private var tab = 0
    @State private var toDelete: PageID?
    @State private var contents: [PDFContents.Entry] = []

    var body: some View {
        VStack(spacing: 12) {
            Picker("Show", selection: $tab) { Text("Pages").tag(0); if !contents.isEmpty { Text("Contents").tag(3) }; Text("Bookmarks").tag(1); Text("Trash").tag(2) }.pickerStyle(.segmented)
            let list = tab == 0 ? session.editor.order : tab == 1 ? session.editor.order.filter { session.editor.bookmark($0) != nil } : session.editor.trashed
            if tab == 3 {
                contentsList
            } else if list.isEmpty {
                Text(tab == 1 ? "No bookmarks yet." : "No pages in the trash.").font(.callout).foregroundStyle(Theme.small).frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { r in
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) { ForEach(list, id: \.self) { cell($0) } }.padding(.bottom, 80)
                    }.onAppear { r.scrollTo(session.current) }
                }
            }
        }
        .padding(14).frame(width: contents.isEmpty ? 300 : 340).background(Theme.panel).foregroundStyle(Theme.text)
        // Again when pages come or go, because a PDF can be added, undone or put back.
        .task(id: Set(session.editor.order + session.editor.trashed)) {
            await session.readBackgrounds()
            var all: [PDFContents.Entry] = []
            for f in session.pdfsInUse where f.type == "pdf" { all += await app.pdfs.contents(of: f, in: session) }
            guard !Task.isCancelled else { return }
            contents = all
            if all.isEmpty, tab == 3 { tab = 0 }
        }
        .confirmationDialog("Delete this page forever?", isPresented: Binding { toDelete != nil } set: { if !$0 { toDelete = nil } }, titleVisibility: .visible) {
            Button("Delete Forever", role: .destructive) { if let p = toDelete { session.change { $0.deleteForever(p) } } }
        } message: { Text("This cannot be undone, and it clears this document's undo steps.") }
    }
    private var contentsList: some View {
        let places = session.pdfPlaces, numbers = Dictionary(session.editor.order.enumerated().map { ($1, $0 + 1) }, uniquingKeysWith: { a, _ in a })
        return ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(contents) { e in
                    let p = e.page.flatMap { places[PDFBackground(file: e.id.file, page: $0)] }
                    Button { if let p { app.jump(to: p, in: session) } } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Text(e.title).multilineTextAlignment(.leading).padding(.leading, CGFloat(e.depth) * 14)
                            Spacer(minLength: 8)
                            if let p, let n = numbers[p] { Text("\(n)").foregroundStyle(Theme.small).monospacedDigit() }
                        }
                        .font(e.depth == 0 ? .callout.weight(.semibold) : .callout).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    // Its page was deleted or is in the trash.
                    .buttonStyle(.plain).disabled(p == nil).opacity(p == nil ? 0.35 : 1)
                }
            }.padding(.bottom, 80)
        }
    }
    private func cell(_ p: PageID) -> some View {
        let n = session.editor.order.firstIndex(of: p)
        return VStack(spacing: 4) {
            Button { if tab != 2 { app.canvas.finishEditing(); Task { await session.show(p) } } } label: {
                Thumbnail(session: session, page: p, dark: scheme == .dark)
                    .overlay { RoundedRectangle(cornerRadius: 4).stroke(p == session.current && tab != 2 ? Theme.accent : Theme.small.opacity(0.3), lineWidth: p == session.current && tab != 2 ? 2.5 : 1) }
            }.buttonStyle(.plain).accessibilityLabel(n.map { "Page \($0 + 1)" } ?? "Page in trash")
            // Hold a page and drag it to its new place.
            .modifier(PageDrag(session: session, page: p, isOn: tab == 0 && !session.isReadOnly && !app.isReading))
            Menu {
                if let n {
                    Button("Move Earlier") { session.change { $0.move(p, to: n - 1) } }.disabled(n == 0)
                    Button("Move Later") { session.change { $0.move(p, to: n + 1) } }.disabled(n == session.editor.order.count - 1)
                    Button("Move to Trash", role: .destructive) { session.change { $0.trash(p, date: Date()) }; Task { await session.show(session.current) } }.disabled(session.editor.order.count < 2)
                } else {
                    Button("Put Back") { session.change { $0.putBack(p) } }
                    Button("Delete Forever…", role: .destructive) { toDelete = p }
                }
            } label: { Label(n.map { "\($0 + 1)" } ?? "Options", systemImage: "chevron.down").labelStyle(.titleAndIcon).font(.footnote).foregroundStyle(Theme.small).frame(minHeight: 32) }.disabled(session.isReadOnly || app.isReading)
        }.id(p)
    }
}

private struct PageDrag: ViewModifier {
    let session: Session, page: PageID, isOn: Bool
    @State private var isOver = false
    func body(content: Content) -> some View {
        if isOn {
            content
                .draggable("page " + page.description)
                .dropDestination(for: String.self) { all, _ in
                    guard let from = session.editor.order.first(where: { "page " + $0.description == all.first }), from != page, let to = session.editor.order.firstIndex(of: page) else { return false }
                    session.change { $0.move(from, to: to) }
                    return true
                } isTargeted: { isOver = $0 }
                .overlay { if isOver { RoundedRectangle(cornerRadius: 4).stroke(Theme.accent, lineWidth: 3) } }
        } else { content }
    }
}

struct Thumbnail: View {
    @Environment(AppState.self) private var app
    let session: Session, page: PageID, dark: Bool
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            if let image { Image(uiImage: image).resizable().scaledToFit() } else { Rectangle().fill(Theme.background).aspectRatio(0.77, contentMode: .fit) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .task(id: Thumbnails.key(page, session, dark: dark)) {
            // Waits for a pause in writing.
            if image != nil { do { try await Task.sleep(for: .seconds(1.2)) } catch { return } }
            if let i = await app.thumbnails.image(page, session, dark: dark, app: app) { image = i }
        }
    }
}

struct FindPanel: View {
    @Environment(AppState.self) private var app
    let done: () -> Void
    @State private var query = ""
    var body: some View {
        VStack(spacing: 0) {
            TextField("Search notes, handwriting and PDFs", text: $query).textFieldStyle(.roundedBorder).padding(14)
            SearchResults(query: query, first: app.model.current, done: done)
        }.background(Theme.panel)
    }
}

struct SearchResults: View {
    @Environment(AppState.self) private var app
    let query: String
    var first: DocumentID?
    var done: () -> Void = {}
    var body: some View {
        let hits = app.model.search(query), sorted = hits.filter { $0.document == first } + hits.filter { $0.document != first }
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            Spacer()
        } else if sorted.isEmpty {
            Text("Nothing found. New writing can be searched a few seconds after you stop.").font(.callout).foregroundStyle(Theme.small).padding().frame(maxHeight: .infinity, alignment: .top)
        } else {
            List {
                if sorted[0].isSimilar { Section("Similar") { rows(sorted) } } else { rows(sorted) }
            }.listStyle(.plain)
        }
    }
    private func rows(_ hits: [SearchHit]) -> some View {
        ForEach(hits, id: \.self) { h in
            Button {
                app.canvas.finishEditing()
                Task {
                    if await app.model.open(h.document, page: h.page) != nil { app.finder.start(query, h, app.model) }
                    done()
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.model.library.entries[h.document]?.title ?? "").font(.subheadline.bold())
                    if h.source != .title { Text(h.snippet).font(.footnote).foregroundStyle(Theme.small).lineLimit(2) }
                }.foregroundStyle(Theme.text).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
    }
}

/// Says that a PDF is being added, or leads back to where a link was followed.
private struct WayBack: View {
    @Environment(AppState.self) private var app
    let session: Session
    var body: some View {
        if session.isAddingPDF {
            HStack(spacing: 10) { ProgressView(); Text("Adding PDF") }.font(.callout).foregroundStyle(Theme.text).padding(.horizontal, 16).frame(height: 44).card()
        } else if let b = app.wayBack, b.document == session.id, b.page != session.current, let i = session.editor.order.firstIndex(of: b.page) {
            Button { app.goBack(in: session) } label: {
                Label("Back to page \(i + 1)", systemImage: "arrow.uturn.backward").font(.callout).foregroundStyle(Theme.text).padding(.horizontal, 16).frame(height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).card()
        }
    }
}
