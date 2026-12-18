import Foundation

/// Lightweight snapshot of a sit used by pure-Swift calculators (decoupled from SwiftData).
struct SessionSnapshot: Sendable, Hashable {
    let stage: JhanaStage
    let lineage: JhanaLineage
    let date: Date
    let durationSeconds: Int
    let plannedDurationSeconds: Int
    let isShortSit: Bool
    let clarityQuality: ClarityQuality
    let factorTags: [JhanaFactorTag]
    let readinessSigns: [ReadinessSign]
    let vasiMasteries: [VasiMastery]
    let totalHindrancesNoted: Int
    let hindranceCounts: [HindranceCategory: Int]
    let timeToSettleSeconds: Int?
    let resolvedDurationCompleted: Bool
    let emergenceOffsetSeconds: Int?

    init(
        stage: JhanaStage,
        lineage: JhanaLineage = .suttaBrasington,
        date: Date,
        durationSeconds: Int,
        plannedDurationSeconds: Int? = nil,
        isShortSit: Bool = false,
        clarityQuality: ClarityQuality = .calmAndClear,
        factorTags: [JhanaFactorTag] = [],
        readinessSigns: [ReadinessSign] = [],
        vasiMasteries: [VasiMastery] = [],
        hindranceCounts: [HindranceCategory: Int] = [:],
        timeToSettleSeconds: Int? = nil,
        resolvedDurationCompleted: Bool = false,
        emergenceOffsetSeconds: Int? = nil
    ) {
        self.stage = stage
        self.lineage = lineage
        self.date = date
        self.durationSeconds = max(0, durationSeconds)
        self.plannedDurationSeconds = max(0, plannedDurationSeconds ?? durationSeconds)
        self.isShortSit = isShortSit
        self.clarityQuality = clarityQuality
        self.factorTags = factorTags
        self.readinessSigns = readinessSigns
        self.vasiMasteries = vasiMasteries
        self.hindranceCounts = hindranceCounts
        self.totalHindrancesNoted = hindranceCounts.values.reduce(0, +)
        self.timeToSettleSeconds = timeToSettleSeconds
        self.resolvedDurationCompleted = resolvedDurationCompleted
        self.emergenceOffsetSeconds = emergenceOffsetSeconds
    }

    init(record: SessionRecord) {
        self.stage = record.stage
        self.lineage = record.lineage
        self.date = record.date
        self.durationSeconds = record.durationSeconds
        self.plannedDurationSeconds = record.plannedDurationSeconds
        self.isShortSit = record.isShortSit
        self.clarityQuality = record.clarityQuality
        self.factorTags = record.factorTags
        self.readinessSigns = record.readinessSigns
        self.vasiMasteries = record.vasiMasteries
        self.hindranceCounts = [
            .craving: record.cravingNotedCount,
            .aversion: record.aversionNotedCount,
            .drowsiness: record.drowsinessNotedCount,
            .restlessness: record.restlessnessNotedCount,
            .doubt: record.doubtNotedCount
        ]
        self.totalHindrancesNoted = record.totalHindrancesNoted
        self.timeToSettleSeconds = record.timeToSettleSeconds
        self.resolvedDurationCompleted = record.resolvedDurationCompleted
        self.emergenceOffsetSeconds = record.emergenceOffsetSeconds
    }
}

struct WeekDayActivity: Identifiable, Hashable, Sendable {
    let id: String
    let dayKey: DayKey
    let shortSymbol: String
    let hasPracticed: Bool
    let isToday: Bool
}

struct DailyMinutesPoint: Identifiable, Hashable, Sendable {
    let id: String
    let dayKey: DayKey
    let label: String
    let minutes: Double
    let exactSeconds: Int
}

struct VasiLabSummary: Hashable, Sendable {
    let medianTimeToSettleSeconds: Int?
    let resolvedSitsCount: Int
    let totalTrackedAdhitthana: Int
    let accurateEmergencesCount: Int // within ±3 min (180s)
    let totalEmergenceAttempts: Int
    let recentEmergenceAccuracyText: String?
}

