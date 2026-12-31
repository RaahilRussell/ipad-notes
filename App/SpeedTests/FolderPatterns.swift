#if canImport(UIKit)
import NotesCore
import PDFKit
import PencilKit
import SwiftUI
import XCTest
@testable import Notes

/// Notes kept in a folder in Files, with real files, real ink and real PDFs. The folders here are ordinary ones in the app's temporary storage:
/// only the system's own folder picker can give access to others.
@MainActor final class FolderPatterns: XCTestCase {
    private var made: [URL] = []
    override func tearDown() async throws { made.forEach { try? FileManager.default.removeItem(at: $0) }; made = [] }

    private func makeApp(_ name: String) async -> AppState {
        setenv("NOTES_TEST_LIBRARY", name, 1)
        let a = AppState()
        await a.start()
        return a
    }
    private func folder(_ name: String = "Notes") throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        made.append(u.deletingLastPathComponent())
        return u
    }
    private func ink(_ y: CGFloat) -> PKDrawing {
        let points = (0...20).map { PKStrokePoint(location: CGPoint(x: 100 + CGFloat($0) * 20, y: y), timeOffset: Double($0) / 20, size: CGSize(width: 8, height: 8), opacity: 1, force: 1, azimuth: 0, altitude: 1) }
        return PKDrawing(strokes: [PKStroke(ink: PKInk(.monoline, color: .red), path: PKStrokePath(controlPoints: points, creationDate: Date()))])
    }
    private func height(_ d: PKDrawing?) -> CGFloat { d?.bounds.midY.rounded() ?? -1 }
    /// Makes a note with one line of ink in it, and leaves it.
    @discardableResult private func note(_ app: AppState, _ title: String, _ y: CGFloat, folder: FolderID? = nil) async throws -> DocumentID {
        let made = await app.model.create(title: title, folder: folder)
        let s = try XCTUnwrap(made)
        s.setDrawing(ink(y), on: s.current)
        let ok = await app.model.close(s.id)
        XCTAssertTrue(ok)
        return s.id
    }
    private func shown(_ app: AppState, _ id: DocumentID) async -> CGFloat {
        guard let s = await app.model.open(id) else { return -2 }
        return height(s.drawing(s.current))
    }
    private func exists(_ u: URL, _ path: String) -> Bool { FileManager.default.fileExists(atPath: u.appendingPathComponent(path).path) }
    private func pdfs(_ u: URL) -> [String] {
        let all = FileManager.default.enumerator(atPath: u.appendingPathComponent("PDFs").path)?.allObjects as? [String] ?? []
        return all.filter { $0.hasSuffix(".pdf") }.sorted()
    }
    private func titles(_ app: AppState) -> [String] { app.model.library.documents(on: .all).map(\.title).sorted() }

    func testMovingOpeningAgainAndGoingBack() async throws {
        let name = UUID().uuidString, app = await makeApp(name), u = try folder()
        let school = Folder(name: "School", color: RGBA(hex: 1))
        app.model.changeLibrary { $0.add(school) }
        let bio = try await note(app, "Biology", 200, folder: school.id), odd = try await note(app, "a/b: \"c\"?", 300)
        await app.keepNotes(in: u)
        XCTAssertNil(app.place.problem); XCTAssertNil(app.place.progress)
        XCTAssertEqual(app.place.root.standardizedFileURL, u.standardizedFileURL)
        XCTAssertTrue(app.model.notice?.contains("now in “Notes”") == true, app.model.notice ?? "")
        for f in ["library.json", "Format.md", "notes-folder.json", "Documents/\(bio)/manifest.json"] { XCTAssertTrue(exists(u, f), f) }
        XCTAssertTrue(exists(app.place.home, "Documents/\(bio)/manifest.json"), "the originals stay")

        // A PDF for each, in folders like the app's.
        await app.folderPDFs.run(leaving: true)
        XCTAssertEqual(pdfs(u), ["School/Biology.pdf", "a b c.pdf"])
        let pdf = try XCTUnwrap(PDFDocument(url: u.appendingPathComponent("PDFs/School/Biology.pdf")))
        let small = try XCTUnwrap(PDFRender.image(try XCTUnwrap(pdf.page(at: 0)), pixels: CGSize(width: 612, height: 792)))
        let px = try XCTUnwrap(small.dataProvider?.data as Data?), row = Int(200 * 0.75) * small.bytesPerRow + 200 * small.bitsPerPixel / 8
        XCTAssertTrue(px[row..<row + 3].max()! > 180 && px[row..<row + 3].min()! < 100, "the ink is in the PDF")

        // Renamed, changed and thrown away.
        await app.model.rename(bio, "Biology 2")
        await app.model.trash(odd)
        await app.folderPDFs.run(leaving: true)
        XCTAssertEqual(pdfs(u), ["School/Biology 2.pdf"])

        // The app is opened again.
        let again = await makeApp(name)
        XCTAssertTrue(again.place.isShared && again.model.isReady)
        XCTAssertEqual(titles(again), ["Biology 2"])
        var y = await shown(again, bio)
        XCTAssertEqual(y, 200, accuracy: 3)
        let s = try XCTUnwrap(again.model.session)
        s.setDrawing(ink(400), on: s.current)
        await again.keepNotesInApp()
        XCTAssertFalse(again.place.isShared)
        XCTAssertEqual(titles(again), ["Biology 2"])
        XCTAssertEqual(again.model.library.documents(on: .trash).count, 1)
        y = await shown(again, bio)
        XCTAssertEqual(y, 400, accuracy: 3)
        XCTAssertTrue(exists(u, "Documents/\(bio)/manifest.json"))
    }

    func testAfterDeletingTheAppTheFolderOpens() async throws {
        let u = try folder(), first = await makeApp(UUID().uuidString)
        let id = try await note(first, "Old", 200)
        await first.keepNotes(in: u)
        // Installed again: another library, with a note of its own.
        let new = await makeApp(UUID().uuidString)
        try await note(new, "New", 300)
        await new.keepNotes(in: u)
        XCTAssertEqual(titles(new), ["New", "Old"])
        let y = await shown(new, id)
        XCTAssertEqual(y, 200, accuracy: 3)
        XCTAssertTrue(new.model.notice?.contains("Opened the 1 note in") == true, new.model.notice ?? "")
    }

    func testFoldersWithOtherThingsInThem() async throws {
        let app = await makeApp(UUID().uuidString), u = try folder("Papers")
        try await note(app, "A", 200)
        try Data("tax".utf8).write(to: u.appendingPathComponent("taxes.txt"))
        await app.keepNotes(in: u)
        XCTAssertEqual(app.place.root.lastPathComponent, "Notes Library")
        XCTAssertEqual(try String(contentsOf: u.appendingPathComponent("taxes.txt"), encoding: .utf8), "tax")
        // Installed again, and the same folder picked: the library inside is found, even with another name.
        try FileManager.default.moveItem(at: u.appendingPathComponent("Notes Library"), to: u.appendingPathComponent("My Notes"))
        let new = await makeApp(UUID().uuidString)
        await new.keepNotes(in: u)
        XCTAssertEqual(new.place.root.lastPathComponent, "My Notes")
        XCTAssertEqual(titles(new), ["A"])

        let backup = try folder("Notes Backup"), other = await makeApp(UUID().uuidString)
        for f in ["objects", "snapshots"] { try FileManager.default.createDirectory(at: backup.appendingPathComponent(f), withIntermediateDirectories: true) }
        try await note(other, "B", 200)
        await other.keepNotes(in: backup)
        XCTAssertFalse(other.place.isShared)
        XCTAssertTrue(other.model.isReady && titles(other) == ["B"] && other.model.notice?.contains("backups") == true, other.model.notice ?? "")
    }

    func testAMissingFolderIsNeverAnEmptyLibrary() async throws {
        let name = UUID().uuidString, app = await makeApp(name), u = try folder()
        let id = try await note(app, "A", 200)
        await app.keepNotes(in: u)
        // Renamed in Files: the bookmark still finds it.
        let renamed = u.deletingLastPathComponent().appendingPathComponent("School Notes", isDirectory: true)
        try FileManager.default.moveItem(at: u, to: renamed)
        var again = await makeApp(name)
        XCTAssertNil(again.place.problem)
        XCTAssertEqual(titles(again), ["A"]); XCTAssertEqual(again.place.name, "School Notes")
        // Out of reach: copied elsewhere, and the original deleted.
        let copy = try folder("Copy"), inside = copy.appendingPathComponent("From Before", isDirectory: true)
        try FileManager.default.copyItem(at: renamed, to: inside)
        try FileManager.default.removeItem(at: renamed)
        again = await makeApp(name)
        XCTAssertNotNil(again.place.problem)
        XCTAssertFalse(again.model.isReady)
        XCTAssertFalse(exists(renamed, "") || exists(u, ""), "nothing is made in its place")
        // The wrong folder.
        let wrong = try folder("Wrong")
        await again.chooseAgain(wrong)
        XCTAssertNotNil(again.place.problem)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: wrong.path), [])
        // The right one, one level down.
        await again.chooseAgain(copy)
        XCTAssertNil(again.place.problem)
        XCTAssertEqual(titles(again), ["A"])
        let y = await shown(again, id)
        XCTAssertEqual(y, 200, accuracy: 3)
        // There, but emptied.
        try FileManager.default.removeItem(at: inside.appendingPathComponent("Documents"))
        again = await makeApp(name)
        XCTAssertTrue(again.place.problem?.contains("notes in it are not") == true, again.place.problem ?? "none")
        await again.openAppCopy()
        XCTAssertEqual(titles(again), ["A"])
        XCTAssertFalse(again.place.isShared)
    }

    func testTheFolderGoesAwayWhileWriting() async throws {
        let app = await makeApp(UUID().uuidString), u = try folder()
        let id = try await note(app, "A", 200)
        await app.keepNotes(in: u)
        await app.model.open(id)
        let s = try XCTUnwrap(app.model.session), away = u.deletingLastPathComponent().appendingPathComponent("Away")
        // Moved: found again by itself, with what was written meanwhile.
        try FileManager.default.moveItem(at: u, to: away)
        s.setDrawing(ink(300), on: s.current)
        var ok = await s.save()
        XCTAssertFalse(ok)
        XCTAssertFalse(exists(u, ""))
        await app.checkFolder()
        XCTAssertNil(app.place.problem)
        XCTAssertEqual(app.place.root.lastPathComponent, "Away")
        var y = await shown(app, id)
        XCTAssertEqual(y, 300, accuracy: 3)
        XCTAssertFalse(app.model.session?.editor.hasUnsaved ?? true)
        // Deleted: what was not saved comes along to the copy in the app.
        let t = try XCTUnwrap(app.model.session)
        try FileManager.default.removeItem(at: away)
        t.setDrawing(ink(500), on: t.current)
        ok = await t.save()
        XCTAssertFalse(ok)
        await app.checkFolder()
        XCTAssertNotNil(app.place.problem)
        await app.openAppCopy()
        XCTAssertEqual(titles(app), ["A", "A (not saved in the folder)"])
        let new = try XCTUnwrap(app.model.library.documents(on: .all).first { $0.title != "A" })
        y = await shown(app, new.id)
        XCTAssertEqual(y, 500, accuracy: 3)
        y = await shown(app, id)
        XCTAssertEqual(y, 200, accuracy: 3)
    }

    /// Another app follows Format.md.
    func testAnotherAppChangesANote() async throws {
        let app = await makeApp(UUID().uuidString), u = try folder()
        let id = try await note(app, "A", 200)
        await app.keepNotes(in: u)
        await app.model.open(id)
        let w = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        w.rootViewController = UIHostingController(rootView: RootView().environment(app))
        w.makeKeyAndVisible()
        func outside(_ y: CGFloat) throws {
            let store = DocumentStore(disk: FolderDisk(root: u), id: id), m = try store.open().manifest
            guard case .ready(var c) = store.load(m.pages[0]) else { return XCTFail("cannot be read") }
            c.ink = ink(y).dataRepresentation()
            _ = try store.save(m, changed: [c.page.id: c], inkChanged: [c.page.id], now: Date())
        }
        try outside(400)
        await app.cameBack()
        let s = try XCTUnwrap(app.model.session)
        XCTAssertEqual(height(s.drawing(s.current)), 400, accuracy: 3)
        // Both at once.
        try outside(600)
        s.setDrawing(ink(700), on: s.current)
        let ok = await s.save()
        XCTAssertTrue(ok)
        XCTAssertEqual(titles(app), ["A", "A (changed outside)"])
        let other = try XCTUnwrap(app.model.library.documents(on: .all).first { $0.id != id })
        var y = await shown(app, other.id)
        XCTAssertEqual(y, 600, accuracy: 3)
        y = await shown(app, id)
        XCTAssertEqual(y, 700, accuracy: 3)
        // A half-written file does not take away what is on screen.
        let list = u.appendingPathComponent("Documents/\(id)/manifest.json")
        try (try Data(contentsOf: list)).prefix(80).write(to: list)
        await app.cameBack()
        XCTAssertEqual(height(app.model.session.flatMap { $0.drawing($0.current) }), 700, accuracy: 3)
        w.isHidden = true
    }

    /// Saving a page in the folder, next to saving the same in the app.
    /// The first start after installing. Once it said that the notes folder was lost.
    func testANewInstallIsNotALostFolder() throws {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("New \(UUID().uuidString)/Application Support", isDirectory: true)
        for test in [nil, "x"] as [String?] {
            let p = NotesPlace(support: u.appendingPathComponent(test ?? "real"), test: test)
            XCTAssertFalse(p.isShared); XCTAssertNil(p.problem)
        }
    }
    /// Going to the Home Screen asks for this twice in a row. Once that never came back, and iPadOS closed the app.
    func testLeavingTheAppManyTimesAtOnce() async throws {
        setenv("NOTES_TEST_LIBRARY", UUID().uuidString, 1)
        let app = AppState()
        await app.start()
        for _ in 0..<50 {
            var left = 0
            for n in 0..<6 { Task { await app.folderPDFs.run(leaving: n % 3 != 2); left += 1 } }
            for _ in 0..<400 where left < 6 { try await Task.sleep(for: .milliseconds(5)) }
            XCTAssertEqual(left, 6)
        }
    }
    func testSavingStaysFast() async throws {
        var times: [String: [Double]] = [:]
        for place in ["app", "folder"] {
            let app = await makeApp(UUID().uuidString), u = try folder()
            if place == "folder" { await app.keepNotes(in: u) }
            let made = await app.model.create(title: "Fast"), s = try XCTUnwrap(made)
            var d = PKDrawing()
            for i in 0..<300 { d.append(ink(CGFloat(i * 3))) }
            for _ in 0..<20 {
                d.append(ink(5))
                s.setDrawing(d, on: s.current)
                let from = Date()
                let ok = await s.save()
                XCTAssertTrue(ok)
                times[place, default: []].append(Date().timeIntervalSince(from) * 1000)
            }
        }
        let a = times["app"]!.sorted()[10], f = times["folder"]!.sorted()[10]
        print("SPEED saving 300 strokes: app \(a) ms, folder \(f) ms, slowest \(times["folder"]!.max()!) ms")
        XCTAssertLessThan(f, 400)
    }

    /// The new screens. TEST_RUNNER_FOLDER_SCREENS names a folder on the Mac for pictures of them.
    func testScreens() async throws {
        setenv("NOTES_TEST_OFFER", "1", 1)
        defer { unsetenv("NOTES_TEST_OFFER") }
        let app = await makeApp(UUID().uuidString), u = try folder()
        try await note(app, "A", 200)
        let w = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        func picture(_ name: String, _ v: some View) async {
            w.rootViewController = UIHostingController(rootView: v.environment(app).tint(Theme.accent))
            w.makeKeyAndVisible()
            try? await Task.sleep(for: .seconds(0.7))
            let i = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
            guard let path = ProcessInfo.processInfo.environment["FOLDER_SCREENS"] else { return }
            let to = URL(fileURLWithPath: path)
            try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
            try? i.jpegData(compressionQuality: 0.7)?.write(to: to.appendingPathComponent(name + ".jpg"))
        }
        XCTAssertTrue(app.place.isOffering)
        await picture("offer", RootView())
        await picture("settings", SettingsScreen())
        app.place.closeOffer()
        XCTAssertFalse(app.place.isOffering)
        await app.keepNotes(in: u)
        await picture("settings-folder", SettingsScreen())
        await picture("moving", MovingNotes(done: 12, of: 40))
        try FileManager.default.removeItem(at: u)
        await app.checkFolder()
        await picture("missing", RootView())
        w.isHidden = true
    }
}
#endif
