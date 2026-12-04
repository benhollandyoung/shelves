import XCTest
@testable import YTClient

final class ArticleProgressTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testSetReadingProgressUpdatesDocumentAndPersists() {
        let url = dir.appendingPathComponent("library.json")
        let library = Library(url: url)
        let shelf = library.createFolder(named: "Reading")
        let doc = Document(title: "Story", kind: .article, sourceURL: "https://example.com/a")
        library.addDocument(doc, to: shelf)

        library.setReadingProgress(doc.id, progress: 0.5, lastPage: 7)

        let stored = Library(url: url).folder(shelf)?.documents.first
        XCTAssertEqual(stored?.progress ?? -1, 0.5, accuracy: 0.0001)
        XCTAssertEqual(stored?.lastPage, 7)
    }

    func testSetReadingProgressForUnknownDocumentIsNoOp() {
        let library = Library(url: dir.appendingPathComponent("library.json"))
        let shelf = library.createFolder(named: "Reading")
        library.setReadingProgress(UUID(), progress: 0.9, lastPage: 3)
        XCTAssertEqual(library.folder(shelf)?.documents.count, 0)
    }
}
