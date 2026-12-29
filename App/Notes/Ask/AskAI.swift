import Network
import NotesCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The study sidebar: which website shows, the question on its way, and the answer coming back.
/// Nothing is made, copied or sent except on a tap.
@MainActor @Observable
final class AskAI {
    /// Exactly what is sent or copied.
    struct Question: Identifiable {
        let id = UUID(), words: String, page: PageID, circled: CGRect?
        /// The page, and the same with the question printed above it, for a website that takes only one of the two.
        let picture: UIImage, png: Data, printed: Data
    }
    enum Phase: Equatable {
        case none, making, ready, sending, sent, copied
        /// It was not sent, and why. `mayRetry` is false when it may already be in the chat.
        case stopped(String, mayRetry: Bool)
    }
    enum Sheet: Identifiable {
        case agree(Question), answer(Answer), preset(AskPreset, isNew: Bool)
        var id: String {
            switch self { case .agree(let q): q.id.uuidString; case .answer: "answer"; case .preset(let p, _): p.id.uuidString }
        }
    }

    @ObservationIgnored weak var app: AppState?
    private(set) var isOpen = false
    var site: AskSite { didSet { if site != oldValue { keep(site.rawValue, "askSite"); siteChanged() } } }
    var presets: [AskPreset] { didSet { keep(try? JSONEncoder().encode(presets), "askPresets") } }
    /// Beside the page, in points. Below it, as a part of the height.
    var width: Double { didSet { keep(width, "askWidth") } }
    var share: Double { didSet { keep(share, "askShare") } }
    static let usualWidth = 400.0, usualShare = 0.45

    private(set) var question: Question?
    private(set) var phase = Phase.none
    var sheet: Sheet?
    /// Something was copied since the last question, so the strip offers to add it.
    private(set) var hasCopy = false

    @ObservationIgnored private var sites: [AskSite: UIViewController] = [:]
    /// Changes when a website must be made again.
    private(set) var reloads = 0
    @ObservationIgnored private var hasAgreed: Bool
    @ObservationIgnored private var seenCopy = 0
    @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored private var network: NWPathMonitor?
    @ObservationIgnored private var isOffline = false
    @ObservationIgnored private var warning: NSObjectProtocol?
    private let isTest: Bool

    init(isTest: Bool) {
        self.isTest = isTest
        let d = isTest ? nil : UserDefaults.standard
        site = d?.string(forKey: "askSite").flatMap(AskSite.init) ?? .chatGPT
        presets = AskPreset.read(d?.data(forKey: "askPresets"))
        width = d?.object(forKey: "askWidth") as? Double ?? Self.usualWidth
        share = d?.object(forKey: "askShare") as? Double ?? Self.usualShare
        hasAgreed = d?.bool(forKey: "askAgreed") ?? false
    }
    private func keep(_ v: Any?, _ key: String) { if !isTest { UserDefaults.standard.set(v, forKey: key) } }

    // MARK: Opening

