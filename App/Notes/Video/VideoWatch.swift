import NotesCore
import SwiftUI
import UIKit
import WebKit

/// The video above the notes, or beside them: what plays, and what comes back when it closes.
@MainActor @Observable
final class VideoWatch {
    @ObservationIgnored weak var app: AppState?
    private(set) var now: VideoLink?
    var isOpen: Bool { now != nil }
    /// For when the iPad is on its side.
    private(set) var isBeside: Bool { didSet { keep(isBeside, "videoBeside") } }
    /// A part of the window that the person chose. Nil is the video's own shape.
    private(set) var share: Double? { didSet { keep(share, "videoShare") } }
    private(set) var sideShare: Double? { didSet { keep(sideShare, "videoSideShare") } }

    enum Load { case loading, shown, failed }
    fileprivate(set) var load = Load.loading
    fileprivate(set) var isPlaying = false
    /// The player refused this one, so its website shows instead.
    fileprivate(set) var isOnItsSite = false
    @ObservationIgnored private(set) var controller: UIViewController?
    /// The chat was open when the video came.
    @ObservationIgnored private var hadChat = false
    @ObservationIgnored private var hadBars = true
    /// Goes up with each opening and closing. The last one counts.
    @ObservationIgnored private var run = 0
    private let isTest: Bool

    init(isTest: Bool) {
        self.isTest = isTest
        let d = isTest ? nil : UserDefaults.standard
        isBeside = d?.bool(forKey: "videoBeside") ?? false
        share = d?.object(forKey: "videoShare") as? Double
        sideShare = d?.object(forKey: "videoSideShare") as? Double
    }
    private func keep(_ v: Any?, _ key: String) { if !isTest { UserDefaults.standard.set(v, forKey: key) } }

    /// The video's own shape again, unless a website shows, which has none.
    var isWide: Bool { now?.isWide == true && !isOnItsSite }

    func open(_ v: VideoLink) {
        guard let app, app.model.session != nil else { return }
        // The sound of a video can take the microphone away.
        guard !app.recorder.isOn else { return app.tell("Stop recording first, then open the video") }
        app.player.pause()
        run += 1
        let mine = run
        Task {
            await app.ask.strokeEnds()
            guard run == mine, app.model.session != nil else { return }
            if !isOpen { hadChat = false; hadBars = app.barsAreShown }
            if app.ask.isOpen { hadChat = true }
            (load, isPlaying, isOnItsSite) = (.loading, false, false)
            if controller == nil { controller = isTest ? UIViewController() : VideoController(self) }
            withAnimation(.easeOut(duration: 0.2)) {
                now = v
                app.ask.tuck(true)
                app.showBars(false)      // the room is for the notes now
            }
            (controller as? VideoController)?.play(v)
        }
    }
    /// Everything is as it was before the video.
    func close() {
        guard isOpen, let app else { return }
        run += 1
        let mine = run
        quiet()
        Task {
            await app.ask.strokeEnds()
            guard run == mine else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                now = nil
                if hadChat { app.ask.tuck(false) }
                app.showBars(hadBars)
            }
            controller = nil
        }
    }
    /// In the library there is no video, and the next note does not start with one.
    func leave() {
        guard isOpen else { return }
        run += 1
        quiet()
        (now, controller) = (nil, nil)
        if hadChat { app?.ask.tuck(false) }
    }
    /// Closed by hand, the chat does not come back after the video.
    func chatClosed() { hadChat = false }
    func quiet() { (controller as? VideoController)?.quiet() }
    /// While a note is recorded, nothing plays: the sound could take the microphone away.
    func hold(_ on: Bool) {
        guard let c = controller as? VideoController, c.isHeld != on else { return }
        c.isHeld = on
        if on { app?.tell("The video waits until the recording ends") }
    }
    fileprivate func gaveUp(on v: VideoLink) { if load == .loading, now == v { load = .failed } }
    func reload() {
        guard let now else { return }
        (load, isPlaying, isOnItsSite) = (.loading, false, false)
        (controller as? VideoController)?.play(now)
    }
    func putBeside(_ b: Bool) { resize { self.isBeside = b } }
    func resize(share s: Double?) { resize { self.share = s } }
    func resize(sideShare s: Double?) { resize { self.sideShare = s } }
    /// The page changes size once, and not under a stroke.
    private func resize(_ f: @escaping () -> Void) {
        Task { await app?.ask.strokeEnds(); withAnimation(.easeOut(duration: 0.2)) { f() } }
    }
}

