import Foundation

/// A snapshot of a video's metadata. Folders store these so bookmarks work without re-searching.
struct Video: Identifiable, Codable, Hashable {
    let id: String
    var title: String
    var channel: String
    var publishedAt: Date?
    var durationSeconds: Int
    var viewCount: Int?
    var categoryID: String?
    /// YouTube's channel ID, when known. Used to open the channel page.
    var channelID: String? = nil

    var thumbnailURL: URL {
        URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg") ?? URL(fileURLWithPath: "/dev/null")
    }
    var searchableText: String { "\(title) \(channel)" }

    /// YouTube's Shorts are vertical videos up to three minutes long. The API doesn't flag them,
    /// so length is the test. Some short horizontal clips will count too.
    var isShort: Bool { durationSeconds > 0 && durationSeconds <= 180 }
}

/// Separates regular videos from Shorts, keeping each group in its original order.
enum ShortsSplit {
    static func partition(_ videos: [Video]) -> (videos: [Video], shorts: [Video]) {
        (videos.filter { !$0.isShort }, videos.filter(\.isShort))
    }

    /// The split for display. With `hideShorts`, Shorts are dropped rather than shown below.
    static func visible(_ videos: [Video], hideShorts: Bool) -> (videos: [Video], shorts: [Video]) {
        let split = partition(videos)
        return hideShorts ? (split.videos, []) : split
    }
}

/// What the player window plays: one video, or a folder as an auto-advancing queue.
struct PlaySession: Codable, Hashable {
    var title: String
    var videos: [Video]
    var folderID: Folder.ID?
}

enum Category: String, CaseIterable, Identifiable {
    case any, education, science, howto, entertainment, comedy, gaming, music, people
    var id: Self { self }

    /// YouTube `videoCategoryId`. Nil means any category.
    var apiID: String? {
        switch self {
        case .any: nil
        case .education: "27"
        case .science: "28"
        case .howto: "26"
        case .entertainment: "24"
        case .comedy: "23"
        case .gaming: "20"
        case .music: "10"
        case .people: "22"
        }
    }

    var label: String {
        switch self {
        case .any: "Any category"
        case .education: "Education"
        case .science: "Science & Tech"
        case .howto: "How-to"
        case .entertainment: "Entertainment"
        case .comedy: "Comedy"
        case .gaming: "Gaming"
        case .music: "Music"
        case .people: "People & Blogs"
        }
    }
}

enum Order: String, CaseIterable, Identifiable {
    case relevance, viewCount, date
    var id: Self { self }

    var label: String {
        switch self {
        case .relevance: "Relevance"
        case .viewCount: "Most viewed"
        case .date: "Newest"
        }
    }
}

enum Recency: String, CaseIterable, Identifiable {
    case any, day, week, month, year
    var id: Self { self }

    var label: String {
        switch self {
        case .any: "Any time"
        case .day: "Past 24 hours"
        case .week: "Past week"
        case .month: "Past month"
        case .year: "Past year"
        }
    }

    func cutoff(from now: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .any: nil
        case .day: calendar.date(byAdding: .day, value: -1, to: now)
        case .week: calendar.date(byAdding: .day, value: -7, to: now)
        case .month: calendar.date(byAdding: .month, value: -1, to: now)
        case .year: calendar.date(byAdding: .year, value: -1, to: now)
        }
    }
}

enum Length: String, CaseIterable, Identifiable {
    case any, underFourMin, fourToTwentyMin, twentyPlus, hourPlus
    var id: Self { self }

    var label: String {
        switch self {
        case .any: "Any length"
        case .underFourMin: "Under 4 min"
        case .fourToTwentyMin: "4–20 min"
        case .twentyPlus: "20+ min"
        case .hourPlus: "1 hour+"
        }
    }

    /// Inclusive bounds in seconds. Max nil means unbounded.
    var bounds: (min: Int, max: Int?) {
        switch self {
        case .any: (0, nil)
        case .underFourMin: (0, 240)
        case .fourToTwentyMin: (240, 1200)
        case .twentyPlus: (1200, nil)
        case .hourPlus: (3600, nil)
        }
    }
}

struct SearchFilters: Equatable {
    var category: Category = .any
    var order: Order = .relevance
    var recency: Recency = .any
    var length: Length = .any
    var requireCaptions = true
    /// Set when browsing one channel. Not offered in the filter bar.
    var channelID: String? = nil
    /// Client-side: drops Shorts from the results. Not sent to the API.
    var hideShorts = false
    /// Biases results towards videos in this language (ISO 639-1). Nil for any language.
    var relevanceLanguage: String? = nil

    func accepts(_ video: Video) -> Bool {
        let b = length.bounds
        return video.durationSeconds >= b.min && (b.max.map { video.durationSeconds <= $0 } ?? true)
    }
}

func formatDuration(_ seconds: Int) -> String {
    guard seconds > 0 else { return "LIVE" }
    let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

func formatMinutes(_ seconds: Int) -> String {
    let minutes = Int((Double(seconds) / 60).rounded())
    if minutes >= 60 { return "\(minutes / 60)h \(minutes % 60)m" }
    return "\(minutes)m"
}

/// A channel to browse. `id` is nil when we only know the name, such as a channel typed into an interest.
struct ChannelRef: Hashable, Codable {
    var name: String
    var id: String?

    var youTubeURL: URL? {
        guard let id else { return nil }
        return URL(string: "https://www.youtube.com/channel/\(id)")
    }
}