    func toggle() { if isOpen { close() } else { open() } }
    /// The page changes size, so a stroke that is being drawn is finished first.
    private func open(then done: (() -> Void)? = nil) {
        if isOpen { done?(); return }
        Task {
            await strokeEnds()
            guard !isOpen else { done?(); return }
            seenCopy = UIPasteboard.general.changeCount
            hasCopy = false
            watchNetwork()
            // Websites that do not show are let go when memory is short.
            warning = warning ?? NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.letGo() }
            }
            isOpen = true
            done?()
        }
    }
    func close() {
        Task {
            await strokeEnds()
            stopSending()
            isOpen = false
            network?.cancel()
            network = nil
        }
    }
    private func strokeEnds() async {
        app?.canvas.closeMenus()
        // Not for ever, in case the end of a stroke was never heard of.
        for _ in 0..<100 where app?.model.session?.isDrawing == true { try? await Task.sleep(for: .seconds(0.05)) }
        app?.canvas.finishEditing()
    }
    private func watchNetwork() {
        let n = NWPathMonitor()
        n.pathUpdateHandler = { [weak self] p in
            let off = p.status != .satisfied
            Task { @MainActor in self?.isOffline = off }
        }
        n.start(queue: .global(qos: .utility))
        network = n
    }

    // MARK: Websites

    /// The website, made the first time it shows. It keeps its chat while the app is open.
    func controller(for s: AskSite) -> UIViewController {
        if let c = sites[s] { return c }
        let c: UIViewController
        if isTest { c = UIViewController() }      // tests never go online
        else if s.sendsByItself { c = ChatController(s, app: app) }
        else { c = SafariSite.make(s) { [weak self] in self?.close() } }
        sites[s] = c
        return c
    }
    func reload() {
        guard phase != .sending else { return }
        sites[site] = nil
        reloads += 1
    }
    private func letGo() { for s in AskSite.allCases where !isOpen || s != site { sites[s] = nil } }
    private func siteChanged() {
        stopSending()
        // A question that is ready stays ready.
        if question != nil, phase != .sent { phase = .ready } else { clear() }
    }

    // MARK: Asking

    /// Makes the picture of the page and sends or copies it with the question.
    func ask(_ words: String, circled: CGRect? = nil, on p: PageID? = nil) {
        guard let app, let s = app.model.session, phase != .making, phase != .sending else { return }
        guard !words.allSatisfy(\.isWhitespace) else { return }
        app.canvas.finishEditing()
        let page = p ?? s.current
        clear()
        phase = .making
        open { [weak self] in
            Task {
                guard let self, self.phase == .making else { return }
                guard s.states[page]?.canEdit == true, let x = await app.picture(page, in: s) else { return self.stop("This page isn't ready yet. Nothing was sent.") }
                let full = AskWords.question(words, isCircled: circled != nil)
                let made = await Task.detached(priority: .userInitiated) { () -> (UIImage, Data, Data)? in
                    let i = x.asked(circled: circled, words: nil), t = x.asked(circled: circled, words: full)
                    guard let a = i.pngData(), let b = t.pngData() else { return nil }
                    return (i, a, b)
                }.value
                guard self.phase == .making, app.model.session === s else { return self.clear() }
                guard let made else { return self.stop("The page could not be made into a picture. Nothing was sent.") }
                let q = Question(words: full, page: page, circled: circled, picture: made.0, png: made.1, printed: made.2)
                self.question = q
                self.go()
            }
        }
    }
    /// Sends or copies what is ready.
    func go() {
        guard let q = question, phase != .sending else { return }
        fading?.cancel()
        if isOffline { return stop("You're offline. Nothing was sent.") }
        guard site.sendsByItself else { return copy() }
        guard hasAgreed else { phase = .ready; sheet = .agree(q); return }
        send(q)
    }
    func agreed() {
        hasAgreed = true
        keep(true, "askAgreed")
        sheet = nil
        go()
    }
    private func send(_ q: Question) {
        guard let c = controller(for: site) as? ChatController else { return stop("Nothing was sent.") }
        phase = .sending
        Task {
            let r = await c.send(q.png, words: q.words)
            guard phase == .sending, question?.id == q.id else { return }
            switch r {
            case .sent: phase = .sent; fade()
            case .hasWords: stop("The message box already has something in it. Send or clear it, then tap Send.")
            case .busy: stop("ChatGPT is still answering. Tap Send when it is done.")
            case .signedOut: stop("Sign in to ChatGPT below, then tap Send.")
            case .robot: stop("ChatGPT wants to check that you are a person. Do that below, then tap Send.")
            case .inBox: stop("It's in the message box, but not sent. Tap ChatGPT's own send button.", mayRetry: false)
            case .noWords: put([[UTType.utf8PlainText.identifier: q.words]]); stop("The page is in the message box. Tap the box, then Paste to add the question.", mayRetry: false)
            case .unsure: stop("It may have been sent. Look at the chat before you try again.", mayRetry: false)
            case .failed: copy(); stop("Couldn't send it. It's copied, so tap the message box, then Paste.")
            case .stopped: phase = .ready
            }
        }
    }
    private func stopSending() {
        guard phase == .sending else { return }
        (sites[.chatGPT] as? ChatController)?.stop()
        // The tap on Send may have come first.
        stop("Stopped. Look at the chat before you try again.", mayRetry: false)
    }
    /// For a website that the app cannot reach into. The person pastes and sends.
    func copy() {
        guard let q = question else { return }
        put([[UTType.png.identifier: q.printed], [UTType.utf8PlainText.identifier: q.words]])
        phase = .copied
        fading?.cancel()
        fading = Task { try? await Task.sleep(for: .seconds(Self.copyLasts)); if !Task.isCancelled, phase == .copied { phase = .ready } }
    }
    private static let copyLasts = 600.0
    /// Only on this iPad, and gone after ten minutes.
    private func put(_ items: [[String: Any]]) {
        UIPasteboard.general.setItems(items, options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(Self.copyLasts)])
        seenCopy = UIPasteboard.general.changeCount
        hasCopy = false
    }
    private func stop(_ why: String, mayRetry: Bool = true) { phase = .stopped(why, mayRetry: mayRetry && question != nil) }
    private func fade() {
        fading?.cancel()
        fading = Task { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled, phase == .sent { clear() } }
    }
    /// Puts the strip away.
    func clear() {
        fading?.cancel()
        if phase == .sending { (sites[.chatGPT] as? ChatController)?.stop() }
        question = nil
        phase = .none
    }

    // MARK: Answers

    /// Looks whether something was copied, never at what. Runs only while the sidebar shows.
    func watchCopies() async {
        while !Task.isCancelled {
            let b = UIPasteboard.general, n = b.changeCount
            if n != seenCopy { seenCopy = n; hasCopy = b.hasStrings }
            try? await Task.sleep(for: .seconds(1))
        }
    }
    func forgetCopy() { hasCopy = false }
    /// From the Paste button, so the system asks nothing.
    func pasted(_ s: String?) {
        guard let app, let session = app.model.session else { return }
        guard !session.isReadOnly, !app.isReading else { return app.tell("This note is Read Only") }
        guard let s, s.count <= Answer.longest, case let a = Answer(s), !a.isEmpty else { return app.tell(s.map { $0.count > Answer.longest } == true ? "That is too long to add" : "There are no words in what was copied") }
        app.canvas.finishEditing()
        sheet = .answer(a)
    }
    func added() { sheet = nil; hasCopy = false; if phase != .sending { clear() } }

    // MARK: Buttons

    func save(_ p: AskPreset) {
        if let i = presets.firstIndex(where: { $0.id == p.id }) { presets[i] = p } else { presets.append(p) }
        sheet = nil
    }
    func move(_ p: AskPreset, by n: Int) {
        guard let i = presets.firstIndex(of: p), presets.indices.contains(i + n) else { return }
        presets.swapAt(i, i + n)
    }
    func remove(_ p: AskPreset) { presets.removeAll { $0.id == p.id } }
}

