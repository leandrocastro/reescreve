import XCTest
@testable import ReescreveCore

final class TextFramingTests: XCTestCase {
    func testSplitsTheWhitespaceAroundTheText() {
        let framing = TextFraming("\n  oi, tudo bem? \n\n")

        XCTAssertEqual(framing.leading, "\n  ")
        XCTAssertEqual(framing.core, "oi, tudo bem?")
        XCTAssertEqual(framing.trailing, " \n\n")
    }

    func testWrapPutsTheWhitespaceBackAroundTheRewrittenText() {
        XCTAssertEqual(TextFraming("  oi\r\n").wrap("Olá"), "  Olá\r\n")
    }

    func testTextWithoutSurroundingWhitespaceIsAllCore() {
        let framing = TextFraming("duas linhas\n\ndo meio")

        XCTAssertEqual(framing.core, "duas linhas\n\ndo meio")
        XCTAssertEqual(framing.wrap("x"), "x")
    }

    func testBlankTextHasNoCore() {
        let framing = TextFraming(" \n ")

        XCTAssertEqual(framing.core, "")
        XCTAssertEqual(framing.wrap(""), " \n ")
    }
}
