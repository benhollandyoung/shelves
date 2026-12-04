import Foundation

enum GeminiError: LocalizedError {
    case missingKey
    case api(status: Int, message: String)
    case noText

    var errorDescription: String? {
        switch self {
        case .missingKey: "Add a Gemini API key in Settings (⌘,)."
        case .api(let status, let message): "Gemini error \(status): \(message)"
        case .noText: "Gemini returned no explanation. Try again."
        }
    }
}

/// The prompt sent with a highlighted phrase.
enum GeminiPrompt {
    static func build(selection: String, context: String, language: String) -> String {
        """
        You are helping someone learn a language from a video transcript.
        Explain the highlighted text in \(language). Cover what it means in this sentence, any useful grammar or register notes, and a short translation. Keep it under 120 words and use plain text, no headings.

        Highlighted text: "\(selection)"

        Surrounding transcript:
        \(context)
        """
    }
}

/// Builds Gemini's request and reads its reply. Pure, so it can be tested without the network.
enum GeminiCodec {
    static func requestBody(prompt: String) -> Data {
        // Serialising a dictionary of strings cannot fail.
        try! JSONSerialization.data(withJSONObject: ["contents": [["parts": [["text": prompt]]]]])
    }

    static func text(from data: Data) throws -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GeminiError.noText
        }
        if let error = json["error"] as? [String: Any] {
            throw GeminiError.api(status: error["code"] as? Int ?? 0, message: error["message"] as? String ?? "unknown error")
        }
        let candidates = json["candidates"] as? [[String: Any]] ?? []
        let content = candidates.first?["content"] as? [String: Any]
        let parts = content?["parts"] as? [[String: Any]] ?? []
        let text = parts.compactMap { $0["text"] as? String }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GeminiError.noText }
        return text
    }
}

/// Asks Gemini to explain a phrase. The key is the user's own; nothing is sent until they ask.
struct GeminiClient {
    static let defaultModel = "gemini-2.5-flash"

    let apiKey: String
    let model: String

    func explain(selection: String, context: String, language: String) async throws -> String {
        guard !apiKey.isEmpty else { throw GeminiError.missingKey }
        let name = model.trimmingCharacters(in: .whitespaces).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? model
        var request = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(name):generateContent")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = GeminiCodec.requestBody(prompt: GeminiPrompt.build(selection: selection, context: context, language: language))

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            // Gemini's error payloads carry a message. Use it, and fall back to a generic one.
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let message = (json?["error"] as? [String: Any])?["message"] as? String ?? "request failed"
            throw GeminiError.api(status: status, message: message)
        }
        return try GeminiCodec.text(from: data)
    }
}

/// The lines around a highlighted line, for context in the prompt.
enum TranscriptContext {
    static func window(_ lines: [TranscriptLine], around index: Int, radius: Int = 2) -> String {
        guard lines.indices.contains(index) else { return "" }
        let low = max(0, index - radius)
        let high = min(lines.count - 1, index + radius)
        return lines[low...high].map(\.text).joined(separator: " ")
    }
}
