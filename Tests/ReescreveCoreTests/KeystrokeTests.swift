import Carbon.HIToolbox
import XCTest
@testable import ReescreveCore

final class KeystrokeTests: XCTestCase {
    private let qwerty = KeyboardLayout { [kVK_ANSI_A: "a", kVK_ANSI_C: "c", kVK_ANSI_V: "v", kVK_ANSI_Q: "q"][Int($0)] }
    /// The French keyboard swaps the A and the Q.
    private let azerty = KeyboardLayout { [kVK_ANSI_A: "q", kVK_ANSI_C: "c", kVK_ANSI_V: "v", kVK_ANSI_Q: "a"][Int($0)] }
    private let dvorak = KeyboardLayout { [kVK_ANSI_A: "a", kVK_ANSI_I: "c", kVK_ANSI_Period: "v", kVK_ANSI_C: "j"][Int($0)] }
    private let withoutLetters = KeyboardLayout { _ in nil }

    func testOnQwertyTheKeysAreWhereTheyAlwaysWere() {
        XCTAssertEqual(Keystroke.selectAll.keyCode(on: qwerty), UInt16(kVK_ANSI_A))
        XCTAssertEqual(Keystroke.copy.keyCode(on: qwerty), UInt16(kVK_ANSI_C))
        XCTAssertEqual(Keystroke.paste.keyCode(on: qwerty), UInt16(kVK_ANSI_V))
    }

    func testOnAzertySelectAllIsNotTheKeyThatQuits() {
        XCTAssertEqual(Keystroke.selectAll.keyCode(on: azerty), UInt16(kVK_ANSI_Q))
        XCTAssertEqual(Keystroke.copy.keyCode(on: azerty), UInt16(kVK_ANSI_C))
    }

    func testOnDvorakTheKeysAreWhereTheLettersAre() {
        XCTAssertEqual(Keystroke.selectAll.keyCode(on: dvorak), UInt16(kVK_ANSI_A))
        XCTAssertEqual(Keystroke.copy.keyCode(on: dvorak), UInt16(kVK_ANSI_I))
        XCTAssertEqual(Keystroke.paste.keyCode(on: dvorak), UInt16(kVK_ANSI_Period))
    }

    func testALayoutWithoutTheLettersGoesByQwertyPosition() {
        XCTAssertEqual(Keystroke.selectAll.keyCode(on: withoutLetters), UInt16(kVK_ANSI_A))
        XCTAssertEqual(Keystroke.paste.keyCode(on: withoutLetters), UInt16(kVK_ANSI_V))
    }

    func testTheArrowIsTheSameKeyOnEveryLayout() {
        XCTAssertEqual(Keystroke.collapseSelection.keyCode(on: azerty), UInt16(kVK_RightArrow))
        XCTAssertFalse(Keystroke.collapseSelection.withCommand)
        XCTAssertTrue(Keystroke.paste.withCommand)
    }

    @MainActor
    func testOnTheLayoutsThatComeWithTheSystem() throws {
        XCTAssertEqual(try keys(on: "com.apple.keylayout.ABC"), [kVK_ANSI_A, kVK_ANSI_C, kVK_ANSI_V])
        XCTAssertEqual(try keys(on: "com.apple.keylayout.French"), [kVK_ANSI_Q, kVK_ANSI_C, kVK_ANSI_V])
        XCTAssertEqual(try keys(on: "com.apple.keylayout.Dvorak"), [kVK_ANSI_A, kVK_ANSI_I, kVK_ANSI_Period])
        // These two type QWERTY letters while ⌘ is held.
        XCTAssertEqual(try keys(on: "com.apple.keylayout.DVORAK-QWERTYCMD"), [kVK_ANSI_A, kVK_ANSI_C, kVK_ANSI_V])
        XCTAssertEqual(try keys(on: "com.apple.keylayout.Russian"), [kVK_ANSI_A, kVK_ANSI_C, kVK_ANSI_V])
    }

    /// The keys of select all, copy and paste on an installed layout, in use or not.
    @MainActor
    private func keys(on inputSource: String) throws -> [Int] {
        let filter = [kTISPropertyInputSourceID as String: inputSource] as CFDictionary
        let sources = TISCreateInputSourceList(filter, true).takeRetainedValue() as? [TISInputSource]
        let layout = KeyboardLayout(source: try XCTUnwrap(sources?.first, "\(inputSource) is not installed"))
        return [Keystroke.selectAll, .copy, .paste].map { Int($0.keyCode(on: layout)) }
    }

    /// Whatever the layout of this Mac is, it answers with a key.
    @MainActor
    func testFindsAKeyOnTheLayoutInUse() {
        XCTAssertLessThan(Keystroke.selectAll.keyCode(on: .current), 128)
    }
}
