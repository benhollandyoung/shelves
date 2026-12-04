import Foundation
import Observation

/// One stretch of watching. `seconds` is wall-clock time with the player open, capped at the video length.
struct WatchSession: Identifiable, Codable, Hashable {
    var id = UUID()
    var videoID: String
    var title: String
    var channel: String
    var folderID: Folder.ID?
    var startedAt: Date
    var seconds: Int
    /// YouTube's channel ID, when the video had one. Older sessions don't have it.
    var channelID: String? = nil
    /// nil for a video. Set to the document's kind for reading sessions, where `videoID` holds the document ID.
    var contentKind: DocumentKind? = nil
}

struct ViewingData: Codable, Equatable {
    var sessions: [WatchSession] = []
    /// Free-text reflection per week, keyed by the week's start date.
    var reflections: [String: String] = [:]
}

@Observable
final class ViewingLog {
    private(set) var data: ViewingData
    private let store: JSONStore<ViewingData>

    init(url: URL) {
        store = JSONStore(url: url)
        data = (try? store.load()) ?? ViewingData()
    }

    func record(_ session: WatchSession) {
        guard session.seconds > 0 else { return }
        data.sessions.append(session)
        persist()
    }

    /// Removes the sessions that match. Persists only if something was removed.
    func removeSessions(where shouldRemove: (WatchSession) -> Bool) {
        let before = data.sessions.count
        data.sessions.removeAll(where: shouldRemove)
        if data.sessions.count != before { persist() }
    }

    func setReflection(_ text: String, forWeek key: String) {
        data.reflections[key] = text
        persist()
    }

    private func persist() {
        try? store.save(data)
    }
}
