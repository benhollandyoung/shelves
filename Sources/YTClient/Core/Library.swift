import Foundation
import Observation

enum FolderColor: String, Codable, CaseIterable {
    case indigo, amber, rose, teal, orange, green

    var hex: UInt32 {
        switch self {
        case .indigo: 0x4B5BD6
        case .amber: 0xE0A526
        case .rose: 0xD9577A
        case .teal: 0x2A9D8F
        case .orange: 0xE76F2E
        case .green: 0x5B9A4A
        }
    }
}

/// SF Symbols offered when styling a shelf.
enum ShelfSymbols {
    static let all: [String] = [
        "folder", "books.vertical", "book.pages", "character.book.closed", "headphones",
        "function", "graduationcap", "brain", "flask", "chart.bar", "music.note",
        "globe", "paintbrush", "camera", "leaf", "bolt.fill",
    ]
}

struct Folder: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var symbol: String = "folder"
    var color: FolderColor = .indigo
    var videos: [Video] = []
    /// nil for a top-level shelf. Shelves nest by pointing at their parent.
    var parentID: Folder.ID? = nil
    /// Documents (PDFs, articles) on this shelf. Older libraries have none.
    var documents: [Document] = []

    init(id: UUID = UUID(), name: String, symbol: String = "folder", color: FolderColor = .indigo,
         videos: [Video] = [], parentID: Folder.ID? = nil, documents: [Document] = []) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.color = color
        self.videos = videos
        self.parentID = parentID
        self.documents = documents
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? "folder"
        color = try c.decodeIfPresent(FolderColor.self, forKey: .color) ?? .indigo
        videos = try c.decodeIfPresent([Video].self, forKey: .videos) ?? []
        parentID = try c.decodeIfPresent(UUID.self, forKey: .parentID)
        documents = try c.decodeIfPresent([Document].self, forKey: .documents) ?? []
    }
}

/// One node of the shelf tree. `children` is nil for a shelf with no subshelves, so outlines show no disclosure arrow.
struct ShelfNode: Identifiable, Hashable {
    let folder: Folder
    var children: [ShelfNode]?
    var id: Folder.ID { folder.id }
}

/// Shelves of bookmarked videos, nested as deep as you like, persisted as JSON.
@Observable
final class Library {
    private(set) var folders: [Folder]
    private let store: JSONStore<[Folder]>

    init(url: URL) {
        store = JSONStore(url: url)
        if let saved = try? store.load() {
            folders = saved
        } else {
            folders = Library.seedFolders
            try? store.save(folders)
        }
    }

    /// New installs start with no shelves. Create your own from the Desk or the sidebar.
    static let seedFolders: [Folder] = []

    // MARK: Lookup

    func folder(_ id: Folder.ID) -> Folder? { folders.first { $0.id == id } }

    /// Direct subshelves of `parentID`, in display order. Nil means top level.
    func children(of parentID: Folder.ID?) -> [Folder] {
        folders.filter { $0.parentID == parentID }
    }

    /// Every shelf below `id`, at any depth. Excludes `id` itself.
    func descendantIDs(of id: Folder.ID) -> Set<Folder.ID> {
        var result = Set<Folder.ID>()
        var queue = children(of: id).map(\.id)
        while let next = queue.popLast() {
            if result.insert(next).inserted {
                queue += children(of: next).map(\.id)
            }
        }
        return result
    }

    /// Ancestors and the shelf itself, root first. Guarded against malformed loops.
    func breadcrumb(to id: Folder.ID) -> [Folder] {
        var chain: [Folder] = []
        var current = folder(id)
        var hops = 0
        while let c = current, hops <= folders.count {
            chain.insert(c, at: 0)
            current = c.parentID.flatMap(folder)
            hops += 1
        }
        return chain
    }

    func tree() -> [ShelfNode] {
        nodes(under: nil)
    }

    private func nodes(under parent: Folder.ID?, depth: Int = 0) -> [ShelfNode] {
        guard depth < 64 else { return [] }
        return children(of: parent).map { f in
            let kids = nodes(under: f.id, depth: depth + 1)
            return ShelfNode(folder: f, children: kids.isEmpty ? nil : kids)
        }
    }

    /// The shelf followed by its subshelves, depth first. Used for "play with subshelves".
    private func branch(of id: Folder.ID, depth: Int = 0) -> [Folder] {
        guard depth < 64, let f = folder(id) else { return [] }
        return [f] + children(of: id).flatMap { branch(of: $0.id, depth: depth + 1) }
    }

    /// Videos on a shelf, optionally including all subshelves. Duplicates are dropped, keeping the first.
    func videos(in id: Folder.ID, includeSubshelves: Bool) -> [Video] {
        let shelves = includeSubshelves ? branch(of: id) : [folder(id)].compactMap { $0 }
        var seen = Set<String>()
        var out: [Video] = []
        for shelf in shelves {
            for video in shelf.videos where seen.insert(video.id).inserted {
                out.append(video)
            }
        }
        return out
    }

    // MARK: Create and edit

    @discardableResult
    func createFolder(named name: String, symbol: String = "folder", color: FolderColor = .indigo, parentID: Folder.ID? = nil) -> Folder.ID {
        let folder = Folder(name: name, symbol: symbol, color: color, parentID: parentID)
        folders.append(folder)
        persist()
        return folder.id
    }

    /// Change a shelf's name, symbol, colour or anything else on the folder.
    func edit(_ id: Folder.ID, _ change: (inout Folder) -> Void) {
        guard let i = folders.firstIndex(where: { $0.id == id }) else { return }
        change(&folders[i])
        persist()
    }

