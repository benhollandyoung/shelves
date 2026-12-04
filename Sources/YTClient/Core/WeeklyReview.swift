import Foundation

struct DayTotal: Identifiable, Equatable {
    let day: Date
    let seconds: Int
    var id: Date { day }
}

struct FolderTotal: Identifiable, Equatable {
    let id: String
    let name: String
    let seconds: Int
}

/// A summary of one calendar week, built from viewing sessions.
struct WeeklyReview: Equatable {
    let weekStart: Date
    let days: [DayTotal]
    let totalSeconds: Int
    /// Time spent on videos and on documents, reported separately.
    let watchingSeconds: Int
    let readingSeconds: Int
    let folderTotals: [FolderTotal]
    /// Watch time by interest, largest first. Videos that match no interest are grouped as "Unmatched".
    let interestTotals: [FolderTotal]
    /// Share of watch time spent on videos that match an enabled interest, 0...1.
    let interestCoverage: Double
    let suggestions: [String]

    var activeDays: Int { days.filter { $0.seconds > 0 }.count }

    static func weekKey(containing date: Date, calendar: Calendar = .current) -> String {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        let f = DateFormatter()
        f.calendar = calendar
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: start)
    }

    static func make(
        sessions: [WatchSession],
        containing date: Date,
        interests: InterestProfile,
        folderNames: [Folder.ID: String],
        calendar: Calendar = .current
    ) -> WeeklyReview {
        let interval = calendar.dateInterval(of: .weekOfYear, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 7 * 86_400)
        let week = sessions.filter { interval.contains($0.startedAt) }

        let days: [DayTotal] = (0..<7).map { offset in
            let day = calendar.date(byAdding: .day, value: offset, to: interval.start) ?? interval.start
            let seconds = week
                .filter { calendar.isDate($0.startedAt, inSameDayAs: day) }
                .reduce(0) { $0 + $1.seconds }
            return DayTotal(day: day, seconds: seconds)
        }

        let total = week.reduce(0) { $0 + $1.seconds }
        let reading = week.filter { $0.contentKind != nil }.reduce(0) { $0 + $1.seconds }

        var byFolder: [String: Int] = [:]
        for s in week {
            let name = s.folderID.flatMap { folderNames[$0] } ?? "Search"
            byFolder[name, default: 0] += s.seconds
        }
        let folderTotals = byFolder
            .map { FolderTotal(id: $0.key, name: $0.key, seconds: $0.value) }
            .sorted { $0.seconds > $1.seconds }

        var byInterest: [String: Int] = [:]
        for s in week {
            let name = interests.bestMatch(title: s.title, channel: s.channel)?.label ?? "Unmatched"
            byInterest[name, default: 0] += s.seconds
        }
        let interestTotals = byInterest
            .map { FolderTotal(id: $0.key, name: $0.key, seconds: $0.value) }
            .sorted { $0.seconds > $1.seconds }

        let matched = week
            .filter { interests.bestMatch(title: $0.title, channel: $0.channel) != nil }
            .reduce(0) { $0 + $1.seconds }
        let coverage = total == 0 ? 0 : Double(matched) / Double(total)

        return WeeklyReview(
            weekStart: interval.start,
            days: days,
            totalSeconds: total,
            watchingSeconds: total - reading,
            readingSeconds: reading,
            folderTotals: folderTotals,
            interestTotals: interestTotals,
            interestCoverage: coverage,
            suggestions: makeSuggestions(total: total, coverage: coverage)
        )
    }

    /// Plain rules, not model output. Each one states the number it came from. At most two.
    static func makeSuggestions(total: Int, coverage: Double) -> [String] {
        guard total > 0 else {
            return ["Nothing watched this week. Start with one of your interests on the Desk."]
        }
        var out: [String] = []
        if coverage < 0.5 {
            out.append("Only \(Int(coverage * 100))% of your watching matched your interests. Widen a shelf or check Interests in Settings.")
        } else {
            out.append("\(Int(coverage * 100))% of your watching matched your interests. Keep the rhythm.")
        }
        return Array(out.prefix(2))
    }
}
