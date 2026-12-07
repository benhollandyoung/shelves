import XCTest
@testable import YTClient

final class BrowseTests: XCTestCase {
    func testEveryLanguageHasAUniqueCode() {
        let codes = NativeLanguage.allCases.map(\.code)
        XCTAssertEqual(Set(codes).count, codes.count)
        XCTAssertTrue(codes.allSatisfy { $0.count == 2 })
    }

    func testEveryCategoryHasAWordInEveryLanguage() {
        for language in NativeLanguage.allCases {
            for category in ContentCategory.allCases {
                XCTAssertFalse(category.term(in: language).isEmpty, "\(category) in \(language)")
            }
        }
    }

    func testFrenchDocumentaryUsesTheFrenchWord() {
        XCTAssertEqual(ContentCategory.documentary.term(in: .french), "documentaire")
    }

    func testSearchSendsTheLanguageToTheAPI() {
        var f = SearchFilters(category: .any, order: .relevance, recency: .any, length: .any, requireCaptions: false)
        f.relevanceLanguage = "fr"
        let items = YouTubeAPI.queryItems(query: "documentaire", filters: f)
        XCTAssertEqual(items.first { $0.name == "relevanceLanguage" }?.value, "fr")
    }

    func testNoLanguageSendsNoParameter() {
        let items = YouTubeAPI.queryItems(query: "x", filters: SearchFilters())
        XCTAssertNil(items.first { $0.name == "relevanceLanguage" })
    }
}

@MainActor
final class FilterRerunTests: XCTestCase {
    private func video(_ id: String) -> Video {
        Video(id: id, title: id, channel: "c", publishedAt: nil, durationSeconds: 600, viewCount: nil, categoryID: nil)
    }

    func testChangingACategoryRerunsTheCurrentSearch() async {
        let fake = FakeSearcher(videos: [video("1")])
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        await model.search("documentaire")
        XCTAssertEqual(fake.calls, 1)
        model.filters.category = .music
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(fake.calls, 2)
    }

    func testHidingShortsDoesNotRerun() async {
        let fake = FakeSearcher(videos: [video("1")])
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        await model.search("documentaire")
        model.filters.hideShorts = true
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(fake.calls, 1)
    }

    func testChangingFiltersOnTheDeskDoesNotSearch() async {
        let fake = FakeSearcher()
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        model.filters.category = .music
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(fake.calls, 0)
    }
}
