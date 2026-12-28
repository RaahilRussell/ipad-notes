import XCTest

/// Adding a PDF, up to the system's file picker.
@MainActor final class PDFTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testChoosingNoPDFLeavesTheNoteAsItWas() {
        let p = Person()
        p.newNote()
        p.draw(0.3, 0.4, 0.6, 0.5)
        p.expect(strokes: 1)
        p.menu("Add Page", "PDF After This Page…")
        p.tap("Cancel")
        XCTAssertEqual(p.page, "1 of 1")
        p.expect(strokes: 1)
        p.tap("Pages")
        XCTAssertFalse(p.button("Contents").exists, "A note without a PDF has no contents list")
    }
}
