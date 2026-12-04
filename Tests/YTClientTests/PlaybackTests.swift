import XCTest
@testable import YTClient

final class ResumeRuleTests: XCTestCase {
    func testNoSavedPositionStartsAtZero() {
        XCTAssertNil(resumePoint(saved: nil, duration: 600))
    }

    func testTinyPositionsAreNotResumed() {
        XCTAssertNil(resumePoint(saved: 9, duration: 600))
    }

    func testResumesFromSavedSecond() {
        XCTAssertEqual(resumePoint(saved: 754.4, duration: 1200), 754)
    }

    func testFinishedVideosStartOver() {
        XCTAssertNil(resumePoint(saved: 590, duration: 600))
    }

    func testUnknownDurationStillResumes() {
        XCTAssertEqual(resumePoint(saved: 120, duration: 0), 120)
    }
}

@MainActor
final class PlaybackStoreTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private var url: URL { dir.appendingPathComponent("playback.json") }

    func testPositionPersists() {
        let store = PlaybackStore(url: url)
        store.record(videoID: "abc", seconds: 333, duration: 900)
        XCTAssertEqual(PlaybackStore(url: url).position(for: "abc"), 333)
    }

    func testRecordingNearTheEndForgetsThePosition() {
        let store = PlaybackStore(url: url)
        store.record(videoID: "abc", seconds: 100, duration: 900)
        store.record(videoID: "abc", seconds: 890, duration: 900)
        XCTAssertNil(store.position(for: "abc"))
    }

    func testZeroSecondsIsIgnored() {
        let store = PlaybackStore(url: url)
        store.record(videoID: "abc", seconds: 0, duration: 900)
        XCTAssertNil(store.position(for: "abc"))
    }

    func testClearRemovesPosition() {
        let store = PlaybackStore(url: url)
        store.record(videoID: "abc", seconds: 200, duration: 900)
        store.clear("abc")
        XCTAssertNil(PlaybackStore(url: url).position(for: "abc"))
    }

    func testSmallMovesAreThrottledUntilFlush() {
        let store = PlaybackStore(url: url)
        store.record(videoID: "abc", seconds: 100, duration: 900)
        store.record(videoID: "abc", seconds: 102, duration: 900)
        XCTAssertEqual(PlaybackStore(url: url).position(for: "abc"), 100)
        store.flush()
        XCTAssertEqual(PlaybackStore(url: url).position(for: "abc"), 102)
    }
}
