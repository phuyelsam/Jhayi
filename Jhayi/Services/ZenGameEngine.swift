import Foundation
import HealthKit
import SwiftData

struct SessionCompletionOutcome: Equatable, Sendable {
    let actualSeconds: Int
    let isShortSit: Bool
    let xpEarned: Int
    let hitDailyXPCap: Bool
    let seedsEarned: Int
    let daysPracticedLast7: Int
    let daysPracticedLast30: Int
    let syncedToHealthKit: Bool
    let stageTitle: String
    let lineage: JhanaLineage
    let factorTags: [JhanaFactorTag]
    let clarityQuality: ClarityQuality
    let stagePractice: StagePracticeSummary
    let emergenceOffsetSeconds: Int?
    let persistenceWarning: String?
}

/// Honest, calm-technology persistence & progression engine:
/// - Zero fabricated defaults, zero seeded fake sits, zero bot peers
/// - Uses Gregorian `DayKey` immune to regional calendar/numeral shifts
/// - Derives rhythm, totals, and week strips from real `SessionRecord`s
/// - Surfaces save failures via `os.Logger` and explicit error messages
@MainActor
enum ZenGameEngine {
    static func todayDayKey(now: Date = Date(), timeZone: TimeZone = .autoupdatingCurrent) -> String {
        DayKey(date: now, timeZone: timeZone).rawValue
    }

