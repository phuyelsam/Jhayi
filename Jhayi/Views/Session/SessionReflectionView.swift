import HealthKit
import SwiftUI

/// Honest, Unbiased Post-Sit Review (Paccavekkhaṇa — §1.7 & §5.2):
/// - NOTHING preselected (`selectedClarity` starts nil, requiring an honest choice including "Not Sure")
/// - Stage-appropriate Jhāna factors (+ "Something Else")
/// - Cleanly separates General Readiness Signs (Stages 1–2) from the Five Canonical Vasī (Stages 3–6)
/// - Includes free-text Journal Notes & optional iOS 18+ Apple Health State of Mind check-in
struct SessionReflectionView: View {
    let stage: JhanaStage
    let lineage: JhanaLineage
    let elapsedSeconds: Int
    let plannedSeconds: Int
    let hindranceCounts: [HindranceCategory: Int]
    let spokenTriggersCount: Int
    let timeToSettleSeconds: Int?
    let emergenceOffsetSeconds: Int?
    let healthKitEnabled: Bool
    let onSaveReview: (
        ClarityQuality,
        [JhanaFactorTag],
        [ReadinessSign],
        [VasiMastery],
        String,
        Double?,
        [HKStateOfMind.Label]
    ) -> Void

    // Zero preselected answers (§1.7)!
    @State private var selectedClarity: ClarityQuality? = nil
    @State private var selectedFactors: Set<JhanaFactorTag> = []
    @State private var selectedReadinessSigns: Set<ReadinessSign> = []
    @State private var selectedVasiMasteries: Set<VasiMastery> = []
    @State private var notes: String = ""
    @State private var showAllFactors: Bool = false

    // Optional HKStateOfMind check-in (§11.3)
    @State private var logStateOfMind: Bool = false
    @State private var stateOfMindValence: Double = 0.25
    @State private var selectedMoodLabels: Set<HKStateOfMind.Label> = []

    private var relevantFactors: [JhanaFactorTag] {
        showAllFactors ? JhanaFactorTag.allCases : JhanaFactorTag.factorsRelevant(for: stage, lineage: lineage)
    }

    private var relevantReadinessSigns: [ReadinessSign] {
        ReadinessSign.signsRelevant(for: stage)
    }

