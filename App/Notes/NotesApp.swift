import NotesCore
import PencilKit
import SwiftUI
import UIKit

@main
struct NotesApp: App {
    @State private var app = AppState()
    @Environment(\.scenePhase) private var phase
    @AppStorage("appearance") private var appearance = 0

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .preferredColorScheme(appearance == 1 ? .light : appearance == 2 ? .dark : nil)
                .tint(Theme.accent)
                .task { await app.start() }
                .onOpenURL { u in Task { await app.openFromOutside(u) } }
        }
        .onChange(of: phase) { _, new in if new != .active { app.saveBeforeLeaving() } else { app.recorder.comeBack(); app.transcripts.comeBack(); Task { await app.cameBack() } } }
    }
}

/// The app's model, plus what belongs to this iPad: tools, PDFs and the backup folder.
@MainActor @Observable
final class AppState {
    /// Where the notes are. When that changes, the model and everything that reads its files are made anew.
    let place: NotesPlace
    private(set) var model: Model
    private(set) var pdfs: PDFStore
    private(set) var pictures: PictureStore
    private(set) var thumbnails = Thumbnails()
    @ObservationIgnored private(set) lazy var folderPDFs = FolderPDFs(self)
    /// Where the person was in the library, for coming back from a note.
    var shelf = Shelf.all
    var showsShelves = true
    let backup = BackupFolder()
    let canvas = CanvasLink()
    let finder = Finder()
    private(set) var pdfText: PDFTextReader
    let recorder: Recorder
    private(set) var player: Player
    let transcripts: Transcripts
    let ask: AskAI
    let video: VideoWatch
    var tools: ToolState { didSet { if tools != oldValue { store(tools); canvas.toolChosen(tools) } } }
    /// Read Only. Whatever is being typed or drawn is finished first.
    var isReading = false { willSet { if newValue, !isReading { canvas.settle(); canvas.finishEditing() } } }
    /// Pages under one another, instead of one at a time.
    var scrollsPages = false {
        willSet { if newValue != scrollsPages { canvas.settle(); canvas.finishEditing() } }
        didSet { if !isTest { UserDefaults.standard.set(scrollsPages, forKey: "scrollsPages") } }
    }
    /// The bars at the top go away while writing, and come over the page when they are wanted. Off, they stay.
    var hidesBars = true {
        didSet { barsAreShown = true; if !isTest { UserDefaults.standard.set(hidesBars, forKey: "hidesBars") } }
    }
    var barsAreShown = true
    /// Compact mode has cards of its own, which stay.
    var barsMayHide: Bool { hidesBars && !tools.isCompact }
    @ObservationIgnored private(set) var penLifted = Date.distantPast
    /// The bars go when the first stroke has ended, so that nothing moves under the Pencil. The page itself never moves.
    func strokeEnded() { penLifted = Date(); showBars(false) }
    func showBars(_ on: Bool) {
        guard barsMayHide, on != barsAreShown else { return }
        withAnimation(.easeOut(duration: 0.2)) { setBars(on) }
    }
    /// Within an animation that is about more than the bars.
    func setBars(_ on: Bool) {
        if barsMayHide, on != barsAreShown, on || !UIAccessibility.isVoiceOverRunning { barsAreShown = on }
    }
    /// The page moves up by itself after writing near the bottom.
    var followsWriting = true {
        didSet { if !isTest { UserDefaults.standard.set(followsWriting, forKey: "followsWriting") } }
    }
    /// The scroll handle for the Pencil. Off until the screen tests with two fingers pass with it (see HANDOFF.md).
    var showsHandle = false
    /// The scroll handle goes to the other side of a palette on the right.
    var handleIsOnLeft: Bool { !isReading && !tools.palette.isTucked && tools.palette.edge == .right }
    /// Writes obviously misspelled new words again. The others are only marked.
    var fixesSpelling = true {
        didSet { if !isTest { UserDefaults.standard.set(fixesSpelling, forKey: "fixesSpelling") } }
    }
    /// Marks misspelled handwritten words.
    var checksSpelling = true {
        didSet { if !isTest { UserDefaults.standard.set(checksSpelling, forKey: "checksSpelling") } }
    }
    /// Makes handwriting a little neater after each pause.
    var tidiesWriting = true {
        didSet { if !isTest { UserDefaults.standard.set(tidiesWriting, forKey: "tidiesWriting") } }
    }
    private let isTest: Bool

