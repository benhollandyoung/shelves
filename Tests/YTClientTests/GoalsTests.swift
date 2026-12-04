import XCTest
@testable import YTClient

final class GoalsTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func review(_ totals: [(String, Int)]) -> WeeklyReview {
        WeeklyReview(
            weekStart: Date(timeIntervalSince1970: 0),
            days: [],
            totalSeconds: totals.reduce(0) { $0 + $1.1 },
            watchingSeconds: totals.reduce(0) { $0 + $1.1 },
            readingSeconds: 0,
            folderTotals: [],
            interestTotals: totals.map { FolderTotal(id: $0.0, name: $0.0, seconds: $0.1) },
            interestCoverage: 0,
            suggestions: []
        )
    }

    private var profile: InterestProfile { TestInterests.profile }

    // MARK: Store

    func testGoalsPersistAndZeroClearsAGoal() {
        let url = dir.appendingPathComponent("goals.json")
        let store = GoalStore(url: url)
        store.set(180, for: "german")
        store.set(60, for: "maths")
        store.set(0, for: "maths")
        XCTAssertEqual(GoalStore(url: url).minutes(for: "german"), 180)
        XCTAssertEqual(GoalStore(url: url).minutes(for: "maths"), 0)
        XCTAssertEqual(GoalStore(url: url).goals, ["german": 180])
    }

    func testNoGoalMeansZero() {
        XCTAssertEqual(GoalStore(url: dir.appendingPathComponent("goals.json")).minutes(for: "anything"), 0)
    }

    // MARK: Progress

    func testHalfwayThroughAGoal() {
        let progress = GoalMath.progress(goals: ["german": 180], review: review([("German", 90 * 60)]), interests: profile)
        XCTAssertEqual(progress.count, 1)
        XCTAssertEqual(progress[0].label, "German")
        XCTAssertEqual(progress[0].goalMinutes, 180)
        XCTAssertEqual(progress[0].watchedMinutes, 90)
        XCTAssertEqual(progress[0].ratio, 0.5, accuracy: 0.0001)
        XCTAssertEqual(progress[0].fraction, 0.5, accuracy: 0.0001)
    }

    func testFractionIsClampedButRatioIsNot() {
        let progress = GoalMath.progress(goals: ["maths": 60], review: review([("Mathematics", 150 * 60)]), interests: profile)
        XCTAssertEqual(progress[0].ratio, 2.5, accuracy: 0.0001)
        XCTAssertEqual(progress[0].fraction, 1.0)
        XCTAssertEqual(progress[0].watchedMinutes, 150)
    }

    func testNoWatchingMeansZeroProgress() {
        let progress = GoalMath.progress(goals: ["german": 120], review: review([]), interests: profile)
        XCTAssertEqual(progress[0].watchedMinutes, 0)
        XCTAssertEqual(progress[0].fraction, 0)
    }

    func testGoalsWithZeroMinutesAreLeftOut() {
        let progress = GoalMath.progress(goals: ["german": 0, "maths": 30], review: review([]), interests: profile)
        XCTAssertEqual(progress.map(\.interestID), ["maths"])
    }

    func testDisabledInterestsAreLeftOut() {
        var disabled = profile
        disabled.interests[disabled.interests.firstIndex { $0.id == "german" }!].enabled = false
        let progress = GoalMath.progress(goals: ["german": 120], review: review([]), interests: disabled)
        XCTAssertTrue(progress.isEmpty)
    }

    func testProgressFollowsInterestOrder() {
        let progress = GoalMath.progress(goals: ["swift": 30, "german": 30], review: review([]), interests: profile)
        XCTAssertEqual(progress.map(\.interestID), ["german", "swift"])
    }

    // MARK: Formatting

    func testHoursAndMinutesReadNaturally() {
        XCTAssertEqual(GoalMath.formatMinutes(45), "45m")
        XCTAssertEqual(GoalMath.formatMinutes(120), "2h")
        XCTAssertEqual(GoalMath.formatMinutes(150), "2h 30m")
        XCTAssertEqual(GoalMath.formatMinutes(0), "0m")
    }

    func testGoalStepsAreHalfHours() {
        XCTAssertEqual(GoalMath.goalStep, 30)
        XCTAssertEqual(GoalMath.goalRange, 0...2400)
    }
}
