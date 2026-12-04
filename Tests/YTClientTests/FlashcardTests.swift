import XCTest
@testable import YTClient

final class AnkiExportTests: XCTestCase {
    private func card(_ front: String, back: String = "Meaning: x", language: String = "French", type: String = "phrase") -> Flashcard {
        Flashcard(front: front, back: back, language: language, contentType: type, source: "Lesson 1")
    }

    func testHeaderTellsAnkiHowToRead() {
        let csv = AnkiExport.text(for: [card("je suis")])
        XCTAssertTrue(csv.hasPrefix("#separator:tab\n#html:true\n#tags column:3\n"))
    }

    func testRowHasFrontBackAndTags() {
        let csv = AnkiExport.text(for: [card("je suis", back: "I am", language: "French", type: "grammar")])
        let row = csv.components(separatedBy: "\n").first { $0.hasPrefix("je suis") }
        XCTAssertEqual(row, "je suis\tI am<br>Source: Lesson 1\tfrench grammar")
    }

    func testFieldsAreEscapedForHTMLAndTabs() {
        let csv = AnkiExport.text(for: [card("a<b", back: "x & y\nsecond\tline")])
        XCTAssertTrue(csv.contains("a&lt;b\tx &amp; y<br>second line"))
    }

    func testEmptyPileExportsOnlyTheHeader() {
        XCTAssertEqual(AnkiExport.text(for: []).components(separatedBy: "\n").filter { !$0.isEmpty }.count, 3)
    }
}

@MainActor
final class FlashcardStoreTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func store() -> FlashcardStore { FlashcardStore(directory: dir) }

    func testAddedCardsPersistAndAreWrittenToTheFile() throws {
        let s = store()
        s.add(Flashcard(front: "bonjour", back: "hello", language: "French", contentType: "phrase", source: "t"))
        XCTAssertEqual(store().cards.map(\.front), ["bonjour"])
        let file = try String(contentsOf: s.fileURL, encoding: .utf8)
        XCTAssertTrue(file.contains("bonjour"))
    }

    func testSamePhraseAndLanguageIsNotDuplicated() {
        let s = store()
        s.add(Flashcard(front: "Bonjour", back: "one", language: "French", contentType: "phrase", source: "t"))
        s.add(Flashcard(front: "bonjour", back: "two", language: "French", contentType: "phrase", source: "t"))
        XCTAssertEqual(s.cards.count, 1)
        XCTAssertEqual(s.cards[0].back, "two")
    }

    func testExportReturnsTheCardsAndEmptiesThePile() {
        let s = store()
        s.add(Flashcard(front: "bonjour", back: "hello", language: "French", contentType: "phrase", source: "t"))
        let exported = s.takeAll()
        XCTAssertEqual(exported.count, 1)
        XCTAssertTrue(s.cards.isEmpty)
        XCTAssertTrue(store().cards.isEmpty)
    }
}

final class GrammarTabTests: XCTestCase {
    func testGrammarSectionIsFound() {
        let text = "Meaning: a greeting.\nGrammar: passé composé with avoir.\nTranslation: hello"
        XCTAssertEqual(ExplanationText.grammar(in: text), "passé composé with avoir.")
    }

    func testNoGrammarSectionGivesNil() {
        XCTAssertNil(ExplanationText.grammar(in: "Meaning: a greeting.\nTranslation: hello"))
    }

    func testCardWithGrammarIsMarkedAsGrammar() {
        let grammar = Flashcard(front: "ai", back: "Grammar: avoir conjugation", language: "French", contentType: "video", source: "t")
        let plain = Flashcard(front: "bonjour", back: "Meaning: hello", language: "French", contentType: "video", source: "t")
        XCTAssertTrue(grammar.isGrammar)
        XCTAssertFalse(plain.isGrammar)
    }

    @MainActor
    func testRemovingAWaitingCard() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FlashcardStore(directory: dir)
        store.add(Flashcard(front: "bonjour", back: "hello", language: "French", contentType: "video", source: "t"))
        store.remove(store.cards[0].id)
        XCTAssertTrue(store.cards.isEmpty)
    }
}
