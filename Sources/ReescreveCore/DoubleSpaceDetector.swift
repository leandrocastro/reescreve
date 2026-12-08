import AppKit

/// What the user did in another app, as far as the app cares: a key press, or
/// a click, which counts as `other`.
public enum TypedKey: Equatable {
    case text
    case space
    /// Looks like one of the app's own keystrokes, which come back through the same monitor.
    case keystroke
    /// Shortcuts, clicks and the keys that delete, move the caret or change the focus.
    case other

    public init(keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool) {
        let held = modifiers.intersection([.command, .control, .option, .shift])
        if Keystroke.allCases.contains(where: { $0.matches(keyCode: keyCode, characters: characters, held: held) }) {
            self = .keystroke
        } else if let characters, !characters.isEmpty, held.isDisjoint(with: [.command, .control]) {
            if characters == " " {
                // A held space bar is a run of spaces, not a double tap.
                self = isRepeat ? .other : .space
            } else {
                // Return, delete and the arrows also come with characters.
                let isText = characters.unicodeScalars.allSatisfy {
                    !$0.properties.isWhitespace && ![.control, .privateUse].contains($0.properties.generalCategory)
                }
                self = isText ? .text : .other
            }
        } else {
            self = .other
        }
    }
}

/// Recognises the double space that ends a sentence: a character, then two spaces in a row.
public struct DoubleSpaceDetector {
    /// The longest pause between the two spaces.
    static let window: TimeInterval = 0.5

    private enum State {
        case idle
        case afterText
        case afterSpace(at: TimeInterval)
    }

    private var state = State.idle

    public init() {}

    /// Whether this key is the second space of a double space.
    public mutating func completes(with key: TypedKey, at time: TimeInterval) -> Bool {
        switch (key, state) {
        case (.text, _):
            state = .afterText
        case (.space, .afterText):
            state = .afterSpace(at: time)
        case let (.space, .afterSpace(first)) where time - first <= Self.window:
            state = .idle
            return true
        default:
            state = .idle
        }
        return false
    }
}