extension PagePicture {
    /// About 1,500 dots wide, with an orange box around what was circled, and the question above it if a website may take only the picture.
    func asked(circled: CGRect?, words: String?) -> UIImage {
        var light = self
        light.dark = false
        let page = page.size.cg, k = 1500 / max(page.width, 1), side = 40.0
        let text = words.map { NSAttributedString(string: $0, attributes: [.font: UIFont.systemFont(ofSize: 30), .foregroundColor: UIColor.black]) }
        let top = text.map { ItemDrawing.measure($0, width: 1500 - 2 * side).height + 2 * side } ?? 0
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 1500, height: (page.height * k + top).rounded()), format: f).image { c in
            let x = c.cgContext
            UIColor.white.setFill()
            x.fill(CGRect(x: 0, y: 0, width: 1500, height: page.height * k + top))
            text?.draw(with: CGRect(x: side, y: side, width: 1500 - 2 * side, height: top), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            x.translateBy(x: 0, y: top)
            x.scaleBy(x: k, y: k)
            x.clip(to: CGRect(origin: .zero, size: page))
            light.draw(in: x, inkScale: k)
            guard let r = circled else { return }
            let b = UIBezierPath(roundedRect: r.insetBy(dx: -10, dy: -10).intersection(CGRect(origin: .zero, size: page).insetBy(dx: 2, dy: 2)), cornerRadius: 6)
            b.lineWidth = 4
            UIColor(hex: 0xF07A13).setStroke()
            b.stroke()
        }
    }
}
