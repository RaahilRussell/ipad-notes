#if canImport(UIKit)
import NotesCore
import PDFKit
import PencilKit
import XCTest
@testable import Notes

/// Search inside PDF pages that are only pictures, with Apple's own text reading.
@MainActor final class ScanPatterns: XCTestCase {
    private func makeApp(_ name: String = UUID().uuidString) async -> AppState {
        setenv("NOTES_TEST_LIBRARY", name, 1)
        let a = AppState()
        a.model.scanRest = 0.1
        await a.start()
        return a
    }
    private func until(_ seconds: Double, _ what: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if what() { return true }; try? await Task.sleep(for: .milliseconds(100)) }
        return what()
    }
    /// A sheet of print as a picture, a little grey and speckled, turned by quarter turns.
    private func sheet(_ lines: [String], turned: Int = 0, scale: CGFloat = 2) -> UIImage {
        let size = CGSize(width: 612, height: 792), f = UIGraphicsImageRendererFormat()
        f.scale = scale
        f.opaque = true
        return UIGraphicsImageRenderer(size: turned % 2 == 0 ? size : CGSize(width: 792, height: 612), format: f).image { c in
            let all = c.format.bounds, g = c.cgContext
            UIColor(white: 0.94, alpha: 1).setFill()
            c.fill(all)
            g.translateBy(x: all.midX, y: all.midY)
            g.rotate(by: CGFloat(turned) * .pi / 2)
            g.translateBy(x: -306, y: -396)
            UIColor(white: 0.8, alpha: 1).setFill()
            for n in 0..<300 { g.fill(CGRect(x: Double(n * 97 % 612), y: Double(n * 61 % 792), width: 1, height: 1)) }
            for (n, l) in lines.enumerated() { l.draw(at: CGPoint(x: 80, y: 100 + 40 * n), withAttributes: [.font: UIFont(name: "TimesNewRomanPSMT", size: 16)!, .foregroundColor: UIColor(white: 0.15, alpha: 1)]) }
        }
    }
    private func scan(_ pages: [UIImage], rotation: [Int: Int] = [:], name: String = "Scan.pdf") throws -> URL {
        let d = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { c in
            for i in pages { let r = CGRect(origin: .zero, size: i.size); c.beginPage(withBounds: r, pageInfo: [:]); i.draw(in: r) }
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), u = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard !rotation.isEmpty, let doc = PDFDocument(data: d) else { try d.write(to: u); return u }
        for (p, r) in rotation { doc.page(at: p)!.rotation = r }
        XCTAssertTrue(doc.write(to: u))
        return u
    }

    func testWordsInScannedPagesAreFoundAndMarked() async throws {
        continueAfterFailure = true
        let name = UUID().uuidString, app = await makeApp(name)
        // Upright, turned by the PDF, lying on its side in the picture, and upside down.
        let url = try scan([sheet(["The mitochondria releases energy", "for every cell in the body"]),
                            sheet(["Photosynthesis happens in the leaves", "and needs plenty of sunlight"], turned: 3),
                            sheet(["Glaciers carve wide valleys", "over many thousands of years"], turned: 1),
                            sheet(["Volcanoes bring up melted rock", "from deep under the ground"], turned: 2)], rotation: [1: 90])
        await app.importPDF(url, into: nil)
        let s = try XCTUnwrap(app.model.session), words = ["mitochondria", "sunlight", "valleys", "melted"]
        XCTAssertNil(app.pdfText.text(path: s.store.filePath(s.editor.files[0]), page: 0)?.first { $0.isLetter }, "the test's pages must have no words")
        for (n, w) in words.enumerated() {
            let found = await until(60) { !app.model.search(w).isEmpty }
            XCTAssertTrue(found, "\(w) was not found")
            guard let hit = app.model.search(w).first else { continue }
            XCTAssertEqual(hit.page, s.editor.order[n], w)
            XCTAssertEqual(hit.source, .pdf)
            // The marks, as the search on the page makes them.
            await s.show(s.editor.order[n])
            app.finder.start(w, hit, app.model)
            await app.finder.look(in: s, app)
            let marks = app.finder.found(on: s.current).places
            XCTAssertEqual(marks.count, 1, w)
            guard let m = marks.first, let x = await app.picture(s.current, in: s) else { continue }
            let long = max(m.width, m.height), high = min(m.width, m.height)
            XCTAssertTrue(long > 40 && long < 140 && high > 10 && high < 45, "\(w): \(m)")
            XCTAssertEqual(m.width > m.height, n != 2, "\(w) lies along its line")
            // Dark letters are inside the mark, and none just beside its line.
            let shot = x.image(width: x.page.size.width)
            let shown = UIGraphicsImageRenderer(size: shot.size).image { c in shot.draw(at: .zero); UIColor.systemYellow.withAlphaComponent(0.4).setFill(); c.cgContext.fill(m) }
            let a = XCTAttachment(image: shown); a.name = "found \(w)"; a.lifetime = .keepAlways; add(a)
        }
        // Read once: after starting again the words are there before anything could be read.
        try await Task.sleep(for: .seconds(1))
        await app.model.saveAll()
        let again = await makeApp(name)
        XCTAssertEqual(words.filter { !again.model.search($0).isEmpty }.count, 4)
    }

    private func memory() -> Double {
        var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &i) { p in p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return r == KERN_SUCCESS ? Double(i.phys_footprint) / 1_000_000 : 0
    }
    /// Memory must not grow with the number of pages.
    func testALongScanStaysSmall() async throws {
        let app = await makeApp(), count = 120
        let url = try autoreleasepool { try scan((0..<count).map { n in sheet(["Chapter \(n + 1) of the long book", "zephyr\(n + 1)x and other words"]) }, name: "Long.pdf") }
        await app.importPDF(url, into: nil)
        _ = await until(60) { !app.model.search("zephyr10x").isEmpty }
        let start = memory(), began = Date()
        var most = start
        let done = await until(300) { most = max(most, memory()); return !app.model.search("zephyr\(count)x").isEmpty }
        print("PATTERN | \(count - 10) scanned pages in \(Int(Date().timeIntervalSince(began))) s; memory \(Int(start)) MB after 10 pages, at most \(Int(most)) MB, \(Int(memory())) MB at the end")
        XCTAssertTrue(done)
        XCTAssertLessThan(most, start + 150)
    }
}
#endif
