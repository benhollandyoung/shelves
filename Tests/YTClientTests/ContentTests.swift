import XCTest
@testable import YTClient

final class DocumentModelTests: XCTestCase {
    func testLegacyFolderWithoutDocumentsStillDecodes() throws {
        let json = #"{"id":"8E1C6B7A-2F0E-4B8E-9A55-000000000003","name":"Old","symbol":"folder","color":"indigo","videos":[]}"#
        let folder = try JSONDecoder().decode(Folder.self, from: Data(json.utf8))
        XCTAssertEqual(folder.documents, [])
    }

    func testFolderRoundTripsDocuments() throws {
        var folder = Folder(name: "Reading")
        folder.documents = [Document(title: "Paper", kind: .pdf, fileName: "x.pdf", pageCount: 12)]
        let data = try JSONEncoder().encode(folder)
        let back = try JSONDecoder().decode(Folder.self, from: data)
        XCTAssertEqual(back.documents.map(\.title), ["Paper"])
        XCTAssertEqual(back.documents.first?.kind, .pdf)
    }

    func testReadingSessionsAreCountedSeparatelyInTheReview() {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let sessions = [
            WatchSession(videoID: "v", title: "Video", channel: "c", folderID: nil, startedAt: now, seconds: 600),
            WatchSession(videoID: "d", title: "Paper", channel: "", folderID: nil, startedAt: now, seconds: 900, contentKind: .pdf),
        ]
        let review = WeeklyReview.make(sessions: sessions, containing: now, interests: .seed, folderNames: [:], calendar: cal)
        XCTAssertEqual(review.readingSeconds, 900)
        XCTAssertEqual(review.watchingSeconds, 600)
        XCTAssertEqual(review.totalSeconds, 1500)
    }
}

@MainActor
final class DocumentLibraryTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testAddDocumentToAShelfPersists() {
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        let shelf = lib.createFolder(named: "Papers")
        let doc = Document(title: "Attention", kind: .pdf, fileName: "a.pdf", pageCount: 3)
        lib.addDocument(doc, to: shelf)
        XCTAssertEqual(Library(url: dir.appendingPathComponent("library.json")).folder(shelf)?.documents.map(\.title), ["Attention"])
    }

    func testRemoveDocumentFromAShelf() {
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        let shelf = lib.createFolder(named: "Papers")
        let doc = Document(title: "Attention", kind: .article, sourceURL: "https://example.com/a")
        lib.addDocument(doc, to: shelf)
        lib.removeDocument(doc.id, from: shelf)
        XCTAssertEqual(lib.folder(shelf)?.documents.count, 0)
    }

    func testDocumentTextRoundTrips() throws {
        let store = DocumentTextStore(directory: dir)
        let id = UUID()
        try store.save(DocumentText(segments: ["Page one", "Page two"], kind: .pdf), for: id)
        XCTAssertEqual(try store.load(for: id)?.segments, ["Page one", "Page two"])
    }

    func testMissingTextLoadsAsNil() throws {
        XCTAssertNil(try DocumentTextStore(directory: dir).load(for: UUID()))
    }
}
