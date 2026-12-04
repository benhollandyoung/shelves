import XCTest
@testable import YTClient

final class ShelfHierarchyTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private var url: URL { dir.appendingPathComponent("library.json") }

    private func library() -> Library { Library(url: url) }

    private func video(_ id: String) -> Video {
        Video(id: id, title: "Title \(id)", channel: "c", publishedAt: nil, durationSeconds: 600, viewCount: nil, categoryID: nil)
    }

    private func names(_ folders: [Folder]) -> [String] { folders.map(\.name) }

    func testSeedsAreTopLevel() {
        let lib = library()
        XCTAssertTrue(lib.children(of: nil).isEmpty)
    }

    func testCreateSubshelfNestsUnderParent() {
        let lib = library()
        let parent = lib.createFolder(named: "Languages")
        lib.createFolder(named: "Vocabulary", parentID: parent)
        XCTAssertEqual(names(lib.children(of: parent)), ["Vocabulary"])
        XCTAssertFalse(lib.children(of: nil).map(\.name).contains("Vocabulary"))
    }

    func testBreadcrumbIsRootFirst() {
        let lib = library()
        let a = lib.createFolder(named: "A")
        let b = lib.createFolder(named: "B", parentID: a)
        let c = lib.createFolder(named: "C", parentID: b)
        XCTAssertEqual(names(lib.breadcrumb(to: c)), ["A", "B", "C"])
        XCTAssertEqual(names(lib.breadcrumb(to: a)), ["A"])
    }

    func testCannotMoveShelfIntoItself() {
        let lib = library()
        let a = lib.createFolder(named: "A")
        XCTAssertFalse(lib.canMove(a, toParent: a))
        XCTAssertFalse(lib.move(a, toParent: a))
        XCTAssertNil(lib.folder(a)?.parentID)
    }

    func testCannotMoveShelfIntoItsDescendant() {
        let lib = library()
        let a = lib.createFolder(named: "A")
        let b = lib.createFolder(named: "B", parentID: a)
        let c = lib.createFolder(named: "C", parentID: b)
        XCTAssertFalse(lib.canMove(a, toParent: c))
        XCTAssertFalse(lib.move(a, toParent: c))
        XCTAssertNil(lib.folder(a)?.parentID)
    }

    func testMoveReparentsAndPersists() {
        let lib = library()
        let a = lib.createFolder(named: "A")
        let b = lib.createFolder(named: "B", parentID: a)
        XCTAssertTrue(lib.move(b, toParent: nil))
        let reloaded = Library(url: url)
        XCTAssertNil(reloaded.folder(b)?.parentID)
        XCTAssertTrue(reloaded.children(of: a).isEmpty)
    }

    func testReorderSwapsWithSiblingAndPersists() {
        let lib = library()
        let x = lib.createFolder(named: "X")
        let y = lib.createFolder(named: "Y")
        let z = lib.createFolder(named: "Z")
        XCTAssertTrue(lib.reorder(y, by: -1))
        let top = lib.children(of: nil).map(\.id)
        XCTAssertEqual(top.suffix(3), [y, x, z])
        XCTAssertEqual(names(Library(url: url).children(of: nil)).suffix(3), ["Y", "X", "Z"])
    }

    func testReorderAtEdgeIsNoOp() {
        let lib = library()
        let parent = lib.createFolder(named: "P")
        let only = lib.createFolder(named: "Only", parentID: parent)
        XCTAssertFalse(lib.reorder(only, by: -1))
        XCTAssertFalse(lib.reorder(only, by: 1))
    }

    func testReorderOnlyAffectsSiblings() {
        let lib = library()
        let parent = lib.createFolder(named: "P")
        let kid1 = lib.createFolder(named: "K1", parentID: parent)
        let kid2 = lib.createFolder(named: "K2", parentID: parent)
        _ = lib.createFolder(named: "Other")
        XCTAssertTrue(lib.reorder(kid2, by: -1))
        XCTAssertEqual(lib.children(of: parent).map(\.id), [kid2, kid1])
    }

    func testEditChangesNameSymbolAndColourAndPersists() {
        let lib = library()
        let id = lib.createFolder(named: "Old")
        lib.edit(id) { f in
            f.name = "New"
            f.symbol = "brain"
            f.color = .teal
        }
        let reloaded = Library(url: url).folder(id)
        XCTAssertEqual(reloaded?.name, "New")
        XCTAssertEqual(reloaded?.symbol, "brain")
        XCTAssertEqual(reloaded?.color, .teal)
    }

    func testDeleteRemovesWholeSubtreeOnly() {
        let lib = library()
        let a = lib.createFolder(named: "A")
        let b = lib.createFolder(named: "B", parentID: a)
        let c = lib.createFolder(named: "C", parentID: b)
        let sibling = lib.createFolder(named: "Sibling")
        lib.deleteFolder(a)
        XCTAssertNil(lib.folder(a))
        XCTAssertNil(lib.folder(b))
        XCTAssertNil(lib.folder(c))
        XCTAssertNotNil(lib.folder(sibling))
    }

    func testVideosWithSubshelvesAreOrderedAndDeduplicated() {
        let lib = library()
        let a = lib.createFolder(named: "A")
        let b = lib.createFolder(named: "B", parentID: a)
        lib.save(video("v1"), to: a)
        lib.save(video("v1"), to: b)
        lib.save(video("v2"), to: b)
        XCTAssertEqual(lib.videos(in: a, includeSubshelves: false).map(\.id), ["v1"])
        XCTAssertEqual(lib.videos(in: a, includeSubshelves: true).map(\.id), ["v1", "v2"])
    }

    func testTreeNestsChildrenAndLeavesHaveNoChildren() {
        let lib = library()
        let a = lib.createFolder(named: "A")
        let b = lib.createFolder(named: "B", parentID: a)
        _ = lib.createFolder(named: "C", parentID: b)
        let root = lib.tree().first { $0.id == a }
        XCTAssertEqual(root?.children?.map(\.folder.name), ["B"])
        XCTAssertEqual(root?.children?.first?.children?.map(\.folder.name), ["C"])
        XCTAssertNil(root?.children?.first?.children?.first?.children)
    }

    func testOldLibraryFilesStillLoadWithoutParents() throws {
        // A file written before subshelves existed has no parentID key.
        let legacy = """
        [{"id":"8E1C6B7A-2F0E-4B8E-9A55-000000000001","name":"Old shelf","symbol":"folder","color":"indigo","videos":[]}]
        """
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try legacy.write(to: url, atomically: true, encoding: .utf8)
        let lib = Library(url: url)
        XCTAssertEqual(lib.folders.map(\.name), ["Old shelf"])
        XCTAssertNil(lib.folders[0].parentID)
    }
}

