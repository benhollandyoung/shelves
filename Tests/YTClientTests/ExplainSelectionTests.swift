import XCTest
@testable import YTClient

final class ExplainShortcutTests: XCTestCase {
    func testReturnExplainsOnlyWhenThereIsASelection() {
        XCTAssertEqual(ExplainShortcut.action(for: .returnKey, hasSelection: true, popoverOpen: false), .explain)
        XCTAssertEqual(ExplainShortcut.action(for: .returnKey, hasSelection: true, popoverOpen: true), .explain)
        XCTAssertNil(ExplainShortcut.action(for: .returnKey, hasSelection: false, popoverOpen: false))
    }

    func testEscapeClosesOnlyAnOpenPopover() {
        XCTAssertEqual(ExplainShortcut.action(for: .escape, hasSelection: true, popoverOpen: true), .close)
        XCTAssertNil(ExplainShortcut.action(for: .escape, hasSelection: true, popoverOpen: false))
    }

    func testFlashcardAndVocabularyKeysNeedAnOpenExplanation() {
        XCTAssertEqual(ExplainShortcut.action(for: .character("f"), hasSelection: true, popoverOpen: true), .makeFlashcard)
        XCTAssertEqual(ExplainShortcut.action(for: .character("s"), hasSelection: true, popoverOpen: true), .saveVocabulary)
        XCTAssertNil(ExplainShortcut.action(for: .character("f"), hasSelection: true, popoverOpen: false))
        XCTAssertNil(ExplainShortcut.action(for: .character("s"), hasSelection: true, popoverOpen: false))
    }

    func testLettersAreCaseInsensitive() {
        XCTAssertEqual(ExplainShortcut.action(for: .character("F"), hasSelection: false, popoverOpen: true), .makeFlashcard)
        XCTAssertEqual(ExplainShortcut.action(for: .character("S"), hasSelection: false, popoverOpen: true), .saveVocabulary)
    }

    func testOtherKeysAreLeftAlone() {
        XCTAssertNil(ExplainShortcut.action(for: .character("e"), hasSelection: true, popoverOpen: true))
        XCTAssertNil(ExplainShortcut.action(for: .character(" "), hasSelection: true, popoverOpen: true))
    }
}

final class ExplainCardTextTests: XCTestCase {
    func testTrimsBothSides() {
        let cleaned = ExplainCardText.cleaned(front: "  je suis \n", back: "\nI am.\n")
        XCTAssertEqual(cleaned?.front, "je suis")
        XCTAssertEqual(cleaned?.back, "I am.")
    }

    func testKeepsLineBreaksInsideTheExplanation() {
        let cleaned = ExplainCardText.cleaned(front: "bonjour", back: "Meaning: hi\nTranslation: hello")
        XCTAssertEqual(cleaned?.back, "Meaning: hi\nTranslation: hello")
    }

    func testEmptyFrontOrBackHasNothingToSave() {
        XCTAssertNil(ExplainCardText.cleaned(front: "   ", back: "I am."))
        XCTAssertNil(ExplainCardText.cleaned(front: "je suis", back: " \n "))
    }
}

final class FlashcardExportOptionsTests: XCTestCase {
    func testDefaultsToTheShelvesDeckWithoutReverseCards() {
        let options = FlashcardExportOptions()
        XCTAssertEqual(options.deck, "Shelves")
        XCTAssertFalse(options.reverse)
    }

    func testDefaultDeckIsWrittenIntoTheAnkiHeader() {
        let options = FlashcardExportOptions()
        let card = Flashcard(front: "je suis", back: "I am", language: "French", contentType: "phrase", source: "t")
        let text = AnkiExport.text(for: [card], deck: options.deck, reversed: options.reverse)
        XCTAssertTrue(text.contains("#deck:Shelves\n"))
    }
}
