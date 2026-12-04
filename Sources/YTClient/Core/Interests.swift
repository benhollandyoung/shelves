import Foundation

/// One thing the user studies or enjoys. A video matches by a keyword in its title or channel, or by
/// its channel being on the list. Channels are for sources you always want to count, whatever the title.
struct Interest: Identifiable, Codable, Hashable {
    var id: String
    var label: String
    var keywords: [String]
    var weight: Double
    var starterQuery: String
    var enabled: Bool = true
    var channels: [String] = []

    init(id: String, label: String, keywords: [String], weight: Double, starterQuery: String,
         enabled: Bool = true, channels: [String] = []) {
        self.id = id
        self.label = label
        self.keywords = keywords
        self.weight = weight
        self.starterQuery = starterQuery
        self.enabled = enabled
        self.channels = channels
    }

    /// Older files have no `channels` key, so it is optional on read.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        keywords = try c.decode([String].self, forKey: .keywords)
        weight = try c.decode(Double.self, forKey: .weight)
        starterQuery = try c.decode(String.self, forKey: .starterQuery)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        channels = try c.decodeIfPresent([String].self, forKey: .channels) ?? []
    }

    /// Splits a comma-separated field into clean entries.
    static func parseList(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

/// The user's interests. Stored as names, keywords and channels only.
struct InterestProfile: Codable, Equatable {
    var interests: [Interest]

    var enabled: [Interest] { interests.filter(\.enabled) }

    /// Enabled interests that a video matches, by keyword in the text or by channel.
    func matches(_ text: String) -> [Interest] {
        enabled.filter { interest in interest.keywords.contains { Self.contains($0, in: text) } }
    }

    func matches(title: String, channel: String) -> [Interest] {
        enabled.filter { interest in
            interest.keywords.contains { Self.contains($0, in: "\(title) \(channel)") }
                || interest.channels.contains { Self.sameChannel($0, channel) }
        }
    }

    /// The highest-weight enabled interest that matches the text.
    func bestMatch(_ text: String) -> Interest? {
        matches(text).max { $0.weight < $1.weight }
    }

    func bestMatch(title: String, channel: String) -> Interest? {
        matches(title: title, channel: channel).max { $0.weight < $1.weight }
    }

    /// Ranking score used to order results. Zero means no interest matched.
    func score(_ text: String) -> Double {
        bestMatch(text)?.weight ?? 0
    }

    /// Starter searches for the Desk, strongest interests first.
    var starters: [Interest] {
        enabled.sorted { $0.weight > $1.weight }
    }

    // MARK: Editing

    /// Adds the interest, or replaces the one with the same id.
    mutating func upsert(_ interest: Interest) {
        if let i = interests.firstIndex(where: { $0.id == interest.id }) {
            interests[i] = interest
        } else {
            interests.append(interest)
        }
    }

    mutating func remove(_ id: String) {
        interests.removeAll { $0.id == id }
    }

    mutating func addChannel(_ channel: String, to id: String) {
        let name = channel.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, let i = interests.firstIndex(where: { $0.id == id }),
              !interests[i].channels.contains(where: { Self.sameChannel($0, name) }) else { return }
        interests[i].channels.append(name)
    }

    mutating func removeChannel(_ channel: String, from id: String) {
        guard let i = interests.firstIndex(where: { $0.id == id }) else { return }
        interests[i].channels.removeAll { Self.sameChannel($0, channel) }
    }

    // MARK: Matching helpers

    static func contains(_ keyword: String, in text: String) -> Bool {
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: keyword) + "\\b"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func sameChannel(_ a: String, _ b: String) -> Bool {
        let x = a.trimmingCharacters(in: .whitespaces)
        let y = b.trimmingCharacters(in: .whitespaces)
        return !x.isEmpty && x.caseInsensitiveCompare(y) == .orderedSame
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