    /// Whether a shelf can live under `parent`. Never under itself or any of its own subshelves.
    func canMove(_ id: Folder.ID, toParent parent: Folder.ID?) -> Bool {
        guard folder(id) != nil else { return false }
        guard let parent else { return true }
        guard folder(parent) != nil, parent != id else { return false }
        return !descendantIDs(of: id).contains(parent)
    }

    @discardableResult
    func move(_ id: Folder.ID, toParent parent: Folder.ID?) -> Bool {
        guard canMove(id, toParent: parent), let i = folders.firstIndex(where: { $0.id == id }) else { return false }
        if folders[i].parentID == parent { return true }
        var moved = folders.remove(at: i)
        moved.parentID = parent
        folders.append(moved)
        persist()
        return true
    }

    /// Moves a shelf into `parent` at the drop position, the way a list does it.
    /// Dropping on a sibling that sits lower in the list lands just after it, so the shelf takes
    /// the target's slot. Dropping on one that sits higher lands just before it. With no sibling,
    /// the shelf goes to the end of the parent's shelves.
    @discardableResult
    func place(_ id: Folder.ID, inside parent: Folder.ID?, before sibling: Folder.ID?) -> Bool {
        guard id != sibling, canMove(id, toParent: parent),
              let from = folders.firstIndex(where: { $0.id == id }) else { return false }

        let targetBefore = sibling.flatMap { s in folders.firstIndex { $0.id == s && $0.parentID == parent } }
        let movingDown = targetBefore.map { $0 > from } ?? false

        var moved = folders.remove(at: from)
        moved.parentID = parent

        if let target = sibling.flatMap({ s in folders.firstIndex { $0.id == s && $0.parentID == parent } }) {
            folders.insert(moved, at: movingDown ? target + 1 : target)
        } else if let last = folders.lastIndex(where: { $0.parentID == parent }) {
            folders.insert(moved, at: last + 1)
        } else {
            folders.append(moved)
        }
        persist()
        return true
    }

    /// Move a shelf up (-1) or down (+1) among its siblings. Returns false at the edge.
    @discardableResult
    func reorder(_ id: Folder.ID, by offset: Int) -> Bool {
        guard let shelf = folder(id) else { return false }
        let parent = shelf.parentID
        let siblings = folders.indices.filter { folders[$0].parentID == parent }
        guard let position = siblings.firstIndex(where: { folders[$0].id == id }) else { return false }
        let target = position + offset
        guard siblings.indices.contains(target) else { return false }
        folders.swapAt(siblings[position], siblings[target])
        persist()
        return true
    }

    /// How many shelves and saved videos a delete of this shelf would remove. Videos are counted once per shelf.
    func subtreeSize(of id: Folder.ID) -> (shelves: Int, videos: Int) {
        let shelves = branch(of: id)
        return (shelves.count, shelves.reduce(0) { $0 + $1.videos.count })
    }

    /// Deletes the shelf and everything under it. Videos are removed too, so the UI should confirm first.
    func deleteFolder(_ id: Folder.ID) {
        let doomed = descendantIDs(of: id).union([id])
        folders.removeAll { doomed.contains($0.id) }
        persist()
    }

    // MARK: Videos

    func save(_ video: Video, to folderID: Folder.ID) {
        guard let i = folders.firstIndex(where: { $0.id == folderID }),
              !folders[i].videos.contains(where: { $0.id == video.id }) else { return }
        folders[i].videos.insert(video, at: 0)
        persist()
    }

    func remove(_ videoID: String, from folderID: Folder.ID) {
        guard let i = folders.firstIndex(where: { $0.id == folderID }) else { return }
        folders[i].videos.removeAll { $0.id == videoID }
        persist()
    }

    func addDocument(_ document: Document, to folderID: Folder.ID) {
        guard let i = folders.firstIndex(where: { $0.id == folderID }) else { return }
        folders[i].documents.insert(document, at: 0)
        persist()
    }

    /// Records where reading stopped in a document, on whichever shelf holds it.
    func setReadingProgress(_ documentID: Document.ID, progress: Double, lastPage: Int) {
        guard let i = folders.firstIndex(where: { $0.documents.contains { $0.id == documentID } }),
              let j = folders[i].documents.firstIndex(where: { $0.id == documentID }) else { return }
        folders[i].documents[j].progress = min(max(progress, 0), 1)
        folders[i].documents[j].lastPage = lastPage
        persist()
    }

    func removeDocument(_ documentID: Document.ID, from folderID: Folder.ID) {
        guard let i = folders.firstIndex(where: { $0.id == folderID }) else { return }
        folders[i].documents.removeAll { $0.id == documentID }
        persist()
    }

    /// Changes one document wherever it sits on a shelf. Returns false if no shelf holds it.
    @discardableResult
    func updateDocument(_ documentID: Document.ID, _ change: (inout Document) -> Void) -> Bool {
        for i in folders.indices {
            if let j = folders[i].documents.firstIndex(where: { $0.id == documentID }) {
                change(&folders[i].documents[j])
                persist()
                return true
            }
        }
        return false
    }

    /// Shelves that hold this video directly, so the UI can show a saved state.
    func folderIDs(containing videoID: String) -> Set<Folder.ID> {
        Set(folders.filter { $0.videos.contains { $0.id == videoID } }.map(\.id))
    }

    private func persist() {
        try? store.save(folders)
    }
}
