import NotesCore
import PDFKit
import PencilKit
import SwiftUI
import XCTest
@testable import Notes

/// Times what a person would feel, in the real screens: the longest time the app is too busy to answer.
/// At 120 Hz a frame is 8.3 ms. Run with the Speed scheme, which builds for release.
@MainActor final class SpeedTests: XCTestCase {
    /// The longest stretch of work on the main thread, in milliseconds.
    final class Stall {
        private var observer: CFRunLoopObserver?, began = CACurrentMediaTime()
        private(set) var worst = 0.0, busy = 0.0
        init() {
            observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity([.afterWaiting, .beforeWaiting]).rawValue, true, .max) { [weak self] _, a in
                guard let self else { return }
                let now = CACurrentMediaTime()
                if a == .afterWaiting { self.began = now } else { let t = (now - self.began) * 1000; self.worst = max(self.worst, t); self.busy += t }
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }
        func reset() { worst = 0; busy = 0; began = CACurrentMediaTime() }
        deinit { if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) } }
    }
    private func ms(_ body: () throws -> Void) rethrows -> Double {
        let t = CACurrentMediaTime()
        try body()
        return (CACurrentMediaTime() - t) * 1000
    }
    private func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    private func report(_ name: String, _ value: Double, _ unit: String = "ms") { print("SPEED | \(name) | \(String(format: "%.1f", value)) \(unit)") }

    /// Lines of handwriting-like strokes.
    static func strokes(_ n: Int, points: Int = 30) -> [PKStroke] {
        (0..<n).map { i in
            let x = 40 + Double(i % 40) * 18, y = 100 + Double(i / 40 % 45) * 20
            let path = PKStrokePath(controlPoints: (0..<points).map { k in
                let t = Double(k) / Double(points)
                return PKStrokePoint(location: CGPoint(x: x + t * 14 + sin(t * 9) * 3, y: y + cos(t * 11 + Double(i)) * 7), timeOffset: t / 3, size: CGSize(width: 2.6, height: 2.6), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }, creationDate: Date(timeIntervalSince1970: Double(i)))
            return PKStroke(ink: PKInk(.pen, color: .black), path: path)
        }
    }
    private func makeApp(_ name: String = UUID().uuidString) -> AppState {
        setenv("NOTES_TEST_LIBRARY", name, 1)
        return AppState()
    }
    private func show(_ app: AppState) -> UIWindow {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        let w = UIWindow(windowScene: scene)
        w.rootViewController = UIHostingController(rootView: RootView().environment(app))
        w.makeKeyAndVisible()
        return w
    }
    private static func pdf(pages: Int) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("long.pdf")
        try! UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).writePDF(to: url) { c in
            for p in 0..<pages {
                c.beginPage()
                for l in 0..<55 { ("Page \(p) line \(l) " + String(repeating: "lorem ipsum dolor ", count: 5)).draw(at: CGPoint(x: 30, y: 20 + l * 13), withAttributes: [.font: UIFont.systemFont(ofSize: 9)]) }
            }
        }
        return url
    }

    func testWritingOnAFullPage() async throws {
        let app = makeApp()
        await app.start()
        let w = show(app)
        defer { w.isHidden = true }
        let made = await app.model.create(title: "Full")
        let s = try XCTUnwrap(made), page = s.current
        await pause(0.8)
        for count in [200, 2000, 5000] {
            let all = Self.strokes(count + 12)
            s.setDrawing(PKDrawing(strokes: Array(all.prefix(count))), on: page)
            await pause(2.5)
            let c = try XCTUnwrap(app.canvas.canvas)
            XCTAssertEqual(c.drawing.strokes.count, count)
            let stall = Stall()
            var worst: [Double] = []
            // One stroke every 0.3 seconds, as when writing. Saves happen in between.
            for i in 0..<12 {
                stall.reset()
                var d = c.drawing
                d.strokes.append(all[count + i])
                c.delegate?.canvasViewDidBeginUsingTool?(c)
                c.drawing = d
                c.delegate?.canvasViewDidEndUsingTool?(c)
                await pause(0.3)
                worst.append(stall.worst)
            }
            stall.reset()
            await pause(1.5)
            report("\(count) strokes: typical stall after a stroke", worst.sorted()[6])
            report("\(count) strokes: worst stall after a stroke", worst.max()!)
            report("\(count) strokes: stall while saving", stall.worst)
            XCTAssertEqual(s.drawing(page)?.strokes.count, count + 12, "every stroke is kept")
        }
        let d = PKDrawing(strokes: Self.strokes(5000))
        report("5000 strokes: turned into bytes", ms { _ = d.dataRepresentation() })
    }

    func testManyItems() async throws {
        let app = makeApp()
        await app.start()
        let w = show(app)
        defer { w.isHidden = true }
        let made = await app.model.create(title: "Items")
        let s = try XCTUnwrap(made), page = s.current
        s.change { $0.edit(page) { p in
            for i in 0..<60 {
                let r = Rect(x: 40 + Double(i % 3) * 250, y: 60 + Double(i / 3) * 45, width: 220, height: 0)
                p.items.append(i % 2 == 0 ? .text(TextBox(frame: r, text: "A note with a few words \(i)")) : .math(MathLine(frame: r, source: "\(i) * 12 + 4 =")))
            }
        } }
        await pause(1)
        let c = try XCTUnwrap(app.canvas.canvas), stall = Stall(), all = Self.strokes(20)
        var worst: [Double] = []
        for i in 0..<10 {
            stall.reset()
            var d = c.drawing
            d.strokes.append(all[i])
            c.drawing = d
            await pause(0.25)
            worst.append(stall.worst)
        }
        report("60 items: typical stall after a stroke", worst.sorted()[5])
        let first = try XCTUnwrap(s.editor.page(page)?.items.first { if case .text = $0 { true } else { false } })
        c.items.edit(first.id)
        await pause(0.8)
        let v = try XCTUnwrap(c.items.subviews.compactMap { $0 as? UITextView }.first)
        worst = []
        for _ in 0..<15 {
            stall.reset()
            v.insertText("a")
            await pause(0.1)
            worst.append(stall.worst)
        }
        report("60 items: typical stall per typed letter", worst.sorted()[7])
        c.finishEditing()
    }

    func testLongPDF() async throws {
        let app = makeApp()
        await app.start()
        let w = show(app)
        defer { w.isHidden = true }
        let url = Self.pdf(pages: 400), stall = Stall()
        let t = CACurrentMediaTime()
        await app.importPDF(url, into: nil)
        report("400-page PDF: import and open", (CACurrentMediaTime() - t) * 1000)
        report("400-page PDF: stall while importing", stall.worst)
        let s = try XCTUnwrap(app.model.session)
        await pause(6)
        var worst: [Double] = [], shown: [Double] = []
        for _ in 0..<12 {
            stall.reset()
            let t = CACurrentMediaTime()
            await s.show(try XCTUnwrap(s.neighbor(1)))
            shown.append((CACurrentMediaTime() - t) * 1000)
            await pause(0.5)
            worst.append(stall.worst)
        }
        report("400-page PDF: typical stall turning a page", worst.sorted()[6])
        report("400-page PDF: worst stall turning a page", worst.max()!)
        report("400-page PDF: page data ready", shown.sorted()[6])
        stall.reset()
        app.canvas.step(1.5)
        await pause(1.5)
        report("400-page PDF: stall zooming in", stall.worst)
        app.canvas.fit()
        let e = CACurrentMediaTime()
        let out = await app.makePDF(s, pages: Array(s.editor.order.prefix(40)))
        XCTAssertNotNil(out)
        report("Share 40 pages", (CACurrentMediaTime() - e) * 1000)
        report("Memory after all that", Self.memory(), "MB")
    }

    func testBigLibrary() async throws {
        let name = UUID().uuidString
        let maker = makeApp(name)
        await maker.start()
        for i in 0..<300 { await maker.model.create(title: "Note \(i)"); await maker.model.close(maker.model.current!) }
        await pause(1)
        let app = makeApp(name), stall = Stall()
        let t = CACurrentMediaTime()
        await app.start()
        report("300 documents: library ready", (CACurrentMediaTime() - t) * 1000)
        let w = show(app)
        defer { w.isHidden = true }
        await pause(3)
        report("300 documents: stall while opening", stall.worst)
        let id = try XCTUnwrap(app.model.library.documents(on: .all).first?.id)
        stall.reset()
        let o = CACurrentMediaTime()
        await app.model.open(id)
        report("300 documents: open one", (CACurrentMediaTime() - o) * 1000)
        await pause(1)
        report("300 documents: stall opening one", stall.worst)
        report("300 documents: search", ms { _ = app.model.search("note 1") })
    }

    static func memory() -> Double {
        var info = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let k = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return k == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
