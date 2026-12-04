import Foundation

/// One thing the user studies or enjoys, with the words that identify it in titles and channels.
struct Interest: Identifiable, Codable, Hashable {
    var id: String
    var label: String
    var keywords: [String]
    var weight: Double
    var starterQuery: String
    var enabled: Bool = true
}

/// The user's interests. Stored as topic labels and keywords only: no chat text is kept.
struct InterestProfile: Codable, Equatable {
    var interests: [Interest]

    var enabled: [Interest] { interests.filter(\.enabled) }

    /// Enabled interests whose keywords appear as whole words in the text.
    func matches(_ text: String) -> [Interest] {
        enabled.filter { interest in interest.keywords.contains { Self.contains($0, in: text) } }
    }

    /// The highest-weight enabled interest that matches the text.
    func bestMatch(_ text: String) -> Interest? {
        matches(text).max { $0.weight < $1.weight }
    }

    /// Ranking score used to order Learn results. Zero means no interest matched.
    func score(_ text: String) -> Double {
        bestMatch(text)?.weight ?? 0
    }

    /// Starter searches for the Desk, strongest interests first.
    var starters: [Interest] {
        enabled.sorted { $0.weight > $1.weight }
    }

    static func contains(_ keyword: String, in text: String) -> Bool {
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: keyword) + "\\b"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Starting interests for a new install. Edit them in Settings. Keywords are kept specific so they
    /// don't fire on everyday words.
    static let seed = InterestProfile(interests: [
        Interest(id: "science", label: "Science", keywords: ["physics", "chemistry", "biology", "astronomy"],
                 weight: 0.8, starterQuery: "science lecture"),
        Interest(id: "maths", label: "Mathematics", keywords: ["maths", "mathematics", "math", "calculus", "linear algebra", "probability", "proof"],
                 weight: 0.9, starterQuery: "maths lecture"),
        Interest(id: "languages", label: "Languages", keywords: ["language", "grammar", "vocabulary", "comprehensible input"],
                 weight: 1.0, starterQuery: "language lesson"),
        Interest(id: "history", label: "History", keywords: ["history", "historian"],
                 weight: 0.7, starterQuery: "history documentary"),
        Interest(id: "programming", label: "Programming", keywords: ["programming", "python", "swift", "software"],
                 weight: 0.7, starterQuery: "programming tutorial"),
        Interest(id: "literature", label: "Literature & audiobooks", keywords: ["audiobook", "novel", "poetry"],
                 weight: 0.6, starterQuery: "audiobook classic"),
    ])
}