    private let moodOptions: [(String, HKStateOfMind.Label)] = [
        ("Calm", .calm),
        ("Peaceful", .peaceful),
        ("Content", .content),
        ("Grateful", .grateful),
        ("Anxious", .anxious),
        ("Frustrated", .frustrated),
        ("Drained", .drained)
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Header with truthful duration
                    HStack(spacing: 14) {
                        ZennyMascotView(
                            mood: (selectedClarity?.suggestsSubtleDullness == true) ? .sleepy : .meditating,
                            size: 76,
                            stage: stage.visualStage
                        )
                        VStack(alignment: .leading, spacing: 4) {
                            Text("POST-SIT REVIEW (PACCAVEKKHAṆA)")
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.lineageGreen)
                            Text("\(DurationFormatter.honestShort(seconds: elapsedSeconds)) · \(stage.shortTitle)")
                                .font(ZenTheme.font(.title3, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                                .accessibilityAddTraits(.isHeader)
                            Text("Answer honestly — reviewing clearly matters more than any label.")
                                .font(ZenTheme.font(.caption, weight: .medium))
                                .foregroundStyle(ZenTheme.inkSecondary)
                        }
                    }
                    .padding(.top, 10)

                    // Vasī Lab measurements if captured during sit
                    if timeToSettleSeconds != nil || emergenceOffsetSeconds != nil {
                        ZenCard(padding: 13, backgroundColor: ZenTheme.cardTinted) {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("VASĪ LAB MEASUREMENTS", systemImage: "timer")
                                    .font(ZenTheme.font(.caption2, weight: .bold))
                                    .foregroundStyle(ZenTheme.lineageGreen)
                                if let settle = timeToSettleSeconds {
                                    Text("• Time to settle (Samāpajjana): \(DurationFormatter.honestShort(seconds: settle))")
                                        .font(ZenTheme.font(.footnote, weight: .semibold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                }
                                if let offset = emergenceOffsetSeconds {
                                    let sign = offset >= 0 ? "+" : "−"
                                    Text("• Emergence offset (Vuṭṭhāna): \(sign)\(DurationFormatter.honestShort(seconds: abs(offset))) vs. \(plannedSeconds / 60)m target")
                                        .font(ZenTheme.font(.footnote, weight: .semibold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    // 1. Clarity Check (Required — nothing preselected!)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("1. CLARITY & ALERTNESS (REQUIRED)")
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                            .accessibilityAddTraits(.isHeader)

                        ForEach(ClarityQuality.allCases) { q in
                            let chosen = selectedClarity == q
                            Button {
                                selectedClarity = q
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: q.symbolName)
                                        .font(ZenTheme.font(.title3, weight: .semibold))
                                        .foregroundStyle(chosen ? ZenTheme.primaryAction : ZenTheme.inkSecondary)
                                        .frame(width: 28)
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(q.displayName)
                                            .font(ZenTheme.font(.subheadline, weight: .bold))
                                            .foregroundStyle(ZenTheme.inkPrimary)
                                        Text(q.subtitle)
                                            .font(ZenTheme.font(.caption, weight: .medium))
                                            .foregroundStyle(ZenTheme.inkSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(chosen ? ZenTheme.primaryAction : ZenTheme.cardBorder)
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(chosen ? ZenTheme.cardTinted : ZenTheme.cardBg)
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(chosen ? ZenTheme.primaryAction : ZenTheme.cardBorder, lineWidth: chosen ? 2 : 1.2))
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(chosen ? .isSelected : [])
                        }

                        if selectedClarity?.suggestsSubtleDullness == true {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "lightbulb.fill")
                                    .foregroundStyle(ZenTheme.lineageAmber)
                                    .accessibilityHidden(true)
                                Text("Subtle Dullness Note: Cozy dimness can feel peaceful, yet deeper stillness is typically bright and alert. Next sit, try sitting a little taller or practicing outdoors or with brighter light.")
                                    .font(ZenTheme.font(.caption, weight: .semibold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(ZenTheme.cardWarm))
                        }
                    }

                    // 2. Stage-Relevant Factors (Optional)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("2. FACTORS NOTICED (OPTIONAL)")
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(ZenTheme.inkSecondary)
                                .accessibilityAddTraits(.isHeader)
                            Spacer()
                            Button(showAllFactors ? "Stage Only" : "Show All") {
                                showAllFactors.toggle()
                            }
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(ZenTheme.tranquilBlue)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach(relevantFactors) { tag in
                                let active = selectedFactors.contains(tag)
                                Button {
                                    if active { selectedFactors.remove(tag) } else { selectedFactors.insert(tag) }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: tag.symbolName)
                                            .font(ZenTheme.font(.caption, weight: .bold))
                                            .foregroundStyle(active ? .white : ZenTheme.tranquilBlue)
                                            .accessibilityHidden(true)
                                        Text(tag.displayName)
                                            .font(ZenTheme.font(.caption, weight: .bold))
                                            .foregroundStyle(active ? .white : ZenTheme.inkPrimary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(active ? ZenTheme.tranquilBlue : ZenTheme.cardBg)
                                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(active ? ZenTheme.tranquilBevel : ZenTheme.cardBorder, lineWidth: 1.2))
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(active ? .isSelected : [])
                            }
                        }
                    }

                    // 3. Stage Readiness Signs OR All Five Canonical Vasī (§5.2)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(stage.usesCanonicalVasi ? "3. FIVE MASTERIES (PAÑCA VASĪ)" : "3. READINESS SIGNS OBSERVED (OPTIONAL)")
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                            .accessibilityAddTraits(.isHeader)

                        if stage.usesCanonicalVasi {
                            ForEach(VasiMastery.allCases) { vasi in
                                let checked = selectedVasiMasteries.contains(vasi)
                                Button {
                                    if checked { selectedVasiMasteries.remove(vasi) } else { selectedVasiMasteries.insert(vasi) }
                                } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: checked ? "checkmark.square.fill" : "square")
                                            .font(ZenTheme.font(.body))
                                            .foregroundStyle(checked ? ZenTheme.primaryAction : ZenTheme.cardBorder)
                                            .accessibilityHidden(true)
                                        Text(vasi.fullDescription)
                                            .font(ZenTheme.font(.footnote, weight: .semibold))
                                            .foregroundStyle(ZenTheme.inkPrimary)
                                            .multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(11)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(ZenTheme.cardBg)
                                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(checked ? ZenTheme.primaryAction : ZenTheme.cardBorder, lineWidth: 1.25))
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(checked ? .isSelected : [])
                            }
                        }

                        ForEach(relevantReadinessSigns) { sign in
                            let checked = selectedReadinessSigns.contains(sign)
                            Button {
                                if checked { selectedReadinessSigns.remove(sign) } else { selectedReadinessSigns.insert(sign) }
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: checked ? "checkmark.square.fill" : "square")
                                        .font(ZenTheme.font(.body))
                                        .foregroundStyle(checked ? ZenTheme.primaryAction : ZenTheme.cardBorder)
                                        .accessibilityHidden(true)
                                    Text(sign.title)
                                        .font(ZenTheme.font(.footnote, weight: .semibold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .padding(11)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(ZenTheme.cardBg)
                                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(checked ? ZenTheme.primaryAction : ZenTheme.cardBorder, lineWidth: 1.25))
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(checked ? .isSelected : [])
                        }
                    }

                    // 4. Personal Notes (§11.3)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("4. SIT NOTES (OPTIONAL, STORED ON DEVICE)")
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                            .accessibilityAddTraits(.isHeader)

                        TextField(
                            "How did the sit unfold? What helped settle or disturbed stillness?",
                            text: $notes,
                            axis: .vertical
                        )
                        .lineLimit(3...6)
                        .font(ZenTheme.font(.subheadline))
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(ZenTheme.cardBg)
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(ZenTheme.cardBorder, lineWidth: 1.2))
                        )
                    }

                    // 5. Optional Apple Health State of Mind (iOS 18+, §11.3)
                    if healthKitEnabled {
                        ZenCard(padding: 14) {
                            VStack(alignment: .leading, spacing: 10) {
                                Toggle(isOn: $logStateOfMind) {
                                    Label("Log State of Mind to Apple Health", systemImage: "heart.text.square.fill")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                }
                                .tint(ZenTheme.primaryAction)

                                if logStateOfMind {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("Overall Tone: \(valenceLabel)")
                                            .font(ZenTheme.font(.caption, weight: .semibold))
                                            .foregroundStyle(ZenTheme.inkSecondary)
                                        Slider(value: $stateOfMindValence, in: -1.0...1.0, step: 0.25)
                                            .tint(ZenTheme.primaryAction)

                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 6) {
                                                ForEach(moodOptions, id: \.0) { title, label in
                                                    let active = selectedMoodLabels.contains(label)
                                                    Button(title) {
                                                        if active { selectedMoodLabels.remove(label) } else { selectedMoodLabels.insert(label) }
                                                    }
                                                    .font(ZenTheme.font(.caption, weight: .bold))
                                                    .foregroundStyle(active ? .white : ZenTheme.inkPrimary)
                                                    .padding(.horizontal, 12)
                                                    .frame(minHeight: 44)
                                                    .background(Capsule().fill(active ? ZenTheme.primaryAction : ZenTheme.subtleSurface).padding(.vertical, 5))
                                                    .contentShape(Rectangle())
                                                    .buttonStyle(.plain)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(18)
                .padding(.bottom, 18)
                .duoReadableContainer()
            }

            VStack(spacing: 6) {
                Divider().overlay(ZenTheme.cardBorder)
                ZenPrimaryButton(
                    title: selectedClarity == nil ? "Select Clarity Above to Save" : "Save Sit to Journal",
                    isDisabled: selectedClarity == nil
                ) {
                    guard let clarity = selectedClarity else { return }
                    onSaveReview(
                        clarity,
                        Array(selectedFactors),
                        Array(selectedReadinessSigns),
                        Array(selectedVasiMasteries),
                        notes,
                        logStateOfMind ? stateOfMindValence : nil,
                        Array(selectedMoodLabels)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .duoReadableContainer()
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea(edges: .bottom))
        }
        .background(ZenTheme.parchmentBg.ignoresSafeArea())
    }

    private var valenceLabel: String {
        switch stateOfMindValence {
        case ..<(-0.4): return "Unpleasant"
        case -0.4..<(-0.1): return "Slightly Unpleasant"
        case -0.1...0.1: return "Neutral"
        case 0.1..<0.5: return "Slightly Pleasant"
        default: return "Pleasant"
        }
    }
}
