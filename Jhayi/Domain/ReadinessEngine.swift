import Foundation

/// Honest, multi-day Stage Readiness & Pañca Vasī report.
/// Presented as gentle practice guidance — never as certification of attainment.
struct StageReadinessReport: Equatable, Sendable {
    let stage: JhanaStage
    let qualifyingSitsCompleted: Int
    let recommendedSits: Int
    let distinctDaysPracticed: Int
    let requiredDistinctDays: Int
    let minimumSitMinutes: Int
    let distinctReadinessSignsObserved: Set<ReadinessSign>
    let requiredReadinessSigns: [ReadinessSign]
    let distinctVasiObserved: Set<VasiMastery>
    let requiredVasiCount: Int
    let recentDullnessWarnings: Int
    let vasiAccuracyNote: String?

    var sitProgressFraction: Double {
        guard recommendedSits > 0 else { return 0 }
        return min(1.0, Double(qualifyingSitsCompleted) / Double(recommendedSits))
    }

    var isReadyForNextStage: Bool {
        let hasEnoughSits = qualifyingSitsCompleted >= recommendedSits
        let hasEnoughDays = distinctDaysPracticed >= requiredDistinctDays

        let enoughSigns: Bool
        if stage.usesCanonicalVasi {
            enoughSigns = distinctVasiObserved.count >= requiredVasiCount
        } else {
            let observed = requiredReadinessSigns.filter { distinctReadinessSignsObserved.contains($0) }.count
            enoughSigns = observed >= max(2, requiredReadinessSigns.count - 1)
        }

        return hasEnoughSits && hasEnoughDays && enoughSigns && recentDullnessWarnings == 0
    }

    var guidanceSummary: String {
        if recentDullnessWarnings > 0 {
            return "A recent sit showed signs of fogginess or dullness — prioritize bright, clear alertness before deepening."
        }
        if isReadyForNextStage {
            return "Steadiness across separate days looks mature. Feel free to explore the next stage gently, and consider checking in with a qualified teacher."
        }
        if qualifyingSitsCompleted == 0 {
            return "Plant your first clear sit of at least \(minimumSitMinutes) minutes here to begin building steadiness."
        }
        let sitsNeeded = max(0, recommendedSits - qualifyingSitsCompleted)
        if sitsNeeded > 0 {
            if distinctDaysPracticed >= requiredDistinctDays {
                return "\(sitsNeeded) more clear sit\(sitsNeeded == 1 ? "" : "s") of \(minimumSitMinutes)+ minutes to go."
            }
            return "Cultivate \(sitsNeeded) more clear sit\(sitsNeeded == 1 ? "" : "s") of \(minimumSitMinutes)+ min across at least \(requiredDistinctDays) separate days."
        }
        if distinctDaysPracticed < requiredDistinctDays {
            let daysNeeded = requiredDistinctDays - distinctDaysPracticed
            return "Great sit volume — spread practice over \(daysNeeded) more separate day\(daysNeeded == 1 ? "" : "s") so steadiness deepens naturally."
        }
        if stage.usesCanonicalVasi {
            return "Sits are steady — continue cultivating the five canonical vasī (āvajjana, samāpajjana, adhiṭṭhāna, vuṭṭhāna, paccavekkhaṇa)."
        }
        return "Sits are steady — keep gently noticing readiness signs after emerging."
    }
}

enum ReadinessEngine {
    static let minimumDistinctDays = 3

    static func evaluate(
        stage: JhanaStage,
        records: [SessionRecord],
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> StageReadinessReport {
        evaluate(stage: stage, sessions: records.map(SessionSnapshot.init(record:)), timeZone: timeZone)
    }

    static func evaluate(
        stage: JhanaStage,
        sessions: [SessionSnapshot],
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> StageReadinessReport {
        let stageSessions = sessions.filter { $0.stage == stage }
        let minDuration = stage.minimumReadinessDurationSeconds

        // Only clear (vivid or calm-and-clear), non-short sits meeting the stage minimum duration count
        let qualifyingSits = stageSessions.filter {
            !$0.isShortSit
                && $0.durationSeconds >= minDuration
                && $0.clarityQuality.countsAsClear
        }

        let distinctDays = Set(qualifyingSits.map { DayKey(date: $0.date, timeZone: timeZone) }).count
        let observedReadiness = Set(qualifyingSits.flatMap(\.readinessSigns))
        let observedVasi = Set(qualifyingSits.flatMap(\.vasiMasteries))

        // Check recent 2 non-short sits for dullness warnings
        let recentTwo = stageSessions
            .filter { !$0.isShortSit }
            .sorted { $0.date > $1.date }
            .prefix(2)
        let recentDull = recentTwo.filter { $0.clarityQuality.suggestsSubtleDullness }.count

        // Vasī Lab emergence accuracy note for stages 3–6
        let emergenceOffsets = stageSessions
            .sorted { $0.date > $1.date }
            .compactMap(\.emergenceOffsetSeconds)
            .prefix(5)
        let vasiNote: String?
        if stage.usesCanonicalVasi && !emergenceOffsets.isEmpty {
            let hits = emergenceOffsets.filter { abs($0) <= 180 }.count
            vasiNote = "Vuṭṭhāna Lab: emerged within ±3 min in \(hits) of your last \(emergenceOffsets.count) emergence sits."
        } else {
            vasiNote = nil
        }

        return StageReadinessReport(
            stage: stage,
            qualifyingSitsCompleted: qualifyingSits.count,
            recommendedSits: stage.recommendedConsistentSits,
            distinctDaysPracticed: distinctDays,
            requiredDistinctDays: minimumDistinctDays,
            minimumSitMinutes: stage.minimumReadinessMinutes,
            distinctReadinessSignsObserved: observedReadiness,
            requiredReadinessSigns: ReadinessSign.signsRelevant(for: stage),
            distinctVasiObserved: observedVasi,
            requiredVasiCount: stage.usesCanonicalVasi ? 3 : 0,
            recentDullnessWarnings: recentDull,
            vasiAccuracyNote: vasiNote
        )
    }
}
