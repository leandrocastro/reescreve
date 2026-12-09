import AppKit

/// What the user did in another app, as far as the app cares: a key press, or
/// a click, which counts as `other`.
public enum TypedKey: Equatable {
    case space
    /// Looks like one of the app's own keystrokes, which come back through the same monitor.
    case keystroke
    /// Everything else: text, shortcuts, clicks and the keys that delete or move the caret.
    case other

    public init(keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool) {
        let held = modifiers.intersection([.command, .control, .option, .shift])
        if Keystroke.allCases.contains(where: { $0.matches(keyCode: keyCode, characters: characters, held: held) }) {
            self = .keystroke
        } else if characters == " ", held.isDisjoint(with: [.command, .control]), !isRepeat {
            // A held space bar is a run of spaces, not a double tap.
            self = .space
        } else {
            self = .other
        }
    }
}

/// Recognises the space bar pressed twice in a row, whatever came before.
public struct DoubleSpaceDetector {
    /// The longest pause between the two spaces.
    static let window: TimeInterval = 0.5

    private var lastSpace: TimeInterval?

    public init() {}

    /// Whether this key is a space that comes right after another. In a longer
    /// run every space after the first counts, so the last one is the one that stands.
    public mutating func completes(with key: TypedKey, at time: TimeInterval) -> Bool {
        guard key == .space else {
            lastSpace = nil
            return false
        }
        defer { lastSpace = time }
        return lastSpace.map { time - $0 <= Self.window } ?? false
    }
}
