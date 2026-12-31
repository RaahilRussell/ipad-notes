import NotesCore
import SwiftUI

/// The video, and under it one row of buttons. On its side there is room below that for the chat.
/// The same view in both places, so that the video plays on when it moves.
struct VideoPane: View {
    @Environment(AppState.self) private var app
    let session: Session, place: VideoLayout
    let mayBeBeside: Bool, window: CGSize
    let line: DragLine
    /// Handed over by the view that draws the bars, so that the button can never say something else than what shows.
    let barsAreShown: Bool

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                VideoHost(video: app.video, controller: app.video.controller, isWriting: { [weak ask = app.ask] in ask?.isWriting == true })
                    .overlay { state }
                    .frame(height: place.video)
                VideoBar(session: session, mayBeBeside: mayBeBeside, isBeside: place.isBeside, barsAreShown: barsAreShown)
                    .frame(height: VideoLayout.bar)
                    .overlay { if !place.isBeside { grip(isUpright: false) } }
                    .contentShape(Rectangle())
                    .modifier(drag(isOn: !place.isBeside))
                if place.isBeside {
                    if app.ask.isOpen { AskSidebar(session: session, isWide: true, isCover: true).transition(.opacity) } else { Color.clear }
                }
            }
            if place.isBeside {
                Color.clear.frame(width: VideoLayout.strip).overlay { grip(isUpright: true) }.contentShape(Rectangle()).modifier(drag(isOn: true))
            }
        }
        .onChange(of: app.recorder.isOn, initial: true) { _, on in app.video.hold(on) }
        .modifier(NotWhileWriting())
        .background { Theme.panel.ignoresSafeArea(edges: [.top, .bottom]) }
    }
    private func grip(isUpright: Bool) -> some View {
        Capsule().fill(Theme.small.opacity(0.55)).frame(width: isUpright ? 5 : 36, height: isUpright ? 36 : 5)
            .frame(width: isUpright ? VideoLayout.strip : 80, height: isUpright ? 80 : VideoLayout.bar)
            .accessibilityElement().accessibilityLabel("Video Size")
            .accessibilityValue("\(Int(100 * (isUpright ? place.width / max(window.width, 1) : place.video / max(window.height, 1)))) percent\(app.video.isPlaying ? ", playing" : "")")
            .accessibilityAdjustableAction { d in resize(size + (d == .increment ? 40 : -40)) }
    }
    private var size: CGFloat { place.isBeside ? place.width : place.video }
    private func moved(_ v: DragGesture.Value) -> CGFloat { size + (place.isBeside ? v.translation.width : v.translation.height) }
    private func drag(isOn: Bool) -> DragsLine {
        DragsLine(line: line, isOn: isOn, at: { limited(moved($0)) + (place.isBeside ? 0 : VideoLayout.bar) },
                  ended: { v in if !place.isBeside, moved(v) < 90 { app.video.close() } else { resize(limited(moved(v))) } })
    }
    private func limited(_ n: CGFloat) -> CGFloat { place.isBeside ? min(max(n, 340), window.width - 420) : min(max(n, VideoLayout.least), window.height * 0.7) }
    private func resize(_ n: CGFloat) {
        if place.isBeside { app.video.resize(sideShare: n / max(window.width, 1)) }
        else { app.video.resize(share: app.video.isWide ? VideoLayout.share(height: n, width: place.width, window: window.height) : n / max(window.height, 1)) }
    }
    /// Only while there is no player yet, because nothing may lie over YouTube's.
    @ViewBuilder private var state: some View {
        switch app.video.load {
        case .loading: ProgressView().tint(.white).allowsHitTesting(false)
        case .failed:
            VStack(spacing: 12) {
                Text("The video did not load. Your notes are fine.").font(.callout).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                Button("Try Again") { app.video.reload() }.mainButton()
            }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(.black)
        case .shown: EmptyView()
        }
    }
}

private struct VideoBar: View {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    let session: Session, mayBeBeside: Bool, isBeside: Bool, barsAreShown: Bool
    var body: some View {
        HStack(spacing: 0) {
            // Beside the notes the chat is right below, with its own name and cross.
            if !(isBeside && app.ask.isOpen) {
            Button { if app.ask.isOpen { withAnimation(.easeOut(duration: 0.2)) { app.ask.tuck(true) } } else { app.ask.toggle() } } label: {
                let isBack = app.ask.isOpen && !isBeside
                Label(isBack ? "Notes" : app.ask.site.name, systemImage: isBack ? "pencil.tip" : "sparkles").font(.footnote.weight(.semibold)).foregroundStyle(app.ask.isOpen ? Theme.tileIcon : Theme.text)
                    .padding(.horizontal, 12).frame(height: 32).background(app.ask.isOpen ? Theme.tile : Theme.small.opacity(0.14), in: Capsule()).frame(height: Theme.button).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(app.ask.isOpen ? "Back to Notes" : "Show \(app.ask.site.name)")
            }
            // The bars come down from here, because the edge of the screen belongs to the video.
            if app.barsMayHide, !isBeside, !app.ask.isOpen { IconButton(name: barsAreShown ? "Hide Toolbar" : "Show Toolbar", symbol: "menubar.rectangle", selected: barsAreShown, tint: Theme.text) { app.showBars(!barsAreShown) } }
            Spacer(minLength: 88)
            if mayBeBeside {
                IconButton(name: isBeside ? "Video Above Notes" : "Video Beside Notes", symbol: isBeside ? "rectangle.split.1x2" : "rectangle.split.2x1", tint: Theme.text) { app.video.putBeside(!isBeside) }
            }
            Menu {
                Button("Reload Video", systemImage: "arrow.clockwise") { app.video.reload() }
                Button("Open Video Outside Notes", systemImage: "arrow.up.forward.app") { if let v = app.video.now { app.video.quiet(); openURL(v.address) } }
            } label: { MenuIcon("ellipsis") }.accessibilityLabel("Video Options")
            IconButton(name: "Close Video", symbol: "xmark", tint: Theme.text) { app.video.close() }
        }
        .padding(.leading, 8).padding(.trailing, 4)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

private struct VideoHost: UIViewControllerRepresentable {
    let video: VideoWatch, controller: UIViewController?, isWriting: () -> Bool
    func makeUIViewController(context: Context) -> AskSiteView.Host { AskSiteView.Host() }
    func updateUIViewController(_ h: AskSiteView.Host, context: Context) { h.isWriting = isWriting; h.show(controller) }
    static func dismantleUIViewController(_ h: AskSiteView.Host, coordinator: ()) { h.show(nil) }
}