    @discardableResult
    static func saveContext(_ context: ModelContext, operation: String) -> String? {
        do {
            try context.save()
            return nil
        } catch {
            ZenLogger.persistence.error("SwiftData save failed during \(operation, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return "Could not save changes (\(operation)). Please check device storage."
        }
    }

    /// Creates a clean zero-state profile and today's gentle intentions on first launch.
    @discardableResult
    static func bootstrapIfNeeded(
        context: ModelContext,
        clock: ClockProvider = SystemClock(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String? {
        let now = clock.now
        let dayKey = todayDayKey(now: now, timeZone: timeZone)

        let existingProfiles = (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []
        let profile: UserProfile
        if let first = existingProfiles.first {
            profile = first
        } else {
            profile = UserProfile(todayDayKey: dayKey)
            context.insert(profile)
        }

        normalizeDailyWindow(profile: profile, now: now, timeZone: timeZone)
        ensureDailyIntentions(context: context, now: now, timeZone: timeZone)
        return saveContext(context, operation: "bootstrap")
    }

    /// Refreshes day-keyed windows & intentions on scene activation, midnight rollover, or time changes (§1.9).
    @discardableResult
    static func refreshForCurrentDay(
        profile: UserProfile,
        context: ModelContext,
        clock: ClockProvider = SystemClock(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String? {
        let now = clock.now
        normalizeDailyWindow(profile: profile, now: now, timeZone: timeZone)
        ensureDailyIntentions(context: context, now: now, timeZone: timeZone)
        return saveContext(context, operation: "daily-refresh")
    }

    static func normalizeDailyWindow(
        profile: UserProfile,
        now: Date = Date(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) {
        let key = todayDayKey(now: now, timeZone: timeZone)
        if profile.todayDayKey != key {
            profile.todayCalmXP = 0
            profile.todaySeedsEarned = 0
            profile.todayDayKey = key
        }
    }

    static func ensureDailyIntentions(
        context: ModelContext,
        now: Date = Date(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) {
        let key = todayDayKey(now: now, timeZone: timeZone)
        let all = (try? context.fetch(FetchDescriptor<DailyIntentionState>())) ?? []
        let todays = all.filter { $0.dateDayKey == key }
        guard todays.isEmpty else { return }

        // Clean up past days without penalty (completed intentions were already auto-credited!)
        for old in all where old.dateDayKey != key {
            context.delete(old)
        }

        let intentions = [
            DailyIntentionState(
                intentionKey: "intention-sit-\(key)",
                title: "Settle for one eyes-closed sit",
                subtitle: "Show up calmly — rest days are always welcome",
                iconName: "figure.mind.and.body",
                targetCount: 1,
                dateDayKey: key
            ),
            DailyIntentionState(
                intentionKey: "intention-breath-\(key)",
                title: "Optional pre-sit breath settling",
                subtitle: "Complete at least 1 round in the Breath Lab",
                iconName: "wind",
                targetCount: 1,
                dateDayKey: key
            )
        ]
        intentions.forEach { context.insert($0) }
    }

    static func stagePractice(
        for stage: JhanaStage,
        sessions: [SessionRecord],
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> StagePracticeSummary {
        StagePracticeEngine.summarize(stage: stage, records: sessions, timeZone: timeZone)
    }

    /// Records a Breath Lab session honestly — credit only if at least 1 complete round finished (§1.4).
    @discardableResult
    static func recordPranayamaSession(
        practice: PranayamaPractice,
        actualElapsedSeconds: Int,
        roundsCompleted: Int,
        plannedRounds: Int,
        chainedIntoSit: Bool,
        profile: UserProfile,
        context: ModelContext,
        clock: ClockProvider = SystemClock(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> PranayamaRewardEvaluation {
        let now = clock.now
        normalizeDailyWindow(profile: profile, now: now, timeZone: timeZone)

        let eval = RewardPolicy.evaluatePranayama(
            roundsCompleted: roundsCompleted,
            plannedRounds: plannedRounds,
            todaySeedsEarnedSoFar: profile.todaySeedsEarned
        )

        // Only log to history if at least 10s elapsed or 1 round completed
        if actualElapsedSeconds >= 10 || roundsCompleted >= 1 {
            context.insert(PranayamaRecord(
                practiceID: practice.id,
                title: practice.title,
                date: now,
                durationSeconds: max(0, actualElapsedSeconds),
                roundsCompleted: max(0, roundsCompleted),
                chainedIntoJhanaSit: chainedIntoSit
            ))
        }

        if eval.seedsEarned > 0 {
            profile.lotusSeeds += eval.seedsEarned
            profile.todaySeedsEarned += eval.seedsEarned
        }

        if eval.qualifiesForIntention {
            let key = todayDayKey(now: now, timeZone: timeZone)
            let intentions = (try? context.fetch(FetchDescriptor<DailyIntentionState>())) ?? []
            for item in intentions where item.dateDayKey == key && item.intentionKey.hasPrefix("intention-breath") {
                item.currentCount = min(item.targetCount, item.currentCount + 1)
                if item.isCompleted {
                    item.isCompletedAutoCredited = true
                }
            }
        }

        _ = saveContext(context, operation: "record-pranayama")
        return eval
    }

    /// Records a completed sit with truthful duration, exact active HealthKit intervals, and honest reward rules.
    static func recordCompletedSit(
        stage: JhanaStage,
        lineage: JhanaLineage,
        actualActiveSeconds: Int,
        plannedDurationSeconds: Int,
        pausedSeconds: Int = 0,
        activeIntervals: [DateInterval]? = nil,
        clarityQuality: ClarityQuality,
        factorTags: [JhanaFactorTag],
        readinessSigns: [ReadinessSign],
        vasiMasteries: [VasiMastery],
        hindranceCounts: [HindranceCategory: Int],
        spokenVoiceTriggersCount: Int,
        preSitPranayamaName: String?,
        soundscape: AmbientSoundscape,
        notes: String = "",
        timeToSettleSeconds: Int? = nil,
        resolvedDurationCompleted: Bool = false,
        emergenceOffsetSeconds: Int? = nil,
        stateOfMindValence: Double? = nil,
        stateOfMindLabels: [HKStateOfMind.Label] = [],
        profile: UserProfile,
        context: ModelContext,
        healthKit: HealthStoreProtocol,
        clock: ClockProvider = SystemClock(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) async -> SessionCompletionOutcome {
        let now = clock.now
        let clampedActive = max(0, actualActiveSeconds)
        normalizeDailyWindow(profile: profile, now: now, timeZone: timeZone)

        let reward = RewardPolicy.evaluateSit(
            actualActiveSeconds: clampedActive,
            plannedDurationSeconds: plannedDurationSeconds,
            todayXPEarnedSoFar: profile.todayCalmXP,
            todaySeedsEarnedSoFar: profile.todaySeedsEarned
        )

        profile.todayCalmXP += reward.xpEarned
        profile.totalCalmXP += reward.xpEarned
        profile.todaySeedsEarned += reward.seedsEarned
        profile.lotusSeeds += reward.seedsEarned

        // Write ONLY truthful active intervals to Apple Health (never inflated to 60s!)
        var savedHKIDs: [String] = []
        if profile.healthKitSyncEnabled && clampedActive >= 1 {
            let intervals: [DateInterval]
            if let explicit = activeIntervals, !explicit.isEmpty {
                intervals = explicit
            } else {
                let start = now.addingTimeInterval(-TimeInterval(clampedActive))
                intervals = [DateInterval(start: start, end: now)]
            }
            savedHKIDs = await healthKit.saveMindfulIntervals(intervals)

            if let valence = stateOfMindValence {
                _ = await healthKit.saveStateOfMind(valence: valence, labels: stateOfMindLabels, date: now)
            }
        }

        let record = SessionRecord(
            stage: stage,
            lineage: lineage,
            title: stage.shortTitle,
            date: now,
            durationSeconds: clampedActive,
            plannedDurationSeconds: plannedDurationSeconds,
            pausedSeconds: pausedSeconds,
            isShortSit: reward.isShortSit,
            xpAwarded: reward.xpEarned,
            lotusSeedsAwarded: reward.seedsEarned,
            clarityQuality: clarityQuality,
            factorTags: factorTags,
            readinessSigns: readinessSigns,
            vasiMasteries: vasiMasteries,
            hindranceCounts: hindranceCounts,
            spokenVoiceTriggersCount: spokenVoiceTriggersCount,
            preSitPranayamaName: preSitPranayamaName,
            soundscape: soundscape,
            syncedToHealthKit: !savedHKIDs.isEmpty,
            healthKitSampleIDs: savedHKIDs,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            timeToSettleSeconds: timeToSettleSeconds,
            resolvedDurationCompleted: resolvedDurationCompleted,
            emergenceOffsetSeconds: emergenceOffsetSeconds
        )
        context.insert(record)

        // Auto-credit daily sit intention only if sit met minimum effort
        if reward.qualifiesForIntention {
            let key = todayDayKey(now: now, timeZone: timeZone)
            let intentions = (try? context.fetch(FetchDescriptor<DailyIntentionState>())) ?? []
            for item in intentions where item.dateDayKey == key && item.intentionKey.hasPrefix("intention-sit") {
                item.currentCount = min(item.targetCount, item.currentCount + 1)
                if item.isCompleted {
                    item.isCompletedAutoCredited = true
                }
            }
        }

        let warning = saveContext(context, operation: "record-sit")

        let allSessions = (try? context.fetch(FetchDescriptor<SessionRecord>())) ?? []
        let stats = PracticeStatsCalculator.compute(from: allSessions, now: now, timeZone: timeZone)
        let practice = stagePractice(for: stage, sessions: allSessions, timeZone: timeZone)

        return SessionCompletionOutcome(
            actualSeconds: clampedActive,
            isShortSit: reward.isShortSit,
            xpEarned: reward.xpEarned,
            hitDailyXPCap: reward.hitDailyXPCap,
            seedsEarned: reward.seedsEarned,
            daysPracticedLast7: stats.daysPracticedLast7,
            daysPracticedLast30: stats.daysPracticedLast30,
            syncedToHealthKit: !savedHKIDs.isEmpty,
            stageTitle: stage.shortTitle,
            lineage: lineage,
            factorTags: factorTags,
            clarityQuality: clarityQuality,
            stagePractice: practice,
            emergenceOffsetSeconds: emergenceOffsetSeconds,
            persistenceWarning: warning
        )
    }

    /// Recovers a crashed/interrupted sit draft into an honest journal record.
    static func saveRecoveredDraft(
        _ draft: SessionDraft,
        profile: UserProfile,
        context: ModelContext,
        healthKit: HealthStoreProtocol
    ) async {
        let elapsed = draft.elapsedAtSave
        guard elapsed > 0 else { return }
        _ = await recordCompletedSit(
            stage: draft.stage,
            lineage: draft.lineage,
            actualActiveSeconds: elapsed,
            plannedDurationSeconds: Int(draft.clock.plannedDuration),
            pausedSeconds: Int(draft.clock.totalPaused(at: draft.savedAt)),
            activeIntervals: draft.clock.activeDateIntervals(endingAt: draft.savedAt),
            clarityQuality: .notSure,
            factorTags: [],
            readinessSigns: [],
            vasiMasteries: [],
            hindranceCounts: draft.hindranceCounts,
            spokenVoiceTriggersCount: draft.spokenTriggersCount,
            preSitPranayamaName: draft.preSitPranayamaName,
            soundscape: draft.soundscape,
            notes: "Recovered after unexpected app close.",
            timeToSettleSeconds: draft.timeToSettleSeconds,
            resolvedDurationCompleted: false,
            emergenceOffsetSeconds: nil,
            profile: profile,
            context: context,
            healthKit: healthKit
        )
    }

    /// Deletes a single session record AND removes its associated Apple Health samples (§1.4).
    static func deleteSession(
        _ record: SessionRecord,
        context: ModelContext,
        healthKit: HealthStoreProtocol
    ) async -> String? {
        let sampleIDs = record.healthKitSampleIDs
        context.delete(record)
        let warning = saveContext(context, operation: "delete-session")
        if !sampleIDs.isEmpty {
            await healthKit.deleteMindfulSamples(ids: sampleIDs)
        }
        return warning
    }

    /// Permanently deletes all local practice records, Apple Health samples written by Jhayi, and resets profile (§1.8).
    static func deleteAllUserData(
        context: ModelContext,
        healthKit: HealthStoreProtocol,
        draftStore: SessionDraftStoreProtocol = FileSessionDraftStore()
    ) async -> String? {
        let sessions = (try? context.fetch(FetchDescriptor<SessionRecord>())) ?? []
        let allSampleIDs = sessions.flatMap(\.healthKitSampleIDs)
        for s in sessions { context.delete(s) }

        let pranayamas = (try? context.fetch(FetchDescriptor<PranayamaRecord>())) ?? []
        for p in pranayamas { context.delete(p) }

        let intentions = (try? context.fetch(FetchDescriptor<DailyIntentionState>())) ?? []
        for q in intentions { context.delete(q) }

        let profiles = (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []
        if let primary = profiles.first {
            // Reset existing UserProfile in place so active SwiftUI bindings stay valid (fixes F10)
            primary.displayName = "Practitioner"
            primary.selectedLineage = .suttaBrasington
            primary.activeStageNumber = 1
            primary.totalCalmXP = 0
            primary.todayCalmXP = 0
            primary.todaySeedsEarned = 0
            primary.todayDayKey = todayDayKey()
            primary.lotusSeeds = 0
            primary.preferredSoundscape = .silence
            primary.preferredGuidance = .openingOnly
            primary.selectedVoiceGuide = .mayaWarmFemale
            primary.intervalBell = .none
            primary.closingCueEnabled = false
            primary.healthKitSyncEnabled = false
            primary.avoidBreathHoldsAndHighEnergy = false
            primary.preferGentleGroundedSits = false
            primary.hasCompletedOnboarding = true
            for extra in profiles.dropFirst() {
                context.delete(extra)
            }
            ensureDailyIntentions(context: context)
        } else {
            _ = bootstrapIfNeeded(context: context)
        }

        draftStore.clear()
        let warning = saveContext(context, operation: "delete-all")

        if !allSampleIDs.isEmpty {
            await healthKit.deleteMindfulSamples(ids: allSampleIDs)
        }
        return warning
    }

    // MARK: - Debug-Only Demo Mode (NEVER Runs in Release Builds — §1.1)

    #if DEBUG
    static func seedDemoDataIfRequested(
        context: ModelContext,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        clock: ClockProvider = SystemClock()
    ) {
        guard arguments.contains("-ZPDemoData") else { return }
        let existing = (try? context.fetch(FetchDescriptor<SessionRecord>())) ?? []
        guard existing.isEmpty else { return }

        _ = bootstrapIfNeeded(context: context, clock: clock)
        if let profile = (try? context.fetch(FetchDescriptor<UserProfile>()))?.first {
            profile.displayName = "Demo Practitioner"
            profile.hasCompletedOnboarding = true
            profile.lotusSeeds = 60
            profile.totalCalmXP = 80
        }

        let now = clock.now
        let cal = Calendar(identifier: .gregorian)
        let samples: [(JhanaStage, Int, Int, ClarityQuality, [JhanaFactorTag], [ReadinessSign], [HindranceCategory: Int], String?)] = [
            (.foundation, -5, 18 * 60, .calmAndClear, [.wholeBodyEase, .vitakkaVicara], [.steadyPosture], [.restlessness: 2, .doubt: 1], "Nāḍī Śodhana"),
            (.foundation, -3, 20 * 60, .calmAndClear, [.wholeBodyEase, .vitakkaVicara], [.steadyPosture, .hindrancesSubsided], [.drowsiness: 1], "Cyclic Sighing"),
            (.foundation, -1, 22 * 60, .vividAndBright, [.wholeBodyEase, .piti], [.steadyPosture, .hindrancesSubsided, .effortlessAnchor], [.craving: 1], "Nāḍī Śodhana")
        ]

        for item in samples {
            let date = cal.date(byAdding: .day, value: item.1, to: now) ?? now
            context.insert(SessionRecord(
                stage: item.0,
                lineage: .suttaBrasington,
                title: item.0.shortTitle,
                date: date,
                durationSeconds: item.2,
                plannedDurationSeconds: item.2,
                clarityQuality: item.3,
                factorTags: item.4,
                readinessSigns: item.5,
                hindranceCounts: item.6,
                spokenVoiceTriggersCount: item.6.values.reduce(0, +),
                preSitPranayamaName: item.7,
                soundscape: .silence,
                notes: "Demo sit entry"
            ))
        }
        _ = saveContext(context, operation: "debug-demo-seed")
    }
    #endif
}

// MARK: - Honest Data Export (JSON, CSV, and Teacher Interview Report — §1.8 & §11.3)

enum PracticeDataExporter {
    struct ExportPayload: Codable {
        struct ExportedSit: Codable {
            let id: String
            let dateISO8601: String
            let stage: Int
            let stageTitle: String
            let lineage: String
            let durationSeconds: Int
            let plannedDurationSeconds: Int
            let pausedSeconds: Int
            let isShortSit: Bool
            let clarity: String
            let factors: [String]
            let readinessSigns: [String]
            let vasiMasteries: [String]
            let hindrancesTotal: Int
            let preSitBreathwork: String?
            let timeToSettleSeconds: Int?
            let emergenceOffsetSeconds: Int?
            let notes: String
        }

        let exportedAtISO8601: String
        let sits: [ExportedSit]
    }

    static func jsonString(sessions: [SessionRecord]) -> String {
        let iso = ISO8601DateFormatter()
        let sits = sessions.sorted { $0.date > $1.date }.map { s in
            ExportPayload.ExportedSit(
                id: s.id.uuidString,
                dateISO8601: iso.string(from: s.date),
                stage: s.stageNumber,
                stageTitle: s.title,
                lineage: s.lineage.displayName,
                durationSeconds: s.durationSeconds,
                plannedDurationSeconds: s.plannedDurationSeconds,
                pausedSeconds: s.pausedSeconds,
                isShortSit: s.isShortSit,
                clarity: s.clarityQuality.displayName,
                factors: s.factorTags.map(\.displayName),
                readinessSigns: s.readinessSigns.map(\.shortLabel),
                vasiMasteries: s.vasiMasteries.map(\.paliTitle),
                hindrancesTotal: s.totalHindrancesNoted,
                preSitBreathwork: s.preSitPranayamaName,
                timeToSettleSeconds: s.timeToSettleSeconds,
                emergenceOffsetSeconds: s.emergenceOffsetSeconds,
                notes: s.notes
            )
        }
        let payload = ExportPayload(exportedAtISO8601: iso.string(from: Date()), sits: sits)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(payload), let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    static func csvString(sessions: [SessionRecord]) -> String {
        let iso = ISO8601DateFormatter()
        var lines = ["date,stage,lineage,duration_seconds,planned_seconds,short_sit,clarity,factors,vasi,hindrances,notes"]
        for s in sessions.sorted(by: { $0.date > $1.date }) {
            let fields: [String] = [
                iso.string(from: s.date),
                "Stage \(s.stageNumber): \(s.title)",
                s.lineage.displayName,
                "\(s.durationSeconds)",
                "\(s.plannedDurationSeconds)",
                s.isShortSit ? "true" : "false",
                s.clarityQuality.displayName,
                s.factorTags.map(\.displayName).joined(separator: "; "),
                s.vasiMasteries.map(\.paliTitle).joined(separator: "; "),
                "\(s.totalHindrancesNoted)",
                s.notes
            ]
            lines.append(fields.map(escapeCSV).joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    static func teacherSummaryReport(profile: UserProfile, sessions: [SessionRecord]) -> String {
        let stats = PracticeStatsCalculator.compute(from: sessions)
        let recent = sessions.sorted { $0.date > $1.date }.prefix(10)
        var out = """
        # Practice Summary for Teacher Check-In
        - Practitioner: \(profile.displayName)
        - Lineage focus: \(profile.selectedLineage.displayName)
        - Active stage: Stage \(profile.activeStageNumber) — \(profile.activeStage.shortTitle)
        - Practice rhythm: \(stats.daysPracticedLast7)/7 days (last week) · \(stats.daysPracticedLast30)/30 days (last month)
        - Total honest cushion time: \(DurationFormatter.honestShort(seconds: stats.totalSeconds)) across \(stats.totalSits) sits

        ## Recent Sits
        """
        if recent.isEmpty {
            out += "\n(No sits logged yet.)"
        } else {
            for s in recent {
                out += "\n- \(s.date.formatted(date: .abbreviated, time: .shortened)) | Stage \(s.stageNumber) | \(s.formattedDuration) | Clarity: \(s.clarityQuality.displayName)"
                if !s.factorTags.isEmpty {
                    out += " | Factors: \(s.factorTags.map(\.displayName).joined(separator: ", "))"
                }
                if !s.notes.isEmpty {
                    out += "\n  Notes: \(s.notes)"
                }
            }
        }
        return out
    }

    private static func escapeCSV(_ value: String) -> String {
        let cleaned = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(cleaned)\""
    }
}
