import XCTest
@testable import YTClient

final class LibraryTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func video(_ id: String) -> Video {
        Video(id: id, title: "Title \(id)", channel: "Channel", publishedAt: nil, durationSeconds: 600, viewCount: 10, categoryID: "27")
    }

    func testFirstLaunchStartsWithNoShelves() {
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        XCTAssertTrue(lib.folders.isEmpty)
    }

    func testSaveIsIdempotentPerFolder() {
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        let id = lib.createFolder(named: "A")
        lib.save(video("a"), to: id)
        lib.save(video("a"), to: id)
        XCTAssertEqual(lib.folder(id)?.videos.count, 1)
    }

    func testSavesNewestFirst() {
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        let id = lib.createFolder(named: "A")
        lib.save(video("a"), to: id)
        lib.save(video("b"), to: id)
        XCTAssertEqual(lib.folder(id)?.videos.map(\.id), ["b", "a"])
    }

    func testPersistsAcrossInstances() {
        let url = dir.appendingPathComponent("library.json")
        let first = Library(url: url)
        let id = first.createFolder(named: "Stoic lectures", symbol: "book", color: .green)
        first.save(video("q"), to: id)

        let second = Library(url: url)
        XCTAssertEqual(second.folder(id)?.name, "Stoic lectures")
        XCTAssertEqual(second.folder(id)?.color, .green)
        XCTAssertEqual(second.folder(id)?.videos.map(\.id), ["q"])
    }

    func testFolderIDsContainingVideo() {
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        let a = lib.createFolder(named: "A"), b = lib.createFolder(named: "B")
        lib.save(video("v"), to: a)
        lib.save(video("v"), to: b)
        XCTAssertEqual(lib.folderIDs(containing: "v"), [a, b])
        XCTAssertTrue(lib.folderIDs(containing: "missing").isEmpty)
    }

    func testRemoveAndDelete() {
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        let id = lib.createFolder(named: "A")
        lib.save(video("a"), to: id)
        lib.remove("a", from: id)
        XCTAssertEqual(lib.folder(id)?.videos.count, 0)
        lib.deleteFolder(id)
        XCTAssertNil(lib.folder(id))
    }
}

final class ViewingLogTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func session(seconds: Int, at date: Date = Date()) -> WatchSession {
        WatchSession(videoID: "v", title: "t", channel: "c", folderID: nil, startedAt: date, seconds: seconds)
    }

    func testIgnoresEmptySessions() {
        let log = ViewingLog(url: dir.appendingPathComponent("viewing.json"))
        log.record(session(seconds: 0))
        XCTAssertTrue(log.data.sessions.isEmpty)
    }

    func testPersistsSessionsAndReflections() {
        let url = dir.appendingPathComponent("viewing.json")
        let log = ViewingLog(url: url)
        log.record(session(seconds: 120))
        log.setReflection("Learned the subjunctive", forWeek: "2026-11-30")

        let reloaded = ViewingLog(url: url)
        XCTAssertEqual(reloaded.data.sessions.count, 1)
        XCTAssertEqual(reloaded.data.reflections["2026-11-30"], "Learned the subjunctive")
    }

    func testOldSessionsWithAModeFieldStillLoad() throws {
        // Files written before modes were removed still carry a "mode" key. It is ignored.
        let url = dir.appendingPathComponent("viewing.json")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let legacy = """
        {"sessions":[{"id":"8E1C6B7A-2F0E-4B8E-9A55-000000000002","videoID":"v","title":"t","channel":"c","mode":"brainrot","startedAt":"2026-12-01T10:00:00Z","seconds":90}],"reflections":{}}
        """
        try legacy.write(to: url, atomically: true, encoding: .utf8)
        let log = ViewingLog(url: url)
        XCTAssertEqual(log.data.sessions.map(\.seconds), [90])
    }
}

