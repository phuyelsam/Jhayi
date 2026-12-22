import SwiftData
import SwiftUI

private enum PathSheet: Identifiable {
    case lineage
    case guidebook(JhanaStageCurriculum)
    case launch(JhanaStageCurriculum)
    case glossary

    var id: String {
        switch self {
        case .lineage: return "lineage"
        case .guidebook(let c): return "guide-\(c.id)"
        case .launch(let c): return "launch-\(c.id)"
        case .glossary: return "glossary"
        }
    }
}

/// Tab 1: 6-Stage Contemplative Jhāna Path
/// - Caches Stage Readiness reports & Practice Rhythm stats instead of recomputing per render (§3.7)
/// - Preview-sit sheet shares `SitSetupFormView` and never silently overrides `profile.activeStage` (B9 & B21)
/// - Zero `asyncAfter` sheet chaining (B27)
struct PathHomeView: View {
    @Bindable var profile: UserProfile
    let soundscapeEngine: SoundscapeEngine
    let voiceListener: VoiceHindranceListener
    let onBeginSit: (JhanaSitConfig) -> Void
    let onJumpToTab: (ZenTab) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \SessionRecord.date, order: .reverse) private var sessions: [SessionRecord]

    @State private var activeSheet: PathSheet?
    @State private var pendingSitAfterSheetDismiss: JhanaSitConfig?
    @State private var cachedReadiness: [JhanaStage: StageReadinessReport] = [:]
    @State private var cachedStats: PracticeRhythmStats = PracticeStatsCalculator.compute(from: [SessionSnapshot]())
    @State private var sheetSetupModel = SitSetupModel()
    @State private var canvasWidth: CGFloat = 0

    private var isWideLayout: Bool {
        AdaptiveLayoutMetrics.isWideGrid(width: canvasWidth, dynamicTypeSize: dynamicTypeSize)
    }

    private var contentMaxWidth: CGFloat {
        AdaptiveLayoutMetrics.containerMaxWidth(isWide: isWideLayout)
    }

    var body: some View {
        ZStack {
            ZenTheme.parchmentBg.ignoresSafeArea()

            VStack(spacing: 0) {
                topHeaderBar

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        lineageHeroCard

                        if sessions.isEmpty {
                            EmptyPracticeCard(
                                title: "Your first sit plants the first seed",
                                message: "Start with Stage 1 below, or open the Cushion tab to set your own quiet timer. Every sit is recorded honestly on your device.",
                                buttonTitle: "Begin First Sit"
                            ) {
                                openLaunchSheet(for: CurriculumCatalog.curriculum(for: .foundation))
                            }
                        }

                        if isWideLayout {
                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: 16, alignment: .top),
                                    GridItem(.flexible(), spacing: 16, alignment: .top)
                                ],
                                spacing: 16
                            ) {
                                ForEach(CurriculumCatalog.stages) { stageSpec in
                                    let report = cachedReadiness[stageSpec.stage]
                                        ?? ReadinessEngine.evaluate(stage: stageSpec.stage, records: sessions)
                                    stageCard(spec: stageSpec, readiness: report, equalHeight: true)
                                }
                            }
                        } else {
                            ForEach(CurriculumCatalog.stages) { stageSpec in
                                let report = cachedReadiness[stageSpec.stage]
                                    ?? ReadinessEngine.evaluate(stage: stageSpec.stage, records: sessions)
                                stageCard(spec: stageSpec, readiness: report, equalHeight: false)
                            }
                        }
                    }
                    .padding(.horizontal, isWideLayout ? 24 : 16)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                    .duoReadableContainer(maxWidth: contentMaxWidth)
                }
            }
        }
        .trackCanvasWidth($canvasWidth)
        .onAppear {
            recomputeCachedMetrics()
        }
        .onChange(of: sessions.count) { _, _ in
            recomputeCachedMetrics()
        }
        .onChange(of: sessions.first?.id) { _, _ in
            recomputeCachedMetrics()
        }
        .sheet(item: $activeSheet, onDismiss: {
            if let config = pendingSitAfterSheetDismiss {
                pendingSitAfterSheetDismiss = nil
                onBeginSit(config)
            }
        }) { sheet in
            switch sheet {
            case .lineage:
                LineagePickerSheet(
                    selectedLineage: $profile.selectedLineage,
                    voiceGuide: profile.selectedVoiceGuide,
                    voiceVolume: profile.chimeAndVoiceVolume,
                    soundscapeEngine: soundscapeEngine
                ) {
                    _ = ZenGameEngine.saveContext(modelContext, operation: "save-lineage")
                    activeSheet = nil
                }
                .presentationSizing(.page)
            case .guidebook(let spec):
                UnitGuidebookView(curriculum: spec, lineage: profile.selectedLineage)
                    .presentationSizing(.page)
            case .glossary:
                PaliGlossaryView()
                    .presentationSizing(.page)
            case .launch(let spec):
                NavigationStack {
                    ScrollView(showsIndicators: false) {
                        SitSetupFormView(
                            profile: profile,
                            setupModel: sheetSetupModel,
                            lockedStage: spec.stage,
                            voiceListener: voiceListener,
                            onBeginSit: { config in
                                pendingSitAfterSheetDismiss = config
                                activeSheet = nil
                            }
                        )
                        .padding(18)
                        .duoReadableContainer()
                    }
                    .background(ZenTheme.parchmentBg.ignoresSafeArea())
                    .navigationTitle("Stage \(spec.stage.rawValue): \(spec.stage.shortTitle)")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Close") { activeSheet = nil }
                                .font(ZenTheme.font(.body, weight: .bold))
                        }
                    }
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationSizing(.page)
            }
        }
    }

    private func openLaunchSheet(for spec: JhanaStageCurriculum) {
        let model = SitSetupModel()
        model.initializeIfNeeded(from: profile)
        model.selectedStage = spec.stage
        model.durationMinutes = Double(spec.stage.defaultSitMinutes)
        sheetSetupModel = model
        activeSheet = .launch(spec)
    }

    private func recomputeCachedMetrics() {
        let snapshots = sessions.map(SessionSnapshot.init(record:))
        var reports: [JhanaStage: StageReadinessReport] = [:]
        for stage in JhanaStage.allCases {
            reports[stage] = ReadinessEngine.evaluate(stage: stage, sessions: snapshots)
        }
        cachedReadiness = reports
        cachedStats = PracticeStatsCalculator.compute(from: snapshots)
    }

    // MARK: - Top Status Header (Quiet Mode Aware)

    private var topHeaderBar: some View {
        Group {
            if dynamicTypeSize >= .xxLarge {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        profileHeaderButton
                        Spacer(minLength: 0)
                        glossaryHeaderButton
                        lineageHeaderButton
                    }
                    if !profile.quietModeEnabled {
                        HStack(spacing: 8) {
                            practiceRhythmPill
                            totalTimePill
                            Spacer(minLength: 0)
                        }
                    }
                }
            } else {
                HStack(spacing: 6) {
                    profileHeaderButton
                    if !profile.quietModeEnabled {
                        practiceRhythmPill
                        totalTimePill
                    }
                    Spacer(minLength: 0)
                    glossaryHeaderButton
                    lineageHeaderButton
                }
            }
        }
        .padding(.horizontal, isWideLayout ? 24 : 12)
        .padding(.vertical, 8)
        .duoReadableContainer(maxWidth: contentMaxWidth)
        .background(ZenTheme.parchmentBg)
        .overlay(alignment: .bottom) {
            Divider()
                .overlay(ZenTheme.cardBorder)
                .padding(.horizontal, isWideLayout ? 24 : 16)
                .duoReadableContainer(maxWidth: contentMaxWidth)
        }
    }

    private var profileHeaderButton: some View {
        Button { onJumpToTab(.profile) } label: {
            ZennyMascotView(mood: .portrait, size: 38)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open Profile")
    }

    private var practiceRhythmPill: some View {
        StatusPill(
            icon: "calendar.badge.checkmark",
            iconColor: ZenTheme.primaryAction,
            text: "\(cachedStats.daysPracticedLast7)/7d",
            accessibilityDescription: "Practiced \(cachedStats.daysPracticedLast7) of the last 7 days"
        )
    }

    private var totalTimePill: some View {
        StatusPill(
            icon: "clock.fill",
            iconColor: ZenTheme.tranquilBlue,
            text: DurationFormatter.honestShort(seconds: cachedStats.totalSeconds),
            accessibilityDescription: "Total sit time \(DurationFormatter.honestShort(seconds: cachedStats.totalSeconds))"
        )
    }

    private var glossaryHeaderButton: some View {
        Button {
            activeSheet = .glossary
        } label: {
            Image(systemName: "character.book.closed.fill")
                .font(ZenTheme.font(.subheadline, weight: .bold))
                .foregroundStyle(ZenTheme.inkPrimary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(ZenTheme.cardBg).overlay(Circle().stroke(ZenTheme.cardBorder, lineWidth: 1.2)).padding(4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pāli Glossary")
    }

    private var lineageHeaderButton: some View {
        Button {
            activeSheet = .lineage
        } label: {
            HStack(spacing: 4) {
                Image(systemName: profile.selectedLineage.icon)
                    .font(ZenTheme.font(.caption, weight: .bold))
                    .foregroundStyle(ZenTheme.named(profile.selectedLineage.accentColorName))
                    .accessibilityHidden(true)
                Text(profile.selectedLineage.shortBadge)
                    .font(ZenTheme.font(.caption, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .fixedSize(horizontal: true, vertical: false)
                Image(systemName: "chevron.down")
                    .font(ZenTheme.font(.caption, weight: .bold))
                    .foregroundStyle(ZenTheme.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(
                Capsule()
                    .fill(ZenTheme.cardBg)
                    .overlay(Capsule().stroke(ZenTheme.cardBorder, lineWidth: 1.25))
                    .padding(.vertical, 4)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Lineage: \(profile.selectedLineage.displayName)")
        .accessibilityHint("Double tap to switch meditation lineage.")
    }

    // MARK: - Lineage Hero Card

    private var lineageHeroCard: some View {
        let lineage = profile.selectedLineage
        return Button {
            activeSheet = .lineage
        } label: {
            ZenCard(padding: 14) {
                HStack(spacing: 12) {
                    ZennyMascotView(mood: .idle, size: 72, greetsOnAppear: true)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("ACTIVE LINEAGE")
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.named(lineage.accentColorName))
                            Spacer()
                            Text("Change")
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(ZenTheme.tranquilBlue)
                        }

                        Text(lineage.displayName)
                            .font(ZenTheme.font(.headline, weight: .bold))
                            .foregroundStyle(ZenTheme.inkPrimary)

                        Text("\(lineage.teachers) · \(lineage.typicalDurationLabel)")
                            .font(ZenTheme.font(.caption, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens lineage selector.")
    }

    // MARK: - Stage Card with Optimized Biome & Honest Readiness

    private func stageCard(spec: JhanaStageCurriculum, readiness: StageReadinessReport, equalHeight: Bool = false) -> some View {
        let isCurrentFocus = profile.activeStage == spec.stage
        let lineageProto = spec.protocolFor(lineage: profile.selectedLineage)

        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                if dynamicTypeSize >= .xxLarge {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(spec.title)
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(.white)
                        Text(spec.recommendedDurationRange)
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.black.opacity(0.55)))
                    }
                } else {
                    HStack(alignment: .center, spacing: 8) {
                        Text(spec.title)
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer(minLength: 4)
                        Text(spec.recommendedDurationRange)
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.black.opacity(0.55)))
                    }
                }

                Text(spec.paliTitle)
                    .font(ZenTheme.font(.title3, weight: .bold))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)

                Text("\(spec.simileTitle) · \(lineageProto.protocolTitle)")
                    .font(ZenTheme.font(.caption, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 148, alignment: .bottomLeading)
            .background {
                Image(spec.biomeAssetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .overlay(
                        LinearGradient(
                            stops: [
                                .init(color: Color.black.opacity(0.38), location: 0.0),
                                .init(color: Color.black.opacity(0.68), location: 0.36),
                                .init(color: Color.black.opacity(0.86), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)
                    )
                    .clipped()
            }

            VStack(alignment: .leading, spacing: 11) {
                if !profile.quietModeEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label(
                                readiness.isReadyForNextStage ? "Readiness Matured" : "Stage Readiness",
                                systemImage: readiness.isReadyForNextStage ? "checkmark.seal.fill" : "clock.badge.checkmark"
                            )
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(readiness.isReadyForNextStage ? ZenTheme.lineageGreen : ZenTheme.inkSecondary)

                            Spacer()

                            Text("\(readiness.qualifyingSitsCompleted)/\(readiness.recommendedSits) sits · \(readiness.distinctDaysPracticed)/\(readiness.requiredDistinctDays) days")
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                        }

                        ProgressView(value: readiness.sitProgressFraction)
                            .tint(ZenTheme.named(spec.accentColorName))
                    }
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Stage \(spec.stage.rawValue) readiness")
                    .accessibilityValue("\(readiness.qualifyingSitsCompleted) of \(readiness.recommendedSits) qualifying sits across \(readiness.distinctDaysPracticed) of \(readiness.requiredDistinctDays) days")
                }

                Text(readiness.guidanceSummary)
                    .font(ZenTheme.font(.footnote, weight: .medium))
                    .foregroundStyle(ZenTheme.inkSecondary)

                if equalHeight {
                    Spacer(minLength: 0)
                }

                HStack(spacing: 10) {
                    Button {
                        activeSheet = .guidebook(spec)
                    } label: {
                        Label("Protocol & Vasī", systemImage: "book.closed.fill")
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

                    Button {
                        openLaunchSheet(for: spec)
                    } label: {
                        Label(isCurrentFocus ? "Sit Now" : "Explore Sit", systemImage: "moon.stars.fill")
                            .font(ZenTheme.font(.footnote, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isCurrentFocus ? ZenTheme.primaryAction : ZenTheme.named(spec.bannerTopColorName))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .frame(maxHeight: equalHeight ? .infinity : nil, alignment: .top)
            .background(ZenTheme.cardBg)
        }
        .frame(maxHeight: equalHeight ? .infinity : nil, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isCurrentFocus ? ZenTheme.primaryAction : ZenTheme.cardBorder, lineWidth: isCurrentFocus ? 2 : 1.25)
        )
        .shadow(color: ZenTheme.cardShadow.opacity(0.35), radius: 0, y: 2)
    }
}

// MARK: - Lineage Method Selector Sheet (With Audio Previews & Teacher Disclaimer)

private struct LineagePickerSheet: View {
    @Binding var selectedLineage: JhanaLineage
    let voiceGuide: MeditationVoiceGuide
    let voiceVolume: Double
    let soundscapeEngine: SoundscapeEngine
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Choose one coherent protocol and stay with it for 2–3 weeks so your mind learns one steady skill. Lineages honestly differ on how light or deep jhāna is.")
                            .font(ZenTheme.font(.subheadline, weight: .medium))
                            .foregroundStyle(ZenTheme.inkSecondary)

                        ForEach(JhanaLineage.allCases) { lineage in
                            let chosen = selectedLineage == lineage
                            ZenCard(padding: 14, backgroundColor: chosen ? ZenTheme.cardTinted : ZenTheme.cardBg) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Button {
                                        selectedLineage = lineage
                                    } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            HStack {
                                                Image(systemName: lineage.icon)
                                                    .foregroundStyle(ZenTheme.named(lineage.accentColorName))
                                                    .accessibilityHidden(true)
                                                Text(lineage.displayName)
                                                    .font(ZenTheme.font(.headline, weight: .bold))
                                                    .foregroundStyle(ZenTheme.inkPrimary)
                                                Spacer()
                                                Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                                    .foregroundStyle(chosen ? ZenTheme.primaryAction : ZenTheme.cardBorder)
                                            }

                                            Text("\(lineage.teachers) · Typical sit: \(lineage.typicalDurationLabel)")
                                                .font(ZenTheme.font(.caption, weight: .bold))
                                                .foregroundStyle(ZenTheme.named(lineage.accentColorName))

                                            Text(lineage.doorwaySummary)
                                                .font(ZenTheme.font(.footnote, weight: .medium))
                                                .foregroundStyle(ZenTheme.inkSecondary)
                                                .multilineTextAlignment(.leading)
                                        }
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        soundscapeEngine.previewGuidedCue(
                                            ContentManifest.shared.cue(for: lineage.introVoiceCueID),
                                            guide: voiceGuide,
                                            volume: voiceVolume
                                        )
                                    } label: {
                                        Label("Listen to opening pointer", systemImage: "play.circle.fill")
                                            .font(ZenTheme.font(.caption, weight: .bold))
                                            .foregroundStyle(ZenTheme.primaryAction)
                                            .frame(minHeight: 44, alignment: .leading)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        ZenCard(backgroundColor: ZenTheme.subtleSurface) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Note on Retreat-Style Absorption")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                Text("Retreat lineages such as the Pa-Auk Sayadaw tradition emphasize extended unbroken sits (often 1.5–3+ hours) and strict paṭibhāga-nimitta stabilization. For daily householder practice, the four lineages above provide clear protocols — select Forest / Ajahn Brahm with longer sits if practicing toward deep nimitta absorption.")
                                    .font(ZenTheme.font(.caption, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkSecondary)

                                Divider()

                                Text("Inspired by the publicly available teachings of these teachers; Jhayi is independent and not affiliated with or endorsed by them.")
                                    .font(ZenTheme.font(.caption2, weight: .semibold))
                                    .foregroundStyle(ZenTheme.inkMuted)
                            }
                        }
                    }
                    .padding(18)
                    .duoReadableContainer()
                }

                VStack(spacing: 0) {
                    Divider().overlay(ZenTheme.cardBorder)
                    ZenPrimaryButton(title: "Use \(selectedLineage.shortBadge)") {
                        soundscapeEngine.narrationEngine.stop()
                        onDone()
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .duoReadableContainer()
                }
                .background(ZenTheme.parchmentBg.ignoresSafeArea(edges: .bottom))
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Choose Lineage")
            .navigationBarTitleDisplayMode(.inline)
            .onDisappear {
                soundscapeEngine.narrationEngine.stop()
            }
        }
    }
}