/// YouTube's own player, or the website of the video. The app only starts and pauses it. Nothing may lie over YouTube's player.
final class VideoController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private weak var watch: VideoWatch?
    private let web: WKWebView
    private var video: VideoLink?
    /// A website shows, and not the app's own page with YouTube's player in it.
    private var isSite = false
    private var hasDied = false
    /// Cleared by anything that wants quiet, also while the player is still loading.
    private var mayPlay = false, waiting: Task<Void, Never>?
    var isHeld = false { didSet { if isHeld { quiet() }; web.setAllMediaPlaybackSuspended(isHeld) } }

    /// YouTube wants to know which app its player is in, by the app's ID as an address. Without it: error 153.
    /// https://developers.google.com/youtube/terms/required-minimum-functionality#set-the-referer
    private static let origin = "https://" + (Bundle.main.bundleIdentifier ?? "private.notes.ipad").lowercased()

    /// Lets go of the controller, which the web view would otherwise keep for ever.
    private final class Ear: NSObject, WKScriptMessageHandler {
        weak var to: VideoController?
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { if m.frameInfo.isMainFrame, let s = m.body as? String { to?.heard(s) } }
    }

    init(_ w: VideoWatch) {
        watch = w
        let c = WKWebViewConfiguration(), ear = Ear()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.preferences.isElementFullscreenEnabled = true
        c.userContentController.add(ear, name: "notes")
        web = WKWebView(frame: .zero, configuration: c)
        super.init(nibName: nil, bundle: nil)
        ear.to = self
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
    }
    required init?(coder: NSCoder) { nil }
    override func loadView() {
        view = UIView()
        view.backgroundColor = .black
        web.isOpaque = false
        web.backgroundColor = .clear
        web.frame = view.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(web)
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hasDied { watch?.reload() }
    }
    /// In the library it is quiet. Going to another note only moves it, so it plays on.
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.5))
            if let self, self.viewIfLoaded?.window == nil { self.quiet() }
        }
    }
    func quiet() { mayPlay = false; web.pauseAllMediaPlayback() }

    func play(_ v: VideoLink) {
        video = v
        hasDied = false
        mayPlay = !isHeld
        waiting?.cancel()
        waiting = Task { [weak self] in try? await Task.sleep(for: .seconds(15)); if !Task.isCancelled { self?.watch?.gaveUp(on: v) } }
        guard case .youTube(let id) = v.kind else { return showSite(v.address) }
        isSite = false
        // `id` is eleven letters and digits, checked by VideoLink.
        web.scrollView.isScrollEnabled = false
        web.loadHTMLString(Self.player.replacingOccurrences(of: "VIDEO", with: id).replacingOccurrences(of: "START", with: "\(v.start)").replacingOccurrences(of: "ORIGIN", with: Self.origin), baseURL: URL(string: Self.origin))
    }
    private func showSite(_ u: URL) {
        isSite = true
        web.scrollView.isScrollEnabled = true
        web.load(URLRequest(url: u))
    }
    private static let player = """
    <!DOCTYPE html><html><head><meta name="viewport" content="width=device-width, initial-scale=1, user-scalable=no"><meta name="referrer" content="strict-origin-when-cross-origin">
    <style>html, body { margin: 0; height: 100%; background: #000; overflow: hidden } #p, iframe { width: 100%; height: 100%; border: 0; display: block }</style></head><body><div id="p"></div><script>
    const say = s => window.webkit.messageHandlers.notes.postMessage(String(s));
    function onYouTubeIframeAPIReady() {
      window.player = new YT.Player('p', { width: '100%', height: '100%', videoId: 'VIDEO',
        playerVars: { playsinline: 1, rel: 0, start: START, origin: 'ORIGIN', widget_referrer: 'ORIGIN' },
        events: { onReady: () => say('ready'), onStateChange: e => say(e.data === 1 ? 'playing' : 'still'), onError: e => say('refused ' + e.data) } });
    }
    </script><script src="https://www.youtube.com/iframe_api" onerror="say('offline')"></script></body></html>
    """
    private func heard(_ s: String) {
        guard !isSite, let watch else { return }
        switch s {
        case "ready":
            watch.load = .shown
            if mayPlay, viewIfLoaded?.window != nil { web.evaluateJavaScript("player.playVideo()") }
        case "playing": watch.load = .shown; watch.isPlaying = true
        case "still": watch.isPlaying = false
        case "offline": watch.load = .failed
        default:
            // Its owner may allow it only on YouTube. The website plays it, or says why not.
            guard s.hasPrefix("refused"), let video else { return }
            watch.isPlaying = false
            watch.isOnItsSite = true
            showSite(video.address)
        }
    }

    // MARK: Going places

    /// Another video takes this one's place. Links out of the player ask first. On a website, one moves freely, such as for signing in.
    private func go(_ u: URL) {
        guard let app = watch?.app else { return }
        if let v = VideoLink(u) {
            if v.address.host() == video?.address.host(), v.kind == video?.kind, !isSite { watch?.isOnItsSite = true; showSite(v.address) } else { app.video.open(v) }
        } else if isSite { web.load(URLRequest(url: u)) } else if PDFLinks.mayOpen(u) { app.askedLink = u }
    }
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, preferences p: WKWebpagePreferences, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        let isMain = a.targetFrame?.isMainFrame != false, u = a.request.url
        // The player is at the top of YouTube's page for phones, and in the middle of the other one.
        if isMain, u?.host()?.hasSuffix("youtube.com") == true { p.preferredContentMode = .mobile }
        if isMain, a.navigationType == .linkActivated, let u, !isSite || VideoLink(u) != nil {
            decisionHandler(.cancel, p)
            return go(u)
        }
        decisionHandler(.allow, p)
    }
    /// There are no windows here, so what would open one comes in this place.
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url, ["http", "https"].contains(u.scheme) { go(u) }
        return nil
    }
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) { if isSite { watch?.load = .shown } }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        let e = e as NSError
        // Not when another page took its place, or a video file plays by itself.
        guard e.code != NSURLErrorCancelled, e.domain != "WebKitErrorDomain" else { return }
        if isSite { watch?.load = .failed }
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { if w.window != nil { watch?.reload() } else { hasDied = true } }
    func webView(_ w: WKWebView, requestMediaCapturePermissionFor o: WKSecurityOrigin, initiatedByFrame f: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void) { decisionHandler(.deny) }
}
