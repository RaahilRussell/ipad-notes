import Foundation
import NotesCore

/// The same numbers every time.
struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int.random(in: 0..<n, using: &self) }
}

enum Do: String, CaseIterable, Sendable {
    // Working in a note
    case write, erase, type, addThing, changeThing, changePaper, picture, pdf, record, stopRecording, transcript
    case addPage, movePage, trashPage, putPageBack, deletePage, bookmark, rename, cover, turnPage, undo, redo
    // The library
    case newNote, openNote, closeNote, folder, moveNote, star, trashNote, putNoteBack, deleteNote, removeFolder
    // Trips. Everything is compared after each.
    case undoAll, pause, home, quit, forceQuit, powerCut, backUp, cutBackup, restore, cutRestore, newIPad, olderVersion, intoFolder, cutIntoFolder, outOfFolder, reinstall, olderIPad, damagedFile

    static let inNote = Set(allCases.prefix { $0 != .newNote })
    static let trips: [Do] = [.undoAll, .pause, .quit, .forceQuit, .powerCut, .backUp, .cutBackup, .restore, .cutRestore, .newIPad, .olderVersion, .intoFolder, .cutIntoFolder, .outOfFolder, .reinstall, .olderIPad, .damagedFile]
    var words: String {
        var s = ""
        for c in rawValue { if c.isUppercase { s += " " + c.lowercased() } else { s.append(c) } }
        return s.replacingOccurrences(of: "new i pad", with: "restore on a new iPad").replacingOccurrences(of: "older i pad", with: "whole iPad back to an older state").replacingOccurrences(of: "undo all", with: "undo all, redo all").replacingOccurrences(of: "pdf", with: "add a PDF")
    }
}
struct Act: Sendable {
    var kind: Do, seed: UInt64
    static func list(_ n: Int, seed: UInt64) -> [Act] {
        var r = Dice(state: seed)
        let writing: [Do] = [.write, .write, .write, .write, .write, .type, .type, .addThing, .addThing, .changeThing, .erase, .undo, .undo, .undo, .redo, .addPage, .turnPage, .turnPage, .newNote, .openNote]
        // Half of the sessions write more, the others go on more trips.
        let all = seed % 2 == 0 ? Do.allCases + writing + writing : Do.allCases + Do.trips + [.write, .write, .write, .type, .addThing, .backUp, .quit]
        return [Act(kind: .newNote, seed: r.next())] + (0..<n).map { _ in Act(kind: all[r.below(all.count)], seed: r.next()) }
    }
}

/// One person's iPad, from new. It does what the acts say, in the app and on paper, and compares.
@MainActor final class Desk {
    // The iPad
    private var plug: Plug, app: App, writer = "iPad 1", ipads = 1
    private var own: any Disk, folder: (any Disk)?
    private var mark = UUID(), base: LibraryMerge.Base?, isInFolder = false
    private let cloud: any Disk, newDrive: () -> any Disk

    // What was written
    private var now = World()
    /// Notes with changes the app has not said are saved, and all states each has been in since.
    private var unsure: [DocumentID: [Note?]] = [:]
    private var shelves: [(places: [DocumentID: Place], folders: [Folder])] = []
    private struct Body { var pages: [Sheet], trash: [Sheet] }
    private struct Steps { var back: [Body] = [], again: [Body] = [] }
    private var steps: [DocumentID: Steps] = [:]
    private struct Going { var note: DocumentID, id: RecordingID, name: String, bits: Int, frames: Int }
    private var recording: Going?
    /// What each saved revision held.
    private var revisions: [DocumentID: [Int: Note]] = [:]
    /// Notes that came from a backup while they were also somewhere else.
    private var broughtBack: Set<DocumentID> = []
    /// Notes deleted for good. One can be in the trash of the other side for a while, and may go again from there unless it is put back.
    private var deleted: Set<DocumentID> = []
    private var backups: [(snapshot: Snapshot, world: World, revisions: [DocumentID: [Int: Note]])] = []
    /// The whole iPad as it was some time ago, as a backup of the iPad itself keeps it.
    private var image: (drive: any Disk, world: World, revisions: [DocumentID: [Int: Note]])?
    /// Every state that a note was ever in.
    private var states: [DocumentID: [Note]] = [:], first: [DocumentID: Note] = [:]
    /// What each “(other version)” held when it was made. It is made once, and may be changed after that.
    private var otherVersions: [DocumentID: Note] = [:]
    private(set) var trips: [Do: Int] = [:]
    private var count = 0

    init(newDrive: @escaping () -> any Disk) async {
        self.newDrive = newDrive
        own = newDrive()
        cloud = newDrive()
        plug = Plug(own)
        app = await launch(plug, writer: writer)
        shelves = [(now.places, now.folders)]
    }
    /// Ends the app, so that it lets go of everything.
    func end() { plug.pull() }

    // MARK: Keeping the paper up to date

