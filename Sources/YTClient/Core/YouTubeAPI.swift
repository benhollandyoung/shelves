import Foundation

enum YTError: LocalizedError {
    case missingKey
    case api(status: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .missingKey: "Add a YouTube Data API key in Settings (⌘,)."
        case .api(let status, let message): "YouTube API error \(status): \(message)"
        }
    }
}

/// Minimal client for the official YouTube Data API v3. No login, no OAuth, just an API key.
/// Playback is NOT done here: the player uses YouTube's embed, which is the sanctioned route.
struct YouTubeAPI {
    let apiKey: String
    /// When set, every request is counted against the daily quota, whether or not it succeeds.
    var quota: QuotaMeter? = nil
    private let base = URL(string: "https://www.googleapis.com/youtube/v3/")!

    func search(_ query: String, filters: SearchFilters) async throws -> [Video] {
        guard !apiKey.isEmpty else { throw YTError.missingKey }

        let params = Self.queryItems(query: query, filters: filters)

        // search.list costs 100 quota units; videos.list costs 1. Keep the search count low.
        let hits: SearchResponse = try await get("search", params)
        let ids = hits.items.compactMap(\.id.videoId)
        guard !ids.isEmpty else { return [] }

        let details: VideosResponse = try await get("videos", [
            .init(name: "part", value: "snippet,contentDetails,statistics"),
            .init(name: "id", value: ids.joined(separator: ",")),
        ])
        // videos.list doesn't preserve search order, so restore it.
        let byID = Dictionary(details.items.map { ($0.id, $0.video) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byID[$0] }.filter(filters.accepts)
    }

    /// Builds the search.list parameters. Pure, so it can be tested without the network.
    static func queryItems(query: String, filters: SearchFilters) -> [URLQueryItem] {
        var params: [URLQueryItem] = [
            .init(name: "part", value: "snippet"),
            .init(name: "type", value: "video"),
            .init(name: "maxResults", value: "50"),
            .init(name: "order", value: filters.order.rawValue),
        ]
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { params.append(.init(name: "q", value: text)) }
        if let language = filters.relevanceLanguage {
            params.append(.init(name: "relevanceLanguage", value: language))
        }
        if let channel = filters.channelID {
            params.append(.init(name: "channelId", value: channel))
        }
        if let cat = filters.category.apiID {
            params.append(.init(name: "videoCategoryId", value: cat))
        }
        if let cutoff = filters.recency.cutoff(from: Date()) {
            params.append(.init(name: "publishedAfter", value: ISO8601DateFormatter().string(from: cutoff)))
        }
        if filters.requireCaptions {
            params.append(.init(name: "videoCaption", value: "closedCaption"))
        }
        return params
    }

    func getJSON<T: Decodable>(_ path: String, _ query: [URLQueryItem]) async throws -> T {
        try await get(path, query)
    }

    private func get<T: Decodable>(_ path: String, _ query: [URLQueryItem]) async throws -> T {
        var comps = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        comps.queryItems = query + [.init(name: "key", value: apiKey)]

        // Count the attempt up front: Google charges for requests that reach the API.
        quota?.record(units: QuotaCost.units(forPath: path))
        let (data, response) = try await URLSession.shared.data(from: comps.url!)
        guard let http = response as? HTTPURLResponse else {
            throw YTError.api(status: -1, message: "no HTTP response")
        }
        guard http.statusCode == 200 else {
            let message = (try? JSONDecoder().decode(APIError.self, from: data))?.error.message ?? "unknown error"
            throw YTError.api(status: http.statusCode, message: message)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - Wire types

private struct APIError: Decodable {
    struct Body: Decodable { let message: String }
    let error: Body
}

private struct SearchResponse: Decodable {
    let items: [Hit]
    struct Hit: Decodable { let id: ID }
    struct ID: Decodable { let videoId: String? }
}

private struct VideosResponse: Decodable {
    let items: [Item]

    struct Item: Decodable {
        let id: String
        let snippet: Snippet
        let contentDetails: Details
        let statistics: Stats?

        struct Snippet: Decodable {
            let title: String
            let channelTitle: String
            let publishedAt: String
            let categoryId: String?
            let channelId: String?
        }
        struct Details: Decodable { let duration: String }
        struct Stats: Decodable { let viewCount: String? }

        var video: Video {
            Video(
                id: id,
                title: snippet.title,
                channel: snippet.channelTitle,
                publishedAt: ISO8601DateFormatter().date(from: snippet.publishedAt),
                durationSeconds: parseISODuration(contentDetails.duration),
                viewCount: statistics?.viewCount.flatMap(Int.init),
                categoryID: snippet.categoryId,
                channelID: snippet.channelId
            )
        }
    }
}

/// Parses ISO 8601 durations such as "PT1H2M3S" into seconds. Live streams report "P0D", which yields 0.
func parseISODuration(_ iso: String) -> Int {
    var total = 0
    var number = 0
    for ch in iso.dropFirst(2) { // drop "PT"
        if let digit = ch.wholeNumberValue {
            number = number * 10 + digit
            continue
        }
        switch ch {
        case "H": total += number * 3600
        case "M": total += number * 60
        case "S": total += number
        default: break
        }
        number = 0
    }
    return total
}

/// A channel found by name search.
struct ChannelCandidate: Equatable {
    let id: String
    let title: String
}

/// Chooses the channel that matches a name: an exact title match (ignoring case) first,
/// otherwise the search's top result.
func pickChannel(named name: String, from candidates: [ChannelCandidate]) -> String? {
    let wanted = name.trimmingCharacters(in: .whitespaces)
    if let exact = candidates.first(where: { $0.title.caseInsensitiveCompare(wanted) == .orderedSame }) {
        return exact.id
    }
    return candidates.first?.id
}

extension YouTubeAPI {
    /// Looks a channel up by name. One search, costing 100 quota units.
    func findChannelID(named name: String) async throws -> String? {
        guard !apiKey.isEmpty else { throw YTError.missingKey }
        let params: [URLQueryItem] = [
            .init(name: "part", value: "snippet"),
            .init(name: "type", value: "channel"),
            .init(name: "q", value: name),
            .init(name: "maxResults", value: "5"),
        ]
        let response: ChannelSearchResponse = try await getJSON("search", params)
        let candidates = response.items.compactMap { item -> ChannelCandidate? in
            guard let id = item.id.channelId else { return nil }
            return ChannelCandidate(id: id, title: item.snippet.channelTitle ?? item.snippet.title ?? "")
        }
        return pickChannel(named: name, from: candidates)
    }
}

struct ChannelSearchResponse: Decodable {
    let items: [Item]
    struct Item: Decodable {
        let id: ID
        let snippet: Snippet
    }
    struct ID: Decodable { let channelId: String? }
    struct Snippet: Decodable {
        let title: String?
        let channelTitle: String?
    }
}
