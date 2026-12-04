import XCTest
@testable import YTClient

final class ExplainLanguageTests: XCTestCase {
    func testPromptAsksForMeaningGrammarAndTranslation() {
        let p = GeminiPrompt.build(selection: "je suis allé", context: "…", language: "French")
        XCTAssertTrue(p.contains("Meaning"))
        XCTAssertTrue(p.contains("Grammar"))
        XCTAssertTrue(p.contains("Translation"))
        XCTAssertTrue(p.contains("in French"))
    }
}
