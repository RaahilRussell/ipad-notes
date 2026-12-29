import NotesCore
import SwiftUI
import UniformTypeIdentifiers

struct LibraryScreen: View {
    @Environment(AppState.self) private var app
    private var shelf: Shelf { get { app.shelf } nonmutating set { app.shelf = newValue } }
    @AppStorage("sort") private var sort = SortOrder.edited.rawValue
    @State private var query = ""
    private var showsSidebar: Bool { get { app.showsShelves } nonmutating set { app.showsShelves = newValue } }
    @State private var overlaysSidebar = false
    @State private var sheet: Sheet?
    @State private var importing = false
    @State private var isBusy = false
    @State private var asking: Question?
    @State private var text = ""
    @State private var deleting: [DocumentID] = []
    @State private var removing: Folder?

    enum Sheet: Int, Identifiable { case notebook, settings; var id: Int { rawValue } }
    enum Question: Hashable { case rename(DocumentID), folder(FolderID?), renameFolder(FolderID) }

    private var library: Library { app.model.library }
    private var folder: FolderID? { if case .folder(let f) = shelf { f } else { nil } }

    var body: some View {
        GeometryReader { g in
            // In a narrow window the sidebar lies over the notes, and choosing something puts it away.
            let narrow = g.size.width < 700
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    if showsSidebar, !narrow { sidebar.frame(width: Theme.sidebar).background(Theme.panel) }
                    main(narrow)
                }
                if overlaysSidebar, narrow {
                    Color.black.opacity(0.25).ignoresSafeArea().onTapGesture { overlaysSidebar = false }.accessibilityLabel("Close Sidebar").accessibilityAddTraits(.isButton)
                    sidebar.frame(width: min(Theme.sidebar, g.size.width - 60)).background(Theme.panel).transition(.move(edge: .leading))
                }
            }
        }
        .foregroundStyle(Theme.text)
        .sheet(item: $sheet) { s in
            switch s {
            case .notebook: NewNotebookSheet(folder: folder)
            case .settings: SettingsScreen()
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { r in
            guard case .success(let u) = r else { return }
            isBusy = true
            Task { await app.importPDF(u, into: folder); isBusy = false }
        }
        .overlay { if isBusy { ProgressView("Importing…").padding(24).card() } }
        .alert(questionTitle, isPresented: Binding { asking != nil } set: { if !$0 { asking = nil } }, presenting: asking) { q in
            TextField("Name", text: $text)
            Button("Cancel", role: .cancel) {}
            Button("Done") { answer(q) }
        }
        .confirmationDialog(deleting.count == 1 ? "Delete “\(library.entries[deleting[0]]?.title ?? "")” forever?" : "Delete \(deleting.count) documents forever?",
                            isPresented: Binding { !deleting.isEmpty } set: { if !$0 { deleting = [] } }, titleVisibility: .visible) {
            Button("Delete Forever", role: .destructive) { let list = deleting; Task { for d in list { await app.model.deleteForever(d) } } }
        } message: { Text("This cannot be undone. Backups made earlier still have it for a while.") }
        .confirmationDialog("Delete the folder “\(removing?.name ?? "")”?", isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }, titleVisibility: .visible, presenting: removing) { f in
            Button("Delete Folder", role: .destructive) { remove(f) }
        } message: { _ in Text("Its notes go to the Trash. Folders inside it are deleted too.") }
        .onAppear { if let f = folder, library.folder(f) == nil { shelf = .all } }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Notes").font(.system(.title, design: .serif).bold()).padding(.horizontal, 12).padding(.vertical, 14)
            row("All Notes", "tray.full", .all)
            row("Favorites", "star", .favorites)
            row("Unfiled", "doc", .unfiled)
            row("Trash", "trash", .trash)
            HStack {
                Text("Folders").font(.footnote.bold()).foregroundStyle(Theme.small)
                Spacer()
                IconButton(name: "New Folder", symbol: "plus", tint: Theme.small) { ask(.folder(nil), "") }
            }.padding(.leading, 12)
            ScrollView {
                VStack(spacing: 2) { ForEach(tree(nil, 0), id: \.folder.id) { f in row(f.folder.name, "folder.fill", .folder(f.folder.id), color: f.folder.color.color, indent: f.depth).contextMenu { folderMenu(f.folder) } } }
            }
            status
            Button { sheet = .settings } label: { Label("Settings", systemImage: "gearshape").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 12) }.buttonStyle(.plain)
        }.padding(8)
    }
    private func tree(_ parent: FolderID?, _ depth: Int) -> [(folder: Folder, depth: Int)] {
        library.folders(in: parent).flatMap { [($0, depth)] + tree($0.id, depth + 1) }
    }
    private func row(_ name: String, _ symbol: String, _ s: Shelf, color: Color = Theme.text, indent: Int = 0) -> some View {
        Button { shelf = s; query = ""; overlaysSidebar = false } label: {
            HStack { Image(systemName: symbol).foregroundStyle(color).frame(width: 26); Text(name).lineLimit(1); Spacer() }
                .padding(.leading, 12 + CGFloat(min(indent, 6)) * 16).frame(minHeight: 44)
                .background(shelf == s ? Theme.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: Theme.corner)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(shelf == s ? .isSelected : [])
    }
    @ViewBuilder private func folderMenu(_ f: Folder) -> some View {
        Button("New Folder Inside", systemImage: "folder.badge.plus") { ask(.folder(f.id), "") }
        Button("Rename", systemImage: "pencil") { ask(.renameFolder(f.id), f.name) }
        Menu("Move Into") {
            Button("Top Level") { app.model.changeLibrary { $0.moveFolder(f.id, into: nil) } }
            let own = inside(f.id)
            ForEach(library.folders.filter { !own.contains($0.id) }) { o in Button(o.name) { app.model.changeLibrary { $0.moveFolder(f.id, into: o.id) } } }
        }
        Button("Delete Folder", systemImage: "trash", role: .destructive) {
            // Nothing is lost with an empty one.
            if library.documents(on: .folder(f.id)).isEmpty, library.folders(in: f.id).isEmpty { remove(f) } else { removing = f }
        }
    }
    private func remove(_ f: Folder) {
        let had = library.documents(on: .all).count
        app.model.changeLibrary { $0.removeFolder(f.id, date: Date()) }
        let moved = had - library.documents(on: .all).count
        if moved > 0 { app.model.notice = "Folder deleted. \(moved) document\(moved == 1 ? " is" : "s are") in the Trash." }
        if let now = folder, library.folder(now) == nil { shelf = .all }
    }
    /// The folder itself and those inside it cannot hold it.
    private func inside(_ f: FolderID) -> Set<FolderID> { library.folders(in: f).reduce([f]) { $0.union(inside($1.id)) } }
    @ViewBuilder private var status: some View {
        Group {
            if app.backup.problem != nil { Label("Backup folder can't be reached", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger) } else {
            switch app.model.backupState {
            case .running: Label("Backing up…", systemImage: "arrow.triangle.2.circlepath")
            case .failed: Label("Last backup had a problem", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger)
            case .idle:
                if let d = app.model.lastBackup { Label("Backed up \(d.formatted(.relative(presentation: .named)))", systemImage: "checkmark") } else { Label("Saved here. No backup yet", systemImage: "externaldrive") }
            }
            }
        }.font(.footnote).foregroundStyle(Theme.small).padding(.horizontal, 12).padding(.vertical, 6)
    }

    // MARK: Main

    private func main(_ narrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                IconButton(name: "Sidebar", symbol: "sidebar.left", tint: Theme.text) { withAnimation(.easeOut(duration: 0.2)) { if narrow { overlaysSidebar.toggle() } else { showsSidebar.toggle() } } }
                if !narrow { Spacer() }
                TextField("Search", text: $query).textFieldStyle(.roundedBorder).frame(maxWidth: narrow ? .infinity : 280)
                Menu { Picker("Sort", selection: $sort) { Text("Last Edited").tag(SortOrder.edited.rawValue); Text("Created").tag(SortOrder.created.rawValue); Text("Name").tag(SortOrder.name.rawValue) } } label: {
                    Image(systemName: "arrow.up.arrow.down").frame(width: 44, height: 44)
                }.accessibilityLabel("Sort")
                // Tap for a blank note at once. Hold for everything else.
                Menu {
                    Button("Notebook…", systemImage: "book.closed") { sheet = .notebook }
                    Button("Import PDF…", systemImage: "doc.richtext") { importing = true }
                    Button("Folder…", systemImage: "folder.badge.plus") { ask(.folder(folder), "") }
                } label: { Label("New", systemImage: "plus").bold().padding(.horizontal, 6).frame(minHeight: 32).fixedSize() } primaryAction: { Task { await app.quickNote(in: folder) } }
                    .menuStyle(.button).mainButton().accessibilityHint("Hold for a notebook, PDF or folder.")
            }
            if query.trimmingCharacters(in: .whitespaces).isEmpty { shelfView } else { SearchResults(query: query) }
        }.padding(narrow ? 14 : 20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    private var title: String {
        switch shelf {
        case .all: "All Notes"
        case .favorites: "Favorites"
        case .unfiled: "Unfiled"
        case .trash: "Trash"
        case .folder(let f): library.folder(f)?.name ?? "Folder"
        }
    }
    @ViewBuilder private var shelfView: some View {
        let docs = library.documents(on: shelf, by: SortOrder(rawValue: sort) ?? .edited), folders = folder.map { library.folders(in: $0) } ?? []
        HStack {
            Text(title).font(.system(.largeTitle, design: .serif).bold())
            Spacer()
            if shelf == .trash, !docs.isEmpty { Button("Empty Trash…", role: .destructive) { deleting = docs.map(\.id) } }
        }
        if shelf == .all { FolderOffer() }
        if docs.isEmpty, folders.isEmpty {
            Text(shelf == .trash ? "Trash is empty. Notes stay here until you delete them." : shelf == .favorites ? "Star a note to find it here." : "No notes here yet. Tap New to start one. Hold it for a notebook, PDF or folder.")
                .foregroundStyle(Theme.small)
        }
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 180), spacing: 24)], alignment: .leading, spacing: 28) {
                ForEach(folders) { f in
                    Button { shelf = .folder(f.id) } label: {
                        VStack { Image(systemName: "folder.fill").resizable().scaledToFit().foregroundStyle(f.color.color).frame(height: 110); Text(f.name).lineLimit(1) }.frame(maxWidth: .infinity)
                    }.buttonStyle(.plain).contextMenu { folderMenu(f) }
                }
                ForEach(docs) { card($0) }
            }.padding(.bottom, 40)
        }
    }
    private func card(_ e: Entry) -> some View {
        VStack(spacing: 6) {
            Button { if e.trashed == nil { Task { await app.model.open(e.id) } } } label: {
                CoverView(title: e.title, cover: e.cover).overlay(alignment: .topTrailing) { if e.isFavorite { Image(systemName: "star.fill").foregroundStyle(.white).padding(8) } }
            }.buttonStyle(.plain).accessibilityLabel(e.title).contextMenu { menu(e) }
            Menu { menu(e) } label: {
                HStack(spacing: 4) { Text(e.title).lineLimit(1); Image(systemName: "chevron.down").font(.caption2) }.font(.subheadline.weight(.medium)).foregroundStyle(Theme.text).frame(minHeight: 32)
            }.accessibilityLabel(Text(verbatim: "Options for " + e.title))
            Text("\(e.pages) page\(e.pages == 1 ? "" : "s") · \(e.modified.formatted(.relative(presentation: .named)))").font(.caption).foregroundStyle(Theme.small).lineLimit(1)
        }
    }
    @ViewBuilder private func menu(_ e: Entry) -> some View {
        if e.trashed != nil {
            Button("Put Back", systemImage: "arrow.uturn.backward") { app.model.changeLibrary { $0.putBack(e.id) } }
            Button("Delete Forever…", systemImage: "trash", role: .destructive) { deleting = [e.id] }
        } else {
            Button("Rename", systemImage: "pencil") { ask(.rename(e.id), e.title) }
            Button(e.isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: e.isFavorite ? "star.slash" : "star") { app.model.changeLibrary { $0.setFavorite(e.id, !e.isFavorite) } }
            Menu("Cover", systemImage: "paintpalette") {
                ForEach(Array(Theme.covers.enumerated()), id: \.offset) { i, c in
                    Button(CoverView.names[i]) { Task { await app.model.setCover(e.id, Cover(color: RGBA(hex: c), design: e.cover.design)) } }
                }
            }
            Menu("Move to Folder", systemImage: "folder") {
                Button("None") { app.model.changeLibrary { $0.move(e.id, to: nil) } }
                ForEach(library.folders) { f in Button(f.name) { app.model.changeLibrary { $0.move(e.id, to: f.id) } } }
            }
            Button("Move to Trash", systemImage: "trash", role: .destructive) { Task { await app.model.trash(e.id) } }
        }
    }

    // MARK: Names

    private var questionTitle: String { if case .folder = asking { "New Folder" } else { "Rename" } }
    private func ask(_ q: Question, _ t: String) { text = t; asking = q }
    private func answer(_ q: Question) {
        let name = text.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        switch q {
        case .rename(let d): Task { await app.model.rename(d, name) }
        case .folder(let parent): app.model.changeLibrary { $0.add(Folder(name: name, color: RGBA(hex: Theme.folders[$0.folders.count % Theme.folders.count]), parent: parent)) }
        case .renameFolder(let f): app.model.changeLibrary { $0.renameFolder(f, name) }
        }
    }
}

