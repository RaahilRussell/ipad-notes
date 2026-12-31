import Foundation
import NotesCore

/// Ink as the simulator keeps it. PencilKit itself only exists on Apple's systems.
struct Stroke: Hashable, Codable, Sendable {
    struct Dot: Hashable, Codable, Sendable { var x, y, force, time: Double }
    var tool: String, color: RGBA, width: Double, dots: [Dot]
}
typealias Ink = [Stroke]
typealias App = NotesModel<Ink>

/// What was written, kept apart from the app. The app must agree with this after every trip.
struct Sheet: Equatable, Sendable { var page: Page, ink: Ink? = nil, bookmark: String? = nil }
struct Sound: Equatable, Sendable { var name: String, sound: Data, transcript: Transcript? = nil }
struct Note: Equatable, Sendable {
    var title: String, cover: Cover, pages: [Sheet], trash: [Sheet], files: [FileID: Data] = [:], sounds: [RecordingID: Sound] = [:]

    /// The first thing that is different, in plain words. Nil if all is the same.
    func difference(_ now: Note) -> String? {
        if title != now.title { return "the title is “\(now.title)” and not “\(title)”" }
        if cover != now.cover { return "the cover is another one" }
        for (what, a, b) in [("page", pages, now.pages), ("page in the trash", trash, now.trash)] {
            if a.map(\.page.id) != b.map(\.page.id) { return a.count == b.count ? "the \(what)s are in another order" : "there are \(b.count) \(what)s and not \(a.count)" }
            for (n, (x, y)) in zip(a, b).enumerated() where x != y {
                let p = "\(what) \(n + 1)"
                if x.ink != y.ink { return "\(p) has \(y.ink?.count ?? 0) strokes, and should have \(x.ink?.count ?? 0)\(x.ink?.count == y.ink?.count ? " (they are different ones)" : "")" }
                if x.bookmark != y.bookmark { return "\(p) has the bookmark \(y.bookmark ?? "none"), and should have \(x.bookmark ?? "none")" }
                if x.page.items != y.page.items { return "\(p) has other things on it: \(y.page.items.count), and should have \(x.page.items.count)" }
                return "\(p) has another paper, size or PDF"
            }
        }
        if files != now.files { return "a picture or PDF is missing or different (\(now.files.count), should be \(files.count))" }
        for (id, s) in sounds {
            guard let t = now.sounds[id] else { return "the recording “\(s.name)” is gone" }
            if s.sound != t.sound { return "the recording “\(s.name)” has \(t.sound.count) bytes of sound, and should have \(s.sound.count)" }
            if s.name != t.name { return "a recording has the name “\(t.name)” and not “\(s.name)”" }
            if s.transcript != t.transcript { return "the transcript of “\(s.name)” is \(t.transcript == nil ? "gone" : "different")" }
        }
        return sounds.count == now.sounds.count ? nil : "there is a recording too many"
    }
}
/// Where a note is in the library.
struct Place: Hashable, Sendable { var folder: FolderID?, isStarred = false, isTrashed = false }

/// Everything on one iPad.
struct World: Equatable, Sendable {
    var notes: [DocumentID: Note] = [:], places: [DocumentID: Place] = [:], folders: [Folder] = []

    func difference(_ now: World) -> String? {
        for (id, n) in notes {
            guard let m = now.notes[id] else { return "the note “\(n.title)” is gone" }
            if let d = n.difference(m) { return "in “\(n.title)”, \(d)" }
            if var p = places[id], var q = now.places[id], p != q {
                // A note in the trash may still name a folder that was removed. It counts as having none.
                if !folders.contains(where: { $0.id == p.folder }) { p.folder = nil }
                if !now.folders.contains(where: { $0.id == q.folder }) { q.folder = nil }
                if p == q { continue }
                return "“\(n.title)” \(p.isTrashed != q.isTrashed ? (q.isTrashed ? "is in the trash" : "came out of the trash") : p.isStarred != q.isStarred ? "has the wrong star" : "is in another folder")"
            }
        }
        if let extra = now.notes.first(where: { notes[$0.key] == nil }) { return "there is a note too many: “\(extra.value.title)”" }
        return Set(folders) == Set(now.folders) ? nil : "the folders are different (\(now.folders.count), should be \(folders.count))"
    }
}

