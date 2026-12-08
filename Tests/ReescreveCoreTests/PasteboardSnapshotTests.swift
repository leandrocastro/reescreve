import AppKit
import XCTest
@testable import ReescreveCore

final class PasteboardSnapshotTests: XCTestCase {
    private var pasteboard: NSPasteboard!

    override func setUp() {
        pasteboard = NSPasteboard.withUniqueName()
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
    }

    func testRestoresEveryTypeAfterThePasteboardIsBorrowed() {
        pasteboard.clearContents()
        pasteboard.setString("original", forType: .string)
        pasteboard.setString("<b>original</b>", forType: .html)
        let snapshot = PasteboardSnapshot(of: pasteboard)

        pasteboard.clearContents()
        pasteboard.setString("borrowed", forType: .string)
        snapshot.restore(to: pasteboard)

        XCTAssertEqual(pasteboard.string(forType: .string), "original")
        XCTAssertEqual(pasteboard.string(forType: .html), "<b>original</b>")
    }

    func testRestoresAnEmptyPasteboardAsEmpty() {
        pasteboard.clearContents()
        let snapshot = PasteboardSnapshot(of: pasteboard)

        pasteboard.setString("borrowed", forType: .string)
        snapshot.restore(to: pasteboard)

        XCTAssertNil(pasteboard.string(forType: .string))
    }
}