final class ShelfSymbolTests: XCTestCase {
    func testChoicesAreUniqueAndNonEmpty() {
        XCTAssertFalse(ShelfSymbols.all.isEmpty)
        XCTAssertEqual(Set(ShelfSymbols.all).count, ShelfSymbols.all.count)
        XCTAssertTrue(ShelfSymbols.all.allSatisfy { !$0.isEmpty })
    }
}

final class ShelfSubtreeTests: XCTestCase {
    func testSubtreeSizeCountsShelvesAndDistinctVideos() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        let a = lib.createFolder(named: "A")
        let b = lib.createFolder(named: "B", parentID: a)
        let v = Video(id: "v", title: "t", channel: "c", publishedAt: nil, durationSeconds: 1, viewCount: nil, categoryID: nil)
        lib.save(v, to: a)
        lib.save(v, to: b)
        let size = lib.subtreeSize(of: a)
        XCTAssertEqual(size.shelves, 2)
        XCTAssertEqual(size.videos, 2)
    }
}

final class ShelfPlacementTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func library() -> Library { Library(url: dir.appendingPathComponent("library.json")) }

    func testPlaceBeforeSiblingReordersTopLevel() {
        let lib = library()
        let x = lib.createFolder(named: "X")
        let y = lib.createFolder(named: "Y")
        let z = lib.createFolder(named: "Z")
        // Dragging down: x takes z's slot, so z moves up.
        XCTAssertTrue(lib.place(x, inside: nil, before: z))
        XCTAssertEqual(lib.children(of: nil).map(\.id).suffix(3), [y, z, x])
        XCTAssertEqual(Library(url: dir.appendingPathComponent("library.json")).children(of: nil).map(\.id).suffix(3), [y, z, x])
    }

    func testDraggingUpLandsBeforeTarget() {
        let lib = library()
        let x = lib.createFolder(named: "X")
        let y = lib.createFolder(named: "Y")
        let z = lib.createFolder(named: "Z")
        XCTAssertTrue(lib.place(z, inside: nil, before: x))
        XCTAssertEqual(lib.children(of: nil).map(\.id).suffix(3), [z, x, y])
    }

    func testDraggingToTheLastSlotWorks() {
        let lib = library()
        let x = lib.createFolder(named: "X")
        let y = lib.createFolder(named: "Y")
        XCTAssertTrue(lib.place(x, inside: nil, before: y))
        XCTAssertEqual(lib.children(of: nil).map(\.id).suffix(2), [y, x])
    }

    func testPlaceIntoParentAtPosition() {
        let lib = library()
        let p = lib.createFolder(named: "P")
        let k1 = lib.createFolder(named: "K1", parentID: p)
        let k2 = lib.createFolder(named: "K2", parentID: p)
        let x = lib.createFolder(named: "X")
        XCTAssertTrue(lib.place(x, inside: p, before: k2))
        XCTAssertEqual(lib.children(of: p).map(\.id), [k1, x, k2])
        XCTAssertEqual(lib.folder(x)?.parentID, p)
    }

    func testPlaceWithNoSiblingAppendsToParent() {
        let lib = library()
        let p = lib.createFolder(named: "P")
        let k1 = lib.createFolder(named: "K1", parentID: p)
        let x = lib.createFolder(named: "X")
        XCTAssertTrue(lib.place(x, inside: p, before: nil))
        XCTAssertEqual(lib.children(of: p).map(\.id), [k1, x])
    }

    func testSiblingFromAnotherParentFallsBackToAppend() {
        let lib = library()
        let p = lib.createFolder(named: "P")
        let k1 = lib.createFolder(named: "K1", parentID: p)
        let top = lib.createFolder(named: "Top")
        let x = lib.createFolder(named: "X")
        XCTAssertTrue(lib.place(x, inside: p, before: top))
        XCTAssertEqual(lib.children(of: p).map(\.id), [k1, x])
        XCTAssertTrue(lib.children(of: nil).map(\.id).contains(top))
    }

    func testCannotPlaceBeforeItself() {
        let lib = library()
        let x = lib.createFolder(named: "X")
        XCTAssertFalse(lib.place(x, inside: nil, before: x))
    }

    func testCannotPlaceIntoOwnSubtree() {
        let lib = library()
        let a = lib.createFolder(named: "A")
        let b = lib.createFolder(named: "B", parentID: a)
        XCTAssertFalse(lib.place(a, inside: b, before: nil))
        XCTAssertNil(lib.folder(a)?.parentID)
    }
}
