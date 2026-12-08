import AppKit
import Carbon.HIToolbox

/// The keystrokes the app sends to the frontmost app.
public enum Keystroke: CaseIterable {
    case selectAll
    case copy
    case paste
    /// Moves the caret to the end of the selection, leaving nothing selected.
    case collapseSelection

    /// The letter that makes the shortcut with ⌘. None for the right arrow, a key on its own.
    var letter: Character? {
        switch self {
        case .selectAll: "a"
        case .copy: "c"
        case .paste: "v"
        case .collapseSelection: nil
        }
    }

    /// Where the key is on a QWERTY keyboard.
    var qwertyKeyCode: UInt16 {
        switch self {
        case .selectAll: UInt16(kVK_ANSI_A)
        case .copy: UInt16(kVK_ANSI_C)
        case .paste: UInt16(kVK_ANSI_V)
        case .collapseSelection: UInt16(kVK_RightArrow)
        }
    }

    public var withCommand: Bool { letter != nil }

    /// The key to press. A key code names a position, not a letter: where QWERTY
    /// has the A, a French keyboard has the Q, and ⌘Q quits the app in front.
    /// A layout that types no such letter has its shortcuts by QWERTY position.
    public func keyCode(on layout: KeyboardLayout) -> UInt16 {
        guard let letter else { return qwertyKeyCode }
        return layout.keyCode(typing: letter, preferring: qwertyKeyCode) ?? qwertyKeyCode
    }

    /// Whether a key pressed in another app may be this keystroke, back through
    /// the monitor. The letter tells, and so does the QWERTY position, for the
    /// layouts that type no such letter.
    func matches(keyCode: UInt16, characters: String?, held: NSEvent.ModifierFlags) -> Bool {
        guard let letter else { return keyCode == qwertyKeyCode && held.isEmpty }
        return held == .command && (characters?.lowercased() == String(letter) || keyCode == qwertyKeyCode)
    }
}
