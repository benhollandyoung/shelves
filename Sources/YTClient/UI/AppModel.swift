import Foundation
import Observation

/// What the shelf editor sheet is doing. Identifiable so SwiftUI can present it with `sheet(item:)`.
enum ShelfEditTarget: Identifiable, Hashable {
    case new(parent: Folder.ID?)
    case edit(Folder.ID)

    var id: String {
        switch self {
        case .new(let parent): "new-\(parent?.uuidString ?? "top")"
        case .edit(let folder): "edit-\(folder.uuidString)"
        }
    }
}

/// What the interest editor sheet is doing.
enum InterestEditTarget: Identifiable, Hashable {
    case new
    case edit(String)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let id): "edit-\(id)"
        }
    }
}

enum Route: Hashable {
    case desk
    case folder(Folder.ID)
    case review
    case history
    case channel(ChannelRef)
    case vocabulary
}

/// App-wide state. Owns the stores and the search model, and keeps them in step.
@Observable
@MainActor
final class AppModel {
    static let apiKeyDefault = "apiKey"

    let library: Library
    let viewing: ViewingLog
    let annotations: AnnotationStore
    let playback: PlaybackStore
    let vocabulary: VocabularyStore
    let flashcards: FlashcardStore
    /// Extracted text of imported documents, kept beside their files.
    let documentTexts: DocumentTextStore
    let quota: QuotaMeter
    let goals: GoalStore
    /// The extracted text of articles and PDFs, kept beside the library.
    let search: SearchModel
    private let interestStore: JSONStore<InterestProfile>

    /// Where the window is. Every change is recorded so Back can return to it.
    var route: Route = .desk {
        didSet {
            guard route != oldValue, !isRestoring else { return }
            backStack.append(oldValue)
            if backStack.count > 50 { backStack.removeFirst() }
        }
    }

    private(set) var backStack: [Route] = []
    private var isRestoring = false

    /// True when Back would do something: close search results, or return to an earlier screen.
    var canGoBack: Bool { search.hasSearched || !backStack.isEmpty }

    /// Closes search results first. Otherwise steps back to the last screen that still exists.
    func goBack() {
        if search.hasSearched {
            search.closeResults()
            return
        }
        while let previous = backStack.popLast() {
            if case .folder(let id) = previous, library.folder(id) == nil { continue }
            isRestoring = true
            route = previous
            isRestoring = false
            return
        }
    }
    /// Set to present the shelf editor. Lives here so every menu can open it.
    var shelfEditor: ShelfEditTarget?
    /// Set to ask for confirmation before deleting a shelf tree.
    var confirmDeleteShelf: Folder.ID?
    /// Set to present the interest editor from Settings or from a video's menu.
    var interestEditor: InterestEditTarget?

    var interests: InterestProfile {
        didSet {
            search.interests = interests
            try? interestStore.save(interests)
        }
    }

    var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: Self.apiKeyDefault) }
    }

    static let geminiKeyDefault = "geminiApiKey"
    /// The Gemini key, used only for explaining highlighted transcript text.
    var geminiKey: String {
        didSet { UserDefaults.standard.set(geminiKey, forKey: Self.geminiKeyDefault) }
    }

    /// Removes a saved Gemini model name that Google has retired, so the current default is used.
    static func migrateRetiredGeminiModel() {
        let saved = UserDefaults.standard.string(forKey: "geminiModel")
        if let saved, GeminiClient.retiredModels.contains(saved) {
            UserDefaults.standard.removeObject(forKey: "geminiModel")
        }
    }

    init(directory: URL = AppPaths.supportDirectory) {
        Self.migrateRetiredGeminiModel()
        library = Library(url: directory.appendingPathComponent("library.json"))
        viewing = ViewingLog(url: directory.appendingPathComponent("viewing.json"))
        annotations = AnnotationStore(url: directory.appendingPathComponent("annotations.json"))
        playback = PlaybackStore(url: directory.appendingPathComponent("playback.json"))
        vocabulary = VocabularyStore(url: directory.appendingPathComponent("vocabulary.json"))
        flashcards = FlashcardStore(directory: directory)
        documentTexts = DocumentTextStore(directory: directory.appendingPathComponent("Documents", isDirectory: true))
        geminiKey = UserDefaults.standard.string(forKey: Self.geminiKeyDefault) ?? ""
        interestStore = JSONStore(url: directory.appendingPathComponent("interests.json"))
        quota = QuotaMeter(url: directory.appendingPathComponent("quota.json"))
        goals = GoalStore(url: directory.appendingPathComponent("goals.json"))

        let loaded = (try? interestStore.load()) ?? InterestProfile.seed
        interests = loaded
        apiKey = UserDefaults.standard.string(forKey: Self.apiKeyDefault) ?? ""
        let meter = quota
        search = SearchModel(interests: loaded, makeSearcher: {
            YouTubeAPI(apiKey: UserDefaults.standard.string(forKey: AppModel.apiKeyDefault) ?? "", quota: meter)
        })
    }

    var folderNames: [Folder.ID: String] {
        Dictionary(uniqueKeysWithValues: library.folders.map { ($0.id, $0.name) })
    }

    /// The most recent session, shown as "pick up where you left off".
    /// The session the Desk offers to resume. Nil when it has been dismissed.
    var lastSession: WatchSession? {
        guard let latest = viewing.data.sessions.filter({ $0.contentKind == nil }).max(by: { $0.startedAt < $1.startedAt }) else {
            return nil
        }
        return latest.id.uuidString == UserDefaults.standard.string(forKey: Self.dismissedResumeDefault) ? nil : latest
    }

    static let dismissedResumeDefault = "dismissedResumeSession"

    /// Hides the Desk's resume card and forgets the saved position, so it doesn't offer to resume either.
    /// The card comes back when you watch something new.
    func dismissResume(_ session: WatchSession) {
        UserDefaults.standard.set(session.id.uuidString, forKey: Self.dismissedResumeDefault)
        playback.clear(session.videoID)
    }

    func review(containing date: Date) -> WeeklyReview {
        WeeklyReview.make(
            sessions: viewing.data.sessions,
            containing: date,
            interests: interests,
            folderNames: folderNames
        )
    }

    func deleteShelf(_ id: Folder.ID) {
        let doomed = library.descendantIDs(of: id).union([id])
        if case .folder(let current) = route, doomed.contains(current) {
            route = .desk
        }
        library.deleteFolder(id)
    }

    func deleteSummary(for id: Folder.ID) -> String {
        let size = library.subtreeSize(of: id)
        let shelves = size.shelves == 1 ? "this shelf" : "\(size.shelves) shelves, including subshelves,"
        let videos = size.videos == 1 ? "1 saved video" : "\(size.videos) saved videos"
        return "This removes \(shelves) and \(videos). The videos on YouTube are not affected."
    }
}
