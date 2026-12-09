import Carbon.HIToolbox
import Foundation
import ReescreveCore

/// What a preferences window would edit one day. Until then, change and rebuild.
enum Settings {
    static let model = "claude-haiku-5-5"

    static let hotKeyCode = UInt32(kVK_ANSI_R)
    static let hotKeyModifiers = UInt32(optionKey)
    static let hotKeyLabel = "⌥R"

    /// Played when a rewrite starts: two short notes, the second a fifth above,
    /// a sound of the app's own so that it is not taken for another app's.
    static let startSound = [
        Tone(duration: 0.07, pitch: 660, gain: 0.35),
        Tone(start: 0.08, duration: 0.1, pitch: 990, gain: 0.35),
    ]

    /// Played when the rewrite is in the field: it goes on from the note where
    /// the start stopped, up to the octave.
    static let doneSound = [
        Tone(duration: 0.07, pitch: 990, gain: 0.3),
        Tone(start: 0.08, duration: 0.18, pitch: 1320, gain: 0.3),
    ]

    /// How long the keyboard has to stay quiet after a double space. Someone who
    /// goes on typing wants the next sentence, not the rewrite.
    static let doubleSpacePause = Duration.milliseconds(500)

    /// Bundle identifiers, by prefix, of the apps where a double space rewrites
    /// nothing: there "the field" is a whole file, the terminal's history or the
    /// files of a folder.
    static let doubleSpaceIgnoredApps = [
        "com.apple.Terminal", "com.mitchellh.ghostty", "com.googlecode.iterm2",
        "com.microsoft.VSCode", "com.apple.dt.Xcode", "dev.zed.Zed", "com.jetbrains.",
        "com.apple.finder",
    ]

    /// Set by the first launch, which turns "open at login" on. Without it the
    /// option would come back on after the user turns it off in the menu.
    static var didTurnOnOpenAtLogin: Bool {
        get { UserDefaults.standard.bool(forKey: "didTurnOnOpenAtLogin") }
        set { UserDefaults.standard.set(newValue, forKey: "didTurnOnOpenAtLogin") }
    }

    /// The only setting with a switch in the menu.
    static var rewritesOnDoubleSpace: Bool {
        get { UserDefaults.standard.object(forKey: "rewritesOnDoubleSpace") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "rewritesOnDoubleSpace") }
    }
}
