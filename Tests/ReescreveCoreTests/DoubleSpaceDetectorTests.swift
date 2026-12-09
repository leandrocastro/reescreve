import AppKit
import Carbon.HIToolbox
import XCTest
@testable import ReescreveCore

final class DoubleSpaceDetectorTests: XCTestCase {
    private var detector = DoubleSpaceDetector()

    func testTwoSpacesInARowAreADoubleSpace() {
        XCTAssertEqual(type(.space, .space), [false, true])
    }

    func testWhatCameBeforeDoesNotMatter() {
        XCTAssertEqual(type(.other, .space, .space), [false, false, true])
        XCTAssertEqual(type(.keystroke, .space, .space), [false, false, true])
    }

    func testEverySpaceOfALongerRunCounts() {
        XCTAssertEqual(type(.space, .space, .space, .space), [false, true, true, true])
    }

    func testAnyKeyBetweenTheSpacesStartsOver() {
        XCTAssertEqual(type(.space, .keystroke, .space), [false, false, false])
        XCTAssertEqual(type(.space, .other, .space, .space), [false, false, false, true])
    }

    func testASlowSecondSpaceIsNotADoubleSpace() {
        XCTAssertFalse(detector.completes(with: .space, at: 10))
        XCTAssertFalse(detector.completes(with: .space, at: 10.6))
        // But it is the first of the next one.
        XCTAssertTrue(detector.completes(with: .space, at: 10.9))
    }

    func testTheSpacesMayBeHalfASecondApart() {
        XCTAssertFalse(detector.completes(with: .space, at: 60))
        XCTAssertTrue(detector.completes(with: .space, at: 60.5))
    }

    /// Types the keys a tenth of a second apart.
    private func type(_ keys: TypedKey...) -> [Bool] {
        detector = DoubleSpaceDetector()
        return keys.enumerated().map { detector.completes(with: $1, at: Double($0) / 10) }
    }
}

final class TypedKeyTests: XCTestCase {
    func testTheSpaceBar() {
        XCTAssertEqual(key(kVK_Space, " "), .space)
        XCTAssertEqual(key(kVK_Space, " ", .shift), .space)
    }

    func testTheSpaceBarWhenItDoesNotTypeASpace() {
        XCTAssertEqual(key(kVK_Space, " ", isRepeat: true), .other)
        // Spotlight and the input source switcher.
        XCTAssertEqual(key(kVK_Space, " ", .command), .other)
        XCTAssertEqual(key(kVK_Space, " ", .control), .other)
        // The accent of a dead key comes out with the space bar.
        XCTAssertEqual(key(kVK_Space, "´"), .other)
        XCTAssertEqual(key(kVK_Space, "\u{A0}", .option), .other)
    }

    func testEveryOtherKeyIsNotASpace() {
        XCTAssertEqual(key(kVK_ANSI_M, "m"), .other)
        XCTAssertEqual(key(kVK_Return, "\r"), .other)
        XCTAssertEqual(key(kVK_ANSI_Z, "z", .command), .other)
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
        XCTAssertEqual(key(kVK_ANSI_A, "a"), .other)
        XCTAssertEqual(key(kVK_ANSI_V, "v", [.command, .shift]), .other)
        XCTAssertEqual(key(kVK_RightArrow, "\u{F703}", .shift), .other)
    }

    private func key(
        _ code: Int, _ characters: String?, _ modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false
    ) -> TypedKey {
        TypedKey(keyCode: UInt16(code), characters: characters, modifiers: modifiers, isRepeat: isRepeat)
    }
}
