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
        }
        .onChange(of: phase) { _, new in if new != .active { app.saveBeforeLeaving() } }
    }
}

/// The app's model, plus what belongs to this iPad: tools, PDFs and the backup folder.
@MainActor @Observable
final class AppState {
    let model: Model
    let pdfs: PDFStore
    let thumbnails = Thumbnails()
    let backup = BackupFolder()
    let canvas = CanvasLink()
    var tools: ToolState { didSet { if tools != oldValue { store(tools) } } }
    var isReading = false

    init() {
        let root = URL.applicationSupportDirectory.appendingPathComponent("Library", isDirectory: true)
        // On this iPad's own storage, a folder that is not there means a first launch.
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        pdfs = PDFStore(root: root)
        let reader = PDFTextReader(root: root)
        model = Model(disk: FolderDisk(root: root), codec: .pencilKit, pdfText: { reader.text(path: $0, page: $1) })
        tools = UserDefaults.standard.data(forKey: "tools").flatMap { try? JSONDecoder().decode(ToolState.self, from: $0) } ?? ToolState()
    }

    private func store(_ t: ToolState) {
        if let d = try? JSONEncoder().encode(t) { UserDefaults.standard.set(d, forKey: "tools") }
    }

    func start() async {
        guard !model.isReady else { return }
        await model.start()
        guard model.isReady else { return }
        await backup.use { target in
            _ = await self.model.readBackups(in: target)
            if self.model.lastBackup.map({ Date().timeIntervalSince($0) > 20 * 3600 }) ?? true { await self.model.backUp(to: target) }
        }
    }

    /// Asks the system for time to finish saving.
    func saveBeforeLeaving() {
        canvas.canvas?.finishEditing()
        var task = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard task != .invalid else { return }
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        task = UIApplication.shared.beginBackgroundTask(withName: "Save notes") { end() }
        Task {
            await model.saveAll()
            end()
        }
    }

    // MARK: Opening and making

    func quickNote(in folder: FolderID?) async {
        let name = "Note " + Date().formatted(.dateTime.month(.abbreviated).day())
        await model.create(title: name, folder: folder, quick: true)
    }

    func importPDF(_ url: URL, into folder: FolderID?) async {
        let allowed = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        let name = url.deletingPathExtension().lastPathComponent
        let made = await Task.detached { () -> (Data, FileRef, [Page])? in
            guard let data = try? Data(contentsOf: url), let sizes = PDFRender.pageSizes(data) else { return nil }
            let file = FileRef(type: "pdf", name: name)
            let pages = sizes.enumerated().map { i, s in Page(size: s, paper: Paper(style: .blank, color: .white), background: PDFBackground(file: file.id, page: i)) }
            return (data, file, pages)
        }.value
        guard let (data, file, pages) = made else {
            model.notice = "“\(name)” could not be read. It may be damaged or locked with a password."
            return
        }
        await model.create(title: name, paper: Paper(style: .blank, color: .white), size: pages[0].size, folder: folder, pages: pages, files: [(file, data)])
    }
}

struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var model = app.model
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()
            if let s = app.model.session {
                EditorScreen(session: s).id(s.id)
            } else if app.model.isReady {
                LibraryScreen()
            } else if app.model.notice != nil {
                Button("Try Again") { app.model.notice = nil; Task { await app.start() } }.buttonStyle(.borderedProminent).frame(maxHeight: .infinity)
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
            if let n = app.model.notice {
                HStack(spacing: 12) {
                    Text(n).font(.callout).foregroundStyle(Theme.text)
                    Button("OK") { app.model.notice = nil }.bold().frame(minWidth: 44, minHeight: 44)
                }
                .padding(.horizontal, 16).padding(.vertical, 4).card().padding(20).frame(maxWidth: 640)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: app.model.notice)
    }
}
