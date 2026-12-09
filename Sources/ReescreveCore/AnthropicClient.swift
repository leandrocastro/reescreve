import Foundation

public enum RewriteError: Error, Equatable, LocalizedError {
    case api(status: Int, message: String)
    case refused
    case truncated
    case emptyAnswer

    public var errorDescription: String? {
        switch self {
        case let .api(status, message): "A API respondeu \(status): \(message)"
        case .refused: "A IA se recusou a reescrever esse texto."
        case .truncated: "O texto é longo demais: a resposta veio cortada."
        case .emptyAnswer: "A IA respondeu sem texto."
        }
    }
}

/// Rewrites a text with one request to the Messages API.
public struct AnthropicClient {
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    static let openTag = "<texto>"
    static let closeTag = "</texto>"

    let apiKey: String
    let model: String
    let session: URLSession

    public init(apiKey: String, model: String, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.model = model
        self.session = session
    }

    public func rewrite(_ text: String, instructions: String) async throws -> String {
        let request = try makeRequest(text: text, instructions: instructions)
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return try Self.parseAnswer(data: data, status: status)
    }

    func makeRequest(text: String, instructions: String) throws -> URLRequest {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONEncoder().encode(MessagesBody(
            model: model,
            // Thinking counts toward the cap, so it is not sized to the text.
            maxTokens: 16000,
            system: Marker.isIn(text) ? instructions + "\n\n" + Marker.instructions : instructions,
            messages: [.init(role: "user", content: "\(Self.openTag)\n\(text)\n\(Self.closeTag)")],
            // The lowest effort is the fastest: the model skips thinking on simple texts.
            outputConfig: .init(effort: "low")
        ))
        return request
    }

    static func parseAnswer(data: Data, status: Int) throws -> String {
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error.message
                ?? String(decoding: data.prefix(200), as: UTF8.self)
            throw RewriteError.api(status: status, message: message)
        }
        let reply = try JSONDecoder().decode(MessagesReply.self, from: data)
        switch reply.stopReason {
        case "refusal": throw RewriteError.refused
        case "max_tokens": throw RewriteError.truncated
        default: break
        }
        // The answer can come after thinking blocks: read by type, not by position.
        var answer = reply.content.compactMap { $0.type == "text" ? $0.text : nil }.joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if answer.hasPrefix(openTag), answer.hasSuffix(closeTag) {
            answer = String(answer.dropFirst(openTag.count).dropLast(closeTag.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !answer.isEmpty else { throw RewriteError.emptyAnswer }
        return answer
    }
}

private struct MessagesBody: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    struct OutputConfig: Encodable {
        let effort: String
    }

    let model: String
    let maxTokens: Int
    let system: String
    let messages: [Message]
    let outputConfig: OutputConfig

    enum CodingKeys: String, CodingKey {
        case model, system, messages
        case maxTokens = "max_tokens"
        case outputConfig = "output_config"
    }
}

private struct MessagesReply: Decodable {
    struct Block: Decodable {
        let type: String
        let text: String?
    }

    let content: [Block]
    let stopReason: String?

    enum CodingKeys: String, CodingKey {
        case content
        case stopReason = "stop_reason"
    }
}

private struct ErrorBody: Decodable {
    struct Detail: Decodable {
        let message: String
    }

    let error: Detail
}
