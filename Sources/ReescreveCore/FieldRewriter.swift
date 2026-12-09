import AppKit

public enum FieldError: Error, Equatable, LocalizedError {
    case emptyField
    /// The field holds something that pasting the rewrite would delete.
    case objectInTheField
    /// The rewrite came back without the markers of the field's objects.
    case objectsNotKept

    public var errorDescription: String? {
        switch self {
        case .emptyField: "Não há texto no campo em foco."
        case .objectInTheField: "O campo tem uma imagem, anexo ou marcação que a reescrita apagaria."
        case .objectsNotKept: "A IA não manteve as marcações do campo. Tente de novo."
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
/// What the field holds besides text, like a mention, is pasted back as it
/// was copied. When that cannot be done the field is left alone.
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

    /// `whenPasted` runs as soon as the answer is in the field, without waiting
    /// for the clipboard to be given back.
    public func run(
        rewrite: (String) async throws -> String,
        whenPasted: () -> Void = {}
    ) async throws {
        let app = frontmostApp()
        let saved = PasteboardSnapshot(of: pasteboard)
        let untouched = pasteboard.changeCount

        var plain: String
        var html: String?
        do {
            let field = try await copyField()
            plain = field.text.wrap(try await rewrite(field.text.core))
            // The objects go back as HTML, and as what they read as in the plain text.
            if let rich = field.rich { (html, plain) = try rich.contents(for: plain) }
            // Pasting now would overwrite what the user typed since, or whatever
            // is selected in the other app.
            guard !Task.isCancelled, frontmostApp() == app else { throw CancellationError() }
        } catch {
            if pasteboard.changeCount != untouched { saved.restore(to: pasteboard) }
            throw error
        }

        pasteboard.clearContents()
        // An editor that takes HTML prefers it to the plain text.
        if let html { pasteboard.setString(html, forType: .html) }
        pasteboard.setString(plain, forType: .string)
        pasteboard.setData(Data(), forType: Self.transient)
        await pressOverWholeField(.paste)
        whenPasted()
        // The app reads the pasteboard a moment after the keystroke.
        await pause(.milliseconds(500))
        saved.restore(to: pasteboard)
    }

    /// The text of the field, apart from the whitespace around it, which the
    /// rewrite would eat, and the objects that the field has in its text.
    private func copyField() async throws -> (text: TextFraming, rich: RichText?) {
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
        guard pasteboard.changeCount != before else { throw FieldError.emptyField }
        let rich = pasteboard.string(forType: .html).flatMap(RichText.init)
        guard let text = (rich?.text ?? pasteboard.string(forType: .string)).map(TextFraming.init),
              !text.core.isEmpty
        else { throw FieldError.emptyField }
        // Where plain text has this character the field has an attachment, and
        // nothing was found in the HTML to paste it back with.
        if rich == nil, text.core.contains("\u{FFFC}") { throw FieldError.objectInTheField }
        return (text, rich)
    }

    /// The app in front takes a moment to select before the next key.
    private func pressOverWholeField(_ keystroke: Keystroke) async {
        keyboard.press(.selectAll)
        await pause(.milliseconds(50))
        keyboard.press(keystroke)
    }
}
