import XCTest
@testable import YTClient

final class PlayerFeatureFollowTests: XCTestCase {
    private let lines = [
        TranscriptLine(start: 0, text: "one"),
        TranscriptLine(start: 5, text: "two"),
        TranscriptLine(start: nil, text: "[Musique]"),
        TranscriptLine(start: 12, text: "three"),
    ]

    func testNoActiveLineForEmptyTranscript() {
        XCTAssertNil(activeLineIndex(in: [], at: 10))
    }

    func testNoActiveLineBeforeFirstTimedLine() {
        let late = [TranscriptLine(start: 7, text: "late")]
        XCTAssertNil(activeLineIndex(in: late, at: 3))
    }

    func testExactStartIsActive() {
        XCTAssertEqual(activeLineIndex(in: lines, at: 5), 1)
    }

    func testBetweenStartsKeepsPreviousLine() {
        XCTAssertEqual(activeLineIndex(in: lines, at: 8.5), 1)
    }

    func testUntimedLinesDoNotBecomeActive() {
        XCTAssertEqual(activeLineIndex(in: lines, at: 10), 1)
    }

    func testAfterLastLineStaysOnLastTimedLine() {
        XCTAssertEqual(activeLineIndex(in: lines, at: 9_999), 3)
    }

    func testFirstLineActiveAtZero() {
        XCTAssertEqual(activeLineIndex(in: lines, at: 0), 0)
    }

    func testSkipStaysWithinTheStart() {
        XCTAssertEqual(skippedTime(from: 3.7, by: -5), 0)
        XCTAssertEqual(skippedTime(from: 100.2, by: 5), 105)
        XCTAssertEqual(skippedTime(from: 12.9, by: -5), 7)
    }

    func testSpeedListMatchesRequestedSteps() {
        XCTAssertEqual(playbackRates, [0.5, 0.75, 0.85, 1, 1.25, 1.5, 2])
    }

    func testSpeedLabels() {
        XCTAssertEqual(rateLabel(1), "1x")
        XCTAssertEqual(rateLabel(2), "2x")
        XCTAssertEqual(rateLabel(0.75), "0.75x")
        XCTAssertEqual(rateLabel(0.85), "0.85x")
    }

    func testPlayerStateMapping() {
        XCTAssertEqual(isPlayingState(1), true)
        XCTAssertEqual(isPlayingState(2), false)
        XCTAssertEqual(isPlayingState(0), false)
        XCTAssertNil(isPlayingState(3), "buffering should not change the play/pause state")
    }
}
