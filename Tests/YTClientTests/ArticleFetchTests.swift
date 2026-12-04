import XCTest
@testable import YTClient

final class ArticleFetchTests: XCTestCase {
    func testAcceptsHTTPAndHTTPS() {
        XCTAssertEqual(ArticleFetch.validatedURL("https://example.com/story")?.absoluteString, "https://example.com/story")
        XCTAssertEqual(ArticleFetch.validatedURL("http://example.com/a?b=c")?.absoluteString, "http://example.com/a?b=c")
        XCTAssertEqual(ArticleFetch.validatedURL("  https://example.com/x  ")?.absoluteString, "https://example.com/x")
    }

    func testAddsHTTPSWhenSchemeIsMissing() {
        XCTAssertEqual(ArticleFetch.validatedURL("example.com/story")?.absoluteString, "https://example.com/story")
    }

    func testRejectsOtherSchemesAndHostlessInput() {
        XCTAssertNil(ArticleFetch.validatedURL("file:///etc/passwd"))
        XCTAssertNil(ArticleFetch.validatedURL("ftp://example.com/a"))
        XCTAssertNil(ArticleFetch.validatedURL("javascript:alert(1)"))
        XCTAssertNil(ArticleFetch.validatedURL("mailto:someone@example.com"))
        XCTAssertNil(ArticleFetch.validatedURL("https://"))
        XCTAssertNil(ArticleFetch.validatedURL(""))
        XCTAssertNil(ArticleFetch.validatedURL("   "))
    }

    func testHTMLContentTypes() {
        XCTAssertTrue(ArticleFetch.isHTMLContentType("text/html"))
        XCTAssertTrue(ArticleFetch.isHTMLContentType("text/html; charset=utf-8"))
        XCTAssertTrue(ArticleFetch.isHTMLContentType("TEXT/HTML;charset=UTF-8"))
        XCTAssertTrue(ArticleFetch.isHTMLContentType("application/xhtml+xml"))
    }

    func testRejectsNonHTMLContentTypes() {
        XCTAssertFalse(ArticleFetch.isHTMLContentType("application/pdf"))
        XCTAssertFalse(ArticleFetch.isHTMLContentType("application/json"))
        XCTAssertFalse(ArticleFetch.isHTMLContentType("image/png"))
        XCTAssertFalse(ArticleFetch.isHTMLContentType("text/plain"))
        XCTAssertFalse(ArticleFetch.isHTMLContentType(""))
    }

    func testMissingContentTypeIsAccepted() {
        // Some servers omit the header. The extractor finds no text in a non-HTML body, so this is safe.
        XCTAssertTrue(ArticleFetch.isHTMLContentType(nil))
    }
}
