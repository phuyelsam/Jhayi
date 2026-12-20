import SwiftUI

/// Stage Protocol, Readiness / Pañca Vasī Guide, "When It Gets Intense" safety notes,
/// and exact DN 2 Sutta Simile quotations (tr. Bhikkhu Sujato, CC0).
struct UnitGuidebookView: View {
    let curriculum: JhanaStageCurriculum
    let lineage: JhanaLineage

    @Environment(\.dismiss) private var dismiss
    @State private var showGlossary = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    let proto = curriculum.protocolFor(lineage: lineage)

                    // Stage Banner
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 14) {
                            ZennyMascotView(mood: .meditating, size: 74, showCloud: false, stage: curriculum.stage.visualStage)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(curriculum.title)
                                    .font(ZenTheme.font(.caption2, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.92))
                                Text(curriculum.paliTitle)
                                    .font(ZenTheme.font(.title3, weight: .bold))
                                    .foregroundStyle(.white)
                                Text("\(curriculum.recommendedDurationRange) · \(curriculum.simileTitle)")
                                    .font(ZenTheme.font(.caption, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.92))
                            }
                            Spacer(minLength: 0)
                        }

                        Text(curriculum.guidebookSummary)
                            .font(ZenTheme.font(.subheadline, weight: .medium))
                            .foregroundStyle(.white.opacity(0.95))

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(curriculum.activeFactors, id: \.self) { factor in
                                    Text(factor)
                                        .font(ZenTheme.font(.caption2, weight: .bold))
                                        .foregroundStyle(ZenTheme.named(curriculum.bannerBottomColorName))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(Color.white.opacity(0.96)))
                                }
                            }
                        }
                    }
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        ZenTheme.named(curriculum.bannerTopColorName),
                                        ZenTheme.named(curriculum.bannerBottomColorName)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )

                    // Lineage-Specific Protocol
                    ZenCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("\(lineage.displayName.uppercased()) PROTOCOL", systemImage: lineage.icon)
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.named(lineage.accentColorName))
                                .accessibilityAddTraits(.isHeader)

                            Text(proto.protocolTitle)
                                .font(ZenTheme.font(.headline, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)

                            ForEach(Array(proto.stepInstructions.enumerated()), id: \.offset) { idx, step in
                                HStack(alignment: .top, spacing: 8) {
                                    Text("\(idx + 1).")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                        .foregroundStyle(ZenTheme.primaryAction)
                                    Text(step)
                                        .font(ZenTheme.font(.subheadline, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                }
                            }
                        }
                    }

                    // Five Masteries / Readiness Guidance
                    ZenCard(backgroundColor: ZenTheme.cardTinted) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("READINESS & PAÑCA VASĪ GUIDANCE", systemImage: "checkmark.seal.fill")
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.lineageGreen)
                                .accessibilityAddTraits(.isHeader)

                            ForEach(curriculum.readinessToAdvance, id: \.self) { criterion in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "leaf.fill")
                                        .font(ZenTheme.font(.caption2))
                                        .foregroundStyle(ZenTheme.primaryAction)
                                        .padding(.top, 3)
                                        .accessibilityHidden(true)
                                    Text(criterion)
                                        .font(ZenTheme.font(.subheadline, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                }
                            }

                            if curriculum.stage.usesCanonicalVasi {
                                Divider()
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("The Five Canonical Masteries (Visuddhimagga XXIII.27)")
                                        .font(ZenTheme.font(.caption, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                    ForEach(VasiMastery.allCases) { vasi in
                                        Text("• \(vasi.fullDescription)")
                                            .font(ZenTheme.font(.caption, weight: .medium))
                                            .foregroundStyle(ZenTheme.inkSecondary)
                                    }
                                }
                            }
                        }
                    }

                    // Common Pitfalls
                    ZenCard(backgroundColor: ZenTheme.cardWarm) {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("COMMON PITFALLS & CLARITY CHECKS", systemImage: "exclamationmark.triangle.fill")
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.lineageAmber)
                                .accessibilityAddTraits(.isHeader)

                            ForEach(curriculum.commonPitfalls, id: \.self) { pitfall in
                                Text("• \(pitfall)")
                                    .font(ZenTheme.font(.subheadline, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                            }
                        }
                    }

                    // When It Gets Intense (§9 #3)
                    ZenCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("WHEN IT GETS INTENSE", systemImage: "hand.raised.fill")
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.tranquilBlue)
                                .accessibilityAddTraits(.isHeader)

                            Text(curriculum.whenItGetsIntense)
                                .font(ZenTheme.font(.subheadline, weight: .medium))
                                .foregroundStyle(ZenTheme.inkPrimary)
                        }
                    }

                    // Sutta Quotations & Notes (Exact CC0 Sujato citations)
                    ForEach(curriculum.guidebookSections) { section in
                        ZenCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(section.heading)
                                    .font(ZenTheme.font(.headline, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                    .accessibilityAddTraits(.isHeader)

                                Text(section.body)
                                    .font(ZenTheme.font(.subheadline, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                    .lineSpacing(3)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(section.noteTitle)
                                        .font(ZenTheme.font(.caption2, weight: .bold))
                                        .foregroundStyle(ZenTheme.tranquilBlue)
                                    Text(section.noteText)
                                        .font(ZenTheme.font(.subheadline, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                    if let citation = section.citation {
                                        Text("— \(citation)")
                                            .font(ZenTheme.font(.caption2, weight: .semibold))
                                            .foregroundStyle(ZenTheme.inkSecondary)
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(ZenTheme.subtleSurface)
                                )

                                HStack(spacing: 10) {
                                    ZennyMascotView(mood: .portrait, size: 38)
                                    Text("“\(section.zennyTip)”")
                                        .font(ZenTheme.font(.footnote, weight: .medium))
                                        .italic()
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                }
                            }
                        }
                    }

                    // Further Reading & Glossary
                    ZenCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("FURTHER SUTTA READING")
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.inkSecondary)
                            Text(curriculum.furtherReadingSuttas.joined(separator: " · "))
                                .font(ZenTheme.font(.footnote, weight: .semibold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                            Button {
                                showGlossary = true
                            } label: {
                                Label("Open Pāli Glossary", systemImage: "character.book.closed.fill")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                    .foregroundStyle(ZenTheme.primaryAction)
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    ZenPrimaryButton(title: "Back to Path") { dismiss() }
                }
                .padding(18)
                .duoReadableContainer()
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Stage \(curriculum.stage.rawValue) Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(ZenTheme.font(.body, weight: .bold))
                }
            }
            .sheet(isPresented: $showGlossary) {
                PaliGlossaryView()
            }
        }
    }
}
