import Carbon.HIToolbox

/// A system-wide keyboard shortcut. It needs no permission, and it is never
/// unregistered: the app keeps its only one until it quits.
@MainActor
final class HotKey {
    private let action: () -> Void

    /// Fails when another app already holds the shortcut.
    init?(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) {
        self.action = action

        var pressed = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                // Carbon delivers hot keys on the main run loop.
                MainActor.assumeIsolated {
                    Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue().action()
                }
                return noErr
            },
            1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
        guard installed == noErr else { return nil }

        var reference: EventHotKeyRef?
        let registered = RegisterEventHotKey(
            keyCode, modifiers, EventHotKeyID(signature: OSType(0x5253_4352), id: 1),
            GetApplicationEventTarget(), 0, &reference)
        guard registered == noErr else { return nil }
    }
}
