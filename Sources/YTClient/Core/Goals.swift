import Foundation
import Observation

/// Optional weekly minute goals, keyed by interest id. No entry, or zero, means no goal.
@Observable
final class GoalStore {
    private(set) var goals: [String: Int]
    private let store: JSONStore<[String: Int]>

    init(url: URL) {
        store = JSONStore(url: url)
        goals = (try? store.load()) ?? [:]
    }

    func minutes(for interestID: String) -> Int {
        goals[interestID] ?? 0
    }

    /// Setting zero removes the goal.
    func set(_ minutes: Int, for interestID: String) {
        if minutes > 0 {
            goals[interestID] = minutes
        } else {
            goals[interestID] = nil
        }
        try? store.save(goals)
    }
}

/// Progress toward one weekly goal.
struct GoalProgress: Identifiable, Equatable {
    let interestID: String
    let label: String
    let goalMinutes: Int
    let watchedSeconds: Int

    var id: String { interestID }

    /// Whole minutes watched, for display.
    var watchedMinutes: Int { watchedSeconds / 60 }

    /// Watched time over goal. Can exceed 1, so the UI can say how far past the goal you went.
    var ratio: Double {
        Double(watchedSeconds) / Double(goalMinutes * 60)
    }

    /// `ratio` clamped to 0...1, for a progress bar.
    var fraction: Double {
        min(max(ratio, 0), 1)
    }
}

enum GoalMath {
    /// Stepper increment and range for a weekly goal, in minutes.
    static let goalStep = 30
    static let goalRange = 0...2400

    /// Progress for each enabled interest that has a goal, in the profile's order.
    /// Watch time comes from the week's review, which matches interests by label.
    static func progress(goals: [String: Int], review: WeeklyReview, interests: InterestProfile) -> [GoalProgress] {
        interests.enabled.compactMap { interest in
            let goal = goals[interest.id] ?? 0
            guard goal > 0 else { return nil }
            let seconds = review.interestTotals.first { $0.id == interest.label }?.seconds ?? 0
            return GoalProgress(interestID: interest.id, label: interest.label, goalMinutes: goal, watchedSeconds: seconds)
        }
    }

    /// "45m", "2h", or "2h 30m".
    static func formatMinutes(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes)m" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }
}
