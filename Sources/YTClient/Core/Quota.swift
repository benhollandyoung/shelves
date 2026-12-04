import Foundation

/// What each YouTube Data API call costs, in quota units, and the daily allowance.
enum QuotaCost {
    static let dailyLimit = 10_000

    /// search.list costs 100 units. Everything else this app calls (videos.list) costs 1.
    static func units(forPath path: String) -> Int {
        path == "search" ? 100 : 1
    }
}

/// Units spent per local calendar day, keyed "yyyy-MM-dd".
struct QuotaLedger: Codable, Equatable {
    var days: [String: Int] = [:]
}

/// Counts the quota this app has spent. It only knows about its own requests, so its totals are
/// an estimate. Google's quota page is the source of truth.
final class QuotaMeter: @unchecked Sendable {
    /// Older days are dropped so the file stays small.
    static let keptDays = 60

    private let store: JSONStore<QuotaLedger>
    private let calendar: Calendar
    private let lock = NSLock()
    private var ledger: QuotaLedger

    init(url: URL, calendar: Calendar = .current) {
        store = JSONStore(url: url)
        self.calendar = calendar
        ledger = (try? store.load()) ?? QuotaLedger()
    }

    static func dayKey(for date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Adds units to the local day that contains `date`, and saves.
    func record(units: Int, at date: Date = Date()) {
        guard units > 0 else { return }
        lock.lock()
        defer { lock.unlock() }
        ledger.days[Self.dayKey(for: date, calendar: calendar), default: 0] += units
        if ledger.days.count > Self.keptDays {
            for key in ledger.days.keys.sorted().dropLast(Self.keptDays) {
                ledger.days[key] = nil
            }
        }
        try? store.save(ledger)
    }

    /// Units this app has spent on the local day containing `date`.
    func used(on date: Date = Date()) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return ledger.days[Self.dayKey(for: date, calendar: calendar)] ?? 0
    }

    /// Units left on that day, never below zero.
    func remaining(on date: Date = Date()) -> Int {
        max(0, QuotaCost.dailyLimit - used(on: date))
    }
}
