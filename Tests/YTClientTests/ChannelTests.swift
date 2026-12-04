import XCTest
@testable import YTClient

final class ChannelQueryTests: XCTestCase {
    func testChannelIDIsSentAndTextQueryIsOptional() {
        var f = SearchFilters(category: .any, order: .date, recency: .any, length: .any, requireCaptions: false)
        f.channelID = "UC123"
        let items = YouTubeAPI.queryItems(query: "", filters: f)
        XCTAssertEqual(items.first { $0.name == "channelId" }?.value, "UC123")
        XCTAssertNil(items.first { $0.name == "q" })
        XCTAssertEqual(items.first { $0.name == "order" }?.value, "date")
        XCTAssertNil(items.first { $0.name == "videoCategoryId" })
    }

    func testTextQueryIsSentWhenPresent() {
        let items = YouTubeAPI.queryItems(query: "maths", filters: SearchFilters())
        XCTAssertEqual(items.first { $0.name == "q" }?.value, "maths")
        XCTAssertNil(items.first { $0.name == "channelId" })
    }

    func testChannelRefOpensOnYouTubeOnlyWhenIDIsKnown() {
        XCTAssertEqual(ChannelRef(name: "Tonal", id: "UC9").youTubeURL?.absoluteString,
                       "https://www.youtube.com/channel/UC9")
        XCTAssertNil(ChannelRef(name: "Tonal", id: nil).youTubeURL)
    }

    func testOldVideosWithoutChannelIDStillDecode() throws {
        let json = #"{"id":"v","title":"t","channel":"c","durationSeconds":60}"#
        let video = try JSONDecoder().decode(Video.self, from: Data(json.utf8))
        XCTAssertNil(video.channelID)
    }
}
