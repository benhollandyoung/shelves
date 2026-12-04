import Foundation

/// One video watched on one day. Minute-by-minute sessions are combined into a single entry.
struct HistoryEntry: Identifiable, Hashable {
    let videoID: String
    let title: String
    let channel: String
    let channelID: String?
    let lastWatched: Date
    let seconds: Int
    /// Set for reading sessions. `videoID` then holds the document's ID.
    var documentKind: DocumentKind? = nil

    var id: String { videoID }
}

/// A day of history, with its entries latest first.
struct HistoryDay: Identifiable, Hashable {
    let day: Date
    let entries: [HistoryEntry]

    var id: Date { day }
}

enum WatchHistory {
    /// Groups sessions by day (newest first), then by video within the day (latest watch first).
    static func days(from sessions: [WatchSession], calendar: Calendar = .current) -> [HistoryDay] {
        let byDay = Dictionary(grouping: sessions) { calendar.startOfDay(for: $0.startedAt) }
        return byDay.keys.sorted(by: >).map { day in
            let todays = byDay[day] ?? []
            let byVideo = Dictionary(grouping: todays, by: \.videoID)
            let entries: [HistoryEntry] = byVideo.map { videoID, parts in
                let latest = parts.max { $0.startedAt < $1.startedAt }!
                return HistoryEntry(
                    videoID: videoID,
                    title: latest.title,
                    channel: latest.channel,
                    channelID: latest.channelID,
                    lastWatched: latest.startedAt,
                    seconds: parts.reduce(0) { $0 + $1.seconds },
                    documentKind: latest.contentKind
                )
            }
            return HistoryDay(day: day, entries: entries.sorted { $0.lastWatched > $1.lastWatched })
        }
    }
}

extension ViewingLog {
    /// Removes one video's sessions on the day of `date`. Other days and other videos are kept.
    func removeHistory(videoID: String, onDayOf date: Date, calendar: Calendar = .current) {
        removeSessions { $0.videoID == videoID && calendar.isDate($0.startedAt, inSameDayAs: date) }
    }

    /// Removes all watch history. Reflections are kept.
    func clearHistory() {
        removeSessions { _ in true }
    }
}