    init() {
        // Tests use a library of their own, so they never touch real notes.
        let test = ProcessInfo.processInfo.environment["NOTES_TEST_LIBRARY"]
        place = NotesPlace(support: .applicationSupportDirectory, test: test)
        // On this iPad's own storage, a folder that is not there means a first launch.
        try? FileManager.default.createDirectory(at: place.home, withIntermediateDirectories: true)
        (model, pdfs, pictures, pdfText) = Self.parts(place, isTest: test != nil)
        isTest = test != nil
        // Tests never listen to the room.
        recorder = Recorder(source: test == nil ? Microphone() : ToneSource())
        player = Player(root: place.root, isTest: test != nil)
        transcripts = Transcripts(isTest: test != nil)
        ask = AskAI(isTest: test != nil)
        video = VideoWatch(isTest: test != nil)
        defer { recorder.app = self; player.app = self; transcripts.app = self; ask.app = self; video.app = self }
        if test != nil {
            // The simulator has no Pencil. Tests start from the same settings every time and do not keep them.
            tools = ToolState()
            tools.fingerDraws = ProcessInfo.processInfo.environment["NOTES_TEST_PENCIL"] != "1"
            // Most tests look for buttons in the bars.
            hidesBars = ProcessInfo.processInfo.environment["NOTES_TEST_BARS"] == "1"
            return
        }
        tools = UserDefaults.standard.data(forKey: "tools").flatMap { ToolState(saved: $0) } ?? ToolState()
        scrollsPages = UserDefaults.standard.object(forKey: "scrollsPages") as? Bool ?? true
        hidesBars = UserDefaults.standard.object(forKey: "hidesBars") as? Bool ?? true
        tidiesWriting = UserDefaults.standard.object(forKey: "tidiesWriting") as? Bool ?? true
        followsWriting = UserDefaults.standard.object(forKey: "followsWriting") as? Bool ?? true
        fixesSpelling = UserDefaults.standard.object(forKey: "fixesSpelling") as? Bool ?? true
        checksSpelling = UserDefaults.standard.object(forKey: "checksSpelling") as? Bool ?? true
    }

    private static func parts(_ place: NotesPlace, isTest: Bool) -> (Model, PDFStore, PictureStore, PDFTextReader) {
        let root = place.root, reader = PDFTextReader(root: root), scans = reader.scans
        let model = Model(disk: place.disk, codec: .pencilKit, pdfText: { reader.text(path: $0, page: $1) }, inkText: { HandwritingReader.text($0, $1) }, scanText: { await scans.text(path: $0, page: $1) })
        // Another copy of the app, such as one installed another way, may use the same backup folder.
        if !isTest {
            let name = UserDefaults.standard.string(forKey: "backupWriter") ?? UUID().uuidString
            UserDefaults.standard.set(name, forKey: "backupWriter")
            // An iPad set up from another one gets the settings too, but is not the same copy.
            model.writer = name + (UIDevice.current.identifierForVendor.map { " " + $0.uuidString } ?? "")
        }
        return (model, PDFStore(root: root), PictureStore(root: root), reader)
    }
    /// Starts over with the notes where they are now.
    func attach() {
        (model, pdfs, pictures, pdfText) = Self.parts(place, isTest: isTest)
        player.close()
        player = Player(root: place.root, isTest: isTest)
        player.app = self
        thumbnails = Thumbnails()
        folderPDFs.start()
    }

    private func store(_ t: ToolState) {
        if !isTest, let d = try? JSONEncoder().encode(t) { UserDefaults.standard.set(d, forKey: "tools") }
    }