/// Starts the app on a disk, as opening it from the Home Screen does.
@MainActor func launch(_ d: any Disk, writer: String) async -> App {
    let decoder = { (d: Data) in try? JSONDecoder().decode(Ink.self, from: d) }
    let m = App(disk: d, codec: InkCodec(decode: decoder, encode: { try! JSONEncoder().encode($0) }, holds: { new, old in Set(old).isSubset(of: new) }),
                pdfText: { _, p in "text of PDF page \(p)" }, inkText: { d, _ in "ink of \(d.count) bytes" })
    m.writer = writer
    m.indexDelay = 0.05
    await m.start()
    return m
}

struct Lost: Error { var why: String; init(_ s: String) { why = s } }

/// Opens every note and looks at every page, through the app.
@MainActor func look(at app: App) async throws(Lost) -> World {
    guard app.isReady else { throw Lost("the library does not open: \(app.notice ?? "")") }
    if !app.problems.isEmpty { throw Lost("a note cannot be read") }
    var w = World()
    w.folders = app.library.folders
    for (id, e) in app.library.entries {
        app.notice = nil
        guard let s = await app.open(id) else { throw Lost("“\(e.title)” does not open: \(app.notice ?? "")") }
        w.places[id] = Place(folder: e.folder, isStarred: e.isFavorite, isTrashed: e.trashed != nil)
        w.notes[id] = try await read(s)
        // Cut off between saving a note and the list, the list is behind. The app must notice by itself, soon after it starts.
        for _ in 0..<60 where app.library.entries[id]?.title != s.editor.title { try? await Task.sleep(for: .milliseconds(100)) }
        if app.library.entries[id]?.title != s.editor.title { throw Lost("the library calls “\(s.editor.title)” “\(e.title)”") }
        guard await app.close(id) else { throw Lost("“\(e.title)” does not close") }
    }
    return w
}
@MainActor func read(_ s: App.Session) async throws(Lost) -> Note {
    let title = s.editor.title
    if s.source != .current || s.isReadOnly { throw Lost("“\(title)” opens only as an older or rebuilt copy") }
    _ = await s.rescueRecordings(except: nil)
    var n = Note(title: title, cover: s.editor.currentManifest.cover, pages: [], trash: [])
    for p in s.editor.order {
        await s.show(p)
        guard s.states[p] == .ready, let page = s.editor.page(p) else { throw Lost("a page of “\(title)” does not open (\(s.states[p].map { "\($0)" } ?? "nothing"))") }
        n.pages.append(Sheet(page: page, ink: s.drawing(p), bookmark: s.editor.bookmark(p)))
    }
    for p in s.editor.trashed {
        // The app shows pages in the trash as pictures, read straight from the files.
        if let page = s.editor.page(p) { n.trash.append(Sheet(page: page, ink: s.drawing(p), bookmark: s.editor.bookmark(p))); continue }
        guard let r = s.editor.ref(p), case .ready(let c) = s.store.load(r) else { throw Lost("a page in the trash of “\(title)” does not open") }
        n.trash.append(Sheet(page: c.page, ink: c.ink.flatMap { try? JSONDecoder().decode(Ink.self, from: $0) }, bookmark: r.bookmark))
    }
    var sound: Set<FileID> = []
    for r in s.recordings {
        var all = Data()
        for piece in r.pieces {
            sound.insert(piece.file)
            guard let f = s.editor.files.first(where: { $0.id == piece.file }), let d = try? s.store.readFile(f) else { throw Lost("the sound of “\(r.name)” cannot be read") }
            // The first frames repeat the end of the piece before, so that nothing is lost between two.
            let count = AACFrames.count(d).frames
            all += AACFrames.end(d, count - (piece.lead ?? 0)).sound
        }
        if let t = r.transcript { sound.insert(t) }
        n.sounds[r.id] = Sound(name: r.name, sound: all, transcript: await s.transcript(of: r))
    }
    for f in s.editor.files where !sound.contains(f.id) {
        guard let d = try? s.store.readFile(f) else { throw Lost("the file “\(f.name)” in “\(title)” cannot be read") }
        n.files[f.id] = d
    }
    return n
}
