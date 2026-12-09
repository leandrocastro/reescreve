import AppKit
import XCTest
@testable import ReescreveCore

@MainActor
final class FieldRewriterTests: XCTestCase {
    private var pasteboard: NSPasteboard!
    private var field: FakeField!
    private var frontmostApp: pid_t = 1

    override func setUp() async throws {
        pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
        pasteboard.setString("link copiado antes", forType: .string)
        field = FakeField(text: "oi tudo bem", pasteboard: pasteboard)
        frontmostApp = 1
    }

    override func tearDown() async throws {
        pasteboard.releaseGlobally()
    }

    func testReplacesTheWholeFieldWithoutAnySelectionByTheUser() async throws {
        var sent: [String] = []

        try await rewriter().run { text in
            sent.append(text)
            return "Olá, tudo bem?"
        }

        XCTAssertEqual(sent, ["oi tudo bem"])
        XCTAssertEqual(field.text, "Olá, tudo bem?")
        XCTAssertEqual(field.keys, ["soltar", "⌘A", "⌘C", "→", "⌘A", "⌘V"])
    }

    func testKeepsTheWhitespaceAroundTheText() async throws {
        field.text = "  oi tudo bem\n"
        var sent: [String] = []

        try await rewriter().run { text in
            sent.append(text)
            return "Olá, tudo bem?"
        }

        XCTAssertEqual(sent, ["oi tudo bem"])
        XCTAssertEqual(field.text, "  Olá, tudo bem?\n")
    }

    func testNothingIsSelectedWhileTheAnswerIsOnItsWay() async throws {
        try await rewriter().run { _ in
            XCTAssertFalse(self.field.isAllSelected)
            return "Olá, tudo bem?"
        }
    }

    func testCancelledWhileWaitingKeepsWhatTheUserWentOnTyping() async {
        let task = Task {
            try await self.rewriter().run { _ in
                self.field.type(" e você")
                withUnsafeCurrentTask { $0?.cancel() }
                return "Olá, tudo bem?"
            }
        }

        let error = await failure { try await task.value }

        XCTAssertTrue(error is CancellationError)
        XCTAssertEqual(field.text, "oi tudo bem e você")
        XCTAssertEqual(field.keys, ["soltar", "⌘A", "⌘C", "→"])
        XCTAssertEqual(pasteboard.string(forType: .string), "link copiado antes")
    }

