import NotesCore
import SafariServices
import SwiftUI
import UIKit
import WebKit

/// Shows the chosen website. Websites belong to `AskAI`, so they keep their place when the sidebar moves or closes.
struct AskSiteView: UIViewControllerRepresentable {
    let ask: AskAI, site: AskSite, reloads: Int, session: Session
    func makeUIViewController(context: Context) -> Host { Host() }
    func updateUIViewController(_ h: Host, context: Context) {
        // The hand rests on the sidebar while the Pencil writes beside it.
        h.isWriting = { [weak ask] in ask?.isWriting == true || ask?.isInBox == true }
        h.show(ask.controller(for: site))
    }
    static func dismantleUIViewController(_ h: Host, coordinator: ()) { h.show(nil) }

    final class Host: UIViewController {
        private final class Still: UIView {
            var isWriting: () -> Bool = { false }
            override func hitTest(_ p: CGPoint, with event: UIEvent?) -> UIView? { bounds.contains(p) && isWriting() ? self : super.hitTest(p, with: event) }
        }
        var isWriting: () -> Bool = { false } { didSet { (view as? Still)?.isWriting = isWriting } }
        private var shown: UIViewController?
        override func loadView() { view = Still() }
        func show(_ c: UIViewController?) {
            guard c !== shown else { return }
            // Only if it is still here: a new host may have taken it already.
            if let old = shown, old.parent === self {
                old.willMove(toParent: nil)
                old.view.removeFromSuperview()
                old.removeFromParent()
            }
            shown = c
            guard let c else { return }
            if c.parent != nil { c.willMove(toParent: nil); c.view.removeFromSuperview(); c.removeFromParent() }
            addChild(c)
            c.view.frame = view.bounds
            c.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(c.view)
            c.didMove(toParent: self)
        }
    }
}

/// Claude and Gemini in Apple's own Safari view. The app can neither see into it nor control it, and Google allows signing in there.
@MainActor enum SafariSite {
    private final class Finish: NSObject, SFSafariViewControllerDelegate {
        let done: () -> Void
        let play: (VideoLink) -> Void
        init(play p: @escaping (VideoLink) -> Void, _ d: @escaping () -> Void) { play = p; done = d }
        func safariViewControllerDidFinish(_ c: SFSafariViewController) { done() }
        /// In the Share menu, for a video that opened in here.
        func safariViewController(_ c: SFSafariViewController, activityItemsFor u: URL, title: String?) -> [UIActivity] { VideoLink(u).map { [PlayWithNotes($0, play)] } ?? [] }
    }
    private final class PlayWithNotes: UIActivity {
        let video: VideoLink, play: (VideoLink) -> Void
        init(_ v: VideoLink, _ p: @escaping (VideoLink) -> Void) { video = v; play = p; super.init() }
        override class var activityCategory: UIActivity.Category { .action }
        override var activityType: UIActivity.ActivityType? { .init("private.notes.play") }
        override var activityTitle: String? { "Play With My Notes" }
        override var activityImage: UIImage? { UIImage(systemName: "play.rectangle") }
        override func canPerform(withActivityItems items: [Any]) -> Bool { true }
        override func perform() { activityDidFinish(true); play(video) }
    }
    private final class Controller: SFSafariViewController { var finish: Finish? }
    static func make(_ s: AskSite, play: @escaping (VideoLink) -> Void, done: @escaping () -> Void) -> UIViewController {
        let c = SFSafariViewController.Configuration()
        c.barCollapsingEnabled = true
        let v = Controller(url: s.address, configuration: c)
        v.dismissButtonStyle = .close
        v.preferredControlTintColor = Theme.accentUI
        v.finish = Finish(play: play, done)
        v.delegate = v.finish
        return v
    }
}