    func start() async {
        guard !model.isReady else { return }
        if place.isShared {
            guard await place.open() else { return }
            attach()
        }
        await model.start()
        await dailyBackup()
    }
    func cameBack() async {
        if model.isReady || place.problem != nil { await checkFolder() }
        await dailyBackup()
    }
    /// At start, and whenever the app comes back, because it can stay open for days.
    func dailyBackup() async {
        guard model.isReady, isBackupDue else { return }
        await backup.use { target in
            let all = await self.model.readBackups(in: target)
            // An empty app beside older backups is about to be filled from them. An empty backup on top would only be in the way.
            if self.isBackupDue, all.isEmpty || !self.model.library.entries.isEmpty { await self.model.backUp(to: target) }
        }
    }

    /// A date in the future means that the clock was wrong, then or now.
    private var isBackupDue: Bool { model.lastBackup.map { let s = Date().timeIntervalSince($0); return s > 20 * 3600 || s < -60 } ?? true }
    /// Nobody should have to wait a day to be safe. A folder that already has backups is left for the daily one, or for restoring.
    func firstBackup() async {
        await backup.use { if await self.model.readBackups(in: $0).isEmpty { await self.model.backUp(to: $0) } }
    }

    /// Asks the system for time to finish saving.
    func saveBeforeLeaving() {
        canvas.finishEditing()
        transcripts.left()
        var task = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard task != .invalid else { return }
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        task = UIApplication.shared.beginBackgroundTask(withName: "Save notes") { end() }
        Task {
            await model.saveAll()
            await folderPDFs.run(leaving: true)
            end()
        }
    }

    // MARK: Undo

    /// A double tap or squeeze of the Pencil: to the eraser, and back to the same pen. Two parts of the screen may hear of the same tap, and it counts once.
    private func isNewGesture(_ time: TimeInterval) -> Bool {
        guard !isReading, abs(time - lastPencil) > 0.05 else { return false }
        lastPencil = time
        return true
    }
    /// A double tap goes between the eraser and the last pen, whatever tool was chosen. If the iPad's settings say that it shows the colors or tools, it does what a squeeze does.
    func pencilTapped(_ action: UIPencilPreferredAction, at time: TimeInterval, tip: CGPoint? = nil) {
        guard isNewGesture(time), action != .ignore, action != .runSystemShortcut else { return }
        if [.showColorPalette, .showInkAttributes, .showContextualPalette].contains(action) { return toggleTip(tip) }
        canvas.closeMenus()
        tools.pick(tools.tool == .eraser ? .writing : .eraser)
    }
    func pencil(_ tap: UIPencilInteraction.Tap, in view: UIView?) {
        pencilTapped(UIPencilInteraction.preferredTapAction, at: tap.timestamp, tip: place(tap.hoverPose, in: view))
    }
    func pencil(_ squeeze: UIPencilInteraction.Squeeze, in view: UIView?) {
        guard squeeze.phase == .ended else { return }
        pencilSqueezed(UIPencilInteraction.preferredSqueezeAction, at: squeeze.timestamp, tip: place(squeeze.hoverPose, in: view))
    }
    private func place(_ pose: UIPencilHoverPose?, in view: UIView?) -> CGPoint? {
        guard let pose, let view else { return nil }
        // Points from the tip to the other end, so to the hand. Nearly upright says nothing.
        let lean = pose.azimuthUnitVector.dx
        if abs(lean) > 0.2 { canvas.isLeftHanded = lean < 0 }
        return view.convert(pose.location, to: nil)
    }
    private func toggleTip(_ tip: CGPoint?) {
        guard canvas.tip == nil else { canvas.tip = nil; return }
        canvas.showsStyle = false
        canvas.tip = tip ?? canvas.lastPen ?? canvas.middle
    }
    /// A squeeze brings the tools to the tip of the Pencil, and puts them away again.
    func pencilSqueezed(_ action: UIPencilPreferredAction, at time: TimeInterval, tip: CGPoint?) {
        guard isNewGesture(time) else { return }
        switch action {
        case .ignore, .runSystemShortcut: break
        case .switchPrevious: tools.pickPrevious()
        case .switchEraser: tools.pick(tools.tool == .eraser ? .writing : .eraser)
        default:
            toggleTip(tip)
        }
    }
    @ObservationIgnored private var lastPencil: TimeInterval = -1

