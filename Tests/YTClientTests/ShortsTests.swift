import XCTest
@testable import YTClient

final class ShortsTests: XCTestCase {
    private func video(_ id: String, seconds: Int) -> Video {
        Video(id: id, title: id, channel: "c", publishedAt: nil, durationSeconds: seconds, viewCount: nil, categoryID: nil)
    }

    func testShortsAreUpToThreeMinutes() {
        XCTAssertTrue(video("a", seconds: 1).isShort)
        XCTAssertTrue(video("b", seconds: 60).isShort)
        XCTAssertTrue(video("c", seconds: 180).isShort)
        XCTAssertFalse(video("d", seconds: 181).isShort)
    }

    func testLiveAndUnknownLengthAreNotShorts() {
        XCTAssertFalse(video("live", seconds: 0).isShort)
    }

    func testSplitKeepsOrderInBothGroups() {
        let all = [video("long1", seconds: 600), video("short1", seconds: 30),
                   video("long2", seconds: 900), video("short2", seconds: 150)]
        let (videos, shorts) = ShortsSplit.partition(all)
        XCTAssertEqual(videos.map(\.id), ["long1", "long2"])
        XCTAssertEqual(shorts.map(\.id), ["short1", "short2"])
    }
}

final class HideShortsTests: XCTestCase {
    private func video(_ id: String, seconds: Int) -> Video {
        Video(id: id, title: id, channel: "c", publishedAt: nil, durationSeconds: seconds, viewCount: nil, categoryID: nil)
    }

    func testShowingShortsKeepsThemInTheirOwnGroup() {
        let all = [video("long", seconds: 600), video("short", seconds: 30)]
        let (videos, shorts) = ShortsSplit.visible(all, hideShorts: false)
        XCTAssertEqual(videos.map(\.id), ["long"])
        XCTAssertEqual(shorts.map(\.id), ["short"])
    }

    func testHidingShortsDropsThemEntirely() {
        let all = [video("long", seconds: 600), video("short", seconds: 30)]
        let (videos, shorts) = ShortsSplit.visible(all, hideShorts: true)
        XCTAssertEqual(videos.map(\.id), ["long"])
        XCTAssertTrue(shorts.isEmpty)
    }
}
