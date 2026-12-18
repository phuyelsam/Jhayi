import Foundation
import Synchronization

/// Injectable time provider so domain engines and session controllers can be unit-tested deterministically.
protocol ClockProvider: Sendable {
    var now: Date { get }
}

struct SystemClock: ClockProvider {
    var now: Date { Date() }
}

final class MutableTestClock: ClockProvider {
    private let currentDate: Mutex<Date>

    init(start: Date) {
        self.currentDate = Mutex(start)
    }

    var now: Date {
        currentDate.withLock { $0 }
    }

    func advance(by seconds: TimeInterval) {
        currentDate.withLock { $0 = $0.addingTimeInterval(seconds) }
    }

    func set(_ date: Date) {
        currentDate.withLock { $0 = date }
    }
}

/// Calendar-independent Gregorian YYYY-MM-DD key built from integer components.
/// Immune to Thai Buddhist calendar (2569 vs 2026) and Arabic/non-Latin numerals.
struct DayKey: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    var rawValue: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    var description: String { rawValue }

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        let comps = gregorian.dateComponents([.year, .month, .day], from: date)
        self.year = comps.year ?? 2026
        self.month = comps.month ?? 1
        self.day = comps.day ?? 1
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]),
              (1...12).contains(m),
              (1...31).contains(d) else {
            return nil
        }
        self.year = y
        self.month = m
        self.day = d
    }

    static func today(now: Date = Date(), timeZone: TimeZone = .autoupdatingCurrent) -> DayKey {
        DayKey(date: now, timeZone: timeZone)
    }

    func addingDays(_ offset: Int, timeZone: TimeZone = .autoupdatingCurrent) -> DayKey {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12 // Noon avoids DST boundary shifts!
        guard let anchor = gregorian.date(from: comps),
              let shifted = gregorian.date(byAdding: .day, value: offset, to: anchor) else {
            return self
        }
        return DayKey(date: shifted, timeZone: timeZone)
    }

    static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        if lhs.month != rhs.month { return lhs.month < rhs.month }
        return lhs.day < rhs.day
    }
}
