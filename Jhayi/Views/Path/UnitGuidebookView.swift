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
                            ZennyMascotView(mood: .meditating, size: 92, showCloud: false, stage: curriculum.stage.visualStage)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(curriculum.title)
                                    .font(ZenTheme.font(.caption2, weight: .bold))
                                    .foregroundStyle(.white)
                                Text(curriculum.paliTitle)
                                    .font(ZenTheme.font(.title3, weight: .bold))
                                    .foregroundStyle(.white)
                                Text("\(curriculum.recommendedDurationRange) · \(curriculum.simileTitle)")
                                    .font(ZenTheme.font(.caption, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            Spacer(minLength: 0)
                        }

                        Text(curriculum.guidebookSummary)
                            .font(ZenTheme.font(.subheadline, weight: .medium))
                            .foregroundStyle(.white)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(curriculum.activeFactors, id: \.self) { factor in
                                    Text(factor)
                                        .font(ZenTheme.font(.caption2, weight: .bold))
                                        .foregroundStyle(ZenTone.stage(curriculum.stage.rawValue).lip)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(Color.white.opacity(0.96)))
                                }
                            }
                        }
                        // Scrolls right to the edges of the banner.
                        .contentMargins(.horizontal, 18, for: .scrollContent)
                        .padding(.horizontal, -18)
                    }
                    .padding(18)
                    .zenRaised(
                        fill: ZenTone.stage(curriculum.stage.rawValue).fill,
                        lip: ZenTone.stage(curriculum.stage.rawValue).lip,
                        radius: 22,
                        depth: 6
                    )

                    // Lineage-Specific Protocol
                    ZenCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("\(lineage.displayName) protocol", systemImage: lineage.icon)
                                .font(ZenTheme.font(.headline, weight: .bold))
                                .foregroundStyle(ZenTheme.ink(lineage.accentColorName))
                                .accessibilityAddTraits(.isHeader)

                            Text(proto.protocolTitle)
                                .font(ZenTheme.font(.headline, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)

                            ForEach(Array(proto.stepInstructions.enumerated()), id: \.offset) { idx, step in
                                HStack(alignment: .top, spacing: 8) {
                                    ZenStepNumber(idx + 1)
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
                            Label("Readiness and pañca vasī", systemImage: "checkmark.seal.fill")
                                .font(ZenTheme.font(.headline, weight: .bold))
                                .foregroundStyle(ZenTheme.lineageGreen)
                                .accessibilityAddTraits(.isHeader)

                            ForEach(curriculum.readinessToAdvance, id: \.self) { criterion in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "leaf.fill")
                                        .font(ZenTheme.font(.caption2))
                                        .foregroundStyle(ZenTheme.actionInk)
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
                            Label("Common pitfalls", systemImage: "exclamationmark.triangle.fill")
                                .font(ZenTheme.font(.headline, weight: .bold))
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
                            Label("When it gets intense", systemImage: "hand.raised.fill")
                                .font(ZenTheme.font(.headline, weight: .bold))
                                .foregroundStyle(ZenTheme.blueInk)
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
                                        .foregroundStyle(ZenTheme.blueInk)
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
                            Text("Further sutta reading")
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
                                    .foregroundStyle(ZenTheme.actionInk)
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
