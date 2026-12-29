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
        h.isWriting = { [weak session] in session?.isDrawing == true }
        h.show(ask.controller(for: site))
    }
    static func dismantleUIViewController(_ h: Host, coordinator: ()) { h.show(nil) }

    final class Host: UIViewController {
        private final class Still: UIView {
            var isWriting: () -> Bool = { false }
            override func hitTest(_ p: CGPoint, with event: UIEvent?) -> UIView? { isWriting() ? self : super.hitTest(p, with: event) }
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
        init(_ d: @escaping () -> Void) { done = d }
        func safariViewControllerDidFinish(_ c: SFSafariViewController) { done() }
    }
    private final class Controller: SFSafariViewController { var finish: Finish? }
    static func make(_ s: AskSite, done: @escaping () -> Void) -> UIViewController {
        let c = SFSafariViewController.Configuration()
        c.barCollapsingEnabled = true
        let v = Controller(url: s.address, configuration: c)
        v.dismissButtonStyle = .close
        v.preferredControlTintColor = Theme.accentUI
        v.finish = Finish(done)
        v.delegate = v.finish
        return v
    }
}

/// ChatGPT's website. On a tap, it pastes one picture and one question and presses Send, once. It never reads a chat.
final class ChatController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    enum Result: String { case sent, hasWords, busy, signedOut, robot, inBox, noWords, unsure, failed, stopped }

    private weak var app: AppState?
    private let site: AskSite, web: WKWebView
    /// A window that the website opened, such as for signing in with Apple.
    private var popup: UIView?
    /// The app's own corner of the page, which the website cannot see.
    private let world = WKContentWorld.world(name: "Notes")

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
        view.backgroundColor = .systemBackground
        fill(view, with: web)
    }
    private func fill(_ v: UIView, with w: UIView) {
        w.frame = v.bounds
        w.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.addSubview(w)
    }

    // MARK: Sending

    func send(_ png: Data, words: String) async -> Result {
        for _ in 0..<100 where web.isLoading && web.url == nil || web.estimatedProgress < 0.5 && web.isLoading { try? await Task.sleep(for: .seconds(0.15)) }
        guard popup == nil, isOurs(web.url?.host()) else { return .signedOut }
        do {
            let r = try await web.callAsyncJavaScript(Self.script, arguments: ["png": png.base64EncodedString(), "words": words], in: nil, contentWorld: world)
            return (r as? String).flatMap(Result.init) ?? .unsure
        } catch { return .unsure }
    }
    func stop() { web.evaluateJavaScript("window.notesStopped = true", in: nil, in: world) }
    private func isOurs(_ host: String?) -> Bool { host == "chatgpt.com" || host == "www.chatgpt.com" }

    /// Does what a person would: paste the picture, type the question, press Send. Whatever is not as expected stops it before Send.
    private static let script = #"""
    window.notesStopped = false;
    const wait = ms => new Promise(r => setTimeout(r, ms));
    const until = async (f, ms) => { const end = Date.now() + ms; for (;;) { const v = f(); if (v) return v; if (Date.now() > end || window.notesStopped) return null; await wait(150); } };
    const seen = e => !!e && e.getClientRects().length > 0 && e.getBoundingClientRect().height > 1;
    const robot = () => /just a moment/i.test(document.title) || [...document.querySelectorAll('#challenge-form, #challenge-running, iframe[src*="challenges.cloudflare.com"]')].some(e => seen(e) && e.getBoundingClientRect().height > 40);
    const signedOut = () => location.pathname.startsWith('/auth') || [...document.querySelectorAll('[data-testid="login-button"]')].some(seen);
    const box = () => [...document.querySelectorAll('#prompt-textarea, form [contenteditable="true"], form textarea')].find(seen);

    const fresh = document.readyState !== 'complete';
    await until(() => robot() || signedOut() || (box() && document.readyState === 'complete'), 15000);
    if (window.notesStopped) return 'stopped';
    if (robot()) return 'robot';
    if (signedOut()) return 'signedOut';
    if (!box()) return 'failed';
    if (fresh || performance.now() < 8000) await wait(1500);

    const b = box();
    if (!b) return 'failed';
    const form = b.closest('form') || b.parentElement.parentElement;
    const inside = () => (b.value ?? b.innerText ?? '').replace(/\s+/g, ' ').trim();
    const pictures = () => form.querySelectorAll('img, [style*="background-image"]').length;
    const removers = () => form.querySelectorAll('button[aria-label*="Remove" i]').length;
    if (seen(document.querySelector('[data-testid="stop-button"]'))) return 'busy';
    if (inside() || removers()) return 'hasWords';

    const before = pictures();
    const files = new DataTransfer();
    files.items.add(new File([Uint8Array.from(atob(png), c => c.charCodeAt(0))], 'page.png', { type: 'image/png' }));
    b.focus();
    const ignored = b.dispatchEvent(new ClipboardEvent('paste', { clipboardData: files, bubbles: true, cancelable: true }));
    if (ignored) {
        const input = [...document.querySelectorAll('input[type="file"]')].find(i => !i.accept || i.accept.includes('image'));
        if (!input) return 'failed';
        input.files = files.files;
        input.dispatchEvent(new Event('change', { bubbles: true }));
    }
    if (!await until(() => pictures() > before || removers() > 0, 10000)) return window.notesStopped ? 'stopped' : 'failed';

    if (inside()) return 'hasWords';
    b.focus();
    document.execCommand('insertText', false, words);
    await wait(200);
    const said = words.replace(/\s+/g, ' ').trim();
    if (inside() !== said) return inside() ? 'inBox' : 'noWords';

    const button = () => { const s = form.querySelector('[data-testid="send-button"], button[aria-label^="Send" i]'); return seen(s) && !s.disabled && s.getAttribute('aria-disabled') !== 'true' ? s : null; };
    const s = await until(button, 15000);
    if (window.notesStopped || !s || robot() || inside() !== said || !(pictures() > before || removers() > 0)) return 'inBox';
    s.click();
    return await until(() => !b.isConnected || inside() !== said, 6000) ? 'sent' : 'unsure';
    """#

    // MARK: Going places

    private static let near = ["chatgpt.com", "openai.com", "oaistatic.com", "oaiusercontent.com", "apple.com", "icloud.com", "google.com", "microsoftonline.com", "live.com", "microsoft.com"]
    private func isNear(_ u: URL?) -> Bool { u?.host().map { h in Self.near.contains { h == $0 || h.hasSuffix("." + $0) } } ?? true }
    /// Links in an answer open in Safari, after a question. This is not a browser.
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let u = a.request.url
        if a.targetFrame?.isMainFrame != false, a.navigationType == .linkActivated, !isNear(u), let u, PDFLinks.mayOpen(u) {
            app?.askedLink = u
            return decisionHandler(.cancel)
        }
        if a.targetFrame?.isMainFrame == true, u?.host() == "accounts.google.com" { app?.tell("Google may not allow signing in here. Use email or Apple instead") }
        decisionHandler(.allow)
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.reload() }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let u = a.request.url
        guard isNear(u) || u?.scheme == "about" else {
            if let u, PDFLinks.mayOpen(u) { app?.askedLink = u }
            return nil
        }
        closePopup()
        let p = WKWebView(frame: .zero, configuration: c), box = UIView(), bar = UIButton(type: .system, primaryAction: UIAction(title: "Close") { [weak self] _ in self?.closePopup() })
        p.navigationDelegate = self
        p.uiDelegate = self
        box.backgroundColor = .systemBackground
        fill(view, with: box)
        for v in [bar, p] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; box.addSubview(v) }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: box.topAnchor), bar.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12), bar.heightAnchor.constraint(equalToConstant: 44),
            p.topAnchor.constraint(equalTo: bar.bottomAnchor), p.leadingAnchor.constraint(equalTo: box.leadingAnchor), p.trailingAnchor.constraint(equalTo: box.trailingAnchor), p.bottomAnchor.constraint(equalTo: box.bottomAnchor),
        ])
        popup = box
        return p
    }
    func webViewDidClose(_ w: WKWebView) { if w !== web { closePopup() } }
    private func closePopup() { popup?.removeFromSuperview(); popup = nil }
}
