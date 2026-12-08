import AppKit

public enum FieldError: Error, Equatable, LocalizedError {
    case emptyField

    public var errorDescription: String? {
        switch self {
        case .emptyField: "Não há texto no campo em foco."
        }
    }
}

/// Types into the frontmost app.
@MainActor
public protocol Keyboard {
    /// The shortcut's own modifiers are still down when it fires, and they would
    /// turn the keystrokes sent next into other shortcuts.
    func waitForModifiersRelease() async
    func press(_ keystroke: Keystroke)
}

/// Rewrites the text of the focused field of the frontmost app: copies all of
/// it, asks for the rewrite and pastes the answer over all of it.
///
/// When the user moves on while the answer is on its way, the field is left
/// alone and `run` throws `CancellationError`: they went to another app, or
/// whoever saw them type or click cancelled the task.
@MainActor
public final class FieldRewriter {
    /// Clipboard managers skip what carries this type (nspasteboard.org).
    static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private let keyboard: Keyboard
    private let pasteboard: NSPasteboard
    private let frontmostApp: () -> pid_t?
    private let pause: (Duration) async -> Void

    public init(
        keyboard: Keyboard,
        pasteboard: NSPasteboard = .general,
        frontmostApp: @escaping () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier },
        // Not cut short by a cancellation: the app in front needs these waits either way.
        pause: @escaping (Duration) async -> Void = { duration in
            await Task { try? await Task.sleep(for: duration) }.value
        }
    ) {
        self.keyboard = keyboard
        self.pasteboard = pasteboard
        self.frontmostApp = frontmostApp
        self.pause = pause
    }

    public func run(rewrite: (String) async throws -> String) async throws {
        let app = frontmostApp()
        let saved = PasteboardSnapshot(of: pasteboard)
        let untouched = pasteboard.changeCount

        let rewritten: String
        do {
            let text = try await copyFieldText()
            rewritten = text.wrap(try await rewrite(text.core))
            // Pasting now would overwrite what the user typed since, or whatever
            // is selected in the other app.
            guard !Task.isCancelled, frontmostApp() == app else { throw CancellationError() }
        } catch {
            if pasteboard.changeCount != untouched { saved.restore(to: pasteboard) }
            throw error
        }

        pasteboard.clearContents()
        pasteboard.setString(rewritten, forType: .string)
        pasteboard.setData(Data(), forType: Self.transient)
        await pressOverWholeField(.paste)
        // The app reads the pasteboard a moment after the keystroke.
        await pause(.milliseconds(500))
        saved.restore(to: pasteboard)
    }

    /// The whitespace around the text stays out of the rewrite, which would eat it.
    private func copyFieldText() async throws -> TextFraming {
        let before = pasteboard.changeCount
        await keyboard.waitForModifiersRelease()
        try Task.checkCancellation()
        await pressOverWholeField(.copy)
        for _ in 0..<50 {
            if pasteboard.changeCount != before { break }
            await pause(.milliseconds(20))
        }
        // Left selected while the answer is on its way, the whole text would be
        // replaced by the next key typed.
        keyboard.press(.collapseSelection)
        guard pasteboard.changeCount != before,
              let text = pasteboard.string(forType: .string).map(TextFraming.init),
              !text.core.isEmpty
        else { throw FieldError.emptyField }
        return text
    }

    /// The app in front takes a moment to select before the next key.
    private func pressOverWholeField(_ keystroke: Keystroke) async {
        keyboard.press(.selectAll)
        await pause(.milliseconds(50))
        keyboard.press(keystroke)
    }
}
