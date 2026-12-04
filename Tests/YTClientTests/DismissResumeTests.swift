import XCTest
@testable import YTClient

@MainActor
final class DismissResumeTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        UserDefaults.standard.removeObject(forKey: AppModel.dismissedResumeDefault)
    }

    override func tearDownWithError() throws {
        UserDefaults.standard.removeObject(forKey: AppModel.dismissedResumeDefault)
        try? FileManager.default.removeItem(at: dir)
    }

    func testDismissHidesTheCardAndForgetsThePosition() {
        let model = AppModel(directory: dir)
        let session = WatchSession(videoID: "abc", title: "Lesson", channel: "c", folderID: nil, startedAt: Date(), seconds: 300)
        model.viewing.record(session)
        model.playback.record(videoID: "abc", seconds: 120, duration: 900)
        XCTAssertNotNil(model.lastSession)

        model.dismissResume(session)

        XCTAssertNil(model.lastSession)
        XCTAssertNil(model.playback.position(for: "abc"))
    }

    func testANewWatchBringsTheCardBack() {
        let model = AppModel(directory: dir)
        let old = WatchSession(videoID: "abc", title: "Old", channel: "c", folderID: nil, startedAt: Date().addingTimeInterval(-600), seconds: 60)
        model.viewing.record(old)
        model.dismissResume(old)
        model.viewing.record(WatchSession(videoID: "def", title: "New", channel: "c", folderID: nil, startedAt: Date(), seconds: 60))
        XCTAssertEqual(model.lastSession?.videoID, "def")
    }
}
