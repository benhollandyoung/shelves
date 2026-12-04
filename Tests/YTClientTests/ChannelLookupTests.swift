import XCTest
@testable import YTClient

final class ChannelLookupTests: XCTestCase {
    func testExactNameWinsOverFirstResult() {
        let candidates = [
            ChannelCandidate(id: "UCother", title: "Days and Words Fan Club"),
            ChannelCandidate(id: "UCreal", title: "Days and Words"),
        ]
        XCTAssertEqual(pickChannel(named: "days and words", from: candidates), "UCreal")
    }

    func testFallsBackToFirstCandidateWhenNoExactMatch() {
        let candidates = [ChannelCandidate(id: "UCfirst", title: "Something Similar")]
        XCTAssertEqual(pickChannel(named: "Days and Words", from: candidates), "UCfirst")
    }

    func testNoCandidatesGivesNil() {
        XCTAssertNil(pickChannel(named: "Anything", from: []))
    }
}
