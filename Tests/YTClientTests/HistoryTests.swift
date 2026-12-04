import XCTest
@testable import YTClient

final class WatchHistoryTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func at(day: Int, hour: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func session(_ id: String, _ title: String, day: Int, hour: Int, seconds: Int) -> WatchSession {
        WatchSession(videoID: id, title: title, channel: "c", folderID: nil, startedAt: at(day: day, hour: hour), seconds: seconds)
    }

    func testGroupsByDayNewestFirst() {
        let days = WatchHistory.days(from: [
            session("a", "Old", day: 1, hour: 9, seconds: 60),
            session("b", "New", day: 3, hour: 9, seconds: 60),
        ], calendar: cal)
        XCTAssertEqual(days.map { cal.component(.day, from: $0.day) }, [3, 1])
    }

    func testMinuteChunksOfOneVideoCollapseIntoOneEntry() {
        let days = WatchHistory.days(from: [
            session("a", "Lecture", day: 2, hour: 10, seconds: 60),
            session("a", "Lecture", day: 2, hour: 10, seconds: 60),
            session("a", "Lecture", day: 2, hour: 11, seconds: 30),
        ], calendar: cal)
        XCTAssertEqual(days.count, 1)
        XCTAssertEqual(days[0].entries.count, 1)
        XCTAssertEqual(days[0].entries[0].seconds, 150)
    }

    func testSameVideoOnTwoDaysAppearsTwice() {
        let days = WatchHistory.days(from: [
            session("a", "Lecture", day: 2, hour: 10, seconds: 60),
            session("a", "Lecture", day: 3, hour: 10, seconds: 60),
        ], calendar: cal)
        XCTAssertEqual(days.reduce(0) { $0 + $1.entries.count }, 2)
    }

    func testEntriesInDayAreLatestFirst() {
        let days = WatchHistory.days(from: [
            session("a", "First", day: 2, hour: 8, seconds: 60),
            session("b", "Second", day: 2, hour: 20, seconds: 60),
        ], calendar: cal)
        XCTAssertEqual(days[0].entries.map(\.title), ["Second", "First"])
    }

    func testChannelIDIsCarriedIntoHistory() {
        var s = session("a", "Lecture", day: 2, hour: 10, seconds: 60)
        s.channelID = "UC42"
        let days = WatchHistory.days(from: [s], calendar: cal)
        XCTAssertEqual(days[0].entries[0].channelID, "UC42")
    }

    func testTitleComesFromTheLatestWatch() {
        let days = WatchHistory.days(from: [
            session("a", "Old title", day: 2, hour: 8, seconds: 60),
            session("a", "New title", day: 2, hour: 20, seconds: 60),
        ], calendar: cal)
        XCTAssertEqual(days[0].entries[0].title, "New title")
    }
}

@MainActor
final class ViewingHistoryEditTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func log() -> ViewingLog { ViewingLog(url: dir.appendingPathComponent("viewing.json")) }

    func testRemoveEntryOnlyRemovesThatVideosSessionsOnThatDay() {
        let log = log()
        let day2 = Date(timeIntervalSince1970: 1_700_000_000)
        let day3 = day2.addingTimeInterval(86_400)
        log.record(WatchSession(videoID: "a", title: "t", channel: "c", folderID: nil, startedAt: day2, seconds: 60))
        log.record(WatchSession(videoID: "a", title: "t", channel: "c", folderID: nil, startedAt: day3, seconds: 60))
        log.record(WatchSession(videoID: "b", title: "u", channel: "c", folderID: nil, startedAt: day2, seconds: 60))
        log.removeHistory(videoID: "a", onDayOf: day2, calendar: Calendar(identifier: .gregorian))
        XCTAssertEqual(log.data.sessions.count, 2)
        XCTAssertTrue(log.data.sessions.contains { $0.videoID == "a" && $0.startedAt == day3 })
    }

    func testClearHistoryRemovesEverythingButReflections() {
        let log = log()
        log.record(WatchSession(videoID: "a", title: "t", channel: "c", folderID: nil, startedAt: Date(), seconds: 60))
        log.setReflection("kept", forWeek: "2026-12-07")
        log.clearHistory()
        XCTAssertTrue(log.data.sessions.isEmpty)
        XCTAssertEqual(log.data.reflections["2026-12-07"], "kept")
    }
}
