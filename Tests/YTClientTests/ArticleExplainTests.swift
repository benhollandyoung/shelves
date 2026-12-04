import XCTest
@testable import YTClient

final class ArticleExplainTests: XCTestCase {
    private let segments = ["# Title", "First paragraph.", "## Sub", "Second"]

    func testHeadingMarkersAreDroppedAndLevelsKept() {
        let layout = ArticleLayout(segments: segments)
        XCTAssertEqual(layout.paragraphs.map(\.text), ["Title", "First paragraph.", "Sub", "Second"])
        XCTAssertEqual(layout.paragraphs.map(\.heading), [1, 0, 2, 0])
    }

    func testStringJoinsParagraphsWithNewlinesAndRangesMatch() {
        let layout = ArticleLayout(segments: segments)
        XCTAssertEqual(layout.string, "Title\nFirst paragraph.\nSub\nSecond")
        let ns = layout.string as NSString
        for paragraph in layout.paragraphs {
            XCTAssertEqual(ns.substring(with: paragraph.range), paragraph.text)
        }
    }

    func testParagraphIndexMapsEveryCharacterToItsParagraph() {
        let layout = ArticleLayout(segments: segments)
        // "Title" is 0...4, its newline 5, "First paragraph." 6...21, newline 22, "Sub" 23...25, newline 26, "Second" 27...32.
        XCTAssertEqual(layout.paragraphIndex(at: 0), 0)
        XCTAssertEqual(layout.paragraphIndex(at: 4), 0)
        XCTAssertEqual(layout.paragraphIndex(at: 5), 0, "the newline belongs to the paragraph before it")
        XCTAssertEqual(layout.paragraphIndex(at: 6), 1)
        XCTAssertEqual(layout.paragraphIndex(at: 22), 1)
        XCTAssertEqual(layout.paragraphIndex(at: 23), 2)
        XCTAssertEqual(layout.paragraphIndex(at: 27), 3)
        XCTAssertEqual(layout.paragraphIndex(at: 32), 3)
    }

    func testParagraphIndexClampsOutOfRangeLocations() {
        let layout = ArticleLayout(segments: segments)
        XCTAssertEqual(layout.paragraphIndex(at: -1), 0)
        XCTAssertEqual(layout.paragraphIndex(at: 500), 3)
    }

    func testUTF16OffsetsWithEmojiStillMapCorrectly() {
        let layout = ArticleLayout(segments: ["😀 hi", "b"])
        // The emoji is two UTF-16 units, so "b" starts at 6, not 5.
        XCTAssertEqual(layout.paragraphs[1].range.location, 6)
        XCTAssertEqual(layout.paragraphIndex(at: 6), 1)
        XCTAssertEqual(layout.paragraphIndex(at: 4), 0)
    }

    func testContextIsParagraphWithNeighbours() {
        let layout = ArticleLayout(segments: segments)
        XCTAssertEqual(layout.context(around: 1), "Title\n\nFirst paragraph.\n\nSub")
        XCTAssertEqual(layout.context(around: 0), "Title\n\nFirst paragraph.")
        XCTAssertEqual(layout.context(around: 3), "Sub\n\nSecond")
    }

    func testContextWithWiderRadius() {
        let layout = ArticleLayout(segments: segments)
        XCTAssertEqual(layout.context(around: 1, radius: 2), "Title\n\nFirst paragraph.\n\nSub\n\nSecond")
    }

    func testContextSkipsEmptyParagraphsAndRejectsBadIndex() {
        let layout = ArticleLayout(segments: ["One", "", "Three"])
        XCTAssertEqual(layout.context(around: 1), "One\n\nThree")
        XCTAssertEqual(layout.context(around: 9), "")
    }

    func testHeadingsListInOrderWithParagraphIndex() {
        let layout = ArticleLayout(segments: segments)
        let headings = layout.headings
        XCTAssertEqual(headings.map(\.index), [0, 2])
        XCTAssertEqual(headings.map(\.level), [1, 2])
        XCTAssertEqual(headings.map(\.title), ["Title", "Sub"])
    }

    func testBareHashIsAnEmptyHeading() {
        let layout = ArticleLayout(segments: ["#", "#   Spaced"])
        XCTAssertEqual(layout.paragraphs.map(\.heading), [1, 1])
        XCTAssertEqual(layout.paragraphs.map(\.text), ["", "Spaced"])
    }

    func testEmptyArticle() {
        let layout = ArticleLayout(segments: [])
        XCTAssertEqual(layout.count, 0)
        XCTAssertEqual(layout.string, "")
        XCTAssertNil(layout.paragraphIndex(at: 0))
        XCTAssertEqual(layout.context(around: 0), "")
        XCTAssertTrue(layout.headings.isEmpty)
    }
}
