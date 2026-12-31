import NotesCore
import SwiftUI

/// Where the notes are kept: inside the app, or in a folder in Files that the person picked.
@MainActor @Observable final class NotesPlace {
    /// Kept in the app's own storage. The folder counts only once this file names it, so a move that is cut off changes nothing.
    struct Saved: Codable, Sendable {
        /// The mark of the folder in use. Nil means the notes are in the app.
        var folder: UUID?
        var name: String?, bookmark: Data?
        /// The folder inside the one that was picked, if the notes are in one.
        var inside = ""
        /// What each folder and the app last agreed on.
        var known: [LibraryMerge.Base] = []
        var offerClosed = false
    }
    /// A folder that is ready to be used.
    struct Found: Sendable { var picked: URL, root: URL, mark: UUID, bookmark: Data, isNew: Bool }
    struct Trouble: Error { var text: String }

    let home: URL
    private let file: String, support: FolderDisk
    /// Tests of other things start from the plain library.
    private let mayOffer: Bool
    private(set) var saved = Saved()
    private(set) var shared: SharedDisk?
    /// The place file itself cannot be read, so any notes folder will do.
    private var isLost = false
    /// Why the folder cannot be used now, in plain words. Then no notes are shown, rather than none as if they were gone.
    var problem: String?
    /// Notes copied so far, while they are being moved.
    var progress: (done: Int, of: Int)?
    @ObservationIgnored private var using: URL?

    init(support: URL, test: String?) {
        home = support.appendingPathComponent(test.map { "Tests/\($0)" } ?? "Library", isDirectory: true)
        self.support = FolderDisk(root: support)
        mayOffer = test == nil || ProcessInfo.processInfo.environment["NOTES_TEST_OFFER"] == "1"
        file = test.map { "Tests/\($0).place.json" } ?? "notes-place.json"
        // On a new install this is not there yet, and must not look like a disk that is gone.
        try? FileManager.default.createDirectory(at: home.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            saved = try JSONDecoder().decode(Saved.self, from: self.support.read(file))
        } catch DiskError.missing {} catch { isLost = true }
        if isShared { shared = SharedDisk() }
    }

    var isShared: Bool { saved.folder != nil || isLost }
    var disk: any Disk { shared ?? FolderDisk(root: home) }
    var root: URL { shared.map { $0.root ?? home.appendingPathComponent("none") } ?? home }
    var name: String { saved.name ?? "your folder" }
    var isOffering: Bool { !isShared && !saved.offerClosed && mayOffer }

    private func save(_ s: Saved) throws {
        try support.write(try JSONEncoder().encode(s), to: file + ".new")
        try support.replace(file, with: file + ".new")
        saved = s
        isLost = false
    }
    func closeOffer() { var s = saved; s.offerClosed = true; try? save(s) }

    /// What is agreed with a folder. For one never used before, what was agreed with the folder in use holds too, because it gets those notes.
    func base(for mark: UUID) -> LibraryMerge.Base {
        if let b = saved.known.first(where: { $0.folder == mark }) { return b }
        if let now = saved.folder, let b = saved.known.first(where: { $0.folder == now }) { return b.passed(to: mark) }
        return LibraryMerge.Base(folder: mark)
    }

    // MARK: Changing over

    /// From here on, the notes in the folder are the ones in use.
    func use(_ f: Found, _ base: LibraryMerge.Base?) throws {
        var s = saved
        s.folder = f.mark
        s.name = f.root.lastPathComponent
        s.bookmark = f.bookmark
        s.inside = f.root == f.picked ? "" : f.root.lastPathComponent
        s.offerClosed = true
        if let base { s.known = Array(([base] + s.known.filter { $0.folder != base.folder }).prefix(5)) }
        try save(s)
        take(f)
    }
    private func take(_ f: Found) {
        // Access to the folder lasts as long as it is used.
        if using != f.picked { using?.stopAccessingSecurityScopedResource(); using = f.picked } else { f.picked.stopAccessingSecurityScopedResource() }
        if let shared { shared.root = f.root } else { shared = SharedDisk(root: f.root) }
        problem = nil
    }
    func useApp(_ base: LibraryMerge.Base?) throws {
        var s = saved
        s.folder = nil
        s.name = nil
        s.bookmark = nil
        if let base { s.known = Array(([base] + s.known.filter { $0.folder != base.folder }).prefix(5)) }
        try save(s)
        using?.stopAccessingSecurityScopedResource()
        using = nil
        shared = nil
        problem = nil
    }

