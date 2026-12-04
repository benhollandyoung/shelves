import XCTest
@testable import YTClient

@MainActor
final class GeminiModelTests: XCTestCase {
    func testDefaultModelIsTheCurrentOne() {
        XCTAssertEqual(GeminiClient.defaultModel, "gemini-3.5-flash-lite")
    }

    func testRetiredModelIsReplacedInSavedSettings() {
        UserDefaults.standard.set("gemini-2.5-flash", forKey: "geminiModel")
        AppModel.migrateRetiredGeminiModel()
        XCTAssertNil(UserDefaults.standard.string(forKey: "geminiModel"))
    }

    func testOtherSavedModelIsKept() {
        UserDefaults.standard.set("gemini-custom", forKey: "geminiModel")
        AppModel.migrateRetiredGeminiModel()
        XCTAssertEqual(UserDefaults.standard.string(forKey: "geminiModel"), "gemini-custom")
        UserDefaults.standard.removeObject(forKey: "geminiModel")
    }

    func testNotFoundErrorPointsAtTheModelSetting() {
        let text = GeminiError.api(status: 404, message: "no such model").errorDescription ?? ""
        XCTAssertTrue(text.contains("Settings"))
    }
}
