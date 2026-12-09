import XCTest
@testable import ReescreveCore

final class AnthropicClientTests: XCTestCase {
    private let client = AnthropicClient(apiKey: "test-key", model: "claude-haiku-5-5")

    // MARK: - Request

    func testRequestCarriesTheKeyAndTheAPIVersion() throws {
        let request = try client.makeRequest(text: "oi", instructions: "Reescreva.")

        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "test-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        XCTAssertEqual(request.value(forHTTPHeaderField: "content-type"), "application/json")
    }

    func testBodySendsTheInstructionsAsSystemAndTheTextBetweenTags() throws {
        let body = try body(of: client.makeRequest(text: "oi, tudo \"bem\"?", instructions: "Reescreva."))

        XCTAssertEqual(body["model"] as? String, "claude-haiku-5-5")
        XCTAssertEqual(body["system"] as? String, "Reescreva.")
        XCTAssertEqual(body["max_tokens"] as? Int, 16000)
        XCTAssertEqual(body["output_config"] as? [String: String], ["effort": "low"])
        XCTAssertEqual(
            body["messages"] as? [[String: String]],
            [["role": "user", "content": "<texto>\noi, tudo \"bem\"?\n</texto>"]])
        // Sampling parameters are rejected by this API version.
        XCTAssertEqual(
            Set(body.keys), ["model", "system", "max_tokens", "output_config", "messages"])
    }

    func testTheMarkersOfAFieldComeWithInstructionsToKeepThem() throws {
        let body = try body(of: client.makeRequest(text: "fala com ⟦1:Marina⟧ amanhã", instructions: "Reescreva."))

        XCTAssertEqual(body["system"] as? String, "Reescreva.\n\n" + Marker.instructions)
        XCTAssertEqual(
            body["messages"] as? [[String: String]],
            [["role": "user", "content": "<texto>\nfala com ⟦1:Marina⟧ amanhã\n</texto>"]])
    }

    // MARK: - Answer

    func testAnswerIsTheTextAfterTheThinkingBlocks() throws {
        let reply = """
            {"stop_reason": "end_turn", "content": [
              {"type": "thinking", "thinking": "", "signature": "abc"},
              {"type": "text", "text": "Olá, "},
              {"type": "text", "text": "tudo bem?\\n"}
            ]}
            """

        XCTAssertEqual(try parse(reply), "Olá, tudo bem?")
    }

    func testAnswerDropsTheTagsWhenTheModelEchoesThem() throws {
        let reply = #"{"content": [{"type": "text", "text": "<texto>\nOlá!\n</texto>"}]}"#

        XCTAssertEqual(try parse(reply), "Olá!")
    }

    func testRefusalIsAnError() {
        let reply = #"{"stop_reason": "refusal", "content": []}"#

        XCTAssertThrowsError(try parse(reply)) { XCTAssertEqual($0 as? RewriteError, .refused) }
    }

    func testAnswerCutByTheTokenLimitIsNeverPasted() {
        let reply = #"{"stop_reason": "max_tokens", "content": [{"type": "text", "text": "Olá, tu"}]}"#

        XCTAssertThrowsError(try parse(reply)) { XCTAssertEqual($0 as? RewriteError, .truncated) }
    }

    func testAnswerWithoutTextIsAnError() {
        let reply = #"{"stop_reason": "end_turn", "content": [{"type": "text", "text": "  "}]}"#

        XCTAssertThrowsError(try parse(reply)) { XCTAssertEqual($0 as? RewriteError, .emptyAnswer) }
    }

    func testAPIErrorCarriesTheStatusAndTheMessage() {
        let reply = #"{"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}}"#

        XCTAssertThrowsError(try parse(reply, status: 401)) {
            XCTAssertEqual($0 as? RewriteError, .api(status: 401, message: "invalid x-api-key"))
            XCTAssertEqual($0.localizedDescription, "A API respondeu 401: invalid x-api-key")
        }
    }

    func testErrorThatIsNotJSONShowsTheBody() {
        XCTAssertThrowsError(try parse("Bad Gateway", status: 502)) {
            XCTAssertEqual($0 as? RewriteError, .api(status: 502, message: "Bad Gateway"))
        }
    }

    // MARK: - Round trip

    func testRewriteSendsTheTextAndReadsTheAnswer() async throws {
        StubProtocol.reply = (200, #"{"content": [{"type": "text", "text": "Olá, tudo bem?"}]}"#)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        let client = AnthropicClient(
            apiKey: "test-key", model: "claude-haiku-5-5", session: URLSession(configuration: configuration))

        let rewritten = try await client.rewrite("oi tudo bem", instructions: "Reescreva.")

        XCTAssertEqual(rewritten, "Olá, tudo bem?")
    }

    private func body(of request: URLRequest) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
    }

    private func parse(_ reply: String, status: Int = 200) throws -> String {
        try AnthropicClient.parseAnswer(data: Data(reply.utf8), status: status)
    }
}

/// Answers every request of a session with a canned reply, without the network.
private final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var reply: (status: Int, body: String) = (200, "")

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!, statusCode: Self.reply.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