    // MARK: Finding the folder

    /// Finds the folder in use again, wherever it is now. False, with the reason in `problem`, if it cannot be used.
    func open() async -> Bool {
        guard isShared else { return true }
        let s = saved, name = name
        let found = await Task.detached { () -> Result<Found, Trouble> in
            guard let mark = s.folder, let data = s.bookmark else { return .failure(Trouble(text: "The app no longer knows which folder your notes are in.")) }
            var isOld = false
            guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &isOld) else {
                return .failure(Trouble(text: "The folder “\(name)” can't be found. It may have been deleted, or be on a drive or server that isn't connected."))
            }
            let has = url.startAccessingSecurityScopedResource()
            do {
                guard !url.pathComponents.contains(".Trash") else { throw Trouble(text: "The folder “\(name)” is in Recently Deleted. In Files, open Recently Deleted and recover it. Then tap Try Again.") }
                let root = try Self.find(mark, in: url, inside: s.inside, name: name)
                return .success(Found(picked: url, root: root, mark: mark, bookmark: isOld ? (try? url.bookmarkData()) ?? data : data, isNew: false))
            } catch {
                if has { url.stopAccessingSecurityScopedResource() }
                return .failure(error as? Trouble ?? Trouble(text: "The folder “\(name)” can't be read just now. \(error.localizedDescription)"))
            }
        }.value
        switch found {
        case .success(let f):
            if f.bookmark != s.bookmark || f.root.lastPathComponent != s.name {
                var new = saved
                new.bookmark = f.bookmark
                new.name = f.root.lastPathComponent
                new.inside = f.root == f.picked ? "" : f.root.lastPathComponent
                try? save(new)
            }
            take(f)
            return true
        case .failure(let t):
            problem = t.text
            return false
        }
    }
    /// A shared disk also knows about files that are still in iCloud, but it needs the mark.
    nonisolated private static func disk(at u: URL) -> any Disk {
        let d = SharedDisk(root: u)
        return (try? d.list("")) == nil ? FolderDisk(root: u) : d
    }
    /// The folder with this mark: the one picked, or one directly inside it.
    nonisolated private static func find(_ mark: UUID?, in url: URL, inside: String = "", name: String) throws -> URL {
        let children = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        for u in [inside.isEmpty ? url : url.appendingPathComponent(inside, isDirectory: true), url] + children.filter(\.hasDirectoryPath) {
            guard let m = FolderMark.read(disk(at: u)), mark == nil || m.id == mark else { continue }
            guard try !FolderContents.isMissingItsNotes(SharedDisk(root: u)) else { throw Trouble(text: "The folder “\(name)” is there, but the notes in it are not. They may have been moved, or still be downloading.") }
            return u
        }
        throw Trouble(text: "“\(name)” is not the folder your notes are in.")
    }

    /// Gets a folder that the person picked ready for notes. Nothing that is in it is changed.
    func prepare(_ url: URL) async throws -> Found {
        try await Task.detached {
            let has = url.startAccessingSecurityScopedResource()
            do {
                var root = url, mark: FolderMark?, isNew = true
                func check(_ u: URL) throws -> Bool {
                    switch try FolderContents.look(Self.disk(at: u)) {
                    case .empty: root = u; return true
                    case .ours(let m): root = u; mark = m; isNew = false; return true
                    case .newer: throw Trouble(text: "The notes in “\(u.lastPathComponent)” were made by a newer version of this app. Update the app first.")
                    case .backup: throw Trouble(text: "“\(u.lastPathComponent)” holds backups. Pick another folder for your notes.")
                    case .inside: throw Trouble(text: "That is the inside of a notes folder. Pick the folder around it.")
                    case .other: return false
                    }
                }
                if try !check(url) {
                    // Something else is in it. Notes from before may be one level down, and otherwise they get a folder of their own there.
                    let children = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles).filter(\.hasDirectoryPath)
                    let ours = children.filter { FolderMark.read(Self.disk(at: $0)) != nil }
                    if ours.count > 1 { throw Trouble(text: "There are \(ours.count) notes folders in “\(url.lastPathComponent)”. Open it and pick the one you want.") }
                    if let one = ours.first, try check(one) {} else {
                        for n in 1... {
                            let u = url.appendingPathComponent(n == 1 ? "Notes Library" : "Notes Library \(n)", isDirectory: true)
                            if !FileManager.default.fileExists(atPath: u.path) { try FileManager.default.createDirectory(at: u, withIntermediateDirectories: false) }
                            if try check(u) { break }
                        }
                    }
                }
                let m = mark ?? FolderMark()
                if mark == nil { try m.write(to: FolderDisk(root: root)) }
                return Found(picked: url, root: root, mark: m.id, bookmark: try url.bookmarkData(), isNew: isNew)
            } catch {
                if has { url.stopAccessingSecurityScopedResource() }
                throw error as? Trouble ?? Trouble(text: "“\(url.lastPathComponent)” could not be used. \(error.localizedDescription)")
            }
        }.value
    }
    /// A folder that was picked because the one in use was lost. It has to be that one.
    func recognize(_ url: URL) async throws -> Found {
        let mark = saved.folder
        return try await Task.detached {
            let has = url.startAccessingSecurityScopedResource()
            do {
                let root = try Self.find(mark, in: url, name: url.lastPathComponent)
                return Found(picked: url, root: root, mark: FolderMark.read(Self.disk(at: root))?.id ?? mark ?? UUID(), bookmark: try url.bookmarkData(), isNew: false)
            } catch {
                if has { url.stopAccessingSecurityScopedResource() }
                throw error as? Trouble ?? Trouble(text: "“\(url.lastPathComponent)” could not be read. \(error.localizedDescription)")
            }
        }.value
    }
}

