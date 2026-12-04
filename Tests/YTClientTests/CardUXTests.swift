import XCTest
@testable import YTClient

final class ExplanationTextTests: XCTestCase {
    func testFindsTheTranslationSection() {
        let text = """
        Meaning: "I am" in French.
        Grammar: present tense of être.
        Translation: I am
        """
        XCTAssertEqual(ExplanationText.translation(in: text), "I am")
    }

    func testTranslationRunsOnUntilTheNextHeading() {
        let text = "Translation:\nI am going\nto the shop.\nGrammar: passé composé."
        XCTAssertEqual(ExplanationText.translation(in: text), "I am going\nto the shop.")
    }

    func testNoTranslationGivesNil() {
        XCTAssertNil(ExplanationText.translation(in: "Meaning: a greeting."))
    }
}

final class PhraseCheckTests: XCTestCase {
    func testCountsWords() {
        XCTAssertEqual(PhraseCheck.wordCount("  je suis  allé "), 3)
    }

    func testLongSelectionsAreFlagged() {
        XCTAssertFalse(PhraseCheck.isLong("bonjour à tous"))
        XCTAssertTrue(PhraseCheck.isLong(Array(repeating: "mot", count: 13).joined(separator: " ")))
    }
}

final class ReverseAndDeckExportTests: XCTestCase {
    private func card(_ front: String, back: String = "Meaning: x\nTranslation: I am") -> Flashcard {
        Flashcard(front: front, back: back, language: "French", contentType: "phrase", source: "Lesson 1")
    }

    func testDeckLineIsWrittenWhenGiven() {
        let csv = AnkiExport.text(for: [card("je suis")], deck: "Shelves::French")
        XCTAssertTrue(csv.contains("#deck:Shelves::French\n"))
    }

    func testReverseCardsAskForTheTranslation() {
        let csv = AnkiExport.text(for: [card("je suis")], reversed: true)
        let rows = csv.components(separatedBy: "\n").filter { $0.contains("\t") }
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows[1].hasPrefix("I am\tje suis<br>Source: Lesson 1"))
    }

    func testReverseCardsSkipCardsWithoutATranslation() {
        let csv = AnkiExport.text(for: [card("bonjour", back: "A greeting.")], reversed: true)
        XCTAssertEqual(csv.components(separatedBy: "\n").filter { $0.contains("\t") }.count, 1)
    }
}
