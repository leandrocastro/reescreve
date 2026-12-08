import XCTest
@testable import ReescreveCore

final class PromptStoreTests: XCTestCase {
    private var folder: URL!
    private var store: PromptStore!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        store = PromptStore(fileURL: folder.appendingPathComponent("nested/prompt.txt"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testLoadsTheDefaultPromptWhileThereIsNoFile() {
        XCTAssertEqual(store.load(), PromptStore.defaultPrompt)
    }

    func testCreatesTheFileWithTheDefaultPrompt() throws {
        try store.createIfMissing()

        XCTAssertEqual(try String(contentsOf: store.fileURL, encoding: .utf8), PromptStore.defaultPrompt)
    }

    func testNeverOverwritesAnEditedPrompt() throws {
        try store.createIfMissing()
        try "Deixe mais formal.".write(to: store.fileURL, atomically: true, encoding: .utf8)

        try store.createIfMissing()

        XCTAssertEqual(store.load(), "Deixe mais formal.")
    }

    func testBlankFileFallsBackToTheDefaultPrompt() throws {
        try store.createIfMissing()
        try " \n".write(to: store.fileURL, atomically: true, encoding: .utf8)

        XCTAssertEqual(store.load(), PromptStore.defaultPrompt)
    }
}