extension AppState {
    /// Copies the notes to a folder, checks them, and only then uses that folder. The originals stay in the app.
    /// If the folder already has notes, for example from before the app was deleted, those are opened and the app's are added.
    func keepNotes(in url: URL) async {
        await change { [self] in
            let found = try await place.prepare(url)
            if place.isShared, found.mark == place.saved.folder, found.root.standardizedFileURL == place.root.standardizedFileURL {
                found.picked.stopAccessingSecurityScopedResource()
                return "Your notes are already in “\(found.root.lastPathComponent)”."
            }
            do {
                let to = SharedDisk(root: found.root), out = try await copy(from: place.disk, to: to, base: place.base(for: found.mark))
                // Only a help for others, so a failure does not matter.
                await Task.detached { try? FormatText.write(to: to) }.value
                try place.use(found, out.base)
                var say = "Your notes are now in “\(found.root.lastPathComponent)”."
                if out.already > 0 { say = "Opened the \(out.already) note\(out.already == 1 ? "" : "s") in “\(found.root.lastPathComponent)”." + (out.added > 0 ? " \(out.added) from this app \(out.added == 1 ? "was" : "were") added." : "") }
                return say + bothText(out)
            } catch {
                found.picked.stopAccessingSecurityScopedResource()
                throw error
            }
        }
    }
    /// Back to the app's own storage, with everything that changed in the folder. The folder stays as it is.
    func keepNotesInApp() async {
        guard let mark = place.saved.folder else { return }
        await change { [self] in
            let name = place.name, out = try await copy(from: place.disk, to: FolderDisk(root: place.home), base: place.base(for: mark))
            try place.useApp(out.base)
            return "Your notes are in the app again. The folder “\(name)” still has a copy, which no longer changes." + bothText(out)
        }
    }
    private func bothText(_ out: LibraryMerge.Outcome) -> String {
        out.keptBoth == 0 ? "" : " \(out.keptBoth) note\(out.keptBoth == 1 ? " was" : "s were") different in both places, so both versions are kept."
    }
    private func copy(from: any Disk, to: any Disk, base: LibraryMerge.Base) async throws -> LibraryMerge.Outcome {
        let place = place
        return try await Task.detached(priority: .userInitiated) {
            try LibraryMerge(from: from, to: to).run(base: base) { done, of in Task { @MainActor in if place.progress != nil { place.progress = (done, of) } } }
        }.value
    }

