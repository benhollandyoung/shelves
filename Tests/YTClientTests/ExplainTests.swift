import XCTest
@testable import YTClient

final class GeminiCodecTests: XCTestCase {
    func testRequestBodyCarriesThePrompt() throws {
        let data = GeminiCodec.requestBody(prompt: "Explain \"hallo\"")
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let contents = json?["contents"] as? [[String: Any]]
        let parts = contents?.first?["parts"] as? [[String: Any]]
        XCTAssertEqual(parts?.first?["text"] as? String, "Explain \"hallo\"")
    }

    func testReadsTheFirstCandidatesText() throws {
        let reply = #"{"candidates":[{"content":{"parts":[{"text":"It means hello."}],"role":"model"},"finishReason":"STOP"}]}"#
        XCTAssertEqual(try GeminiCodec.text(from: Data(reply.utf8)), "It means hello.")
    }

    func testJoinsMultipleParts() throws {
        let reply = #"{"candidates":[{"content":{"parts":[{"text":"Part one. "},{"text":"Part two."}]}}]}"#
        XCTAssertEqual(try GeminiCodec.text(from: Data(reply.utf8)), "Part one. Part two.")
    }

    func testErrorPayloadBecomesAnError() {
        let reply = #"{"error":{"code":400,"message":"API key not valid","status":"INVALID_ARGUMENT"}}"#
        XCTAssertThrowsError(try GeminiCodec.text(from: Data(reply.utf8))) { error in
            XCTAssertEqual((error as? GeminiError)?.errorDescription?.contains("API key not valid"), true)
        }
    }

    func testEmptyReplyIsAnError() {
        XCTAssertThrowsError(try GeminiCodec.text(from: Data(#"{"candidates":[]}"#.utf8)))
    }

    func testPromptNamesTheSelectionAndLanguage() {
        let p = GeminiPrompt.build(selection: "je suis", context: "Bonjour, je suis là.", language: "English")
        XCTAssertTrue(p.contains("\"je suis\""))
        XCTAssertTrue(p.contains("in English"))
        XCTAssertTrue(p.contains("Bonjour, je suis là."))
    }
}

final class TranscriptContextTests: XCTestCase {
    private let lines = (0..<6).map { TranscriptLine(start: $0 * 5, text: "line\($0)") }

    func testWindowTakesTwoLinesEitherSide() {
        XCTAssertEqual(TranscriptContext.window(lines, around: 3), "line1 line2 line3 line4 line5")
    }

    func testWindowClampsAtTheEdges() {
        XCTAssertEqual(TranscriptContext.window(lines, around: 0), "line0 line1 line2")
        XCTAssertEqual(TranscriptContext.window(lines, around: 5), "line3 line4 line5")
    }
}

final class TranscriptLayoutTests: XCTestCase {
    private let lines = [
        TranscriptLine(start: 0, text: "Hallo zusammen"),
        TranscriptLine(start: nil, text: "Chapter one"),
        TranscriptLine(start: 65, text: "Wie geht es dir"),
    ]

    func testRendersTimeThenTextPerLine() {
        let layout = TranscriptLayout(lines: lines)
        XCTAssertTrue(layout.string.hasPrefix("0:00  Hallo zusammen\n"))
        XCTAssertTrue(layout.string.contains("Chapter one\n"))
        XCTAssertTrue(layout.string.contains("1:05  Wie geht es dir"))
    }

    func testCharacterMapsBackToItsLine() {
        let layout = TranscriptLayout(lines: lines)
        let inSecondLine = (layout.string as NSString).range(of: "Chapter").location
        XCTAssertEqual(layout.lineIndex(at: inSecondLine), 1)
        XCTAssertEqual(layout.lineIndex(at: 0), 0)
    }

    func testSelectionSpanningLinesReportsEachLine() {
        let layout = TranscriptLayout(lines: lines)
        let whole = (layout.string as NSString).range(of: "Hallo zusammen\nChapter one")
        XCTAssertEqual(layout.lineIndices(in: whole), [0, 1])
    }

    func testOnlyTheTimestampSeeks() {
        let layout = TranscriptLayout(lines: lines)
        XCTAssertEqual(layout.seekTarget(at: 0), 0)
        // Words are for selecting, not seeking.
        XCTAssertNil(layout.seekTarget(at: (layout.string as NSString).range(of: "Wie").location))
    }
}

@MainActor
final class VocabularyStoreTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private var url: URL { dir.appendingPathComponent("vocabulary.json") }

    func testSavingPersists() {
        let store = VocabularyStore(url: url)
        store.add(phrase: "je suis", explanation: "I am", videoID: "v", videoTitle: "Lesson")
        XCTAssertEqual(VocabularyStore(url: url).entries.map(\.phrase), ["je suis"])
    }

    func testSamePhraseIgnoringCaseIsNotDuplicated() {
        let store = VocabularyStore(url: url)
        store.add(phrase: "Je suis", explanation: "one", videoID: "v", videoTitle: "t")
        store.add(phrase: "je suis", explanation: "two", videoID: "v", videoTitle: "t")
        XCTAssertEqual(store.entries.count, 1)
        XCTAssertEqual(store.entries[0].explanation, "two")
    }

    func testRemove() {
        let store = VocabularyStore(url: url)
        store.add(phrase: "bonjour", explanation: "hello", videoID: "v", videoTitle: "t")
        store.remove(store.entries[0].id)
        XCTAssertTrue(store.entries.isEmpty)
    }
}