final class WeeklyReviewTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = 2
        return c
    }()

    private func at(day: Int) -> Date {
        // 2026-12-07 is a Monday in UTC.
        cal.date(from: DateComponents(year: 2026, month: 12, day: 7 + day, hour: 12))!
    }

    private func session(seconds: Int, day: Int, title: String = "x", folder: Folder.ID? = nil) -> WatchSession {
        WatchSession(videoID: UUID().uuidString, title: title, channel: "c", folderID: folder, startedAt: at(day: day), seconds: seconds)
    }

    func testTotalsAndDaysForWeek() {
        let sessions = [
            session(seconds: 1200, day: 0, title: "German comprehensible input"),
            session(seconds: 600, day: 1),
            session(seconds: 600, day: 6, title: "Random cooking"),
        ]
        let review = WeeklyReview.make(sessions: sessions, containing: at(day: 2), interests: TestInterests.profile, folderNames: [:], calendar: cal)
        XCTAssertEqual(review.totalSeconds, 2400)
        XCTAssertEqual(review.days.count, 7)
        XCTAssertEqual(review.days[0].seconds, 1200)
        XCTAssertEqual(review.days[1].seconds, 600)
        XCTAssertEqual(review.activeDays, 3)
    }

    func testExcludesSessionsOutsideTheWeek() {
        let lastWeek = WatchSession(videoID: "old", title: "t", channel: "c", folderID: nil,
                                    startedAt: at(day: -3), seconds: 9999)
        let review = WeeklyReview.make(sessions: [lastWeek], containing: at(day: 2), interests: TestInterests.profile, folderNames: [:], calendar: cal)
        XCTAssertEqual(review.totalSeconds, 0)
    }

    func testInterestCoverageIsShareOfWatchTime() {
        let sessions = [
            session(seconds: 600, day: 0, title: "German comprehensible input"),
            session(seconds: 600, day: 0, title: "Cooking pasta"),
        ]
        let review = WeeklyReview.make(sessions: sessions, containing: at(day: 0), interests: TestInterests.profile, folderNames: [:], calendar: cal)
        XCTAssertEqual(review.interestCoverage, 0.5, accuracy: 0.001)
    }

    func testFolderTotalsUseNamesAndSearchFallback() {
        let folder = UUID()
        let sessions = [
            session(seconds: 300, day: 0, folder: folder),
            session(seconds: 500, day: 0),
        ]
        let review = WeeklyReview.make(sessions: sessions, containing: at(day: 0), interests: TestInterests.profile, folderNames: [folder: "Maths"], calendar: cal)
        XCTAssertEqual(review.folderTotals.map(\.name), ["Search", "Maths"])
        XCTAssertEqual(review.folderTotals.first?.seconds, 500)
    }

    func testEmptyWeekGetsStartingSuggestion() {
        let suggestions = WeeklyReview.makeSuggestions(total: 0, coverage: 0)
        XCTAssertEqual(suggestions.count, 1)
        XCTAssertTrue(suggestions[0].contains("Nothing watched"))
    }

    func testLowInterestCoverageSuggestsWidening() {
        let suggestions = WeeklyReview.makeSuggestions(total: 1000, coverage: 0.2)
        XCTAssertTrue(suggestions.contains { $0.contains("Only 20%") })
    }

    func testSuggestionsCappedAtTwo() {
        XCTAssertLessThanOrEqual(WeeklyReview.makeSuggestions(total: 1000, coverage: 0).count, 2)
    }

    func testWeekKeyIsStableWithinAWeek() {
        XCTAssertEqual(WeeklyReview.weekKey(containing: at(day: 0), calendar: cal), WeeklyReview.weekKey(containing: at(day: 5), calendar: cal))
        XCTAssertNotEqual(WeeklyReview.weekKey(containing: at(day: 0), calendar: cal), WeeklyReview.weekKey(containing: at(day: 8), calendar: cal))
    }
}

/// Fake searcher for SearchModel tests. Counts calls and returns canned videos.
final class FakeSearcher: VideoSearching, @unchecked Sendable {
    var calls = 0
    var videos: [Video]
    var error: Error?

    init(videos: [Video] = []) { self.videos = videos }

    func search(_ query: String, filters: SearchFilters) async throws -> [Video] {
        calls += 1
        if let error { throw error }
        return videos
    }
}

@MainActor
final class SearchModelTests: XCTestCase {
    private func video(_ id: String, _ title: String) -> Video {
        Video(id: id, title: title, channel: "c", publishedAt: nil, durationSeconds: 600, viewCount: nil, categoryID: nil)
    }

    func testEmptyQueryMakesNoRequest() async {
        let fake = FakeSearcher()
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        await model.search("   ")
        XCTAssertEqual(fake.calls, 0)
    }

    func testRepeatSearchUsesCache() async {
        let fake = FakeSearcher(videos: [video("1", "one")])
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        await model.search("cats")
        await model.search("cats")
        XCTAssertEqual(fake.calls, 1)
        XCTAssertEqual(model.results.map(\.id), ["1"])
    }

    func testChangingFiltersBypassesCache() async {
        let fake = FakeSearcher(videos: [video("1", "one")])
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        await model.search("cats")
        model.filters.order = .date
        // Changing the order re-runs the search by itself. Wait for it, then searching again is served from cache.
        try? await Task.sleep(for: .milliseconds(200))
        await model.search("cats")
        XCTAssertEqual(fake.calls, 2)
    }

    func testInterestMatchesRankFirst() async {
        let fake = FakeSearcher(videos: [
            video("generic", "Top 10 cooking hacks"),
            video("german", "German comprehensible input, lesson 3"),
        ])
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        await model.search("lessons")
        XCTAssertEqual(model.results.map(\.id), ["german", "generic"])
        XCTAssertEqual(model.interest(for: model.results[0])?.id, "german")
    }

    func testNonMatchingResultsKeepAPIOrder() async {
        let fake = FakeSearcher(videos: [
            video("a", "Top 10 cooking hacks"),
            video("b", "Garden tour"),
        ])
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        await model.search("anything")
        XCTAssertEqual(model.results.map(\.id), ["a", "b"])
    }

    func testErrorIsReportedAndResultsCleared() async {
        let fake = FakeSearcher()
        fake.error = YTError.missingKey
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        await model.search("anything")
        XCTAssertNotNil(model.errorMessage)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertFalse(model.isLoading)
    }

    func testCloseResultsReturnsToDesk() async {
        let fake = FakeSearcher(videos: [video("1", "one")])
        let model = SearchModel(interests: TestInterests.profile, makeSearcher: { fake })
        await model.search("cats")
        XCTAssertTrue(model.hasSearched)
        model.closeResults()
        XCTAssertFalse(model.hasSearched)
        XCTAssertTrue(model.results.isEmpty)
    }
}
