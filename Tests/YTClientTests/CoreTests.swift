import XCTest
@testable import YTClient

final class DurationTests: XCTestCase {
    func testParsesHoursMinutesSeconds() {
        XCTAssertEqual(parseISODuration("PT1H2M3S"), 3723)
    }
    func testParsesSecondsOnly() {
        XCTAssertEqual(parseISODuration("PT45S"), 45)
    }
    func testParsesMinutesOnly() {
        XCTAssertEqual(parseISODuration("PT10M"), 600)
    }
    func testLiveStreamIsZero() {
        XCTAssertEqual(parseISODuration("P0D"), 0)
    }
    func testFormatsDurations() {
        XCTAssertEqual(formatDuration(3723), "1:02:03")
        XCTAssertEqual(formatDuration(65), "1:05")
        XCTAssertEqual(formatDuration(0), "LIVE")
    }
    func testFormatsMinutesForReview() {
        XCTAssertEqual(formatMinutes(90), "2m")
        XCTAssertEqual(formatMinutes(3900), "1h 5m")
    }
}

final class FilterTests: XCTestCase {
    private func video(seconds: Int) -> Video {
        Video(id: "x", title: "t", channel: "c", publishedAt: nil, durationSeconds: seconds, viewCount: nil, categoryID: nil)
    }

    func testDefaultFiltersAreEducationWithCaptions() {
        let f = SearchFilters()
        XCTAssertEqual(f.category, .education)
        XCTAssertTrue(f.requireCaptions)
        XCTAssertEqual(f.order, .relevance)
    }

    func testUnderFourMinuteBoundaryIsInclusive() {
        var f = SearchFilters()
        f.length = .underFourMin
        XCTAssertTrue(f.accepts(video(seconds: 240)))
        XCTAssertFalse(f.accepts(video(seconds: 241)))
    }

    func testHourPlusRejectsShorterVideos() {
        var f = SearchFilters()
        f.length = .hourPlus
        XCTAssertFalse(f.accepts(video(seconds: 3599)))
        XCTAssertTrue(f.accepts(video(seconds: 3600)))
    }

    func testRecencyCutoffs() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertNil(Recency.any.cutoff(from: now))
        let week = Recency.week.cutoff(from: now)!
        XCTAssertEqual(now.timeIntervalSince(week), 7 * 86_400, accuracy: 1)
    }
}

final class InterestTests: XCTestCase {
    let profile = TestInterests.profile

    func testMatchesGermanComprehensibleInput() {
        XCTAssertEqual(profile.bestMatch("German comprehensible input A2 Lesson 4")?.id, "german")
    }

    func testMatchesWholeWordsOnly() {
        // "math" must not fire inside "mathematical".
        XCTAssertNil(profile.bestMatch("A gentle mathematical history"))
        XCTAssertEqual(profile.bestMatch("Maths lecture on proof")?.id, "maths")
    }

    func testBestMatchPrefersHigherWeight() {
        // "statistics" (stats-ml, 0.8) and "math" (maths, 0.9) both match.
        XCTAssertEqual(profile.bestMatch("Statistics and math basics")?.id, "maths")
    }

    func testDisabledInterestsDoNotMatch() {
        var p = profile
        for i in p.interests.indices where p.interests[i].id == "german" { p.interests[i].enabled = false }
        XCTAssertNil(p.bestMatch("German comprehensible input"))
    }

    func testStartersAreStrongestFirst() {
        XCTAssertEqual(profile.starters.first?.id, "german")
    }

    func testSeedHasNoEmptyKeywords() {
        for interest in profile.interests {
            XCTAssertFalse(interest.keywords.isEmpty, interest.id)
            XCTAssertFalse(interest.keywords.contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }, interest.id)
        }
    }
}

final class PaletteTests: XCTestCase {
    func testWhiteIsFullLuminance() {
        XCTAssertEqual(Palette.luminance(0xFFFFFF), 1, accuracy: 0.001)
    }

    func testAccentMeetsAANormalTextOnBothSurfaces() {
        XCTAssertGreaterThanOrEqual(Palette.contrast(Palette.accentLight, Palette.surfaceLight), 4.5)
        XCTAssertGreaterThanOrEqual(Palette.contrast(Palette.accentDark, Palette.surfaceDark), 4.5)
    }
}

final class FolderColorTests: XCTestCase {
    func testEveryFolderColourHasReadableText() {
        for color in FolderColor.allCases {
            XCTAssertGreaterThanOrEqual(Palette.contrast(Palette.readableText(on: color.hex), color.hex), 4.5, "\(color)")
        }
    }
}
