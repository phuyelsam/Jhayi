import SwiftData
import SwiftUI

/// Calm, Honest Post-Sit Summary (§10 Calm Technology):
/// - Zero confetti, zero celebration chord, zero fake "15 peers" leaderboard standing
/// - Shows truthful sit duration, clarity summary, derived locale-aware week strip,
///   stage readiness guidance, and optional quiet merit-sharing (pattidāna)
struct SessionCelebrationView: View {
    let outcome: SessionCompletionOutcome
    let profile: UserProfile
    let onContinue: () -> Void

    @Query(sort: \SessionRecord.date, order: .reverse) private var sessions: [SessionRecord]

    private var stats: PracticeRhythmStats {
        PracticeStatsCalculator.compute(from: sessions)
    }

    var body: some View {
        ZStack {
            ZenTheme.parchmentBg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    VStack(spacing: 10) {
                        ZennyMascotView(
                            mood: outcome.clarityQuality.suggestsSubtleDullness ? .idle : .celebrating,
                            size: 190,
                            isInteractive: true
                        )

                        Text(outcome.isShortSit ? "Short sit, well sat" : "Well sat")
                            .font(ZenTheme.font(.largeTitle, weight: .heavy))
                            .foregroundStyle(ZenTheme.actionInk)
                            .accessibilityAddTraits(.isHeader)

                        Text("You sat \(DurationFormatter.honestShort(seconds: outcome.actualSeconds)) in \(outcome.stageTitle). Mind felt \(outcome.clarityQuality.displayName.lowercased()).")
                            .font(ZenTheme.font(.body, weight: .medium))
                            .foregroundStyle(ZenTheme.inkSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 14)

                    if !profile.quietModeEnabled {
                        HStack(spacing: 12) {
                            ZenStatTile(
                                value: DurationFormatter.honestShort(seconds: outcome.actualSeconds),
                                label: "This sit",
                                systemImage: "clock.fill",
                                color: ZenTheme.tranquilBlue
                            )
                            .zenPopIn(2)
                            ZenStatTile(
                                value: "\(stats.daysPracticedLast7) of 7",
                                label: "Last 7 days",
                                systemImage: "leaf.fill",
                                color: ZenTheme.primaryAction
                            )
                            .zenPopIn(5)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    if let warning = outcome.persistenceWarning {
                        ZenCard(backgroundColor: ZenTheme.cardWarm) {
                            Label(warning, systemImage: "exclamationmark.triangle.fill")
                                .font(ZenTheme.font(.footnote, weight: .semibold))
                                .foregroundStyle(ZenTheme.alertInk)
                        }
                    }

                    // Vuṭṭhāna Emergence Accuracy if practiced
                    if let offset = outcome.emergenceOffsetSeconds {
                        ZenCard(backgroundColor: ZenTheme.cardTinted) {
                            let sign = offset >= 0 ? "+" : "−"
                            VStack(alignment: .leading, spacing: 4) {
                                Label("Vuṭṭhāna emergence lab", systemImage: "timer")
                                    .font(ZenTheme.font(.caption2, weight: .bold))
                                    .foregroundStyle(ZenTheme.lineageGreen)
                                Text("Emerged \(sign)\(DurationFormatter.honestShort(seconds: abs(offset))) relative to your resolved time.")
                                    .font(ZenTheme.font(.subheadline, weight: .semibold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    // Stage Readiness & Vasī Progress (hidden in Quiet Mode)
                    if !profile.quietModeEnabled {
                        ZenCard(backgroundColor: outcome.stageReadiness.isReadyForNextStage ? ZenTheme.cardTinted : ZenTheme.cardBg) {
                            VStack(alignment: .leading, spacing: 10) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Label(
                                            outcome.stageReadiness.isReadyForNextStage ? "Readiness matured" : "Stage readiness",
                                            systemImage: outcome.stageReadiness.isReadyForNextStage ? "checkmark.seal.fill" : "leaf.fill"
                                        )
                                        .font(ZenTheme.font(.caption, weight: .bold))
                                        .foregroundStyle(ZenTheme.lineageGreen)
                                        Spacer()
                                        Text("\(outcome.stageReadiness.qualifyingSitsCompleted)/\(outcome.stageReadiness.recommendedSits) sits · \(outcome.stageReadiness.distinctDaysPracticed)/\(outcome.stageReadiness.requiredDistinctDays)d")
                                            .font(ZenTheme.font(.caption, weight: .bold))
                                            .foregroundStyle(ZenTheme.inkPrimary)
                                    }

                                    ZenProgressBar(value: outcome.stageReadiness.sitProgressFraction)
                                }
                                .frame(minHeight: 44)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("Stage readiness")
                                .accessibilityValue("\(outcome.stageReadiness.qualifyingSitsCompleted) of \(outcome.stageReadiness.recommendedSits) qualifying sits across \(outcome.stageReadiness.distinctDaysPracticed) of \(outcome.stageReadiness.requiredDistinctDays) days")

                                Text(outcome.stageReadiness.guidanceSummary)
                                    .font(ZenTheme.font(.footnote, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkSecondary)

                                if let vasiNote = outcome.stageReadiness.vasiAccuracyNote {
                                    Text(vasiNote)
                                        .font(ZenTheme.font(.caption, weight: .semibold))
                                        .foregroundStyle(ZenTheme.actionInk)
                                }
                            }
                        }

                        // Derived Practice Rhythm Week Strip (honors Calendar.firstWeekday — §1.9!)
                        ZenCard {
                            VStack(spacing: 12) {
                                HStack {
                                    Text("Practice Rhythm")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                    Spacer()
                                    Text("\(stats.daysPracticedLast7) of 7 days · \(stats.daysPracticedLast30) of 30")
                                        .font(ZenTheme.font(.caption, weight: .semibold))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                }

                                ZenWeekStrip(days: stats.currentWeekStrip)

                                Text("Rest days are a natural part of steady practice.")
                                    .font(ZenTheme.font(.caption, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkMuted)
                            }
                        }
                    }

                    // Quiet Merit Sharing (Pattidāna — §10)
                    ZenCard(backgroundColor: ZenTheme.subtleSurface) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Sharing merit (pattidāna)")
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.inkSecondary)
                            Text("May the stillness and clarity of this practice benefit all beings everywhere.")
                                .font(ZenTheme.font(.footnote, weight: .medium))
                                .italic()
                                .foregroundStyle(ZenTheme.inkPrimary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if outcome.syncedToHealthKit {
                        Label("Exact active interval saved to Apple Health", systemImage: "heart.fill")
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(ZenTheme.lineageGreen)
                    }

                    Spacer(minLength: 84)
                }
                .padding(.horizontal, 20)
                .duoReadableContainer()
            }

            VStack {
                Spacer()
                ZenPrimaryButton(title: "Return to Jhayi") {
                    onContinue()
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 16)
                .duoReadableContainer()
                .background(
                    LinearGradient(
                        colors: [ZenTheme.parchmentBg.opacity(0), ZenTheme.parchmentBg],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()
                )
            }
        }
    }
}
