import XCTest
@testable import YTClient

final class QuotaTests: XCTestCase {
    private var dir: URL!
    private var cal: Calendar!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/London")!
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private func meter() -> QuotaMeter {
        QuotaMeter(url: dir.appendingPathComponent("quota.json"), calendar: cal)
    }

    func testCostsMatchTheAPIPricing() {
        XCTAssertEqual(QuotaCost.units(forPath: "search"), 100)
        XCTAssertEqual(QuotaCost.units(forPath: "videos"), 1)
        XCTAssertEqual(QuotaCost.dailyLimit, 10_000)
    }

    func testStartsAtZeroWithFullRemaining() {
        let q = meter()
        XCTAssertEqual(q.used(on: at(2026, 12, 4)), 0)
        XCTAssertEqual(q.remaining(on: at(2026, 12, 4)), 10_000)
    }

    func testRecordsAddUpWithinADay() {
        let q = meter()
        let day = at(2026, 12, 4)
        q.record(units: 100, at: day)
        q.record(units: 1, at: at(2026, 12, 4, 18))
        XCTAssertEqual(q.used(on: day), 101)
        XCTAssertEqual(q.remaining(on: day), 9_899)
    }

    func testCountsRollOverAtLocalMidnight() {
        let q = meter()
        q.record(units: 100, at: at(2026, 12, 4, 23, 59))
        q.record(units: 1, at: at(2026, 12, 5, 0, 1))
        XCTAssertEqual(q.used(on: at(2026, 12, 4, 23, 59)), 100)
        XCTAssertEqual(q.used(on: at(2026, 12, 5, 0, 1)), 1)
    }

    func testRemainingNeverGoesBelowZero() {
        let q = meter()
        let day = at(2026, 12, 4)
        for _ in 0..<101 { q.record(units: 100, at: day) }
        XCTAssertEqual(q.used(on: day), 10_100)
        XCTAssertEqual(q.remaining(on: day), 0)
    }

    func testTotalsPersistAcrossInstances() {
        let day = at(2026, 12, 4)
        meter().record(units: 250, at: day)
        XCTAssertEqual(meter().used(on: day), 250)
    }

    func testOldDaysArePrunedSoTheFileStaysSmall() throws {
        let q = meter()
        for offset in 0..<90 {
            let day = cal.date(byAdding: .day, value: -offset, to: at(2026, 12, 4))!
            q.record(units: 1, at: day)
        }
        let saved = try JSONStore<QuotaLedger>(url: dir.appendingPathComponent("quota.json")).load()
        XCTAssertLessThanOrEqual(saved?.days.count ?? 0, 60)
        XCTAssertEqual(q.used(on: at(2026, 12, 4)), 1)
    }

    func testZeroUnitsAreIgnored() {
        let q = meter()
        q.record(units: 0, at: at(2026, 12, 4))
        XCTAssertEqual(q.used(on: at(2026, 12, 4)), 0)
    }
}