struct PracticeRhythmStats: Hashable, Sendable {
    let totalSits: Int
    let totalSeconds: Int
    let totalHonestMinutes: Int
    let daysPracticedLast7: Int
    let daysPracticedLast30: Int
    let consecutiveDays: Int
    let longestConsecutiveDays: Int
    let currentWeekStrip: [WeekDayActivity]
    let last7DaysChart: [DailyMinutesPoint]
    let totalHindrancesNoted: Int
    let hindranceBreakdown: [HindranceCategory: Int]
    let vasiLab: VasiLabSummary
}

/// Derives ALL practice metrics cleanly from `SessionRecord`s — zero stored counters, zero drift!
enum PracticeStatsCalculator {
    static func compute(
        from records: [SessionRecord],
        now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> PracticeRhythmStats {
        compute(from: records.map(SessionSnapshot.init(record:)), now: now, calendar: calendar, timeZone: timeZone)
    }

    static func compute(
        from sessions: [SessionSnapshot],
        now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> PracticeRhythmStats {
        let today = DayKey(date: now, timeZone: timeZone)

        // All sessions contribute truthfully to total seconds & minutes
        let totalSeconds = sessions.reduce(0) { $0 + $1.durationSeconds }
        let totalHonestMinutes = totalSeconds / 60

        // Active days set (any session >= 60s counts as showing up on the cushion)
        let activeDayKeys = Set(
            sessions
                .filter { $0.durationSeconds >= 60 }
                .map { DayKey(date: $0.date, timeZone: timeZone) }
        )

        // Practice rhythm: days practiced in last 7 and 30 days
        let last7Keys = Set((0..<7).map { today.addingDays(-$0, timeZone: timeZone) })
        let last30Keys = Set((0..<30).map { today.addingDays(-$0, timeZone: timeZone) })
        let daysLast7 = activeDayKeys.intersection(last7Keys).count
        let daysLast30 = activeDayKeys.intersection(last30Keys).count

        // Consecutive days ending today or yesterday (no penalty / reset surprise)
        var consecutive = 0
        if activeDayKeys.contains(today) {
            var cursor = today
            while activeDayKeys.contains(cursor) {
                consecutive += 1
                cursor = cursor.addingDays(-1, timeZone: timeZone)
            }
        } else {
            let yesterday = today.addingDays(-1, timeZone: timeZone)
            if activeDayKeys.contains(yesterday) {
                var cursor = yesterday
                while activeDayKeys.contains(cursor) {
                    consecutive += 1
                    cursor = cursor.addingDays(-1, timeZone: timeZone)
                }
            }
        }

        // Longest consecutive days computed directly from sorted active DayKeys
        let sortedDays = activeDayKeys.sorted()
        var longest = 0
        var run = 0
        var prev: DayKey?
        for day in sortedDays {
            if let p = prev, p.addingDays(1, timeZone: timeZone) == day {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
            prev = day
        }

        // Current week strip respecting user's Calendar.firstWeekday!
        var displayCal = calendar
        displayCal.timeZone = timeZone
        let weekStrip = buildCurrentWeekStrip(
            now: now,
            todayKey: today,
            activeDayKeys: activeDayKeys,
            calendar: displayCal,
            timeZone: timeZone
        )

        // Last 7 days bar chart using honest exact seconds / minutes (never rounding 10s up to 1 min!)
        let last7Chart = buildLast7DaysChart(
            sessions: sessions,
            todayKey: today,
            calendar: displayCal,
            timeZone: timeZone
        )

        // Hindrance totals
        var hindranceTotals: [HindranceCategory: Int] = [:]
        for cat in HindranceCategory.allCases {
            hindranceTotals[cat] = 0
        }
        for s in sessions {
            for (cat, count) in s.hindranceCounts {
                hindranceTotals[cat, default: 0] += count
            }
        }
        let totalHindrances = hindranceTotals.values.reduce(0, +)

        // Vasī Lab summary
        let settleTimes = sessions.compactMap(\.timeToSettleSeconds).sorted()
        let medianSettle: Int? = settleTimes.isEmpty ? nil : settleTimes[settleTimes.count / 2]
        let adhitthanaTracked = sessions.filter { !$0.isShortSit && $0.plannedDurationSeconds > 0 }
        let resolvedCount = adhitthanaTracked.filter(\.resolvedDurationCompleted).count

        let emergenceAttempts = sessions
            .sorted { $0.date > $1.date }
            .compactMap(\.emergenceOffsetSeconds)
        let recent5Emergences = Array(emergenceAttempts.prefix(5))
        let accurateEmergences = recent5Emergences.filter { abs($0) <= 180 }.count
        let emergenceText: String? = recent5Emergences.isEmpty
            ? nil
            : "Emerged within ±3 min in \(accurateEmergences) of your last \(recent5Emergences.count) emergence sits"

        return PracticeRhythmStats(
            totalSits: sessions.count,
            totalSeconds: totalSeconds,
            totalHonestMinutes: totalHonestMinutes,
            daysPracticedLast7: daysLast7,
            daysPracticedLast30: daysLast30,
            consecutiveDays: consecutive,
            longestConsecutiveDays: longest,
            currentWeekStrip: weekStrip,
            last7DaysChart: last7Chart,
            totalHindrancesNoted: totalHindrances,
            hindranceBreakdown: hindranceTotals,
            vasiLab: VasiLabSummary(
                medianTimeToSettleSeconds: medianSettle,
                resolvedSitsCount: resolvedCount,
                totalTrackedAdhitthana: adhitthanaTracked.count,
                accurateEmergencesCount: accurateEmergences,
                totalEmergenceAttempts: recent5Emergences.count,
                recentEmergenceAccuracyText: emergenceText
            )
        )
    }

    private static func buildCurrentWeekStrip(
        now: Date,
        todayKey: DayKey,
        activeDayKeys: Set<DayKey>,
        calendar: Calendar,
        timeZone: TimeZone
    ) -> [WeekDayActivity] {
        let startOfWeek: Date
        if let interval = calendar.dateInterval(of: .weekOfYear, for: now) {
            startOfWeek = interval.start
        } else {
            startOfWeek = calendar.startOfDay(for: now)
        }

        let symbols = calendar.veryShortWeekdaySymbols
        return (0..<7).map { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: startOfWeek) ?? startOfWeek
            let key = DayKey(date: date, timeZone: timeZone)
            let weekdayIndex = max(0, min(symbols.count - 1, calendar.component(.weekday, from: date) - 1))
            let symbol = symbols.isEmpty ? "" : symbols[weekdayIndex]
            return WeekDayActivity(
                id: key.rawValue,
                dayKey: key,
                shortSymbol: symbol,
                hasPracticed: activeDayKeys.contains(key),
                isToday: key == todayKey
            )
        }
    }

    private static func buildLast7DaysChart(
        sessions: [SessionSnapshot],
        todayKey: DayKey,
        calendar: Calendar,
        timeZone: TimeZone
    ) -> [DailyMinutesPoint] {
        var secondsByDay: [DayKey: Int] = [:]
        for session in sessions {
            let key = DayKey(date: session.date, timeZone: timeZone)
            secondsByDay[key, default: 0] += session.durationSeconds
        }

        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        let symbols = calendar.shortWeekdaySymbols

        return (0..<7).reversed().map { offset in
            let key = todayKey.addingDays(-offset, timeZone: timeZone)
            var comps = DateComponents()
            comps.year = key.year
            comps.month = key.month
            comps.day = key.day
            comps.hour = 12
            let anchor = gregorian.date(from: comps) ?? Date()
            let wd = max(0, min(symbols.count - 1, calendar.component(.weekday, from: anchor) - 1))
            let label = symbols.isEmpty ? key.rawValue : symbols[wd]
            let secs = secondsByDay[key] ?? 0
            return DailyMinutesPoint(
                id: key.rawValue,
                dayKey: key,
                label: label,
                minutes: Double(secs) / 60.0,
                exactSeconds: secs
            )
        }
    }
}
