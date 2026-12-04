import Foundation

enum GeminiError: LocalizedError {
    case missingKey
    case api(status: Int, message: String)
    case noText

    var errorDescription: String? {
        switch self {
        case .missingKey: "Add a Gemini API key in Settings (⌘,)."
        case .api(let status, let message) where status == 404:
            "Gemini couldn't find the model (\(message)). Check the Model setting in Settings → Explanations."
        case .api(let status, let message): "Gemini error \(status): \(message)"
        case .noText: "Gemini returned no explanation. Try again."
        }
    }
}

/// Which language explanations are written in.
enum ExplainLanguageMode: String, CaseIterable, Identifiable {
    case english
    case target

    var id: Self { self }

    var label: String {
        switch self {
        case .english: "English"
        case .target: "The video's language (detected)"
        }
    }
}

enum ExplainLanguage {
    /// English, or the language the video is in as detected from its transcript.
    /// Falls back to English when detection finds nothing.
    static func resolve(mode: ExplainLanguageMode, detected: String?) -> String {
        guard mode == .target, let detected else { return "English" }
        return detected
    }
}

/// The prompt sent with a highlighted phrase.
enum GeminiPrompt {
    static func build(selection: String, context: String, language: String) -> String {
        """
        You are a patient tutor helping someone learn a language from a video transcript, an article or a document.
        Explain the highlighted text for a learner. Write the explanation in \(language).
        Use three short sections with these headings: Meaning, Grammar, Translation.
        Under Grammar, name any tense, mood, case, gender, word order or idiom that matters for this phrase.
        Keep it under 150 words. Plain text, no Markdown.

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
    static let defaultModel = "gemini-3.5-flash-lite"
    /// Models Google has retired. A saved setting naming one of these is replaced with the default.
    static let retiredModels: Set<String> = ["gemini-2.5-flash"]

    let apiKey: String
    let model: String

    func explain(selection: String, context: String, language: String) async throws -> String {
        guard !apiKey.isEmpty else { throw GeminiError.missingKey }
        let name = model.trimmingCharacters(in: .whitespaces).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? model
        guard let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(name):generateContent") else {
            throw GeminiError.api(status: 0, message: "the model name \"\(model)\" isn't valid")
        }
        var request = URLRequest(url: endpoint)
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

/// Pulls the parts of an explanation the flashcard exporter needs.
enum ExplanationText {
    /// The text under "Translation:", up to the next section heading, or nil when there is none.
    /// The text under "Grammar:", up to the next section heading, or nil when there is none.
    static func grammar(in text: String) -> String? {
        let lines = text.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { isNamedHeading($0, "Grammar") }) else { return nil }
        var parts: [String] = []
        let head = lines[start].trimmingCharacters(in: .whitespaces)
        let inline = head.dropFirst("Grammar".count).drop(while: { $0 == ":" || $0 == " " })
        if !inline.isEmpty { parts.append(String(inline)) }
        for line in lines[(start + 1)...] {
            if isNamedHeading(line, "Meaning") || isNamedHeading(line, "Translation") { break }
            let t = line.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { parts.append(t) }
        }
        let result = parts.joined(separator: "\n")
        return result.isEmpty ? nil : result
    }

    private static func isNamedHeading(_ line: String, _ word: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.lowercased().hasPrefix(word.lowercased()) else { return false }
        let rest = t.dropFirst(word.count)
        return rest.isEmpty || rest.first == ":" || rest.first == " "
    }

    static func translation(in text: String) -> String? {
        let lines = text.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { isHeading($0, "Translation") }) else { return nil }
        var parts: [String] = []
        let head = lines[start].trimmingCharacters(in: .whitespaces)
        let inline = head.dropFirst("Translation".count).drop(while: { $0 == ":" || $0 == " " })
        if !inline.isEmpty { parts.append(String(inline)) }
        for line in lines[(start + 1)...] {
            if isHeading(line, "Meaning") || isHeading(line, "Grammar") { break }
            let t = line.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { parts.append(t) }
        }
        let result = parts.joined(separator: "\n")
        return result.isEmpty ? nil : result
    }

    private static func isHeading(_ line: String, _ word: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.lowercased().hasPrefix(word.lowercased()) else { return false }
        let rest = t.dropFirst(word.count)
        return rest.isEmpty || rest.first == ":" || rest.first == " " || rest.first == "\n"
    }
}

/// Checks on a selected phrase.
enum PhraseCheck {
    static let longThreshold = 12

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }

    /// Long selections get vaguer explanations, so the UI suggests a shorter phrase.
    static func isLong(_ text: String) -> Bool {
        wordCount(text) > longThreshold
    }
}

/// A key press in the transcript that the explain flow may use.
enum ExplainKey: Equatable {
    case returnKey
    case escape
    case character(Character)
}

/// What a key press in the explain flow does.
enum ExplainAction: Equatable {
    case explain
    case makeFlashcard
    case saveVocabulary
    case close
}

/// Maps keys to explain actions. Return explains a selection. Escape closes an open explanation.
/// F and S make a flashcard or save to vocabulary, but only while an explanation is open.
enum ExplainShortcut {
    static func action(for key: ExplainKey, hasSelection: Bool, popoverOpen: Bool) -> ExplainAction? {
        switch key {
        case .returnKey:
            return hasSelection ? .explain : nil
        case .escape:
            return popoverOpen ? .close : nil
        case .character(let c):
            guard popoverOpen else { return nil }
            switch String(c).lowercased() {
            case "f": return .makeFlashcard
            case "s": return .saveVocabulary
            default: return nil
            }
        }
    }
}

/// The phrase and explanation as the user leaves them in the explanation card, ready to save.
/// Nil when either is empty, because a card needs both.
enum ExplainCardText {
    static func cleaned(front: String, back: String) -> (front: String, back: String)? {
        let f = front.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = back.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !f.isEmpty, !b.isEmpty else { return nil }
        return (f, b)
    }
}
