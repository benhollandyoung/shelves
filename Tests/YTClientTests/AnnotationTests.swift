import XCTest
@testable import YTClient

final class TranscriptParserTests: XCTestCase {
    /// Copied from YouTube's transcript panel: timestamp, accessibility label, text, all run together.
    func testParsesCopiedYouTubePanel() {
        let raw = """
        Chapter 1: Début
        LIVE
        secondsSalut à toutes et à tous. Je suis très content.
        0:55
        secondsComme vous pouvez le voir.
        0:1313 secondsJe vais y passer quelques mois.
        0:2424 secondsMais voilà, je suis de retour.
        Chapter 2: Les registres en français
        """
        XCTAssertEqual(TranscriptParser.parse(raw), [
            TranscriptLine(start: nil, text: "Chapter 1: Début"),
            TranscriptLine(start: 0, text: "Salut à toutes et à tous. Je suis très content."),
            TranscriptLine(start: 55, text: "Comme vous pouvez le voir."),
            TranscriptLine(start: 13, text: "Je vais y passer quelques mois."),
            TranscriptLine(start: 24, text: "Mais voilà, je suis de retour."),
            TranscriptLine(start: nil, text: "Chapter 2: Les registres en français"),
        ])
    }

    func testAccessibilityLabelsOnTheirOwnLinesAreDropped() {
        let raw = "0:13\n13 seconds\nJe vais y passer.\n0:24\n24 seconds\nMais voilà."
        XCTAssertEqual(TranscriptParser.parse(raw), [
            TranscriptLine(start: 13, text: "Je vais y passer."),
            TranscriptLine(start: 24, text: "Mais voilà."),
        ])
    }

    /// Copied from the same panel, with the longer "N minutes, S seconds" label.
    func testMinuteAndSecondLabels() {
        let raw = """
        1:291 minute, 29 secondsSi vous parlez à un inconnu dans la rue.
        2:082 minutes, 8 secondssi vous êtes à table, au restaurant.
        2:121 minute, 1 secondParce que dans le registre formel.
        2:182 minutes, 18 secondsLeur ordre
        """
        XCTAssertEqual(TranscriptParser.parse(raw), [
            TranscriptLine(start: 89, text: "Si vous parlez à un inconnu dans la rue."),
            TranscriptLine(start: 128, text: "si vous êtes à table, au restaurant."),
            TranscriptLine(start: 132, text: "Parce que dans le registre formel."),
            TranscriptLine(start: 138, text: "Leur ordre"),
        ])
    }

    func testLabelOnItsOwnLineIsDropped() {
        let raw = "2:12\n1 minute, 1 second\nParce que.\n0:24\n24 seconds\nMais voilà."
        XCTAssertEqual(TranscriptParser.parse(raw), [
            TranscriptLine(start: 132, text: "Parce que."),
            TranscriptLine(start: 24, text: "Mais voilà."),
        ])
    }

    func testHourTimestampsSurviveTheLabelFormat() {
        XCTAssertEqual(TranscriptParser.parse("1:02:033723 secondsLong one").first?.start, 3723)
    }

    func testParsesTimestampThenTextPairs() {
        let raw = """
        0:00
        Hallo, wie geht's?
        0:05
        Gut, danke.
        """
        let lines = TranscriptParser.parse(raw)
        XCTAssertEqual(lines, [
            TranscriptLine(start: 0, text: "Hallo, wie geht's?"),
            TranscriptLine(start: 5, text: "Gut, danke."),
        ])
    }

    func testParsesInlineTimestamps() {
        let lines = TranscriptParser.parse("1:02:03 Inline text")
        XCTAssertEqual(lines, [TranscriptLine(start: 3723, text: "Inline text")])
    }

    func testPlainTextBecomesUntimedLines() {
        let lines = TranscriptParser.parse("Just a paragraph")
        XCTAssertEqual(lines, [TranscriptLine(start: nil, text: "Just a paragraph")])
    }

    func testBlankLinesAreIgnored() {
        let lines = TranscriptParser.parse("\n\n0:01\n\nHi\n\n")
        XCTAssertEqual(lines, [TranscriptLine(start: 1, text: "Hi")])
    }

    func testInvalidTimestampIsTreatedAsText() {
        let lines = TranscriptParser.parse("12:99 not a real time")
        XCTAssertEqual(lines, [TranscriptLine(start: nil, text: "12:99 not a real time")])
    }

    func testDanglingTimestampIsDropped() {
        let lines = TranscriptParser.parse("0:10\n0:20\nWords")
        XCTAssertEqual(lines, [TranscriptLine(start: 20, text: "Words")])
    }

    func testTimestampParsing() {
        XCTAssertEqual(TranscriptParser.parseTimestamp("4:05"), 245)
        XCTAssertEqual(TranscriptParser.parseTimestamp("1:00:00"), 3600)
        XCTAssertNil(TranscriptParser.parseTimestamp("4:75"))
        XCTAssertNil(TranscriptParser.parseTimestamp("soon"))
    }
}

@MainActor
final class AnnotationStoreTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private var url: URL { dir.appendingPathComponent("annotations.json") }

    func testNotesPersistPerVideo() {
        let store = AnnotationStore(url: url)
        store.setNote("## Key idea\nRoots are cheap.", for: "abc")
        XCTAssertEqual(AnnotationStore(url: url).note(for: "abc"), "## Key idea\nRoots are cheap.")
        XCTAssertEqual(AnnotationStore(url: url).note(for: "other"), "")
    }

    func testEmptyNoteIsRemoved() {
        let store = AnnotationStore(url: url)
        store.setNote("text", for: "abc")
        store.setNote("", for: "abc")
        XCTAssertNil(store.data.notes["abc"])
    }

    func testTranscriptIsParsedAndStored() {
        let store = AnnotationStore(url: url)
        let count = store.setTranscript(raw: "0:00\nHello\n0:03\nWorld", for: "abc")
        XCTAssertEqual(count, 2)
        XCTAssertEqual(AnnotationStore(url: url).transcript(for: "abc").map(\.start), [0, 3])
    }

    func testEmptyTranscriptIsNotStored() {
        let store = AnnotationStore(url: url)
        XCTAssertEqual(store.setTranscript(raw: "   \n ", for: "abc"), 0)
        XCTAssertTrue(store.transcript(for: "abc").isEmpty)
    }

    func testRemoveTranscript() {
        let store = AnnotationStore(url: url)
        store.setTranscript(raw: "0:00 Hello", for: "abc")
        store.removeTranscript(for: "abc")
        XCTAssertTrue(store.transcript(for: "abc").isEmpty)
    }
}
