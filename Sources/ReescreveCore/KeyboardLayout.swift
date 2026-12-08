import Carbon.HIToolbox

/// What each key types while ⌘ is held, which is what shortcuts go by: some
/// layouts type other letters then (Dvorak - QWERTY ⌘, Russian).
public struct KeyboardLayout {
    private let typed: (UInt16) -> Character?

    init(typed: @escaping (UInt16) -> Character?) {
        self.typed = typed
    }

    func keyCode(typing letter: Character, preferring preferred: UInt16) -> UInt16? {
        typed(preferred) == letter ? preferred : (UInt16(0)..<128).first { typed($0) == letter }
    }

    /// The layout in use now. Input sources belong to the main thread.
    @MainActor
    public static var current: KeyboardLayout {
        KeyboardLayout(source: TISCopyCurrentKeyboardLayoutInputSource().takeRetainedValue())
    }

    /// The layout of an input source. One that is not a keyboard layout types nothing.
    @MainActor
    init(source: TISInputSource) {
        guard let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            self.init { _ in nil }
            return
        }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        let keyboard = UInt32(LMGetKbdType())
        self.init { keyCode in
            layout.withUnsafeBytes { bytes in
                var deadKeys: UInt32 = 0
                var length = 0
                var characters = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(
                    bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self), keyCode,
                    UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8), keyboard,
                    OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters)
                guard status == noErr, length == 1, let scalar = Unicode.Scalar(characters[0]) else { return nil }
                return Character(scalar)
            }
        }
    }
}
