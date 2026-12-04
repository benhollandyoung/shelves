import PDFKit
import XCTest
@testable import YTClient

final class PDFReaderContentsTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func makePDF(pages: Int) throws -> PDFDocument {
        let url = dir.appendingPathComponent("\(UUID().uuidString).pdf")
        try PDFFixtures.makePDF(at: url, pages: Array(repeating: PDFFixtures.PageContent.text("Page"), count: pages))
        return try XCTUnwrap(PDFDocument(url: url))
    }

    private func outline(_ label: String, page: Int, in pdf: PDFDocument) throws -> PDFOutline {
        let node = PDFOutline()
        node.label = label
        node.destination = PDFDestination(page: try XCTUnwrap(pdf.page(at: page)), at: .zero)
        return node
    }

    func testWithoutAnOutlineEveryPageIsListed() throws {
        let pdf = try makePDF(pages: 3)
        XCTAssertEqual(PDFContents.entries(in: pdf), [
            PDFContentsEntry(title: "Page 1", depth: 0, page: 0),
            PDFContentsEntry(title: "Page 2", depth: 0, page: 1),
            PDFContentsEntry(title: "Page 3", depth: 0, page: 2),
        ])
    }

    func testOutlineIsFlattenedWithDepthAndPages() throws {
        let pdf = try makePDF(pages: 3)
        let root = PDFOutline()
        let chapter = try outline("Chapter 1", page: 0, in: pdf)
        chapter.insertChild(try outline("1.1 Start", page: 1, in: pdf), at: 0)
        root.insertChild(chapter, at: 0)
        root.insertChild(try outline("Chapter 2", page: 2, in: pdf), at: 1)
        pdf.outlineRoot = root

        XCTAssertEqual(PDFContents.entries(in: pdf), [
            PDFContentsEntry(title: "Chapter 1", depth: 0, page: 0),
            PDFContentsEntry(title: "1.1 Start", depth: 1, page: 1),
            PDFContentsEntry(title: "Chapter 2", depth: 0, page: 2),
        ])
    }

    func testEntryWithoutDestinationIsSkippedButChildrenKept() throws {
        let pdf = try makePDF(pages: 2)
        let root = PDFOutline()
        let part = PDFOutline()
        part.label = "Part"
        part.insertChild(try outline("Inside", page: 1, in: pdf), at: 0)
        root.insertChild(part, at: 0)
        pdf.outlineRoot = root

        XCTAssertEqual(PDFContents.entries(in: pdf), [
            PDFContentsEntry(title: "Inside", depth: 0, page: 1),
        ])
    }

    func testOutlineWithNoResolvableDestinationFallsBackToPages() throws {
        let pdf = try makePDF(pages: 2)
        let root = PDFOutline()
        let empty = PDFOutline()
        empty.label = "Nowhere"
        root.insertChild(empty, at: 0)
        pdf.outlineRoot = root

        XCTAssertEqual(PDFContents.entries(in: pdf).map(\.title), ["Page 1", "Page 2"])
    }

    func testBlankLabelBecomesUntitled() throws {
        let pdf = try makePDF(pages: 1)
        let root = PDFOutline()
        root.insertChild(try outline("   ", page: 0, in: pdf), at: 0)
        pdf.outlineRoot = root

        XCTAssertEqual(PDFContents.entries(in: pdf), [PDFContentsEntry(title: "Untitled", depth: 0, page: 0)])
    }

    func testShortPageIsSentWhole() {
        let text = "  The cat sat on the mat.  "
        XCTAssertEqual(PDFContents.explanationWindow(pageText: text, phrase: "cat"), "The cat sat on the mat.")
    }

    func testLongPageIsCutAroundThePhraseOnWordBoundaries() {
        let words = (0..<400).map { "word\($0)" }
        let text = words.joined(separator: " ")
        let window = PDFContents.explanationWindow(pageText: text, phrase: "word200", maxLength: 200)

        XCTAssertLessThanOrEqual(window.count, 200)
        XCTAssertTrue(window.contains("word200"))
        // Starts and ends on whole words, so every piece is one of the original words.
        XCTAssertTrue(window.split(separator: " ").allSatisfy { words.contains(String($0)) })
    }

    func testPhraseNearTheStartKeepsTheStartOfThePage() {
        let text = (0..<300).map { "w\($0)" }.joined(separator: " ")
        let window = PDFContents.explanationWindow(pageText: text, phrase: "w0", maxLength: 100)
        XCTAssertTrue(text.hasPrefix(window))
        XCTAssertTrue(window.hasPrefix("w0 "))
    }

    func testPhraseNearTheEndKeepsTheEndOfThePage() {
        let text = (0..<300).map { "w\($0)" }.joined(separator: " ")
        let window = PDFContents.explanationWindow(pageText: text, phrase: "w299", maxLength: 100)
        XCTAssertTrue(text.hasSuffix(window))
        XCTAssertTrue(window.hasSuffix(" w299"))
    }

    func testMissingPhraseStartsAtTheTopOfThePage() {
        let text = (0..<300).map { "w\($0)" }.joined(separator: " ")
        let window = PDFContents.explanationWindow(pageText: text, phrase: "absent phrase", maxLength: 100)
        XCTAssertTrue(window.hasPrefix("w0 "))
        XCTAssertLessThanOrEqual(window.count, 100)
    }

    func testPhraseMatchIgnoresCase() {
        let text = (0..<300).map { "w\($0)" }.joined(separator: " ") + " Hello"
        let window = PDFContents.explanationWindow(pageText: text, phrase: "hello", maxLength: 60)
        XCTAssertTrue(window.hasSuffix("Hello"))
    }
}