    func testCancelledBeforeStartingSendsNoKey() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await self.rewriter().run { _ in XCTFail("asked"); return "" }
        }

        let error = await failure { try await task.value }

        XCTAssertTrue(error is CancellationError)
        XCTAssertEqual(field.keys, ["soltar"])
    }

    func testPutsBackWhatWasOnTheClipboard() async throws {
        try await rewriter().run { _ in "Olá, tudo bem?" }

        XCTAssertEqual(pasteboard.string(forType: .string), "link copiado antes")
    }

    func testEmptyFieldAsksNothingFromTheModel() async {
        field.text = ""

        let error = await failure { try await self.rewriter().run { _ in XCTFail("asked"); return "" } }

        XCTAssertEqual(error as? FieldError, .emptyField)
        XCTAssertEqual(field.keys, ["soltar", "⌘A", "⌘C", "→"])
        XCTAssertEqual(pasteboard.string(forType: .string), "link copiado antes")
    }

    func testFieldWithOnlyWhitespaceAsksNothingFromTheModel() async {
        field.text = " \n "

        let error = await failure { try await self.rewriter().run { _ in XCTFail("asked"); return "" } }

        XCTAssertEqual(error as? FieldError, .emptyField)
        XCTAssertEqual(field.text, " \n ")
    }

    func testFailedRewriteLeavesTheTextAsItWasAndNothingSelected() async {
        let error = await failure { try await self.rewriter().run { _ in throw RewriteError.refused } }

        XCTAssertEqual(error as? RewriteError, .refused)
        XCTAssertEqual(field.text, "oi tudo bem")
        XCTAssertFalse(field.isAllSelected)
        XCTAssertEqual(field.keys, ["soltar", "⌘A", "⌘C", "→"])
        XCTAssertEqual(pasteboard.string(forType: .string), "link copiado antes")
    }

    func testNeverPastesIntoAnotherApp() async {
        let error = await failure {
            try await self.rewriter().run { _ in
                self.frontmostApp = 2
                return "Olá, tudo bem?"
            }
        }

        XCTAssertTrue(error is CancellationError)
        XCTAssertEqual(field.keys, ["soltar", "⌘A", "⌘C", "→"])
        XCTAssertEqual(field.text, "oi tudo bem")
        XCTAssertEqual(pasteboard.string(forType: .string), "link copiado antes")
    }

    func testTellsWhenTheAnswerIsInTheField() async throws {
        var told: [String] = []

        try await rewriter().run { _ in
            "Olá, tudo bem?"
        } whenPasted: {
            told.append(self.field.text)
        }

        XCTAssertEqual(told, ["Olá, tudo bem?"])
    }

    func testTellsBeforeGivingTheClipboardBack() async throws {
        var clipboard: String?

        try await rewriter().run { _ in
            "Olá, tudo bem?"
        } whenPasted: {
            clipboard = self.pasteboard.string(forType: .string)
        }

        XCTAssertEqual(clipboard, "Olá, tudo bem?")
        XCTAssertEqual(pasteboard.string(forType: .string), "link copiado antes")
    }

    func testARewriteThatDoesNotReachTheFieldTellsNothing() async {
        var told = 0

        _ = await failure {
            try await self.rewriter().run { _ in throw RewriteError.refused } whenPasted: { told += 1 }
        }
        _ = await failure {
            try await self.rewriter().run { _ in
                self.frontmostApp = 2
                return "Olá, tudo bem?"
            } whenPasted: {
                told += 1
            }
        }

        XCTAssertEqual(told, 0)
    }

    // MARK: - Mentions and other objects

    private static let mention = #"<action-text-attachment sgid="SGID" content="&lt;span&gt;Marina&lt;/span&gt;" content-type="application/vnd.basecamp.mention"></action-text-attachment>"#

    func testKeepsTheMentionsOfARichField() async throws {
        // Lexxy, the editor of Basecamp, copies a mention as this character.
        field.text = "Acompanhe de perto para ver se resolve\u{FEFF} "
        field.html = "<meta charset='utf-8'>Acompanhe de perto para ver se resolve\(Self.mention) "
        var sent: [String] = []

        try await rewriter().run { text in
            sent.append(text)
            return "⟦1:Marina⟧, acompanhe de perto para ver se isso resolve."
        }

        XCTAssertEqual(sent, ["Acompanhe de perto para ver se resolve⟦1:Marina⟧"])
        XCTAssertEqual(
            field.html,
            #"<meta charset="utf-8">"# + Self.mention + ", acompanhe de perto para ver se isso resolve. ")
        XCTAssertEqual(field.text, "Marina, acompanhe de perto para ver se isso resolve. ")
        XCTAssertEqual(pasteboard.string(forType: .string), "link copiado antes")
        XCTAssertNil(pasteboard.string(forType: .html))
    }

    func testARewriteThatLosesAMentionChangesNothing() async {
        field.text = "Fala com \u{FEFF} amanhã"
        field.html = "Fala com \(Self.mention) amanhã"

        let error = await failure { try await self.rewriter().run { _ in "Fale amanhã." } }

        XCTAssertEqual(error as? FieldError, .objectsNotKept)
        XCTAssertEqual(field.html, "Fala com \(Self.mention) amanhã")
        XCTAssertEqual(field.keys, ["soltar", "⌘A", "⌘C", "→"])
        XCTAssertEqual(pasteboard.string(forType: .string), "link copiado antes")
    }

    func testFormattedTextWithoutObjectsIsPastedAsPlainText() async throws {
        field.text = "oi tudo bem"
        field.html = "<p>oi <b>tudo</b> bem</p>"

        try await rewriter().run { _ in "Olá, tudo bem?" }

        XCTAssertEqual(field.text, "Olá, tudo bem?")
        XCTAssertNil(field.html)
    }

    func testAnAttachmentThatPlainTextCannotCarryStopsTheRewrite() async {
        // What a native text view copies where it has an image.
        field.text = "veja a foto \u{FFFC} e me diga"

        let error = await failure { try await self.rewriter().run { _ in XCTFail("asked"); return "" } }

        XCTAssertEqual(error as? FieldError, .objectInTheField)
        XCTAssertEqual(field.text, "veja a foto \u{FFFC} e me diga")
        XCTAssertEqual(field.keys, ["soltar", "⌘A", "⌘C", "→"])
        XCTAssertEqual(pasteboard.string(forType: .string), "link copiado antes")
    }

    private func rewriter() -> FieldRewriter {
        FieldRewriter(
            keyboard: field, pasteboard: pasteboard, frontmostApp: { self.frontmostApp }, pause: { _ in })
    }

    private func failure(of run: () async throws -> Void) async -> Error? {
        do {
            try await run()
            return nil
        } catch {
            return error
        }
    }
}

/// A text field that answers the keystrokes the way an app would.
@MainActor
private final class FakeField: Keyboard {
    var text: String
    /// What a rich field copies along with its text, and takes when pasted into.
    var html: String?
    private(set) var isAllSelected = false
    private(set) var keys: [String] = []
    private let pasteboard: NSPasteboard

    init(text: String, pasteboard: NSPasteboard) {
        self.text = text
        self.pasteboard = pasteboard
    }

    func waitForModifiersRelease() async {
        keys.append("soltar")
    }

    func press(_ keystroke: Keystroke) {
        switch keystroke {
        case .selectAll:
            keys.append("⌘A")
            isAllSelected = true
        case .copy:
            keys.append("⌘C")
            guard isAllSelected, !text.isEmpty else { return }
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            if let html { pasteboard.setString(html, forType: .html) }
        case .paste:
            keys.append("⌘V")
            html = pasteboard.string(forType: .html)
            type(pasteboard.string(forType: .string) ?? "")
        case .collapseSelection:
            keys.append("→")
            isAllSelected = false
        }
    }

    /// What the user types goes over the selection, or after the text.
    func type(_ typed: String) {
        text = isAllSelected ? typed : text + typed
        isAllSelected = false
    }
}
