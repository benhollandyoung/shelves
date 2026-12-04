import XCTest
@testable import YTClient

final class InterestChannelTests: XCTestCase {
    private func profile(channels: [String] = []) -> InterestProfile {
        InterestProfile(interests: [
            Interest(id: "music", label: "Music theory", keywords: ["harmony"], weight: 0.8,
                     starterQuery: "harmony basics", channels: channels),
        ])
    }

    func testChannelAloneMatchesAnInterest() {
        let p = profile(channels: ["Tonal Academy"])
        XCTAssertEqual(p.bestMatch(title: "Episode 4", channel: "Tonal Academy")?.id, "music")
    }

    func testChannelMatchIgnoresCaseAndSpaces() {
        let p = profile(channels: ["  tonal academy "])
        XCTAssertEqual(p.bestMatch(title: "Episode 4", channel: "Tonal Academy")?.id, "music")
    }

    func testKeywordStillMatchesWhenChannelDoesNot() {
        let p = profile(channels: ["Tonal Academy"])
        XCTAssertEqual(p.bestMatch(title: "Harmony in practice", channel: "Someone Else")?.id, "music")
    }

    func testUnrelatedVideoDoesNotMatch() {
        let p = profile(channels: ["Tonal Academy"])
        XCTAssertNil(p.bestMatch(title: "Cooking pasta", channel: "Kitchen"))
    }

    func testDisabledInterestIgnoresItsChannels() {
        var p = profile(channels: ["Tonal Academy"])
        p.interests[0].enabled = false
        XCTAssertNil(p.bestMatch(title: "Episode 4", channel: "Tonal Academy"))
    }

    func testOldInterestFilesWithoutChannelsStillLoad() throws {
        let legacy = """
        {"id":"old","label":"Old","keywords":["x"],"weight":0.5,"starterQuery":"x","enabled":true}
        """
        let interest = try JSONDecoder().decode(Interest.self, from: Data(legacy.utf8))
        XCTAssertEqual(interest.channels, [])
        XCTAssertEqual(interest.label, "Old")
    }
}

final class InterestEditingTests: XCTestCase {
    func testUpsertAddsThenReplaces() {
        var p = InterestProfile(interests: [])
        let id = "new"
        p.upsert(Interest(id: id, label: "First", keywords: ["a"], weight: 0.5, starterQuery: "a"))
        p.upsert(Interest(id: id, label: "Renamed", keywords: ["a", "b"], weight: 0.9, starterQuery: "b"))
        XCTAssertEqual(p.interests.count, 1)
        XCTAssertEqual(p.interests[0].label, "Renamed")
        XCTAssertEqual(p.interests[0].keywords, ["a", "b"])
    }

    func testRemoveDeletesOnlyThatInterest() {
        var p = InterestProfile.seed
        let before = p.interests.count
        p.remove("maths")
        XCTAssertEqual(p.interests.count, before - 1)
        XCTAssertNil(p.interests.first { $0.id == "maths" })
    }

    func testAddChannelIsIdempotentAndTrimmed() {
        var p = InterestProfile.seed
        p.addChannel("  Tonal Academy ", to: "maths")
        p.addChannel("tonal academy", to: "maths")
        let channels = p.interests.first { $0.id == "maths" }?.channels
        XCTAssertEqual(channels, ["Tonal Academy"])
    }

    func testRemoveChannel() {
        var p = InterestProfile.seed
        p.addChannel("Tonal Academy", to: "maths")
        p.removeChannel("Tonal Academy", from: "maths")
        XCTAssertEqual(p.interests.first { $0.id == "maths" }?.channels, [])
    }

    func testKeywordParsingSplitsAndDropsBlanks() {
        XCTAssertEqual(Interest.parseList("linear algebra,  proof , ,calculus"), ["linear algebra", "proof", "calculus"])
    }
}

final class BreakdownTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = 2
        return c
    }()

    private func at(day: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: 7 + day, hour: 12))!
    }

    private func session(_ seconds: Int, title: String, channel: String = "c", folder: Folder.ID? = nil) -> WatchSession {
        WatchSession(videoID: UUID().uuidString, title: title, channel: channel, folderID: folder, startedAt: at(day: 0), seconds: seconds)
    }

    func testInterestBreakdownGroupsByMatchAndKeepsUnmatched() {
        var p = InterestProfile.seed
        p.addChannel("Tonal Academy", to: "maths")
        let sessions = [
            session(600, title: "Proof techniques"),
            session(300, title: "Anything", channel: "Tonal Academy"),
            session(100, title: "Cooking pasta"),
        ]
        let review = WeeklyReview.make(sessions: sessions, containing: at(day: 0), interests: p, folderNames: [:], calendar: cal)
        XCTAssertEqual(review.interestTotals.map(\.name), ["Mathematics", "Unmatched"])
        XCTAssertEqual(review.interestTotals.first?.seconds, 900)
        XCTAssertEqual(review.interestTotals.last?.seconds, 100)
    }

    func testShelfBreakdownStillWorks() {
        let shelf = UUID()
        let review = WeeklyReview.make(sessions: [session(400, title: "x", folder: shelf)], containing: at(day: 0),
                                       interests: .seed, folderNames: [shelf: "Maths shelf"], calendar: cal)
        XCTAssertEqual(review.folderTotals.map(\.name), ["Maths shelf"])
    }
}