/// ChatGPT's website. On a tap, it pastes the pictures and one question and presses Send, once. Without a question it only pastes. It never reads a chat.
final class ChatController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    enum Result: String { case sent, attached, hasWords, joined, busy, signedOut, robot, notLoaded, inBox, noWords, late, unsure, failed, stopped }

    private weak var app: AppState?
    private let site: AskSite, web: WKWebView
    /// A window that the website opened, such as for signing in with Apple.
    private var popup: UIView?, popupWeb: WKWebView?
    /// The app's own corner of the page, which the website cannot see.
    private let world = WKContentWorld.world(name: "Notes")
    /// Which sending is going on. A stop or a newer one ends an older one, wherever it is.
    private var run = 0
    /// The system ended the website while it was hidden. It loads again when it next shows.
    private var hasDied = false

    init(_ s: AskSite, app: AppState?) {
        site = s
        self.app = app
        web = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        super.init(nibName: nil, bundle: nil)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.load(URLRequest(url: s.address))
    }
    required init?(coder: NSCoder) { nil }
    override func loadView() {
        view = UIView()
        view.backgroundColor = Theme.panelUI
        web.isOpaque = false
        web.backgroundColor = .clear
        fill(view, with: web)
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hasDied { reload() }
    }
    /// Closed, it neither listens nor plays.
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        quiet()
    }
    func quiet() {
        for w in [web, popupWeb].compactMap({ $0 }) {
            w.setMicrophoneCaptureState(.none)
            w.setCameraCaptureState(.none)
            w.pauseAllMediaPlayback()
        }
    }
    func reload() {
        hasDied = false
        app?.ask.load = .loading
        // A sign-in page that leads nowhere has no way back of its own.
        if popup != nil { closePopup() }
        if isOurs(web.url?.host()) { web.reload() } else { web.load(URLRequest(url: site.address)) }
    }
    private func fill(_ v: UIView, with w: UIView) {
        w.frame = v.bounds
        w.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.addSubview(w)
    }

    // MARK: Sending

    func send(_ base64: [String], words: String) async -> Result {
        run += 1
        let mine = run
        if web.url == nil, !web.isLoading { reload() }      // it could not load before
        for _ in 0..<100 where web.isLoading && web.estimatedProgress < 0.5 && run == mine { try? await Task.sleep(for: .seconds(0.15)) }
        guard run == mine else { return .stopped }
        guard let host = web.url?.host(), web.estimatedProgress > 0.1 else { return .notLoaded }
        guard popup == nil, isOurs(host) else { return .signedOut }
        do {
            let r = try await web.callAsyncJavaScript(Self.script, arguments: ["pngs": base64, "words": words, "run": mine], in: nil, contentWorld: world)
            return (r as? String).flatMap(Result.init) ?? .unsure
        } catch { return .unsure }
    }
    func stop() {
        run += 1
        web.evaluateJavaScript("window.notesRun = 0", in: nil, in: world)
    }
    private func isOurs(_ host: String?) -> Bool { host == "chatgpt.com" || host == "www.chatgpt.com" }

    /// Does what a person would: paste the pictures, type the question, press Send. Whatever is not as expected stops it before Send.
    private static let script = #"""
    window.notesRun = run;
    const off = () => window.notesRun !== run;
    const wait = ms => new Promise(r => setTimeout(r, ms));
    const until = async (f, ms) => { const end = Date.now() + ms; for (;;) { if (off()) return null; const v = f(); if (v) return v; if (Date.now() > end) return null; await wait(150); } };
    const seen = e => !!e && e.getClientRects().length > 0 && e.getBoundingClientRect().height > 1;
    const robot = () => /just a moment/i.test(document.title) || [...document.querySelectorAll('#challenge-form, #challenge-running, iframe[src*="challenges.cloudflare.com"]')].some(e => seen(e) && e.getBoundingClientRect().height > 40);
    const signedOut = () => location.pathname.startsWith('/auth') || [...document.querySelectorAll('[data-testid="login-button"]')].some(seen);

    // Looked up each time, because the website may put a new message box in the place of the old one.
    const box = () => [...document.querySelectorAll('#prompt-textarea, form [contenteditable="true"], form textarea')].find(seen);
    const form = () => { const b = box(); return b && (b.closest('form') || b.parentElement.parentElement); };
    const tidy = s => s.replace(/\s+/g, ' ').trim();
    const inside = () => { const b = box(); return b ? tidy(b.value ?? b.innerText ?? '') : ''; };
    const pictures = () => form()?.querySelectorAll('img, [style*="background-image"]').length ?? 0;
    // Not the ones that turn off a way of answering, such as "Study, click to remove".
    const removers = () => [...(form()?.querySelectorAll('button[aria-label*="Remove" i]') ?? [])].filter(b => !/, click to remove$/i.test(b.getAttribute('aria-label'))).length;
    const left = () => form()?.querySelectorAll('img[src^="blob:"], img[src*="/backend-api/"], img[src*="oaiusercontent"]').length ?? 0;      // in any language
    const said = tidy(words);

    const fresh = document.readyState !== 'complete';
    await until(() => robot() || signedOut() || (box() && document.readyState === 'complete'), 15000);
    if (off()) return 'stopped';
    if (robot()) return 'robot';
    if (signedOut()) return 'signedOut';
    if (!box()) return 'failed';
    if (fresh || performance.now() < 8000) await wait(1500);
    if (off()) return 'stopped';
    if (!box()) return 'failed';
    if (seen(document.querySelector('[data-testid="stop-button"]'))) return 'busy';
    if (inside() || removers() || left()) return 'hasWords';

    const before = pictures();
    const some = () => pictures() > before || removers() > 0;
    // Every page, not just the first ones to arrive.
    const attached = () => removers() ? removers() >= pngs.length : pictures() >= before + pngs.length;
    if (pngs.length) {
    const files = new DataTransfer();
    pngs.forEach((png, i) => files.items.add(new File([Uint8Array.from(atob(png), c => c.charCodeAt(0))], pngs.length > 1 ? `page ${i + 1}.png` : 'page.png', { type: 'image/png' })));
    box().focus();
    const ignored = box().dispatchEvent(new ClipboardEvent('paste', { clipboardData: files, bubbles: true, cancelable: true }));
    if (ignored && !await until(some, 700)) {
        if (off()) return 'stopped';
        const input = [...document.querySelectorAll('input[type="file"]')].find(i => (!i.accept || i.accept.includes('image')) && (i.multiple || pngs.length === 1));
        if (!input) return 'failed';
        input.files = files.files;
        input.dispatchEvent(new Event('change', { bubbles: true }));
    }
    if (!await until(attached, 12000 + 4000 * (pngs.length - 1))) return off() ? 'stopped' : 'late';
    }

    if (!box()) return 'inBox';
    if (inside()) return 'joined';
    if (!said) { box().focus(); return 'attached'; }
    box().focus();
    document.execCommand('insertText', false, words);
    await wait(300);
    if (off()) return 'stopped';
    if (inside() !== said) return inside() ? 'inBox' : 'noWords';

    const button = () => { const s = form()?.querySelector('[data-testid="send-button"], button[aria-label^="Send" i]'); return seen(s) && !s.disabled && s.getAttribute('aria-disabled') !== 'true' ? s : null; };
    const s = await until(() => robot() || inside() !== said || button(), 20000);
    if (off()) return 'stopped';
    if (!inside()) return some() ? 'noWords' : 'unsure';
    if (!s || robot() || inside() !== said || !attached() || !button()) return 'inBox';
    button().click();
    // Sent only if both have left the box, and stay away.
    const gone = () => box() && !inside() && !some();
    if (!await until(gone, 10000)) return 'unsure';
    await wait(1200);
    return gone() ? 'sent' : 'unsure';
    """#

    // MARK: Going places

    private static let near = ["chatgpt.com", "openai.com", "oaistatic.com", "oaiusercontent.com", "apple.com", "icloud.com", "google.com", "microsoftonline.com", "live.com", "microsoft.com"]
    private func isNear(_ u: URL?) -> Bool { u?.host().map { h in Self.near.contains { h == $0 || h.hasSuffix("." + $0) } } ?? true }
    /// Only signing in opens a window of its own here. Anything else would lie over the chat.
    private static let signIn = ["chatgpt.com", "auth.openai.com", "auth0.openai.com", "accounts.google.com", "appleid.apple.com", "login.microsoftonline.com", "login.live.com"]
    private func isSignIn(_ u: URL?) -> Bool { u?.host().map { h in Self.signIn.contains { h == $0 || h.hasSuffix("." + $0) } } ?? true }
    /// A video opens with the notes. Other links in an answer open in Safari, after a question. This is not a browser.
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let u = a.request.url
        if a.targetFrame?.isMainFrame != false, a.navigationType == .linkActivated, !(w === web ? isSignIn(u) : isNear(u)), let u, PDFLinks.mayOpen(u) {
            app?.follow(u)
            return decisionHandler(.cancel)
        }
        if a.targetFrame?.isMainFrame == true, u?.host() == "accounts.google.com" { app?.tell("Google may not allow signing in here. Use email or Apple instead") }
        decisionHandler(.allow)
    }
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) { if w === web { app?.ask.load = .shown } }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        let e = e as NSError
        // Not when another page took its place, or a file was refused.
        guard w === web, e.code != NSURLErrorCancelled, e.domain != "WebKitErrorDomain", app?.ask.load != .shown || web.url == nil else { return }
        app?.ask.load = .failed
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { if w !== web { closePopup() } else if w.window != nil { reload() } else { hasDied = true } }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let u = a.request.url
        guard isSignIn(u) || u?.scheme == "about" else {
            if let u, PDFLinks.mayOpen(u) { app?.follow(u) }
            return nil
        }
        closePopup()
        let p = WKWebView(frame: .zero, configuration: c), box = UIView(), bar = UIButton(type: .system, primaryAction: UIAction(title: "Close") { [weak self] _ in self?.closePopup() })
        p.navigationDelegate = self
        p.uiDelegate = self
        box.backgroundColor = Theme.panelUI
        bar.tintColor = Theme.accentUI
        fill(view, with: box)
        for v in [bar, p] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; box.addSubview(v) }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: box.topAnchor), bar.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12), bar.heightAnchor.constraint(equalToConstant: 44),
            p.topAnchor.constraint(equalTo: bar.bottomAnchor), p.leadingAnchor.constraint(equalTo: box.leadingAnchor), p.trailingAnchor.constraint(equalTo: box.trailingAnchor), p.bottomAnchor.constraint(equalTo: box.bottomAnchor),
        ])
        (popup, popupWeb) = (box, p)
        return p
    }
    func webView(_ w: WKWebView, requestMediaCapturePermissionFor o: WKSecurityOrigin, initiatedByFrame f: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void) {
        let isBusy = app?.recorder.isOn == true
        if isBusy { app?.tell("Stop recording first") }
        decisionHandler(isBusy ? .deny : .prompt)
    }
    func webViewDidClose(_ w: WKWebView) { if w !== web { closePopup() } }
    private func closePopup() { popup?.removeFromSuperview(); (popup, popupWeb) = (nil, nil) }
}
