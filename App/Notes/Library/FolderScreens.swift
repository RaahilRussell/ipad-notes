import SwiftUI
import UniformTypeIdentifiers

/// The system's folder picker. SwiftUI's own `fileImporter` does not open inside a screen that has another one, as the library and Settings do.
private struct FolderPicker: UIViewControllerRepresentable {
    let picked: (URL) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(picked) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let c = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIDocumentPickerViewController, context: Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let picked: (URL) -> Void
        init(_ picked: @escaping (URL) -> Void) { self.picked = picked }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { if let u = urls.first { picked(u) } }
    }
}
private extension View {
    func folderPicker(_ shows: Binding<Bool>, _ picked: @escaping (URL) -> Void) -> some View {
        sheet(isPresented: shows) { FolderPicker { u in shows.wrappedValue = false; picked(u) }.ignoresSafeArea() }
    }
}

/// In Settings: where the notes are, and how to change it.
struct NotesPlaceSection: View {
    @Environment(AppState.self) private var app
    let done: () -> Void
    @State private var choosing = false
    @State private var asking = false

    var body: some View {
        Section {
            LabeledContent("Kept in", value: app.place.isShared ? "“\(app.place.name)” in Files" : "This app")
            Button(app.place.isShared ? "Choose Another Folder…" : "Keep Notes in a Folder…") { choosing = true }
                .folderPicker($choosing) { u in done(); Task { await app.keepNotes(in: u) } }
            if app.place.isShared {
                Button("Keep Notes in the App Again…") { asking = true }
                    .confirmationDialog("Keep notes in the app again?", isPresented: $asking, titleVisibility: .visible) {
                        Button("Copy Notes Back to the App") { done(); Task { await app.keepNotesInApp() } }
                    } message: { Text("Everything in the folder is copied back first. The folder stays as it is.") }
            }
        } header: { Text("Where Notes Are Kept") } footer: {
            Text(app.place.isShared ? "Your notes stay in this folder even if you delete the app. Other apps can open the PDFs in it."
                 : "Notes inside the app are gone if you delete the app. In a folder, such as one in On My iPad, they stay, and other apps can use them.")
        }
    }
}

/// Once, above the notes. It goes away for good when it is closed.
struct FolderOffer: View {
    @Environment(AppState.self) private var app
    @State private var choosing = false

    var body: some View {
        if app.place.isOffering {
            HStack(spacing: 14) {
                Image(systemName: "folder").font(.title2).foregroundStyle(Theme.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Keep your notes in a folder?").font(.callout.bold())
                    Text("Then they stay if you ever delete the app. Had this app before? Pick your old notes folder.").font(.footnote).foregroundStyle(Theme.small)
                }
                Spacer(minLength: 0)
                Button("Choose Folder…") { choosing = true }.font(.callout.bold()).foregroundStyle(Theme.accent).frame(minHeight: 44)
                IconButton(name: "Not Now", symbol: "xmark", tint: Theme.small) { withAnimation(.easeOut(duration: 0.2)) { app.place.closeOffer() } }
            }
            .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 8).background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.menuCorner))
            .folderPicker($choosing) { u in Task { await app.keepNotes(in: u) } }
        }
    }
}

struct MovingNotes: View {
    let done: Int, of: Int
    var body: some View {
        VStack(spacing: 14) {
            if of > 0 { ProgressView(value: Double(done), total: Double(of)).frame(width: 260) } else { ProgressView() }
            Text("Copying your notes…").font(.headline)
            Text(of > 0 ? "\(done) of \(of). Each one is checked before anything changes." : "Each one is checked before anything changes.").font(.footnote).foregroundStyle(Theme.small)
        }.foregroundStyle(Theme.text).padding(28).card().frame(maxHeight: .infinity)
    }
}

/// Shown in place of the library. An empty one would look as if the notes were gone.
struct FolderMissing: View {
    @Environment(AppState.self) private var app
    @State private var choosing = false
    @State private var asking = false
    @State private var isBusy = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "folder.badge.questionmark").font(.system(size: 44)).foregroundStyle(Theme.accent).accessibilityHidden(true)
            Text("Your notes folder can't be opened").font(.system(.title2, design: .serif).bold()).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            Text(app.place.problem ?? "").foregroundStyle(Theme.text).multilineTextAlignment(.center)
            Text("The app has not deleted or changed anything in it.").font(.footnote).foregroundStyle(Theme.small)
            Button("Choose Folder Again") { choosing = true }.buttonStyle(.borderedProminent)
            Button("Try Again") { run { await app.tryFolderAgain() } }.frame(minHeight: 44)
            Button("Open the Older Copy in the App…") { asking = true }.font(.callout).frame(minHeight: 44)
        }
        .disabled(isBusy).padding(28).frame(maxWidth: 480).card().padding(20).frame(maxHeight: .infinity)
        .folderPicker($choosing) { u in run { await app.chooseAgain(u) } }
        .confirmationDialog("Open the older copy?", isPresented: $asking, titleVisibility: .visible) {
            Button("Open the Older Copy") { run { await app.openAppCopy() } }
        } message: { Text("It has your notes as they were when you moved them to the folder, without anything newer. If you find the folder later, both are put together.") }
    }
    private func run(_ work: @escaping () async -> Void) { isBusy = true; Task { await work(); isBusy = false } }
}
