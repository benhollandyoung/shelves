import XCTest
@testable import YTClient

final class ExplainLanguageTests: XCTestCase {
    func testEnglishModeExplainsInEnglishWhateverTheTarget() {
        XCTAssertEqual(ExplainLanguage.resolve(mode: .english, target: "French"), "English")
    }

    func testTargetModeUsesTheLanguageBeingLearned() {
        XCTAssertEqual(ExplainLanguage.resolve(mode: .target, target: " French "), "French")
    }

    func testTargetModeWithNoLanguageFallsBackToEnglish() {
        XCTAssertEqual(ExplainLanguage.resolve(mode: .target, target: "  "), "English")
    }

    func testPromptAsksForMeaningGrammarAndTranslation() {
        let p = GeminiPrompt.build(selection: "je suis allé", context: "…", language: "French")
        XCTAssertTrue(p.contains("Meaning"))
        XCTAssertTrue(p.contains("Grammar"))
        XCTAssertTrue(p.contains("Translation"))
        XCTAssertTrue(p.contains("in French"))
    }
}
