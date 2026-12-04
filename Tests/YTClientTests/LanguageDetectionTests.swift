import XCTest
@testable import YTClient

final class LanguageDetectionTests: XCTestCase {
    func testDetectsFrench() {
        let text = "Bonjour à tous, aujourd'hui nous allons parler de la création d'une entreprise et des choix que vous devez faire avant de vous lancer."
        XCTAssertEqual(LanguageDetector.detect(text), "French")
    }

    func testDetectsGerman() {
        let text = "Heute sprechen wir darüber, wie man Deutsch lernt und warum es wichtig ist, jeden Tag ein bisschen zu üben."
        XCTAssertEqual(LanguageDetector.detect(text), "German")
    }

    func testTooLittleTextGivesNil() {
        XCTAssertNil(LanguageDetector.detect(""))
        XCTAssertNil(LanguageDetector.detect("12 345"))
    }

    func testResolveUsesTheDetectedLanguageInTargetMode() {
        XCTAssertEqual(ExplainLanguage.resolve(mode: .target, detected: "French"), "French")
    }

    func testResolveFallsBackToEnglishWhenUnknown() {
        XCTAssertEqual(ExplainLanguage.resolve(mode: .target, detected: nil), "English")
        XCTAssertEqual(ExplainLanguage.resolve(mode: .english, detected: "French"), "English")
    }
}
