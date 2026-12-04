import XCTest
@testable import YTClient

final class MarkdownDocumentTests: XCTestCase {
    private func roundTrip(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(MarkdownDocument.parse(text).text(), text, file: file, line: line)
    }

    func testRoundTripsExactly() {
        roundTrip("")
        roundTrip("A")
        roundTrip("A\n")
        roundTrip("A\nB")
        roundTrip("A\n\nB")
        roundTrip("A\n\n\n\nB\n\n")
        roundTrip("\n\nLeading blanks\n")
        roundTrip("# Title\n\n- one\n- two\n\nParagraph\n")
        roundTrip("```swift\nlet a = 1\n\nlet b = 2\n```\n\nAfter")
    }

    func testBlankLinesInsideCodeFenceDoNotSplit() {
        let doc = MarkdownDocument.parse("```\nx\n\ny\n```\n\nnext")
        XCTAssertEqual(doc.chunks.count, 2)
        XCTAssertEqual(doc.chunks[0].raw, "```\nx\n\ny\n```")
        XCTAssertEqual(doc.chunks[1].raw, "next")
    }

    func testChunksSplitOnBlankLines() {
        let doc = MarkdownDocument.parse("# Head\nbody line\n\nSecond para")
        XCTAssertEqual(doc.chunks.map(\.raw), ["# Head\nbody line", "Second para"])
    }

    func testSettingRawReplacesOneChunk() {
        var doc = MarkdownDocument.parse("one\n\ntwo\n\nthree")
        doc.setRaw("TWO", at: 1)
        XCTAssertEqual(doc.text(), "one\n\nTWO\n\nthree")
    }

    func testEmptyChunkIsRemovedAndKeepsSpacing() {
        var doc = MarkdownDocument.parse("one\n\ntwo\n\nthree")
        doc.setRaw("   ", at: 1)
        XCTAssertEqual(doc.chunks.map(\.raw), ["one", "three"])
        XCTAssertEqual(doc.text(), "one\n\n\nthree")
    }

    func testAppendAddsEmptyBlockAtEnd() {
        var doc = MarkdownDocument.parse("one")
        let index = doc.appendBlock()
        XCTAssertEqual(index, 1)
        XCTAssertEqual(doc.chunks.last?.raw, "")
    }
}
