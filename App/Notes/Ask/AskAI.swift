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
        let id = UUID(), document: DocumentID, page: PageID, circled: CGRect?
        /// As it is sent. Empty when only pictures go.
        let words: String
        /// In the order of the note. Empty when only words go.
        let sources: [PagePicture], pictures: [UIImage], base64: [String]
    }
    enum Phase: Equatable {
        case none, making, ready, sending, sent, attached, copied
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
    /// What was asked, also while there is no picture yet, so that nothing typed gets lost.
    private struct Wanted: Equatable { var document: DocumentID, page: PageID, circled: CGRect?, words: String, count = 1, isDraft = false }
    @ObservationIgnored private var wanted: Wanted?
    private(set) var phase = Phase.none { didSet { if phase != oldValue, let s = says { UIAccessibility.post(notification: .announcement, argument: s) } } }
    /// Where the last question was about, so that its answer can go beside it.
    @ObservationIgnored private(set) var lastAsked: (page: PageID, circled: CGRect?)?
    /// Goes up with each question and each stop. Work for an older one ends without a word.
    @ObservationIgnored private var run = 0
    /// A question that may already be in ChatGPT's chat.
    @ObservationIgnored private var maybeSent: Wanted?
    /// The one that was chosen at the tap. A question never goes by itself to another.
    @ObservationIgnored private var asked = AskSite.chatGPT
    /// Pages with something missing that the person was told about.
    @ObservationIgnored private var toldGap: [PageID]?
    /// What is written in the question box. It stays until it was surely sent, also when the app ends. A copy may never be pasted.
    var draft: String { didSet { if draft != oldValue { keep(draft, "askDraft") } } }
    /// Goes up to put the cursor into the question box.
    private(set) var draftFocus = 0
    /// How many pages go along, counted back from the open one.
    var pages: Int { didSet { keep(pages, "askPages") } }
    /// It stopped only because of that.
    private(set) var isGap = false
    /// ChatGPT sends at once. Off, it works like the others: copy, paste and send by hand.
    var sendsAtOnce: Bool { didSet { keep(sendsAtOnce, "askSendsAtOnce") } }
    var oneTap: Bool { site.sendsByItself && sendsAtOnce }
    /// Where the answer was copied that can be added.
    @ObservationIgnored private(set) var copiedFrom = AskSite.chatGPT
    var sheet: Sheet?
    /// Something was copied since the last question, so the strip offers to add it.
    private(set) var hasCopy = false { didSet { if hasCopy { copyIsLink = UIPasteboard.general.hasURLs } } }
    /// It looks like a link, so it may be a video. What it is, is not looked at before Paste.
    private(set) var copyIsLink = false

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
        pages = (d?.object(forKey: "askPages") as? Int).flatMap { AskPages.choices.contains($0) ? $0 : nil } ?? 1
        draft = d?.string(forKey: "askDraft") ?? ""
        hasAgreed = d?.bool(forKey: "askAgreed") ?? false
        sendsAtOnce = d?.object(forKey: "askSendsAtOnce") as? Bool ?? true
    }
    private func keep(_ v: Any?, _ key: String) { if !isTest { UserDefaults.standard.set(v, forKey: key) } }

    // MARK: Opening

    /// The hand rests beside the Pencil, also between two strokes. What it touches then was not meant.
    /// Decided when a touch begins: a hand that landed while writing does nothing, however late it lifts.
    private(set) var isWriting = false
    /// The Pencil writes in a box for words. The hand rests on the buttons below it, and the last word may still be on its way.
    var isInBox = false
    @ObservationIgnored private var resting: Task<Void, Never>?
    func pen(isDown: Bool) {
        resting?.cancel()
        if isDown { if isOpen || app?.video.isOpen == true, !isWriting { isWriting = true } } else if isWriting {
            resting = Task { try? await Task.sleep(for: .seconds(0.6)); if !Task.isCancelled { isWriting = false } }
        }
    }
    func toggle() { if isOpen { close() } else { open() } }
    /// The page changes size, so a stroke that is being drawn is finished first.
    private func open(then done: (() -> Void)? = nil) {
        if isOpen { done?(); return }
        Task {
            await strokeEnds()
            guard !isOpen else { done?(); return }
            withAnimation(.easeOut(duration: 0.2)) { show() }
            done?()
        }
    }
    private func show() {
        seenCopy = UIPasteboard.general.changeCount
        hasCopy = false
        watchNetwork()
        // Websites that do not show are let go when memory is short.
        warning = warning ?? NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.letGo() }
        }
        app?.transcripts.isShown = false      // one thing beside the page is enough
        isOpen = true
    }
    /// Out of the way of a video, and back after it. Unlike closing, this keeps a question that is on its way.
    func tuck(_ away: Bool) {
        guard isOpen == away else { return }
        // Out of sight, the website may be put to sleep in the middle of sending.
        if away, phase == .sending { stopSending(); app?.tell("Stopped sending") }
        if away { isOpen = false; network?.cancel(); network = nil } else { show() }
    }
    func close() {
        if phase == .sending { stopSending(); app?.tell("Stopped sending") } else { clear() }
        letQuestionGo()
        app?.video.chatClosed()
        Task {
            await strokeEnds()
            withAnimation(.easeOut(duration: 0.2)) { isOpen = false }
            network?.cancel()
            network = nil
        }
    }
    private func letQuestionGo() { question = nil; wanted = nil; sheet = nil }
    func strokeEnds() async {
        app?.canvas.closeMenus()
        // Not for ever, in case the end of a stroke was never heard of.
        for _ in 0..<100 where app?.model.session?.isDrawing == true { try? await Task.sleep(for: .seconds(0.05)) }
        if app?.model.session?.isDrawing != true { app?.canvas.finishEditing() }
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
        else { c = SafariSite.make(s, play: { [weak self] in self?.app?.video.open($0) }) { [weak self] in self?.close() } }
        sites[s] = c
        return c
    }
    /// How far ChatGPT is. The others show that themselves.
    enum Load { case loading, shown, failed }
    var load = Load.loading
    /// Before a recording, which would be stopped by a website that plays or listens.
    func quiet() { sites.values.forEach { ($0 as? ChatController)?.quiet() } }
    func reload() {
        guard phase != .sending else { return }
        if let c = sites[site] as? ChatController { return c.reload() }
        sites[site] = nil
        reloads += 1
    }
    private func letGo() {
        // A chat that made room for a video is still in use.
        let isTucked = app?.video.isOpen == true
        if !isOpen, !isTucked { clear() }
        for s in AskSite.allCases where !(isOpen || isTucked) || s != site { sites[s] = nil; if s.sendsByItself { load = .loading } }
    }
    private func siteChanged() {
        if phase == .making { return }      // it stops when it is ready
        if phase == .sending { stopSending() }
        guard let w = wanted, phase != .sent, phase != .attached else { return clear() }
        // A question that is ready stays ready, unless it may be there already.
        if oneTap, w == maybeSent { stop("It may have been sent before. Look at the chat first.", mayRetry: false) } else { phase = .ready }
    }

    // MARK: Asking

    var isBusy: Bool { phase == .making || phase == .sending }
    /// Asks what is in the question box. With nothing in it, only the pictures go into the chat, and nothing is sent.
    func askDraft() { ask(draft, count: pages, isDraft: true) }
    var draftIsEmpty: Bool { draft.allSatisfy(\.isWhitespace) }
    /// The words of a button, to change them before asking. What was already written stays.
    func write(_ p: AskPreset) {
        draft = draftIsEmpty ? p.words : p.words + " " + draft
        draftFocus += 1
    }
    /// One of the buttons. It is about a page, so at least that one goes along.
    func ask(_ p: AskPreset) { ask(p.words, count: max(pages, 1)) }
    /// Makes pictures of the pages and sends or copies them with the question.
    func ask(_ words: String, circled: CGRect? = nil, on p: PageID? = nil, count: Int = 1, isDraft: Bool = false) {
        // A palm beside the Pencil must not send anything.
        guard let app, let s = app.model.session, !isBusy, isDraft && count > 0 || !words.allSatisfy(\.isWhitespace) else { return }
        // What was typed about a circled part must not get lost, so that waits for the end of a stroke.
        if circled == nil, s.isDrawing { return }
        if !s.isDrawing { app.canvas.finishEditing() }
        let page = p ?? s.current
        asked = site
        clear()
        wanted = Wanted(document: s.id, page: page, circled: circled, words: words, count: count, isDraft: isDraft)
        isGap = false
        let isBlank = s.editor.page(page).map { $0.items.isEmpty && $0.background == nil } == true && s.drawing(page)?.strokes.isEmpty != false
        let all = AskPages.pick(count, of: s.editor.order, from: page, isBlank: isBlank)
        if count > 0, all.isEmpty { return stop("This page is gone. Nothing was sent.") }
        if toldGap != all { toldGap = nil }
        hasCopy = false
        let mine = run
        phase = .making
        open { [weak self] in
            Task {
                guard let self, self.run == mine else { return }
                var sources: [PagePicture] = [], pictures: [UIImage] = [], base64: [String] = [], hasGap = false
                for one in all {
                    let state = s.states[one]
                    let isLost = if case .unreadable = state { true } else { state == .damaged }
                    guard !isLost, let x = await app.picture(one, in: s) else { return self.run == mine ? self.stop(all.count > 1 ? "One of these pages can't be read now. Nothing was sent." : "This page can't be read now. Nothing was sent.") : () }
                    guard self.run == mine else { return }
                    hasGap = hasGap || x.page.background != nil && x.pdf == nil || x.page.items.contains { if case .image(let p) = $0 { x.pictures[p.file] == nil } else { false } }
                    let made = await Task.detached(priority: .userInitiated) { () -> (UIImage, String)? in
                        let i = x.asked(circled: circled, words: nil)
                        return i.pngData().map { (i, $0.base64EncodedString()) }
                    }.value
                    guard self.run == mine else { return }
                    guard let made else { return self.stop("The page could not be made into a picture. Nothing was sent.") }
                    sources.append(x); pictures.append(made.0); base64.append(made.1)
                }
                guard self.isOpen, app.model.session === s else { return self.clear() }
                self.question = Question(document: s.id, page: page, circled: circled, words: AskWords.question(words, isCircled: circled != nil, pages: all.count), sources: sources, pictures: pictures, base64: base64)
                self.lastAsked = (page, circled)
                if hasGap, self.toldGap != all {
                    self.toldGap = all
                    self.isGap = true
                    return self.stop(all.count > 1 ? "Part of these pages can't be read. Nothing was sent." : "Part of this page can't be read. Nothing was sent.")
                }
                self.go()
            }
        }
    }
    /// The same question about the page as it is now.
    /// What was changed in the question box since then counts, not the old words.
    func again() {
        guard let w = wanted else { return }
        if w.isDraft { if draftIsEmpty, pages == 0 { clear() } else { ask(draft, on: w.page, count: pages, isDraft: true) } } else { ask(w.words, circled: w.circled, on: w.page, count: w.count) }
    }
    /// The question box is empty again once its question has gone. Not if something else was written meanwhile.
    private func draftIsDone() { if let w = wanted, w.isDraft, draft == w.words { draft = "" } }
    /// Sends or copies what was just made.
    private func go() {
        guard let q = question, phase != .sending else { return }
        if site != asked { phase = .ready; return }
        if isOffline { return stop("You're offline. Nothing was sent.") }
        guard oneTap else { return copy() }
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
        let mine = run
        Task {
            let r = await c.send(q.base64, words: q.words)
            guard run == mine else { return }
            switch r {
            case .sent: draftIsDone(); phase = .sent; fade()
            case .attached: phase = .attached; fade(after: 12)
            case .hasWords: stop("The message box isn't empty. Clear it there, then try again.")
            case .joined: maybeSent = wanted; stop("Not sent. The page joined what was in the message box. Look there first.", mayRetry: false)
            case .busy: stop("ChatGPT is still answering. Try again after that.")
            case .signedOut: stop("Sign in below, then try again.")
            case .robot: stop("ChatGPT wants a quick check below. Then try again.")
            case .notLoaded: stop("ChatGPT did not load. Nothing was sent.")
            case .inBox: maybeSent = wanted; stop("Not sent yet. Check the message box, then send it there.", mayRetry: false)
            case .noWords: put([[UTType.utf8PlainText.identifier: q.words]]); stop("Not sent. Paste the question into the message box too, then send it.", mayRetry: false)
            case .late: copy(says: "Not sent, but copied. Empty the message box, then paste and send.")
            case .failed: copy(says: "Not sent, but copied. Paste it into the message box, then send it.")
            case .unsure: maybeSent = wanted; stop("It may have been sent. Look at the chat first.", mayRetry: false)
            case .stopped: break
            }
        }
    }
    private func stopSending() {
        run += 1
        (sites[.chatGPT] as? ChatController)?.stop()
        // The tap on Send may have come first, and the picture may be in the box.
        maybeSent = wanted
        stop("Stopped. Look in ChatGPT's message box first.", mayRetry: false)
    }
    /// For a website that the app cannot reach into. The person pastes and sends.
    func copy(says why: String? = nil, then done: (() -> Void)? = nil) {
        guard let q = question else { return }
        let mine = run
        Task {
            defer { done?() }
            // The question is printed above the first page. Each page is a picture of its own, because one tall one would be made too small to read.
            let printed = await Task.detached(priority: .userInitiated) {
                q.sources.enumerated().compactMap { i, x in x.asked(circled: q.circled, words: i == 0 && !q.words.isEmpty ? q.words : nil).pngData() }
            }.value
            guard run == mine, question?.id == q.id else { return }
            guard printed.count == q.sources.count else { return stop("The page could not be copied.") }
            put(printed.map { [UTType.png.identifier: $0] } + (q.words.isEmpty ? [] : [[UTType.utf8PlainText.identifier: q.words]]))
            if let why { stop(why) } else if site != asked { phase = .ready; return } else { phase = .copied }
            fade(after: Self.copyLasts)
        }
    }
    private static let copyLasts = 600.0
    /// Only on this iPad, and gone after ten minutes.
    private func put(_ items: [[String: Any]]) {
        // On the words, so that a website still finds the picture and the words as they are.
        let hasWords = items.contains { $0[UTType.utf8PlainText.identifier] != nil }
        let items = items.map { i in hasWords && i[UTType.utf8PlainText.identifier] == nil ? i : i.merging([Self.askedMark: Data([1])]) { a, _ in a } }
        UIPasteboard.general.setItems(items, options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(Self.copyLasts)])
        seenCopy = UIPasteboard.general.changeCount
        hasCopy = false
    }
    private func stop(_ why: String, mayRetry: Bool = true) { fading?.cancel(); phase = .stopped(why, mayRetry: mayRetry && wanted != nil) }
    private func fade(after s: Double = 6) {
        fading?.cancel()
        fading = Task { try? await Task.sleep(for: .seconds(s)); if !Task.isCancelled { clear() } }
    }
    /// The cross on the strip. While sending it stops, and says what may be left behind.
    func dismiss() { if phase == .sending { stopSending() } else { clear() } }
    private func clear() {
        run += 1
        fading?.cancel()
        question = nil
        wanted = nil
        phase = .none
    }
    /// A question belongs to its note.
    func shows(_ d: DocumentID) {
        guard let w = wanted, w.document != d else { return }
        if phase == .sending { stopSending() } else { clear() }
        letQuestionGo()
    }
    /// What the strip says.
    var says: String? {
        switch phase {
        case .none: nil
        case .making: "Getting the page ready"
        case .ready:
            if let q = question, let s = app?.model.session, q.page != s.current, let n = s.editor.order.firstIndex(of: q.page), q.sources.map(\.page.id) == [q.page] { "Page \(n + 1) is ready for \(site.name)" } else { "Ready for \(site.name)" }
        case .sending: question?.words.isEmpty == true ? "Adding to \(site.name)'s message box" : "Sending to \(site.name)"
        case .attached: "Added, not sent. Write your question in \(site.name)'s message box."
        case .sent: "Sent to \(site.name)"
        case .copied: "Copied. Paste it into the message box below."
        case .stopped(let why, _): why
        }
    }

    // MARK: Answers

    /// Looks whether something was copied, never at what. Runs only while the sidebar shows.
    func watchCopies() async {
        var offered = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            guard UIApplication.shared.applicationState == .active, !isWriting else { continue }
            let b = UIPasteboard.general, n = b.changeCount
            if n != seenCopy {
                seenCopy = n
                // The number can go up although nothing new was copied.
                if Self.isMarked(Self.askedMark) { continue }
                if Self.isMarked(Self.mark) { hasCopy = false; if phase == .copied { clear() }; continue }
                hasCopy = b.hasStrings
                offered = 0
                // Paste would now bring something else than the question.
                if phase == .copied { clear() }
                // Whatever was still to do, an answer is there now.
                if hasCopy { copiedFrom = site; if !isBusy { clear() } }
            } else if hasCopy { offered += 1; if offered > 90 { hasCopy = false } }
        }
    }
    /// From the menu, when the offer is gone.
    func offerCopy() {
        guard UIPasteboard.general.hasStrings, !Self.isMarked(Self.mark), !Self.isMarked(Self.askedMark) else { app?.tell("Copy an answer first"); return }
        if !isBusy { clear() }
        copiedFrom = site
        hasCopy = true
    }
    /// The question comes along when the website is opened outside the app.
    func takeOutside(_ open: @escaping () -> Void) {
        guard question != nil, !isBusy, phase != .sent, phase != .attached else { return open() }
        asked = site
        copy(then: open)
    }
    /// Marks what the app copied. Looking for it does not look at what was copied, so the system asks nothing.
    private static let askedMark = "private.notes.asked", mark = "private.notes.own"
    private static func isMarked(_ mark: String) -> Bool { UIPasteboard.general.types(forItemSet: nil)?.contains { $0.contains(mark) } == true }
    /// Copies words that came from the note, so they are not offered to it again.
    static func copyOut(_ s: String) {
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: s, mark: Data([1])]])
    }
    /// From the Paste button, so the system asks nothing.
    func pasted(_ s: String?) {
        guard let app, let session = app.model.session else { return }
        // Claude and Gemini show in Safari's view, which does not tell what is tapped there. A copied link is the way from them.
        if let s, let v = VideoLink(text: s) { hasCopy = false; return app.video.open(v) }
        guard !session.isReadOnly, !app.isReading else { return app.tell("This note is Read Only") }
        guard let s, !s.isEmpty else { return app.tell("There are no words in what was copied") }
        guard s.count <= Answer.longest else { return app.tell("That is too long to add") }
        Task {
            let a = await Task.detached(priority: .userInitiated) { Answer(s) }.value
            guard app.model.session === session, isOpen else { return }
            if a.isEmpty { return app.tell("There are no words in what was copied") }
            app.canvas.finishEditing()
            sheet = .answer(a)
        }
    }
    func forgetCopy() { hasCopy = false }
    func added() { sheet = nil; seenCopy = UIPasteboard.general.changeCount; hasCopy = false; if !isBusy { clear() } }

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
        // Ink on dark paper is kept as it looks on white.
        if light.page.paper.color == .dark { light.page.paper.color = .white }
        // A page can be very tall, such as a website saved as a PDF.
        let page = page.size.cg, k = min(1500 / max(page.width, 1), 4000 / max(page.height, 1)), wide = max(600, (page.width * k).rounded()), side = 40.0
        let text = words.map { NSAttributedString(string: $0, attributes: [.font: UIFont.systemFont(ofSize: 30), .foregroundColor: UIColor.black]) }
        let top = text.map { ItemDrawing.measure($0, width: wide - 2 * side).height + 2 * side } ?? 0
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: wide, height: (page.height * k + top).rounded()), format: f).image { c in
            let x = c.cgContext
            UIColor.white.setFill()
            x.fill(CGRect(x: 0, y: 0, width: wide, height: page.height * k + top))
            text?.draw(with: CGRect(x: side, y: side, width: wide - 2 * side, height: top), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            x.translateBy(x: 0, y: top)
            x.scaleBy(x: k, y: k)
            x.clip(to: CGRect(origin: .zero, size: page))
            light.draw(in: x, isPlain: true)
            guard let r = circled else { return }
            let b = UIBezierPath(roundedRect: r.insetBy(dx: -10, dy: -10).intersection(CGRect(origin: .zero, size: page).insetBy(dx: 2, dy: 2)), cornerRadius: 6)
            b.lineWidth = 4
            UIColor(hex: 0xF07A13).setStroke()
            b.stroke()
        }
    }
}
