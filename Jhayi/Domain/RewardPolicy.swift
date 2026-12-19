import Foundation

struct SitRewardEvaluation: Equatable, Sendable {
    let isShortSit: Bool
    let xpEarned: Int
    let seedsEarned: Int
    let hitDailyXPCap: Bool
    let hitDailySeedsCap: Bool
    let qualifiesForIntention: Bool
}

struct PranayamaRewardEvaluation: Equatable, Sendable {
    let seedsEarned: Int
    let qualifiesForIntention: Bool
}

/// Honest, non-exploitable reward policy:
/// - No rewards or intention credit for short taps (< min(5 min, 50% of planned sit))
/// - Both XP and Lotus Seeds have daily caps to discourage striving
/// - Breath Lab rewards require at least 1 full completed round
enum RewardPolicy {
    static let dailyCalmXPCap = 40
    static let dailySeedsCap = 80
    static let minimumAbsoluteQualifyingSeconds = 60
    static let standardMinimumQualifyingSeconds = 300 // 5 minutes

    /// Minimum active seconds needed for a sit to qualify beyond a "short sit".
    static func minimumQualifyingSeconds(plannedDurationSeconds: Int) -> Int {
        let halfPlanned = max(minimumAbsoluteQualifyingSeconds, plannedDurationSeconds / 2)
        return min(standardMinimumQualifyingSeconds, halfPlanned)
    }

    static func evaluateSit(
        actualActiveSeconds: Int,
        plannedDurationSeconds: Int,
        todayXPEarnedSoFar: Int,
        todaySeedsEarnedSoFar: Int
    ) -> SitRewardEvaluation {
        let threshold = minimumQualifyingSeconds(plannedDurationSeconds: plannedDurationSeconds)
        guard actualActiveSeconds >= threshold else {
            return SitRewardEvaluation(
                isShortSit: true,
                xpEarned: 0,
                seedsEarned: 0,
                hitDailyXPCap: todayXPEarnedSoFar >= dailyCalmXPCap,
                hitDailySeedsCap: todaySeedsEarnedSoFar >= dailySeedsCap,
                qualifiesForIntention: false
            )
        }

        let rawXP = actualActiveSeconds >= 1200 ? 30 : 20
        let remainingXP = max(0, dailyCalmXPCap - todayXPEarnedSoFar)
        let xp = min(rawXP, remainingXP)
        let hitXP = (todayXPEarnedSoFar + xp) >= dailyCalmXPCap

        let rawSeeds = actualActiveSeconds >= 1200 ? 30 : 20
        let remainingSeeds = max(0, dailySeedsCap - todaySeedsEarnedSoFar)
        let seeds = min(rawSeeds, remainingSeeds)
        let hitSeeds = (todaySeedsEarnedSoFar + seeds) >= dailySeedsCap

        return SitRewardEvaluation(
            isShortSit: false,
            xpEarned: xp,
            seedsEarned: seeds,
            hitDailyXPCap: hitXP,
            hitDailySeedsCap: hitSeeds,
            qualifiesForIntention: true
        )
    }

    static func evaluatePranayama(
        roundsCompleted: Int,
        plannedRounds: Int,
        todaySeedsEarnedSoFar: Int
    ) -> PranayamaRewardEvaluation {
        guard roundsCompleted >= 1 else {
            return PranayamaRewardEvaluation(seedsEarned: 0, qualifiesForIntention: false)
        }
        let ratio = min(1.0, Double(roundsCompleted) / Double(max(1, plannedRounds)))
        let rawSeeds = max(2, Int(round(10.0 * ratio)))
        let remainingSeeds = max(0, dailySeedsCap - todaySeedsEarnedSoFar)
        let seeds = min(rawSeeds, remainingSeeds)
        return PranayamaRewardEvaluation(seedsEarned: seeds, qualifiesForIntention: true)
    }
}