    /// A stroke still being drawn is dropped first, or it would come back with the ink that was undone.
    func undo(_ s: Session) { guard !isReading else { return }; canvas.settle(); s.undo(); canvas.catchUp() }
    func redo(_ s: Session) { guard !isReading else { return }; canvas.settle(); s.redo(); canvas.catchUp() }

    // MARK: Opening and making

    func quickNote(in folder: FolderID?) async {
        let name = "Note " + Date().formatted(.dateTime.month(.abbreviated).day())
        // A new note is ready for the pen, whatever was used last.
        isReading = false
        tools.pick(.writing)
        await model.create(title: name, folder: folder, quick: true)
    }

    /// A PDF sent from Files or another app. The system gives us our own copy.
    func openFromOutside(_ url: URL) async {
        guard url.isFileURL else { return }
        for _ in 0..<100 where !model.isReady { try? await Task.sleep(for: .seconds(0.1)) }
        guard model.isReady else { return }
        canvas.finishEditing()
        await importPDF(url, into: nil)
        if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
    }

    /// A page with the same paper as the one on screen. After a PDF page, a blank one of the same size.
    func addPage(to s: Session, at i: Int) {
        guard !s.isReadOnly, !isReading else { return }
        canvas.finishEditing()
        let now = s.editor.page(s.current), new = Page(size: now?.size ?? .letter, paper: now?.paper ?? Paper())
        s.change { $0.insert([new], at: i) }
        Task { await s.show(new.id) }
    }

    /// Past the last page: a new one, unless the last is still empty.
    func goPastEnd(_ s: Session) {
        guard !s.isReadOnly, !isReading, let p = s.editor.order.last, s.states[p]?.canEdit == true, let page = s.editor.page(p),
              !page.items.isEmpty || page.background != nil || s.drawing(p) != nil else { return }
        addPage(to: s, at: s.editor.order.count)
        tell("Page added")
    }

    /// Reads handwritten math. It loads its model with the first sum.
    @ObservationIgnored private(set) lazy var math = PageMath()
    @ObservationIgnored private var toldMathFailed = false
    /// Missing answers would otherwise look like bad writing.
    func mathFailed() {
        guard !toldMathFailed else { return }
        toldMathFailed = true
        model.notice = "Handwritten math can't be read just now. Your notes are fine."
    }

    /// A few words that go away by themselves.
    private(set) var hint: String?
    /// Stops, and has the recording ready to play, so that nobody has to look for it.
    func finishRecording() async {
        guard let s = recorder.session, let r = await recorder.stop(), model.session === s else { return }
        await player.open(r, in: s)
        tell("Recording saved. Tap your writing with a finger to hear that moment")
    }
    func tell(_ s: String) {
        hint = s
        hinting?.cancel()
        hinting = Task { try? await Task.sleep(for: .seconds(3.5)); if !Task.isCancelled { hint = nil } }
        UIAccessibility.post(notification: .announcement, argument: s)
    }
    @ObservationIgnored private var hinting: Task<Void, Never>?

    func importPDF(_ url: URL, into folder: FolderID?) async {
        let allowed = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        let name = url.deletingPathExtension().lastPathComponent
        guard let (data, sizes) = await readPDF(url) else { return }
        let file = FileRef(type: "pdf", name: name)
        let pages = sizes.enumerated().map { i, s in Page(size: s, paper: Paper(style: .blank, color: .white), background: PDFBackground(file: file.id, page: i)) }
        await model.create(title: name, paper: Paper(style: .blank, color: .white), size: pages[0].size, folder: folder, pages: pages, files: [(file, data)])
    }
    /// Reads a PDF away from the screen. Says so if it cannot.
    private func readPDF(_ url: URL) async -> (Data, [PageSize])? {
        let made = await Task.detached { () -> (Data, [PageSize])? in
            guard let data = try? Data(contentsOf: url), let sizes = PDFRender.pageSizes(data) else { return nil }
            return (data, sizes)
        }.value
        if made == nil { model.notice = "“\(url.deletingPathExtension().lastPathComponent)” could not be read. It may be damaged or locked with a password." }
        return made
    }
    /// Adds a PDF to an open note, after a page or at the end.
    func addPDF(_ url: URL, to s: Session, after p: PageID?) async {
        let allowed = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        guard !s.isReadOnly, let (data, sizes) = await readPDF(url) else { return }
        // The note may have been closed meanwhile.
        guard model.sessions[s.id] === s else { return }
        if model.session === s { canvas.finishEditing() }
        let was = s.current, page = s.editor.page(was), ink = s.editor.ink(was)
        guard let first = await s.addPDF(data, name: url.deletingPathExtension().lastPathComponent, sizes: sizes, after: p) else {
            model.notice = "The PDF could not be added. Your note is as it was."
            return
        }
        guard model.session === s else { return }
        // Someone who went on writing or typing must not find another page under the Pencil.
        let busy = s.isDrawing || canvas.isEditing || s.editor.page(was) != page || s.editor.ink(was) != ink
        if s.current == was, !busy { canvas.finishEditing(); await s.show(first) } else { tell("PDF added") }
    }

