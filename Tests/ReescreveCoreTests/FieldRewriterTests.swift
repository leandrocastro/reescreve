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
        case .paste:
            keys.append("⌘V")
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
