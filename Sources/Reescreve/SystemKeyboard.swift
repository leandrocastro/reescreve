import CoreGraphics
import ReescreveCore

/// Posts the keystrokes as if they were typed. Needs the Accessibility permission.
struct SystemKeyboard: Keyboard {
    func press(_ keystroke: Keystroke) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let key = keystroke.keyCode(on: .current)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: keyDown)
            event?.flags = keystroke.withCommand ? .maskCommand : []
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Gives up after two seconds.
    func waitForModifiersRelease() async {
        let modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        for _ in 0..<100 {
            if CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: modifiers) { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}
