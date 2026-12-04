import XCTest
@testable import YTClient

@MainActor
final class NavigationTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testBackReturnsToPreviousRoute() {
        let model = AppModel(directory: dir)
        model.route = .review
        XCTAssertTrue(model.canGoBack)
        model.goBack()
        XCTAssertEqual(model.route, .desk)
        XCTAssertFalse(model.canGoBack)
    }

    func testBackWalksAMultiStepHistory() {
        let model = AppModel(directory: dir)
        let id = model.library.createFolder(named: "A")
        model.route = .folder(id)
        model.route = .review
        model.goBack()
        XCTAssertEqual(model.route, .folder(id))
        model.goBack()
        XCTAssertEqual(model.route, .desk)
    }

    func testBackIsNoOpWithNoHistory() {
        let model = AppModel(directory: dir)
        model.goBack()
        XCTAssertEqual(model.route, .desk)
    }

    func testBackSkipsDeletedShelves() {
        let model = AppModel(directory: dir)
        let doomed = model.library.createFolder(named: "A")
        model.route = .folder(doomed)
        model.route = .review
        model.library.deleteFolder(doomed)
        model.goBack()
        XCTAssertEqual(model.route, .desk)
    }

}