    private var session: App.Session? { app.session }
    private func put(_ id: DocumentID, _ n: Note?) {
        if unsure[id] == nil { unsure[id] = [now.notes[id]] }
        unsure[id]!.append(n)
        if let n { states[id, default: []].append(n) }
        now.notes[id] = n
    }
    private func shelve(_ body: (inout World) -> Void) {
        body(&now)
        shelves.append((now.places, now.folders))
    }
    /// One step in the note on screen, both here and in the app.
    private func step(_ change: (inout Note) -> Void) {
        guard let s = session, var n = now.notes[s.id] else { return }
        let was = Body(pages: n.pages, trash: n.trash)
        change(&n)
        guard n.pages != was.pages || n.trash != was.trash else { return }
        var t = steps[s.id] ?? Steps()
        t.back.append(was)
        if t.back.count > DocumentEditor.undoLimit { t.back.removeFirst() }
        t.again = []
        steps[s.id] = t
        put(s.id, n)
    }
    /// The app says that this note is saved. From here on, it may not lose anything of it.
    private func confirm(_ s: App.Session) {
        guard s.saveState == .saved, !s.editor.hasUnsaved else { return }
        unsure[s.id] = nil
        revisions[s.id, default: [:]][s.editor.currentManifest.revision] = now.notes[s.id]
    }
    private func confirmAll() { app.sessions.values.forEach(confirm) }
    private func confirmShelves() { shelves = [(now.places, now.folders)] }

    // MARK: Comparing

    /// Looks at a copy of the storage with a fresh app, so that looking changes nothing.
    private func see(_ d: any Disk) async throws -> World {
        let copy = Plug(try plug.still { try copied(d) }, isShared: isInFolder)
        defer { copy.pull() }
        return try await look(at: launch(copy, writer: "looking"))
    }
    private func copied(_ d: any Disk) throws -> any Disk {
        if let m = d as? MemoryDrive { return m.copy() }
        let from = (d as! FolderDisk).root, to = newDrive() as! FolderDisk
        try FileManager.default.removeItem(at: to.root)
        try FileManager.default.copyItem(at: from, to: to.root)
        return to
    }
    private func fail(_ why: String?) throws { if let why { throw Lost(why) } }

    /// After an end without warning: every note must be in one of the states it was in since it was last known to be saved.
    private func settle(_ seen: World) throws {
        for (id, states) in unsure {
            let found = seen.notes[id]
            guard states.contains(where: { $0 == found }) else {
                let last = states.last ?? nil
                throw Lost(found.map { f in "“\(f.title)” is in a state it never was in: \(last?.difference(f) ?? "it should be gone")" } ?? "the note “\(last?.title ?? "")” is gone")
            }
            now.notes[id] = found
        }
        for (id, _) in now.places where now.notes[id] == nil { now.places[id] = nil }
        for (id, p) in seen.places where now.notes[id] != nil {
            // A note in the trash may still name a folder that was removed. It counts as having none.
            func plain(_ p: Place, _ f: [Folder]) -> Place { var p = p; if !f.contains(where: { $0.id == p.folder }) { p.folder = nil }; return p }
            let p = plain(p, seen.folders)
            var may = shelves.compactMap { s in s.places[id].map { plain($0, s.folders) } }
            // The list was not saved after the note was made, so it is found again without a folder.
            if shelves.contains(where: { $0.places[id] == nil }) { may.append(Place()) }
            guard may.contains(p) else { throw Lost("“\(now.notes[id]!.title)” is in a place in the library where it never was") }
            now.places[id] = p
        }
        guard shelves.contains(where: { Set($0.folders) == Set(seen.folders) }) else { throw Lost("the folders are as they never were") }
        now.folders = seen.folders
        try fail(now.difference(seen))
        unsure = [:]
        confirmShelves()
    }
    private func start(_ d: any Disk) async throws {
        plug = Plug(d, isShared: isInFolder)
        steps = [:]
        app = await launch(plug, writer: writer)
        guard app.isReady else { throw Lost("the app does not start: \(app.notice ?? "")") }
    }
    /// The app ends here and now.
    private func die() async throws {
        confirmAll()
        plug.pull()
        recording = nil      // its sound so far must come back
        let d = plug.drive
        try settle(try await see(d))
        try await start(d)
    }
    private func leave() async throws {
        try await stopRecording()
        await app.saveAll()
        for s in app.sessions.values where s.editor.hasUnsaved { throw Lost("“\(s.editor.title)” is not saved on leaving") }
        confirmAll()
        confirmShelves()
    }
    private func compare(_ d: any Disk) async throws { try fail(now.difference(try await see(d))) }

    // MARK: Things to write

