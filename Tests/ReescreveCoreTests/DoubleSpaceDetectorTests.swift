import AppKit
import Carbon.HIToolbox
import XCTest
@testable import ReescreveCore

final class DoubleSpaceDetectorTests: XCTestCase {
    private var detector = DoubleSpaceDetector()

    func testTwoSpacesAfterAWordAreADoubleSpace() {
        XCTAssertEqual(type(.text, .space, .space), [false, false, true])
    }

    func testSpacesWithNoTextBeforeAreNot() {
        XCTAssertEqual(type(.space, .space), [false, false])
        XCTAssertEqual(type(.text, .other, .space, .space), [false, false, false, false])
    }

    func testAThirdSpaceDoesNotCountAgain() {
        XCTAssertEqual(type(.text, .space, .space, .space, .space), [false, false, true, false, false])
    }

    func testAnyKeyBetweenTheSpacesStartsOver() {
        XCTAssertEqual(type(.text, .space, .other, .space), [false, false, false, false])
        XCTAssertEqual(type(.text, .space, .keystroke, .space), [false, false, false, false])
        XCTAssertEqual(type(.text, .space, .text, .space, .space), [false, false, false, false, true])
    }

    func testASlowSecondSpaceIsNotADoubleSpace() {
        XCTAssertFalse(detector.completes(with: .text, at: 10))
        XCTAssertFalse(detector.completes(with: .space, at: 10.1))
        XCTAssertFalse(detector.completes(with: .space, at: 10.7))
        XCTAssertFalse(detector.completes(with: .space, at: 10.8))
    }

    func testThePauseBeforeTheFirstSpaceDoesNotMatter() {
        XCTAssertFalse(detector.completes(with: .text, at: 10))
        XCTAssertFalse(detector.completes(with: .space, at: 60))
        XCTAssertTrue(detector.completes(with: .space, at: 60.3))
    }

    /// Types the keys a tenth of a second apart.
    private func type(_ keys: TypedKey...) -> [Bool] {
        detector = DoubleSpaceDetector()
        return keys.enumerated().map { detector.completes(with: $1, at: Double($0) / 10) }
    }
}

final class TypedKeyTests: XCTestCase {
    func testLettersDigitsAndAccentsAreText() {
        XCTAssertEqual(key(kVK_ANSI_M, "m"), .text)
        XCTAssertEqual(key(kVK_ANSI_M, "M", .shift), .text)
        XCTAssertEqual(key(kVK_ANSI_1, "1"), .text)
        XCTAssertEqual(key(kVK_ANSI_E, "é"), .text)
        XCTAssertEqual(key(kVK_ANSI_G, "©", .option), .text)
        XCTAssertEqual(key(kVK_ANSI_Period, "."), .text)
    }

    func testTheSpaceBar() {
        XCTAssertEqual(key(kVK_Space, " "), .space)
        XCTAssertEqual(key(kVK_Space, " ", .shift), .space)
        XCTAssertEqual(key(kVK_Space, " ", isRepeat: true), .other)
        // The accent of a dead key comes out with the space bar.
        XCTAssertEqual(key(kVK_Space, "´"), .text)
        XCTAssertEqual(key(kVK_Space, "\u{A0}", .option), .other)
    }

    func testKeysThatDeleteOrMoveAreNotText() {
        XCTAssertEqual(key(kVK_Return, "\r"), .other)
        XCTAssertEqual(key(kVK_Tab, "\t"), .other)
        XCTAssertEqual(key(kVK_Delete, "\u{7F}"), .other)
        XCTAssertEqual(key(kVK_ForwardDelete, "\u{F728}", .function), .other)
        XCTAssertEqual(key(kVK_LeftArrow, "\u{F702}", [.numericPad, .function]), .other)
        XCTAssertEqual(key(kVK_Escape, "\u{1B}"), .other)
    }

    func testShortcutsAndDeadKeysAreNotText() {
        XCTAssertEqual(key(kVK_ANSI_Z, "z", .command), .other)
        XCTAssertEqual(key(kVK_ANSI_E, "\u{5}", .control), .other)
        XCTAssertEqual(key(kVK_ANSI_E, ""), .other)
        XCTAssertEqual(key(kVK_ANSI_E, nil), .other)
    }

    func testTheKeystrokesTheAppSends() {
        XCTAssertEqual(key(kVK_ANSI_A, "a", .command), .keystroke)
        XCTAssertEqual(key(kVK_ANSI_C, "c", .command), .keystroke)
        XCTAssertEqual(key(kVK_ANSI_V, "v", .command), .keystroke)
        XCTAssertEqual(key(kVK_RightArrow, "\u{F703}"), .keystroke)
        XCTAssertEqual(key(kVK_RightArrow, "\u{F703}", [.numericPad, .function]), .keystroke)
        // On a French keyboard the A is where QWERTY has the Q.
        XCTAssertEqual(key(kVK_ANSI_Q, "a", .command), .keystroke)
        XCTAssertEqual(key(kVK_ANSI_Q, "A", .command), .keystroke)
        // The same keys in another combination are the user's.
        XCTAssertEqual(key(kVK_ANSI_A, "a"), .text)
        XCTAssertEqual(key(kVK_ANSI_V, "v", [.command, .shift]), .other)
        XCTAssertEqual(key(kVK_RightArrow, "\u{F703}", .shift), .other)
    }

    private func key(
        _ code: Int, _ characters: String?, _ modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false
    ) -> TypedKey {
        TypedKey(keyCode: UInt16(code), characters: characters, modifiers: modifiers, isRepeat: isRepeat)
    }
}
