import Foundation

/// What a meditator has done and noted in one stage.
///
/// It holds facts only. There is no target, score or "ready" flag, because the decision to move between stages
/// belongs to the meditator.
struct StagePracticeSummary: Equatable, Sendable {
    let stage: JhanaStage
    let sits: Int
    let days: Int
    let readinessSignsNoted: Set<ReadinessSign>
    let vasiNoted: Set<VasiMastery>
    let recentSitFeltDull: Bool
    let vasiAccuracyNote: String?

    /// The signs and masteries the meditator ticked in their own reviews, in curriculum order.
    var notedSigns: [String] {
        ReadinessSign.allCases.filter(readinessSignsNoted.contains).map(\.title)
            + VasiMastery.allCases.filter(vasiNoted.contains).map(\.fullDescription)
    }

    var countText: String {
        "\(sits) sit\(sits == 1 ? "" : "s") on \(days) day\(days == 1 ? "" : "s")"
    }

    var reflection: String {
        if sits == 0 { return "No sits in this stage yet. Begin whenever it feels right." }
        if recentSitFeltDull {
            return "A recent sit here felt foggy. A taller posture or more light can bring back brightness."
        }
        return "You’ve had \(countText) here. Stay as long as it feels right."
    }
}

enum StagePracticeEngine {
    static func summarize(
        stage: JhanaStage,
        records: [SessionRecord],
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> StagePracticeSummary {
        summarize(stage: stage, sessions: records.map(SessionSnapshot.init(record:)), timeZone: timeZone)
    }

    static func summarize(
        stage: JhanaStage,
        sessions: [SessionSnapshot],
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> StagePracticeSummary {
        let stageSessions = sessions
            .filter { $0.stage == stage }
            .sorted { $0.date > $1.date }

        // Vasī Lab emergence accuracy note for stages 3–6
        let emergenceOffsets = stageSessions.compactMap(\.emergenceOffsetSeconds).prefix(5)
        let vasiNote: String?
        if stage.usesCanonicalVasi && !emergenceOffsets.isEmpty {
            let hits = emergenceOffsets.filter { abs($0) <= 180 }.count
            vasiNote = "Vuṭṭhāna Lab: emerged within ±3 min in \(hits) of your last \(emergenceOffsets.count) emergence sits."
        } else {
            vasiNote = nil
        }

        return StagePracticeSummary(
            stage: stage,
            sits: stageSessions.count,
            days: Set(stageSessions.map { DayKey(date: $0.date, timeZone: timeZone) }).count,
            readinessSignsNoted: Set(stageSessions.flatMap(\.readinessSigns)),
            vasiNoted: Set(stageSessions.flatMap(\.vasiMasteries)),
            recentSitFeltDull: stageSessions
                .filter { !$0.isShortSit }
                .prefix(2)
                .contains { $0.clarityQuality.suggestsSubtleDullness },
            vasiAccuracyNote: vasiNote
        )
    }
}
