import Foundation
import Observation

/// Anything that can turn a query and filters into videos. The YouTube client is one; tests use a fake.
protocol VideoSearching {
    func search(_ query: String, filters: SearchFilters) async throws -> [Video]
}

extension YouTubeAPI: VideoSearching {}

@Observable
@MainActor
final class SearchModel {
    var query = ""
    /// Changing a filter that the API uses re-runs the current search. Hide Shorts is applied locally and doesn't.
    var filters = SearchFilters() {
        didSet {
            guard hasSearched, !query.isEmpty, requestKey(oldValue) != requestKey(filters) else { return }
            Task { await search(query) }
        }
    }
    var interests: InterestProfile

    private(set) var results: [Video] = []
    private(set) var hasSearched = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    /// Cached per query and filters, so repeat searches don't spend API quota.
    private var cache: [String: [Video]] = [:]
    private let makeSearcher: () -> any VideoSearching

    init(interests: InterestProfile = .seed, makeSearcher: @escaping () -> any VideoSearching) {
        self.interests = interests
        self.makeSearcher = makeSearcher
    }

    func search(_ text: String) async {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        query = q
        hasSearched = true

        let key = "\(q)|\(String(describing: filters))"
        if let cached = cache[key] {
            results = rank(cached)
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let videos = try await makeSearcher().search(q, filters: filters)
            cache[key] = videos
            results = rank(videos)
        } catch {
            results = []
            errorMessage = error.localizedDescription
        }
    }

    /// Interest matches first. Other results keep the API's order (stable).
    func rank(_ videos: [Video]) -> [Video] {
        return videos.enumerated().sorted { a, b in
            let sa = interests.score(a.element.searchableText)
            let sb = interests.score(b.element.searchableText)
            if sa != sb { return sa > sb }
            return a.offset < b.offset
        }.map(\.element)
    }

    func interest(for video: Video) -> Interest? {
        interests.bestMatch(video.searchableText)
    }

    /// Leaves the results view and returns to the Desk. Cached results stay cached.
    func closeResults() {
        hasSearched = false
        results = []
        errorMessage = nil
        query = ""
    }

    /// The filters the API sees: Hide Shorts is left out, since it doesn't change the request.
    private func requestKey(_ f: SearchFilters) -> SearchFilters {
        var copy = f
        copy.hideShorts = false
        return copy
    }
}
