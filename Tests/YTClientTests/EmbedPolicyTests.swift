import XCTest
@testable import YTClient

final class EmbedPolicyTests: XCTestCase {
    private func allowed(_ s: String) -> Bool {
        EmbedPolicy.allowsInside(URL(string: s)!)
    }

    func testEmbeddedPlayerStaysInside() {
        XCTAssertTrue(allowed("https://www.youtube-nocookie.com/embed/abc123?autoplay=1"))
    }

    func testOurOwnPageStaysInside() {
        XCTAssertTrue(allowed("https://ytclient.local/"))
    }

    func testBlankPagesStayInside() {
        XCTAssertTrue(allowed("about:blank"))
    }

    func testYouTubeWatchPagesOpenOutside() {
        XCTAssertFalse(allowed("https://www.youtube.com/watch?v=abc123"))
        XCTAssertFalse(allowed("https://www.youtube.com/"))
    }

    func testOtherSitesOpenOutside() {
        XCTAssertFalse(allowed("https://example.com/page"))
    }

    func testNocookieNonEmbedPagesOpenOutside() {
        XCTAssertFalse(allowed("https://www.youtube-nocookie.com/"))
    }
}
