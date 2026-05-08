import Foundation

enum GroqError: Error, LocalizedError, CustomStringConvertible {
    case missingAPIKey
    case httpError(status: Int, body: String)
    case decodingFailed

    var description: String {
        switch self {
        case .missingAPIKey: return "Groq API key not set"
        case .httpError(let s, _) where s == 401: return "Groq: invalid API key"
        case .httpError(let s, _) where s == 429: return "Groq: rate limited"
        case .httpError(let s, _): return "Groq HTTP \(s)"
        case .decodingFailed: return "Groq: invalid response"
        }
    }

    var errorDescription: String? { description }
}

final class GroqClient {
    private let endpoint = URL(string: "https://api.groq.com/openai/v1/audio/transcriptions")!
    private let model = "whisper-large-v3-turbo"
    private let urlSession: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.waitsForConnectivity = false
        self.urlSession = URLSession(configuration: config)
    }

    func transcribe(wavData: Data, language: String? = "en") async throws -> String {
        let apiKey: String
        do {
            apiKey = try KeychainStore.shared.get(KeychainStore.groqKeyTag)
        } catch {
            throw GroqError.missingAPIKey
        }

        // Retry once on transient failures (timeouts, 5xx, 429) before giving up.
        do {
            return try await sendOnce(wavData: wavData, language: language, apiKey: apiKey)
        } catch GroqError.httpError(let status, _) where status >= 500 || status == 429 {
            log("Groq transient \(status); retrying once.")
            try await Task.sleep(nanoseconds: 400_000_000)
            return try await sendOnce(wavData: wavData, language: language, apiKey: apiKey)
        } catch let error as URLError where Self.transientURLCodes.contains(error.code) {
            log("Groq URL \(error.code); retrying once.")
            try await Task.sleep(nanoseconds: 400_000_000)
            return try await sendOnce(wavData: wavData, language: language, apiKey: apiKey)
        }
    }

    private static let transientURLCodes: Set<URLError.Code> = [
        .timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost,
    ]

    private func sendOnce(wavData: Data, language: String?, apiKey: String) async throws -> String {
        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.appendField(boundary: boundary, name: "model", value: model)
        body.appendField(boundary: boundary, name: "response_format", value: "json")
        if let language { body.appendField(boundary: boundary, name: "language", value: language) }
        body.appendFile(boundary: boundary, name: "file", filename: "audio.wav", mimeType: "audio/wav", data: wavData)
        body.append("--\(boundary)--\r\n")

        let (data, response) = try await urlSession.upload(for: request, from: body)
        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse else {
            throw GroqError.httpError(status: -1, body: "no response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let bodyStr = String(data: data, encoding: .utf8) ?? ""
            throw GroqError.httpError(status: http.statusCode, body: bodyStr)
        }

        struct GroqResponse: Decodable { let text: String }
        guard let decoded = try? JSONDecoder().decode(GroqResponse.self, from: data) else {
            throw GroqError.decodingFailed
        }
        return decoded.text
    }
}

private extension Data {
    mutating func append(_ string: String) {
        if let d = string.data(using: .utf8) { append(d) }
    }
    mutating func appendField(boundary: String, name: String, value: String) {
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
        append("\(value)\r\n")
    }
    mutating func appendFile(boundary: String, name: String, filename: String, mimeType: String, data: Data) {
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\n")
        append("Content-Type: \(mimeType)\r\n\r\n")
        append(data)
        append("\r\n")
    }
}
