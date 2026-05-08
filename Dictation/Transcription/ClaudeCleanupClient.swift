import Foundation

enum ClaudeError: Error, LocalizedError, CustomStringConvertible {
    case missingAPIKey
    case httpError(status: Int, body: String)
    case decodingFailed
    case timeout

    var description: String {
        switch self {
        case .missingAPIKey: return "Anthropic API key not set"
        case .httpError(let s, _) where s == 401: return "Anthropic: invalid API key"
        case .httpError(let s, _): return "Anthropic HTTP \(s)"
        case .decodingFailed: return "Anthropic: invalid response"
        case .timeout: return "Cleanup timed out"
        }
    }

    var errorDescription: String? { description }
}

/// Sends raw transcripts to Claude Haiku for a light cleanup pass:
/// punctuation, capitalization, filler-word removal. Preserves the user's words.
final class ClaudeCleanupClient {
    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private let model = "claude-haiku-4-5-20251001"
    private let urlSession: URLSession

    private static let systemPrompt: String = """
    You clean up dictated speech. Fix punctuation and capitalization, remove filler words \
    (um, uh, like, you know, sort of, kind of), and join run-on fragments into complete sentences. \
    Preserve line breaks when present — if the transcript contains paragraph breaks or list-like \
    structure, keep them. Do NOT paraphrase, summarize, reorder ideas, or change the user's words \
    or meaning. Output only the cleaned text — no preamble, no quotes, no commentary.
    """

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 5
        config.waitsForConnectivity = false
        self.urlSession = URLSession(configuration: config)
    }

    /// - Returns: cleaned text, or the original `raw` on transient failure (graceful degradation).
    func cleanup(raw: String) async throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.split(whereSeparator: { $0.isWhitespace }).count >= 3 else {
            return trimmed
        }

        let apiKey: String
        do {
            apiKey = try KeychainStore.shared.get(KeychainStore.anthropicKeyTag)
        } catch {
            throw ClaudeError.missingAPIKey
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let payload: [String: Any] = [
            "model": model,
            "max_tokens": 1024,
            "system": [
                [
                    "type": "text",
                    "text": Self.systemPrompt,
                    "cache_control": ["type": "ephemeral"],
                ]
            ],
            "messages": [
                [
                    "role": "user",
                    "content": trimmed,
                ]
            ],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await urlSession.data(for: request)
        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse else {
            throw ClaudeError.httpError(status: -1, body: "no response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ClaudeError.httpError(status: http.statusCode, body: body)
        }

        struct Response: Decodable {
            struct Block: Decodable { let type: String; let text: String? }
            let content: [Block]
        }

        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else {
            throw ClaudeError.decodingFailed
        }
        let text = decoded.content
            .compactMap { $0.type == "text" ? $0.text : nil }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? trimmed : text
    }
}