    // MARK: Links

    /// A web address in a PDF, waiting for a yes.
    var askedLink: URL?
    /// The page a link or the contents list was followed from.
    private(set) var wayBack: (document: DocumentID, page: PageID)?
    @ObservationIgnored private var forgetting: Task<Void, Never>?

    /// Goes to a page, and offers the way back for a while.
    func jump(to p: PageID, in s: Session) {
        guard p != s.current else { return }
        canvas.finishEditing()
        wayBack = (s.id, s.current)
        forgetting?.cancel()
        forgetting = Task { try? await Task.sleep(for: .seconds(15)); if !Task.isCancelled { wayBack = nil } }
        Task { await s.show(p) }
    }
    func goBack(in s: Session) {
        guard let b = wayBack, b.document == s.id else { return }
        forgetting?.cancel()
        wayBack = nil
        canvas.finishEditing()
        Task { await s.show(b.page) }
    }
    /// A video plays with the notes. Any other address asks first.
    func follow(_ u: URL) { if model.session != nil, let v = VideoLink(u) { video.open(v) } else { askedLink = u } }
    func follow(_ l: PDFContents.Link, file: FileID, in s: Session) {
        switch l {
        case .web(let u): follow(u)
        case .page(let n):
            let from = s.current
            Task {
                await s.readBackgrounds()
                // The person may have moved on while the pages were looked through.
                guard model.session === s, s.current == from else { return }
                if let p = s.pdfPlaces[PDFBackground(file: file, page: n)] { jump(to: p, in: s) } else { tell("That page is not in this note") }
            }
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var model = app.model
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()
            if let p = app.place.progress {
                MovingNotes(done: p.done, of: p.of)
            } else if app.place.problem != nil {
                FolderMissing()
            } else if let s = app.model.session {
                EditorScreen(session: s).id(ObjectIdentifier(s))
            } else if app.model.isReady {
                LibraryScreen()
            } else if app.model.notice != nil {
                Button("Try Again") { app.model.notice = nil; Task { await app.start() } }.mainButton().frame(maxHeight: .infinity)
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
            VStack(spacing: 10) {
                RecordingElsewhere()
                if let h = app.hint { Text(h).font(.callout).foregroundStyle(Theme.text).padding(.horizontal, 16).padding(.vertical, 10).card().allowsHitTesting(false).accessibilityElement(children: .ignore).accessibilityLabel(h).accessibilityAddTraits(.isStaticText).transition(.opacity) }
                if let n = app.model.notice {
                    HStack(spacing: 12) {
                        Text(n).font(.callout).foregroundStyle(Theme.text)
                        // Until the notes are there, Try Again is the way on.
                        if app.model.isReady || app.place.problem != nil { Button("OK") { app.model.notice = nil }.bold().frame(minWidth: 44, minHeight: 44) }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 4).card().frame(maxWidth: 640)
                    .transition(.opacity)
                }
            }
            // Not over the strip for sound.
            .padding([.horizontal, .top], 20).padding(.bottom, app.model.session.map { app.recorder.isOn(in: $0) || app.player.isOpen(in: $0) } == true ? 130 : 20)
        }
        .animation(.easeOut(duration: 0.2), value: app.model.notice)
        .animation(.easeOut(duration: 0.2), value: app.hint)
    }
}