    /// Everything is saved and closed first, and nothing can be written meanwhile. If anything fails, the notes stay where they are.
    private func change(_ work: () async throws -> String) async {
        guard place.progress == nil, place.problem == nil else { return }
        canvas.finishEditing()
        guard model.backupState != .running else { model.notice = "Wait for the backup to finish, then try again."; return }
        if recorder.isOn { await recorder.stop() }
        guard await model.stop() else { model.notice = "Something you wrote is not saved yet, so your notes stay where they are. Try again in a moment."; return }
        place.progress = (0, 0)
        var task = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard task != .invalid else { return }
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        // Without this, iPadOS ends an app that takes too long in the background.
        task = UIApplication.shared.beginBackgroundTask(withName: "Move notes") { end() }
        UIApplication.shared.isIdleTimerDisabled = true
        defer { end(); UIApplication.shared.isIdleTimerDisabled = false; place.progress = nil }
        do {
            let say = try await work()
            attach()
            await model.start()
            if model.notice == nil { model.notice = say }
        } catch {
            model.goOn()
            let why = (error as? NotesPlace.Trouble)?.text ?? "Not everything could be copied. There may not be enough space, or the folder can't be reached."
            model.notice = why + " Your notes are where they were, and nothing was changed."
        }
    }

    // MARK: When the folder is gone

    /// Whether the folder is still there, and what other apps changed in it. Call when the app comes back.
    func checkFolder() async {
        guard let disk = place.shared, let root = disk.root, let mark = place.saved.folder, place.progress == nil else { return }
        let isFine = await Task.detached {
            !root.pathComponents.contains(".Trash") && FolderMark.read(disk)?.id == mark && (try? FolderContents.isMissingItsNotes(disk)) == false
        }.value
        if isFine { place.problem = nil; await model.refresh() } else { await tryFolderAgain() }
    }
    func tryFolderAgain() async {
        let was = place.shared?.root
        guard await place.open() else { model.notice = nil; return }
        await connected(from: was)
    }
    /// The person picked the folder again.
    func chooseAgain(_ url: URL) async {
        let was = place.shared?.root
        do {
            try place.use(try await place.recognize(url), nil)
            await connected(from: was)
        } catch {
            let why = (error as? NotesPlace.Trouble)?.text ?? error.localizedDescription
            place.problem = why + " Pick the folder that has your notes, or open the copy in the app."
        }
    }
    private func connected(from was: URL?) async {
        guard model.isReady else { attach(); await model.start(); return }
        // Writing that could not be saved while the folder was away.
        if recorder.isOn, was != place.root { await recorder.stop() }
        await model.saveAll()
        guard was != place.root else { await model.refresh(); return }
        let open = model.current
        guard !hasUnsaved else { return }
        // It was moved. Pictures and PDFs are looked for in the new place.
        attach()
        await model.start()
        if let open, model.library.entries[open] != nil { await model.open(open) }
    }
    private var hasUnsaved: Bool { model.sessions.values.contains { $0.editor.hasUnsaved || $0.saveState != .saved } }

    /// The originals that stayed in the app when the notes were moved. Writing that was not saved comes along as a note of its own.
    func openAppCopy() async {
        if recorder.isOn { await recorder.stop() }
        let left = model.sessions.values.filter { $0.editor.hasUnsaved || $0.saveState != .saved }
        do { try place.useApp(nil) } catch { place.problem = "The copy in the app could not be opened. \(error.localizedDescription)"; return }
        attach()
        await model.start()
        for s in left {
            let pages = s.editor.order.compactMap { s.editor.page($0) }
            guard !pages.isEmpty, let new = await model.create(title: s.editor.title + " (not saved in the folder)", pages: pages) else { continue }
            for p in pages {
                await new.show(p.id)
                if let d = s.drawing(p.id) { new.setDrawing(d, on: p.id) }
            }
            _ = await new.save()
        }
        model.notice = "This is the copy from when you moved your notes to the folder. If you find the folder again, choose it in Settings, and everything is put together."
    }
}