    private static let words = ["photosynthesis", "x² + 1", "Zürich", "日本語", "👩‍👩‍👧 family", "a/b\\c", "“quotes” & <b>", "", "line one\nline two", "مرحبا"]
    private func stroke(_ r: inout Dice) -> Stroke {
        func d(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &r) }
        let x = d(0, 700), y = d(0, 1000)
        return Stroke(tool: ["pen", "pencil", "marker", "crayon"][r.below(4)], color: RGBA(d(0, 1), d(0, 1), d(0, 1), d(0.2, 1)), width: d(0.8, 40),
                      dots: (0..<(1 + r.below(25))).map { Stroke.Dot(x: x + Double($0) * 3 + d(-1, 1), y: y + d(-9, 9), force: d(0, 4), time: Double($0) / 240) })
    }
    private func thing(_ r: inout Dice) -> Item {
        let f = Rect(x: Double(r.below(500)) + 0.1, y: Double(r.below(900)) / 3, width: 120.5, height: 60), c = RGBA(0.1, 1.0 / 3, 0.7), w = Self.words[r.below(Self.words.count)]
        let a = Point(f.x, f.y), b = Point(f.maxX, f.maxY)
        switch r.below(8) {
        case 0: var t = TextBox(frame: f, text: w); t.bold = r.below(2) == 0; t.size = 14.5; t.color = c; return .text(t)
        case 1: return .math(MathLine(frame: f, source: "5 + \(r.below(99)) ="))
        case 2: var g = Graph(frame: f, line: ItemID()); g.left = -1.0 / 3; g.lines.append(GraphLine(line: ItemID(), color: c, isHidden: true)); g.turn = 12.25; return .graph(g)
        case 3: var s = Shape(kind: ShapeKind.allCases[r.below(5)], start: a, end: b, width: 2.2, color: c, fill: r.below(2) == 0 ? c : nil); if s.kind == .triangle { s.corners = [Point(0, 0), Point(1, 0.3), Point(0.2, 1)] }; return .shape(s)
        case 4: return .sticky(StickyNote(frame: f, text: w))
        case 5: return .tape(Tape(points: [a, b, a], width: 9, color: c))
        case 6: return .unknown(.object(["type": .string("hologram"), "value": .object(["id": .string(UUID().uuidString), "size": .whole(9_007_199_254_740_993), "deep": .array([.null, .bool(true), .number(0.1)])])]))
        default: return .text(TextBox(frame: f, text: String(repeating: w + " ", count: 200)))
        }
    }
    private func data(_ n: Int, _ r: inout Dice) -> Data { Data((0..<n).map { _ in UInt8(truncatingIfNeeded: r.next()) }) }

    // MARK: Doing

    /// Throws if something was lost.
    func act(_ a: Act) async throws {
        var r = Dice(state: a.seed)
        count += 1
        if Do.trips.contains(a.kind) { if try await trip(a.kind, &r) { trips[a.kind, default: 0] += 1 }; return }
        try await library(a.kind, &r)
        // After a start, the app shows the library. Whoever wants to write opens a note first.
        if session == nil, Do.inNote.contains(a.kind) { try await library(.openNote, &r) }
        guard let s = session, let n = now.notes[s.id] else { return }
        await s.show(s.current)
        guard let i = s.editor.order.firstIndex(of: s.current), s.states[s.current]?.canEdit == true, i < n.pages.count, n.pages[i].page.id == s.current else {
            throw Lost("the page on screen in “\(n.title)” is not the one it should be, or cannot be written on")
        }
        try await write(a.kind, s, i, &r)
        try fail(now.notes[s.id]!.difference(onScreen(s)))
    }
    /// The note as the open app holds it, without reading pages that are not in memory.
    private func onScreen(_ s: App.Session) -> Note {
        let n = now.notes[s.id]!, old = Dictionary((n.pages + n.trash).map { ($0.page.id, $0) }, uniquingKeysWith: { a, _ in a })
        func sheet(_ p: PageID) -> Sheet? { s.editor.page(p).map { Sheet(page: $0, ink: s.drawing(p), bookmark: s.editor.bookmark(p)) } ?? old[p].map { Sheet(page: $0.page, ink: $0.ink, bookmark: s.editor.bookmark(p)) } }
        return Note(title: s.editor.title, cover: s.editor.currentManifest.cover, pages: s.editor.order.compactMap(sheet), trash: s.editor.trashed.compactMap(sheet), files: n.files, sounds: n.sounds)
    }

    private func write(_ k: Do, _ s: App.Session, _ i: Int, _ r: inout Dice) async throws {
        let p = s.current, id = s.id, n = now.notes[id]!
        func edit(_ body: (inout Page) -> Void) { s.change { $0.edit(p, body) }; step { body(&$0.pages[i].page) } }
        switch k {
        case .write:
            let new = (n.pages[i].ink ?? []) + (0..<(1 + r.below(4))).map { _ in stroke(&r) }
            s.setDrawing(new, on: p)
            step { $0.pages[i].ink = new }
        case .erase:
            guard var ink = n.pages[i].ink else { return }
            ink.remove(at: r.below(ink.count))
            if r.below(5) == 0 { ink = [] }
            let new = ink.isEmpty ? nil : ink
            s.setDrawing(new, on: p)
            step { $0.pages[i].ink = new }
        case .type:
            // Letter by letter, and one step to undo.
            var t = TextBox(frame: Rect(x: 40, y: 40, width: 300, height: 0), text: "")
            let word = Self.words[r.below(Self.words.count)] + " \(count)"
            for c in word { t.text.append(c); let now = t; s.change { $0.edit(p, group: "type \(now.id)") { $0.items.removeAll { $0.id == now.id }; $0.items.append(.text(now)) } } }
            s.change { $0.endGroup() }
            let all = t
            step { $0.pages[i].page.items.append(.text(all)) }
        case .addThing: let t = thing(&r); edit { $0.items.append(t) }
        case .changeThing:
            guard !n.pages[i].page.items.isEmpty else { return }
            let k = r.below(n.pages[i].page.items.count), gone = r.below(3) == 0
            edit { if gone { $0.items.remove(at: k) } else { $0.items[k] = $0.items[k].moved(1.0 / 3, -7) } }
        case .changePaper:
            let paper = Paper(style: PaperStyle.allCases[r.below(6)], color: PaperColor.allCases[r.below(4)], spacing: 5 + Double(r.below(7)) / 3)
            edit { $0.paper = paper }
        case .picture:
            let d = data(200 + r.below(3000), &r)
            guard let f = await s.addFile(d, type: "png", name: "Photo") else { throw Lost("a picture could not be added") }
            var new = now.notes[id]!
            new.files[f.id] = d
            put(id, new)
            let i = Item.image(Picture(frame: Rect(x: 9, y: 9, width: 99.9, height: 50), file: f.id))
            edit { $0.items.append(i) }
        case .pdf:
            let d = data(500, &r), sizes = (0..<(1 + r.below(4))).map { PageSize(width: 612.5 + Double($0), height: 792) }, before = Set(s.editor.files.map(\.id))
            guard let first = await s.addPDF(d, name: "Slides", sizes: sizes, after: p), let f = s.editor.files.first(where: { !before.contains($0.id) }), let at = s.editor.order.firstIndex(of: first) else { throw Lost("a PDF could not be added") }
            var new = now.notes[id]!
            new.files[f.id] = d
            put(id, new)
            let ids = s.editor.order[at..<(at + sizes.count)]
            step { n in n.pages.insert(contentsOf: zip(ids, sizes).enumerated().map { k, x in
                var q = Page(size: x.1, paper: Paper(style: .blank, color: .white), background: PDFBackground(file: f.id, page: k))
                q.id = x.0
                return Sheet(page: q)
            }, at: i + 1) }
        case .record:
            if recording?.note != id { try await stopRecording(); recording = Going(note: id, id: RecordingID(), name: "Lecture \(count)", bits: 0, frames: 0) }
            var g = recording!
            if g.bits == 0 { try s.store.writeAbout(Recording(id: g.id, name: g.name, starts: [.init(date: Date(), at: 0)])) }
            for _ in 0..<(1 + r.below(4)) {
                g.bits += 1
                var bit = Data()
                for _ in 0..<(5 + r.below(20)) { bit += AACFrames.frame(data(60 + r.below(90), &r)); g.frames += 1 }
                try s.store.writeBit(bit, g.bits, of: g.id)
                // On disk at once, so it may not be lost by anything from here on.
                var new = now.notes[id]!
                new.sounds[g.id, default: Sound(name: g.name, sound: Data())].sound += bit
                now.notes[id] = new
                if unsure[id] != nil { unsure[id] = unsure[id]!.map { $0.map { var o = $0; o.sounds = new.sounds; return o } } }
            }
            recording = g
            if r.below(3) == 0 { guard await s.takeIn(g.id, isOver: false) else { throw Lost("sound could not be put into the note") }; confirm(s) }
        case .stopRecording: try await stopRecording()
        case .transcript:
            guard recording?.note != id, let x = s.recordings.first(where: { now.notes[id]!.sounds[$0.id] != nil }) else { return }
            let t = Transcript(lines: (0..<3).map { .init(at: Double($0) / 3, end: Double($0) + 0.1, text: Self.words[r.below(Self.words.count)]) }, language: "en")
            guard await s.setTranscript(t, of: x.id) else { throw Lost("a transcript could not be kept") }
            var new = now.notes[id]!
            new.sounds[x.id]!.transcript = t
            // The new file and the change of the list are two steps, and either may be the last one on disk.
            put(id, new)
            _ = await s.save()
            confirm(s)
        case .addPage:
            var q = Page(size: r.below(2) == 0 ? .a4 : .letter)
            q.paper.spacing = 7.1
            let new = q, at = r.below(3) == 0 ? 0 : i + 1
            s.change { $0.insert([new], at: at) }
            step { $0.pages.insert(Sheet(page: new), at: at) }
            await s.show(new.id)
        case .movePage:
            let to = r.below(n.pages.count)
            s.change { $0.move(p, to: to) }
            step { $0.pages.insert($0.pages.remove(at: i), at: to) }
        case .trashPage:
            guard n.pages.count > 1 else { return }
            s.change { $0.trash(p, date: Date()) }
            step { $0.trash.append($0.pages.remove(at: i)) }
        case .putPageBack:
            guard let q = s.editor.trashed.first else { return }
            s.change { $0.putBack(q) }
            guard let at = s.editor.order.firstIndex(of: q) else { throw Lost("a page put back is not there") }
            step { $0.pages.insert($0.trash.removeFirst(), at: at) }
        case .deletePage:
            guard let q = s.editor.trashed.last else { return }
            s.change { $0.deleteForever(q) }
            var new = n
            new.trash.removeLast()
            steps[id] = nil
            put(id, new)
        case .bookmark:
            let name = r.below(4) == 0 ? nil : "Mark \(count)"
            s.change { $0.setBookmark(p, name) }
            step { $0.pages[i].bookmark = name }
        case .rename, .cover:
            var new = n
            if k == .rename { new.title = "\(Self.words[r.below(Self.words.count)]) \(count)" } else { new.cover = Cover(color: RGBA(0.2, 0.1, 1.0 / 7), design: r.below(5)) }
            put(id, new)
            if k == .rename { await app.rename(id, new.title) } else { await app.setCover(id, new.cover) }
            confirm(s)
        case .turnPage: await s.show(s.editor.order[r.below(s.editor.order.count)])
        case .undo: undo(s)
        case .redo: redo(s)
        default: break
        }
    }
    private func undo(_ s: App.Session) {
        s.undo()
        guard let b = steps[s.id]?.back.popLast(), var n = now.notes[s.id] else { return }
        steps[s.id]!.again.append(Body(pages: n.pages, trash: n.trash))
        (n.pages, n.trash) = (b.pages, b.trash)
        put(s.id, n)
    }
    private func redo(_ s: App.Session) {
        s.redo()
        guard let b = steps[s.id]?.again.popLast(), var n = now.notes[s.id] else { return }
        steps[s.id]!.back.append(Body(pages: n.pages, trash: n.trash))
        (n.pages, n.trash) = (b.pages, b.trash)
        put(s.id, n)
    }
    private func stopRecording() async throws {
        guard let g = recording else { return }
        recording = nil
        guard let s = app.sessions[g.note] else { return }
        guard await s.takeIn(g.id, isOver: true) else { throw Lost("a recording could not be finished") }
        confirm(s)
    }
    private func close(_ id: DocumentID) async throws {
        guard let s = app.sessions[id] else { return }
        if recording?.note == id { try await stopRecording() }
        guard await app.close(id) else { throw Lost("a note does not close: \(app.notice ?? "")") }
        confirm(s)
        steps[id] = nil
    }

    private func library(_ k: Do, _ r: inout Dice) async throws {
        let live = now.notes.keys.filter { now.places[$0]?.isTrashed == false }.sorted { now.notes[$0]!.title < now.notes[$1]!.title }
        let gone = now.notes.keys.filter { now.places[$0]?.isTrashed == true }.sorted { now.notes[$0]!.title < now.notes[$1]!.title }
        let place = now.folders.isEmpty || r.below(4) == 0 ? nil : now.folders[r.below(now.folders.count)].id
        func one(_ l: [DocumentID]) -> DocumentID? { l.isEmpty ? nil : l[r.below(l.count)] }
        switch k {
        case .newNote:
            let title = "Note \(count)", size = [PageSize.letter, .a5, .a4.turned][r.below(3)], paper = Paper(style: .grid, color: .white, spacing: 6.3)
            guard let s = await app.create(title: title, paper: paper, size: size, folder: place) else { throw Lost("a note could not be made: \(app.notice ?? "")") }
            now.notes[s.id] = Note(title: title, cover: Cover(), pages: [Sheet(page: s.editor.page(s.current)!)], trash: [])
            first[s.id] = now.notes[s.id]
            shelve { $0.places[s.id] = Place(folder: place) }
            confirm(s)
        case .openNote:
            guard let id = one(live) else { return }
            guard let s = await app.open(id) else { throw Lost("“\(now.notes[id]!.title)” does not open: \(app.notice ?? "")") }
            if recording == nil { _ = await s.rescueRecordings(except: nil) }
        case .closeNote: if let id = app.current { try await close(id) }
        case .home: await app.goHome(); confirmAll()
        case .folder:
            let f = Folder(name: "Folder \(count)", color: RGBA(1.0 / 3, 0, 1), parent: place)
            app.changeLibrary { $0.add(f) }
            shelve { $0.folders.append(f) }
        case .moveNote: if let id = one(live) { app.changeLibrary { $0.move(id, to: place) }; shelve { $0.places[id]!.folder = place } }
        case .star: if let id = one(live) { let on = !now.places[id]!.isStarred; app.changeLibrary { $0.setFavorite(id, on) }; shelve { $0.places[id]!.isStarred = on } }
        case .trashNote:
            guard live.count > 1, let id = one(live) else { return }
            try await close(id)
            await app.trash(id)
            shelve { $0.places[id]!.isTrashed = true }
        case .putNoteBack:
            guard let id = one(gone) else { return }
            app.changeLibrary { $0.putBack(id) }
            deleted.remove(id)
            shelve { w in w.places[id]!.isTrashed = false; if let f = w.places[id]!.folder, !w.folders.contains(where: { $0.id == f }) { w.places[id]!.folder = nil } }
        case .deleteNote:
            guard let id = one(gone) else { return }
            await app.deleteForever(id)
            deleted.insert(id)
            now.notes[id] = nil
            unsure[id] = nil
            revisions[id] = nil
            shelve { $0.places[id] = nil }
        case .removeFolder:
            guard !now.folders.isEmpty, r.below(3) == 0 else { return }
            let f = now.folders[r.below(now.folders.count)].id
            var all: Set<FolderID> = [f]
            while let more = now.folders.first(where: { $0.parent.map(all.contains) == true && !all.contains($0.id) }) { all.insert(more.id) }
            app.changeLibrary { $0.removeFolder(f, date: Date()) }
            shelve { w in
                w.folders.removeAll { all.contains($0.id) }
                for (id, p) in w.places where p.folder.map(all.contains) == true { w.places[id]!.isTrashed = true }
            }
        default: break
        }
    }

    // MARK: Trips

    /// False if there was nothing to do.
    private func trip(_ k: Do, _ r: inout Dice) async throws -> Bool {
        switch k {
        case .undoAll:
            guard let s = session, let n = now.notes[s.id], let t = steps[s.id], !t.back.isEmpty else { return false }
            await s.show(s.current)
            let count = t.back.count
            for _ in 0..<count { undo(s) }
            await s.show(s.current)
            if s.editor.canUndo { throw Lost("there is still something to undo") }
            try fail(now.notes[s.id]!.difference(onScreen(s)))
            for _ in 0..<count { redo(s) }
            await s.show(s.current)
            try fail(n.difference(onScreen(s)))
        case .pause:
            // Nobody presses Save. A second after the last stroke, everything must be there by itself.
            guard app.sessions.values.contains(where: \.editor.hasUnsaved) else { return false }
            try await Task.sleep(for: .seconds(1.3))
            for s in app.sessions.values where s.editor.hasUnsaved || s.saveState != .saved { throw Lost("“\(s.editor.title)” has not saved itself") }
            try await die()
        case .quit:
            try await leave()
            plug.pull()
            try await compare(plug.drive)
            if !isInFolder, r.below(2) == 0 { image = (try copied(own), now, revisions) }
            try await start(plug.drive)
        case .forceQuit: try await die()
        case .powerCut:
            // In the middle of whatever saving does.
            plug.cut(after: r.below(25))
            for s in app.sessions.values { _ = await s.save(); if !plug.isOut { confirm(s) } }
            if r.below(2) == 0, let id = app.current { _ = await app.close(id) } else { await app.saveAll() }
            if !plug.isOut { confirmShelves() }
            try await die()
        case .backUp:
            try await stopRecording()
            await app.backUp(to: Plug(cloud))
            guard app.backupState == .idle else { throw Lost("the backup did not work: \(app.backupState)") }
            confirmAll()
            confirmShelves()
            guard let made = await app.readBackups(in: Plug(cloud)).last else { throw Lost("the backup is not there") }
            let bad = try BackupEngine(library: plug, backup: cloud).check(made)
            if !bad.isEmpty { throw Lost("the backup is not whole: \(bad[0])") }
            backups.append((made, now, revisions))
            try await fresh(backups.last!)
        case .cutBackup:
            guard !backups.isEmpty else { return false }
            try await stopRecording()
            let c = Plug(cloud)
            c.cut(after: r.below(12))
            await app.backUp(to: c)
            confirmAll()
            confirmShelves()
            let kept = await app.readBackups(in: Plug(cloud)), old = backups.last!
            // It was either finished, and then holds everything, or the one before is untouched. Of each day, only the newest stays.
            if let new = kept.last, new != old.snapshot { backups.append((new, now, revisions)); try await fresh(backups.last!) } else { try await fresh(old) }
        case .restore, .cutRestore:
            // Something is deleted by mistake, then brought back.
            guard let b = await usable(&r) else { return false }
            let lost = b.world.notes.keys.filter { now.notes[$0] != nil }.sorted { $0.description < $1.description }.prefix(1 + r.below(3))
            for id in lost {
                try await close(id)
                await app.trash(id)
                await app.deleteForever(id)
                now.notes[id] = nil
                unsure[id] = nil
                revisions[id] = nil
                shelve { $0.places[id] = nil }
            }
            if base != nil { broughtBack.formUnion(lost) }
            try await leave()
            if k == .cutRestore {
                plug.cut(after: r.below(40))
                await app.restore(b.snapshot, from: Plug(cloud))
                let d = plug.drive
                plug.pull()
                // Each note is back whole, or not there yet.
                let seen = try await see(d)
                for (id, n) in seen.notes where now.notes[id] == nil {
                    guard let was = b.world.notes[id] else { throw Lost("a cut-off restore left a note nobody made") }
                    try fail(was.difference(n).map { "after a cut-off restore, in “\(was.title)”, \($0)" })
                }
                for (id, n) in now.notes { try fail(seen.notes[id].map(n.difference) ?? "“\(n.title)” went during a cut-off restore") }
                // Folders may have come already.
                for id in seen.notes.keys where now.notes[id] == nil { now.notes[id] = b.world.notes[id]; now.places[id] = seen.places[id]; revisions[id] = b.revisions[id] }
                now.folders = seen.folders
                confirmShelves()
                try await start(d)
            }
            await app.restore(b.snapshot, from: Plug(cloud))
            await app.saveAll()
            let seen = try await see(plug.drive)
            for (id, n) in b.world.notes where now.notes[id] == nil { now.notes[id] = n; now.places[id] = place(b.world.places[id]!, in: seen); revisions[id] = b.revisions[id] }
            // A note in the trash whose folder was removed: if the folder comes back, it may be in it again, or in none.
            for (id, p) in now.places where p.isTrashed && p.folder != nil && !now.folders.contains(where: { $0.id == p.folder }) && b.world.folders.contains(where: { $0.id == p.folder }) && seen.places[id]?.folder == nil { now.places[id]!.folder = nil }
            // Folders of the backup come back with it, and the ones here stay as they are.
            for f in b.world.folders where !now.folders.contains(where: { $0.id == f.id }) { now.folders.append(f) }
            // A note found after a cut has lost its folder, which is not a loss of writing.
            if k == .cutRestore { for id in now.places.keys where seen.places[id]?.folder == nil { now.places[id] = seen.places[id] } }
            fixParents(seen)
            confirmShelves()
            try fail(now.difference(seen))
        case .newIPad:
            guard let b = await usable(&r) else { return false }
            let d = try await fresh(b)
            // Half the time, life goes on there.
            guard r.below(2) == 0 else { return true }
            try await leave()
            plug.pull()
            ipads += 1
            writer = "iPad \(ipads)"
            (own, isInFolder, base, folder) = (d, false, nil, nil)
            (now, revisions, unsure) = (b.world, b.revisions, [:])
            // The first one keeps its own backups, but they are not this one's any more.
            confirmShelves()
            try await start(d)
        case .olderVersion:
            guard let s = session else { return false }
            let id = s.id
            if recording?.note == id { try await stopRecording() }
            let list = await app.versions(of: id)
            confirm(s)
            for v in list where revisions[id]?[v.id] != nil {
                let old = revisions[id]![v.id]!
                guard let c = await app.openCopy(of: id, version: v.id) else { throw Lost("an earlier version does not open: \(app.notice ?? "")") }
                var want = old, got = try await read(c)
                // The other version of a note got its new name without a new number, so its first version may still have the old one.
                let name = old.title.hasSuffix(" (other version)") ? String(old.title.dropLast(16)) : old.title
                guard got.title.hasPrefix(name + " (") else { throw Lost("the copy of an earlier version has the title “\(got.title)”") }
                want.title = got.title
                want.trash = []
                // Sound that was still being recorded then is not part of the version.
                want.sounds = want.sounds.filter { got.sounds[$0.key] != nil }
                for (k, x) in want.sounds where x.sound.starts(with: got.sounds[k]!.sound) { want.sounds[k] = got.sounds[k] }
                try fail(want.difference(got).map { "in an earlier version of “\(old.title)”, \($0)" })
                got = want
                now.notes[c.id] = got
                first[c.id] = got
                let folder = now.places[id]!.folder
                shelve { $0.places[c.id] = Place(folder: folder) }
                confirm(c)
                return true
            }
            return false
        case .intoFolder, .cutIntoFolder:
            guard !isInFolder else { return false }
            try await leave()
            guard await app.stop() else { throw Lost("the app cannot stop to move the notes") }
            confirmShelves()
            if folder == nil {
                folder = newDrive()
                mark = UUID()
                try FolderMark(id: mark).write(to: folder!)
            }
            let from = base ?? LibraryMerge.Base(folder: mark), to = Plug(folder!)
            if k == .cutIntoFolder {
                to.cut(after: r.below(120))
                _ = try? LibraryMerge(from: own, to: to).run(base: from)
                // The app goes on with its own notes, and tries again.
                try await compare(own)
            }
            let out = try LibraryMerge(from: own, to: Plug(folder!)).run(base: from)
            base = out.base
            plug.pull()
            isInFolder = true
            try await adopt(folder!, twice: out.keptBoth)
        case .outOfFolder:
            guard isInFolder else { return false }
            try await leave()
            guard await app.stop() else { throw Lost("the app cannot stop to move the notes") }
            confirmShelves()
            let out = try LibraryMerge(from: folder!, to: own).run(base: base ?? .init(folder: mark))
            base = out.base
            plug.pull()
            isInFolder = false
            try await adopt(own, twice: out.keptBoth)
        case .reinstall:
            // The app is deleted, its own storage with it. Then it is installed again, and the same folder is chosen.
            guard isInFolder else { return false }
            try await leave()
            plug.pull()
            own = newDrive()
            base = nil
            guard case .ours(let m) = try FolderContents.look(folder!), m?.id == mark else { throw Lost("the notes folder is not known after installing again") }
            base = try LibraryMerge(from: own, to: Plug(folder!)).run(base: .init(folder: mark)).base
            try await adopt(folder!)
        case .olderIPad:
            // Set up again from a backup of the iPad itself. The app's own backups then know newer things than the app.
            guard let i = image else { return false }
            try await leave()
            plug.pull()
            (own, isInFolder, base, folder) = (try copied(i.drive), false, nil, nil)
            (now, revisions, unsure) = (i.world, i.revisions, [:])
            confirmShelves()
            try await compare(own)
            try await start(own)
        case .damagedFile:
            // The list of one note is damaged. An earlier state must open, whole, and writing must go on from there.
            try await leave()
            guard let id = now.notes.keys.sorted(by: { $0.description < $1.description }).first(where: { now.places[$0]?.isTrashed == false && states[$0] != nil && now.notes[$0]!.sounds.isEmpty }) else { return false }
            plug.pull()
            let list = "Documents/\(id)/manifest.json", title = now.notes[id]!.title
            var d = try plug.drive.read(list)
            d[d.count / 2] ^= 1
            try plug.drive.write(d, to: list)
            try await start(plug.drive)
            guard let s = await app.open(id) else { throw Lost("“\(title)” does not open after its list was damaged") }
            if s.source == .current { throw Lost("the damage in “\(title)” was not noticed") }
            // From before the first change, there is only the page as it was made.
            for p in s.editor.order { await s.show(p); if s.states[p] != .ready { throw Lost("after its list was damaged, a page of “\(title)” does not open") } }
            // Saving it makes it whole again.
            await app.rename(id, title + " again")
            let seen = try await see(plug.drive)
            guard var found = seen.notes[id] else { throw Lost("“\(title)” is gone after its list was damaged") }
            found.title = title
            let known = states[id]! + [first[id]].compactMap { $0 }
            // With every list lost, the pages are put together again. Their order may differ, and pages in the trash come back, but no page may be missing.
            // A save that was cut off may have left a page of its own, which then counts as the newest. So each page and its ink must be there, each in a state it really was in: the ink may be the half that was cut off.
            let old = now.notes[id]!, past = known.flatMap { $0.pages + $0.trash }, isRebuilt = s.source == .rebuilt && (old.pages + old.trash).allSatisfy { o in
                found.pages.contains { f in f.page.id == o.page.id && (past + [o]).contains { $0.page == f.page } && (past + [o]).contains { $0.ink == f.ink } }
            } && old.files.allSatisfy { found.files[$0.key] == $0.value }
            guard isRebuilt || known.contains(where: { var k = $0; k.title = title; return k == found }) else { throw Lost("after its list was damaged, “\(title)” is in a state it never was in") }
            found.title = title + " again"
            steps[id] = nil
            put(id, found)
            now.places[id] = seen.places[id]
            await app.saveAll()
            confirmAll()
            confirmShelves()
            try await compare(plug.drive)
        default: return false
        }
        return true
    }
    private func place(_ p: Place, in seen: World) -> Place {
        var p = p
        if let f = p.folder, !seen.folders.contains(where: { $0.id == f }) { p.folder = nil }
        return p
    }
    /// A folder whose parent is not there comes back on the top level.
    private func fixParents(_ seen: World) {
        for i in now.folders.indices { if let p = now.folders[i].parent, !now.folders.contains(where: { $0.id == p }) { now.folders[i].parent = nil } }
    }
    /// One of the backups that are still kept.
    private func usable(_ r: inout Dice) async -> (snapshot: Snapshot, world: World, revisions: [DocumentID: [Int: Note]])? {
        let kept = Set(await app.readBackups(in: Plug(cloud)))
        backups.removeAll { !kept.contains($0.snapshot) }
        return backups.isEmpty ? nil : backups[r.below(backups.count)]
    }
    /// Puts a backup on an iPad that has nothing yet. Everything in it must be there.
    @discardableResult private func fresh(_ b: (snapshot: Snapshot, world: World, revisions: [DocumentID: [Int: Note]])) async throws -> any Disk {
        let d = newDrive(), p = Plug(d), was = isInFolder
        defer { p.pull(); isInFolder = was }
        let new = await launch(p, writer: "iPad new")
        guard await new.readBackups(in: Plug(cloud)).contains(b.snapshot) else { throw Lost("the newest backup is gone") }
        await new.restore(b.snapshot, from: Plug(cloud))
        await new.saveAll()
        isInFolder = false
        try fail(b.world.difference(try await see(d)).map { "on a new iPad, \($0)" })
        return d
    }
    /// After a move. Notes deleted for good on one side may still be in the trash on the other.
    private func adopt(_ d: any Disk, twice: Int = 0) async throws {
        let seen = try await see(d)
        if twice > 0 {
            // Right only if a note was brought back from an older backup, while the other side still had a newer one. Then both must be there.
            guard twice <= broughtBack.count else { throw Lost("moving the notes made \(twice) of them twice") }
            for (id, var n) in seen.notes where now.notes[id] == nil && n.title.hasSuffix(" (other version)") { n.title.removeLast(16); otherVersions[id] = otherVersions[id] ?? n }
            for (id, n) in now.notes {
                let same = seen.notes.keys.contains { otherVersions[$0].map { n.difference($0) == nil } == true } || seen.notes.contains { k, m in var m = m; if k != id, m.title.hasSuffix(" (other version)") { m.title.removeLast(16) } else if k != id { return false }; return n.difference(m) == nil }
                guard same else { throw Lost("“\(n.title)” was on both sides, and one of them is gone") }
            }
            // The other version keeps its own past, under a new name.
            let past = states.values.flatMap { $0 } + first.values
            for (id, n) in seen.notes where now.notes[id] == nil { states[id] = past + [n] }
            // Which side a note's numbers of versions belong to is not known from here on.
            revisions = [:]
            now = seen
        } else { broughtBack = [] }      // two different ones stay different, and may be kept twice again
        for id in deleted where seen.notes[id] == nil && now.notes[id] != nil { now.notes[id] = nil; now.places[id] = nil }
        for (id, n) in seen.notes where now.notes[id] == nil && seen.places[id]?.isTrashed == true { now.notes[id] = n; now.places[id] = seen.places[id] }
        for (id, p) in now.places { now.places[id] = place(p, in: now) }
        try fail(now.difference(seen))
        confirmShelves()
        try await start(d)
    }
    /// The end of a session: leave, and look at everything once more.
    func finish() async throws {
        try await leave()
        plug.pull()
        try await compare(plug.drive)
        if let b = backups.last, try BackupEngine(library: own, backup: cloud).list().contains(b.snapshot) { try await fresh(b) }
    }
}
