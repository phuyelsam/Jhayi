import SwiftData
import SwiftUI

/// Tab 3: Breath Lab — 7 Evidence-Aware Breathing & Prāṇāyāma Side Practices
/// (Nāḍī Śodhana, Cyclic Sighing, Resonance Breathing, 4-7-8, Bhramari, Sama Vṛtti, Kapālabhāti)
struct BreathLabView: View {
    let profile: UserProfile
    let onLaunchPranayama: (PranayamaPractice, Int) -> Void
    let onLaunchPrepAndSit: (PranayamaPractice) -> Void

    @Query(sort: \PranayamaRecord.date, order: .reverse) private var pranayamaHistory: [PranayamaRecord]
    @State private var customRoundsByPracticeID: [String: Int] = [:]

    private func rounds(for practice: PranayamaPractice) -> Int {
        customRoundsByPracticeID[practice.id] ?? practice.defaultRounds
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Pre-Meditation Banner
                    ZenCard(backgroundColor: ZenTheme.cardTinted) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 12) {
                                ZennyMascotView(mood: .idle, size: 72, isInteractive: true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("PRE-SIT SIDE PRACTICES")
                                        .font(ZenTheme.font(.caption2, weight: .bold))
                                        .foregroundStyle(ZenTheme.lineageGreen)
                                    Text("Settle First, Then Let Go")
                                        .font(ZenTheme.font(.title3, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                        .accessibilityAddTraits(.isHeader)
                                    Text("Use structured breathing briefly to settle restlessness before dropping breath control on the cushion.")
                                        .font(ZenTheme.font(.footnote, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                }
                            }

                            if profile.avoidBreathHoldsAndHighEnergy {
                                Label("Gentle mode active: breath-hold and high-energy drills are flagged based on your safety preferences.", systemImage: "heart.text.square.fill")
                                    .font(ZenTheme.font(.caption, weight: .semibold))
                                    .foregroundStyle(ZenTheme.lineageAmber)
                            }
                        }
                    }

                    Text("BREATHWORK & PRĀṆĀYĀMA")
                        .font(ZenTheme.font(.caption, weight: .bold))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .accessibilityAddTraits(.isHeader)

                    VStack(spacing: 14) {
                        ForEach(PranayamaCatalog.practices) { practice in
                            practiceCard(practice)
                        }
                    }

                    if !pranayamaHistory.isEmpty && !profile.quietModeEnabled {
                        ZenCard {
                            HStack {
                                Label("Completed Breathwork Sessions", systemImage: "checkmark.seal.fill")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                Spacer()
                                Text("\(pranayamaHistory.count)")
                                    .font(ZenTheme.font(.headline, weight: .bold))
                                    .foregroundStyle(ZenTheme.primaryAction)
                            }
                        }
                    }
                }
                .padding(18)
                .padding(.bottom, 24)
                .duoReadableContainer()
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Breath Lab")
        }
    }

    private func practiceCard(_ practice: PranayamaPractice) -> some View {
        let accent = ZenTheme.named(practice.accentColorName)
        let currentRounds = rounds(for: practice)
        let flaggedForSafety = profile.avoidBreathHoldsAndHighEnergy && (practice.hasBreathHold || practice.isHighEnergy)

        return ZenCard(padding: 15) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: practice.symbolName)
                        .font(ZenTheme.font(.title2, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(accent.opacity(0.14)))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(practice.title)
                                .font(ZenTheme.font(.headline, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                            Text(practice.ratioBadge)
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(accent.opacity(0.14)))
                        }
                        Text("\(practice.subtitle) · \(practice.formattedDuration(rounds: currentRounds))")
                            .font(ZenTheme.font(.caption, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                    }
                    Spacer(minLength: 0)
                }

                Text(practice.benefitSummary)
                    .font(ZenTheme.font(.footnote, weight: .medium))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .lineSpacing(2)

                if let citation = practice.evidenceCitation {
                    Text("Source: \(citation)")
                        .font(ZenTheme.font(.caption2, weight: .semibold))
                        .foregroundStyle(ZenTheme.inkMuted)
                }

                if practice.isHighEnergy {
                    Label("Empty stomach required · review contraindications before starting", systemImage: "exclamationmark.triangle.fill")
                        .font(ZenTheme.font(.caption, weight: .bold))
                        .foregroundStyle(ZenTheme.alertAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 10).fill(ZenTheme.cardWarm))
                } else if flaggedForSafety {
                    Label("Contains breath holds — consider Resonance Breathing or Cyclic Sighing instead.", systemImage: "info.circle.fill")
                        .font(ZenTheme.font(.caption, weight: .semibold))
                        .foregroundStyle(ZenTheme.lineageAmber)
                }

                // Adjustable rounds within safe limits (§11.9)
                Stepper(
                    value: Binding(
                        get: { currentRounds },
                        set: { customRoundsByPracticeID[practice.id] = $0 }
                    ),
                    in: practice.minRounds...practice.maxRounds
                ) {
                    Text("Rounds: \(currentRounds) (\(practice.formattedDuration(rounds: currentRounds)))")
                        .font(ZenTheme.font(.caption, weight: .bold))
                        .foregroundStyle(ZenTheme.inkSecondary)
                }

                HStack(spacing: 10) {
                    Button {
                        onLaunchPranayama(practice, currentRounds)
                    } label: {
                        Label("Practice Solo", systemImage: "play.fill")
                            .font(ZenTheme.font(.footnote, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent))
                    }
                    .buttonStyle(.plain)

                    if !practice.isHighEnergy {
                        Button {
                            onLaunchPrepAndSit(practice)
                        } label: {
                            Label("Prep → Sit", systemImage: "moon.stars.fill")
                                .font(ZenTheme.font(.footnote, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(ZenTheme.subtleSurface)
                                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(ZenTheme.cardBorder, lineWidth: 1.2))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