/// A plain cover of our own: cloth color, spine and title.
struct CoverView: View {
    static let names = ["Teal", "Clay", "Brown", "Wine", "Plum", "Olive", "Navy"]
    let title: String, cover: Cover
    var body: some View {
        RoundedRectangle(cornerRadius: 8).fill(cover.color.color.gradient)
            .overlay(alignment: .leading) { Rectangle().fill(.black.opacity(0.16)).frame(width: 10) }
            .overlay(alignment: .topLeading) {
                Text(title).font(.system(.headline, design: .serif)).foregroundStyle(.white).lineLimit(3).multilineTextAlignment(.leading).padding(.leading, 22).padding(.trailing, 10).padding(.top, 28)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8)).aspectRatio(0.75, contentMode: .fit).shadow(color: .black.opacity(0.18), radius: 5, y: 3)
    }
}

struct NewNotebookSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let folder: FolderID?
    @State private var name = ""
    @AppStorage("cover") private var cover = 0
    @State private var paper = Paper()
    @State private var size = 0
    @State private var wide = false
    @State private var isMaking = false
    private let sizes: [(name: String, size: PageSize)] = [("Letter", .letter), ("A4", .a4), ("A5", .a5)]

    var body: some View {
        NavigationStack {
            HStack(alignment: .top, spacing: 24) {
                CoverView(title: name.isEmpty ? "New Notebook" : name, cover: chosen).frame(width: 170).padding(.top, 24)
                Form {
                    TextField("Name", text: $name)
                    // Not LabeledContent: that makes one thing of the row for VoiceOver, and the colors cannot be reached.
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Cover").padding(.top, 6)
                        HStack(spacing: 4) {
                            ForEach(Theme.covers.indices, id: \.self) { i in
                                Button { cover = i } label: { Circle().fill(RGBA(hex: Theme.covers[i]).color).frame(width: 24, height: 24).padding(3).overlay { Circle().stroke(i == cover ? Theme.accent : .clear, lineWidth: 2) }.frame(minHeight: 44).contentShape(Rectangle()) }
                                    .buttonStyle(.plain).accessibilityLabel(CoverView.names[i]).accessibilityAddTraits(i == cover ? .isSelected : [])
                            }
                        }
                    }
                    Picker("Paper", selection: $paper.style) { ForEach(PaperStyle.allCases, id: \.self) { Text($0.rawValue.capitalized) } }
                    Picker("Paper color", selection: $paper.color) { ForEach(PaperColor.allCases, id: \.self) { Text($0.rawValue.capitalized) } }
                    if paper.style != .blank { LabeledContent("Line spacing, \(Int(paper.spacing)) mm") { Slider(value: $paper.spacing, in: 5...30, step: 1).frame(width: 180) } }
                    Picker("Size", selection: $size) { ForEach(sizes.indices, id: \.self) { Text(sizes[$0].name) } }
                    Toggle("Landscape", isOn: $wide)
                }.scrollContentBackground(.hidden)
            }
            .padding(.horizontal, 20).background(Theme.background).navigationTitle("New Notebook").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Create", action: make).disabled(isMaking) }
            }
        }
    }
    private var chosen: Cover { Cover(color: RGBA(hex: Theme.covers[min(max(cover, 0), Theme.covers.count - 1)])) }
    private func make() {
        isMaking = true
        let typed = name.trimmingCharacters(in: .whitespaces), s = sizes[size].size
        Task {
            await app.model.create(title: typed.isEmpty ? "New Notebook" : typed, paper: paper, size: wide ? s.turned : s, cover: chosen, folder: folder)
            dismiss()
        }
    }
}
