import NotesCore
import SwiftUI
import UniformTypeIdentifiers

/// The folder the person chose for backups. The system gives access through a bookmark.
@MainActor @Observable final class BackupFolder {
    private(set) var name: String? = UserDefaults.standard.string(forKey: "backupName")
    private(set) var problem: String?

    func choose(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            // The folder with the backups itself, such as on a new iPad. Another one inside it would hide them.
            let isRoot = url.lastPathComponent == "Notes Backup" || FileManager.default.fileExists(atPath: url.appendingPathComponent("snapshots").path)
            // Made only here. Later, if it is gone, that is a problem to report and not a new start.
            if !isRoot { try FileManager.default.createDirectory(at: url.appendingPathComponent("Notes Backup", isDirectory: true), withIntermediateDirectories: true) }
            UserDefaults.standard.set(isRoot, forKey: "backupIsRoot")
            UserDefaults.standard.set(try url.bookmarkData(), forKey: "backupBookmark")
            UserDefaults.standard.set(url.lastPathComponent, forKey: "backupName")
            name = url.lastPathComponent
            problem = nil
        } catch { problem = "That folder could not be used. \(error.localizedDescription)" }
    }

    /// Runs something with the folder, if one is chosen and can be reached.
    func use(_ work: (FolderDisk) async -> Void) async {
        guard let mark = UserDefaults.standard.data(forKey: "backupBookmark") else { return }
        do {
            var old = false
            let url = try URL(resolvingBookmarkData: mark, bookmarkDataIsStale: &old)
            guard url.startAccessingSecurityScopedResource() else { problem = "The backup folder cannot be reached. Choose it again."; return }
            defer { url.stopAccessingSecurityScopedResource() }
            if old, let new = try? url.bookmarkData() { UserDefaults.standard.set(new, forKey: "backupBookmark") }
            problem = nil
            await work(FolderDisk(root: UserDefaults.standard.bool(forKey: "backupIsRoot") ? url : url.appendingPathComponent("Notes Backup", isDirectory: true)))
        } catch { problem = "The backup folder cannot be reached. Choose it again." }
    }
}

struct SettingsScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = 0
    @State private var choosing = false
    @State private var backups: [Snapshot] = []
    @State private var restoring: Snapshot?

    var body: some View {
        @Bindable var app = app
        NavigationStack {
            Form {
                NotesPlaceSection { dismiss() }
                Section("Look") {
                    Picker("Theme", selection: $appearance) { Text("Match iPad").tag(0); Text("Light").tag(1); Text("Dark").tag(2) }
                    Toggle("Compact mode", isOn: $app.tools.isCompact)
                }
                Section("Writing") {
                    Toggle("Draw with a finger", isOn: $app.tools.fingerDraws)
                    Toggle("Hold for a clean shape", isOn: $app.tools.holdMakesShapes)
                    Toggle("Scribble to erase", isOn: $app.tools.scribbleErases)
                    Toggle("Angles in degrees", isOn: $app.tools.degrees)
                }
                Section {
                    LabeledContent("Folder", value: app.backup.name ?? "Not chosen")
                    Button("Choose Folder…") { choosing = true }
                    if app.backup.name != nil {
                        Button("Back Up Now") { Task { await app.backup.use { await app.model.backUp(to: $0) }; await load() } }.disabled(app.model.backupState == .running)
                    }
                    if app.model.backupState == .running { ProgressView("Backing up…") }
                    if case .failed(let why) = app.model.backupState { Text(why).foregroundStyle(Theme.danger) }
                    if let p = app.backup.problem { Text(p).foregroundStyle(Theme.danger) }
                } header: { Text("Backup") } footer: { Text("Backs up once a day when you open the app. Choose a folder that is not only on this iPad, such as iCloud Drive.") }
                if !backups.isEmpty {
                    Section("Restore") {
                        ForEach(backups.reversed(), id: \.date) { b in
                            Button { restoring = b } label: { LabeledContent(b.date.formatted(date: .abbreviated, time: .shortened), value: "\(b.titles.count) documents") }
                        }
                    }
                }
                Section("About") { Text("A private notes app. Some of the page drawing comes from OpenLeaf, under the GPL 3.0 license. The math reader is only for non-commercial use, and the text shape code comes from OwlLuna, under the MIT license. This app is for private use only, so do not give it to others.").font(.footnote).foregroundStyle(Theme.small) }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { r in if case .success(let u) = r { app.backup.choose(u); Task { await app.firstBackup(); await load() } } }
            .confirmationDialog("Restore this backup?", isPresented: Binding { restoring != nil } set: { if !$0 { restoring = nil } }, titleVisibility: .visible) {
                Button("Add Missing Documents") { if let b = restoring { Task { await app.backup.use { await app.model.restore(b, from: $0) }; dismiss() } } }
            } message: { Text("Documents that are missing here will be added. Nothing you have now is replaced.") }
            .task { await load() }
        }
    }
    private func load() async { await app.backup.use { backups = await app.model.readBackups(in: $0) } }
}
