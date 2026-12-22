import SwiftData
import SwiftUI

/// Tab 3: Breath Lab — 7 Evidence-Aware Breathing & Prāṇāyāma Side Practices
/// (Nāḍī Śodhana, Cyclic Sighing, Resonance Breathing, 4-7-8, Bhramari, Sama Vṛtti, Kapālabhāti)
struct BreathLabView: View {
    let profile: UserProfile
    let onLaunchPranayama: (PranayamaPractice, Int) -> Void
    let onLaunchPrepAndSit: (PranayamaPractice) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \PranayamaRecord.date, order: .reverse) private var pranayamaHistory: [PranayamaRecord]
    @State private var customRoundsByPracticeID: [String: Int] = [:]
    @State private var canvasWidth: CGFloat = 0

    private var isWideLayout: Bool {
        AdaptiveLayoutMetrics.isWideGrid(width: canvasWidth, dynamicTypeSize: dynamicTypeSize)
    }

    private var contentMaxWidth: CGFloat {
        AdaptiveLayoutMetrics.containerMaxWidth(isWide: isWideLayout)
    }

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

                    if isWideLayout {
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 16, alignment: .top),
                                GridItem(.flexible(), spacing: 16, alignment: .top)
                            ],
                            spacing: 16
                        ) {
                            ForEach(PranayamaCatalog.practices) { practice in
                                practiceCard(practice, equalHeight: true)
                            }
                        }
                    } else {
                        VStack(spacing: 14) {
                            ForEach(PranayamaCatalog.practices) { practice in
                                practiceCard(practice, equalHeight: false)
                            }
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
                .padding(isWideLayout ? 24 : 18)
                .padding(.bottom, 24)
                .duoReadableContainer(maxWidth: contentMaxWidth)
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Breath Lab")
            .trackCanvasWidth($canvasWidth)
        }
    }

    private func practiceCard(_ practice: PranayamaPractice, equalHeight: Bool = false) -> some View {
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
                                .foregroundStyle(ZenTheme.inkPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule()
                                        .fill(ZenTheme.subtleSurface)
                                        .overlay(Capsule().stroke(accent.opacity(0.45), lineWidth: 1))
                                )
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

                if equalHeight {
                    Spacer(minLength: 0)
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
            .frame(maxHeight: equalHeight ? .infinity : nil, alignment: .top)
        }
        .frame(maxHeight: equalHeight ? .infinity : nil, alignment: .top)
    }
}
