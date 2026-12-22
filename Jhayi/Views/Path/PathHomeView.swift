import SwiftData
import SwiftUI

private enum PathSheet: Identifiable {
    case lineage
    case guidebook(JhanaStageCurriculum)
    case launch(JhanaStageCurriculum, SitSetupModel)
    case glossary
    case stageChoice
    case firstWeek

    var id: String {
        switch self {
        case .lineage: return "lineage"
        case .guidebook(let c): return "guide-\(c.id)"
        case .launch(let c, _): return "launch-\(c.id)"
        case .glossary: return "glossary"
        case .stageChoice: return "stage-choice"
        case .firstWeek: return "first-week"
        }
    }
}

/// Tab 1: 6-Stage Contemplative Jhāna Path
/// - The meditator chooses their stage; sits never unlock or advance one
/// - Caches what was practiced in each stage & Practice Rhythm stats instead of recomputing per render (§3.7)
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
    @State private var cachedPractice: [JhanaStage: StagePracticeSummary] = [:]
    @State private var cachedStats: PracticeRhythmStats = PracticeStatsCalculator.compute(from: [SessionSnapshot]())
    @State private var finishedFirstWeekDays: Set<Int> = []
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
                    Group {
                        if isWideLayout {
                            HStack(alignment: .top, spacing: 36) {
                                VStack(spacing: 24) { todaySection }
                                    .frame(maxWidth: .infinity)
                                trailSection
                                    .frame(maxWidth: .infinity)
                            }
                        } else {
                            VStack(spacing: 24) {
                                todaySection
                                trailSection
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
            case .stageChoice:
                StageChoiceSheet(current: profile.activeStage, practice: practice(in: profile.activeStage)) { stage in
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                        profile.activeStage = stage
                    }
                    _ = ZenGameEngine.saveContext(modelContext, operation: "set-active-stage")
                }
            case .firstWeek:
                FirstWeekSheet(profile: profile, finished: finishedFirstWeekDays) { day in
                    _ = ZenGameEngine.saveContext(modelContext, operation: "first-week-teacher")
                    pendingSitAfterSheetDismiss = JhanaSitConfig(guidedDay: day, profile: profile)
                    activeSheet = nil
                }
                .presentationSizing(.page)
            case .launch(let spec, let setupModel):
                NavigationStack {
                    ScrollView(showsIndicators: false) {
                        SitSetupFormView(
                            profile: profile,
                            setupModel: setupModel,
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
        activeSheet = .launch(spec, model)
    }

    private func recomputeCachedMetrics() {
        let snapshots = sessions.map(SessionSnapshot.init(record:))
        var summaries: [JhanaStage: StagePracticeSummary] = [:]
        for stage in JhanaStage.allCases {
            summaries[stage] = StagePracticeEngine.summarize(stage: stage, sessions: snapshots)
        }
        cachedPractice = summaries
        cachedStats = PracticeStatsCalculator.compute(from: snapshots)
        finishedFirstWeekDays = FirstWeekDay.finishedNumbers(in: sessions)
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
                        lineageHeaderButton()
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
                // Drops the total first, then the lineage name, when a narrow screen runs out of room.
                ViewThatFits(in: .horizontal) {
                    singleRowHeader(showsTotal: true, showsLineageName: true)
                    singleRowHeader(showsTotal: false, showsLineageName: true)
                    singleRowHeader(showsTotal: false, showsLineageName: false)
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

    private func singleRowHeader(showsTotal: Bool, showsLineageName: Bool) -> some View {
        HStack(spacing: 6) {
            profileHeaderButton
            if !profile.quietModeEnabled {
                practiceRhythmPill
                if showsTotal { totalTimePill }
            }
            Spacer(minLength: 0)
            glossaryHeaderButton
            lineageHeaderButton(showsName: showsLineageName)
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
            iconColor: ZenTheme.actionInk,
            text: "\(cachedStats.daysPracticedLast7)/7d",
            accessibilityDescription: "Practiced \(cachedStats.daysPracticedLast7) of the last 7 days"
        )
    }

    private var totalTimePill: some View {
        StatusPill(
            icon: "clock.fill",
            iconColor: ZenTheme.blueInk,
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
                .background(Circle().fill(ZenTheme.cardBg).overlay(Circle().strokeBorder(ZenTheme.cardBorder, lineWidth: 2)).padding(4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pāli Glossary")
    }

    private func lineageHeaderButton(showsName: Bool = true) -> some View {
        Button {
            activeSheet = .lineage
        } label: {
            HStack(spacing: 4) {
                Image(systemName: profile.selectedLineage.icon)
                    .font(ZenTheme.font(.caption, weight: .bold))
                    .foregroundStyle(ZenTheme.ink(profile.selectedLineage.accentColorName))
                    .accessibilityHidden(true)
                if showsName {
                    Text(profile.selectedLineage.shortBadge)
                        .font(ZenTheme.font(.caption, weight: .bold))
                        .foregroundStyle(ZenTheme.inkPrimary)
                        .fixedSize(horizontal: true, vertical: false)
                }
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
                    .overlay(Capsule().strokeBorder(ZenTheme.cardBorder, lineWidth: 2))
                    .padding(.vertical, 4)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Lineage: \(profile.selectedLineage.displayName)")
        .accessibilityHint("Double tap to switch meditation lineage.")
    }

    // MARK: - Today

    @ViewBuilder
    private var todaySection: some View {
        let spec = CurriculumCatalog.curriculum(for: profile.activeStage)
        if sessions.isEmpty {
            EmptyPracticeCard(
                title: "Your first sit plants the first seed",
                message: "New to this? Stage 1 is a kind place to start. If you already practice, choose the stage that fits you."
            )
            firstWeekCard
        } else {
            ZennySays(greets: true) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Ready when you are")
                        .font(ZenTheme.font(.headline, weight: .bold))
                        .foregroundStyle(ZenTheme.inkPrimary)
                    Text(profile.quietModeEnabled ? "Your cushion is waiting. Come as you are." : practice(in: profile.activeStage).reflection)
                        .font(ZenTheme.font(.subheadline, weight: .medium))
                        .foregroundStyle(ZenTheme.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }

        CurrentStageCard(
            spec: spec,
            onSit: { openLaunchSheet(for: spec) },
            onOpenGuide: { activeSheet = .guidebook(spec) },
            onChooseStage: { activeSheet = .stageChoice }
        )

        if !profile.quietModeEnabled && !sessions.isEmpty {
            ZenCard {
                VStack(alignment: .leading, spacing: 12) {
                    ZenSectionTitle("This week")
                    ZenWeekStrip(days: cachedStats.currentWeekStrip)
                }
            }
        }

        if !sessions.isEmpty { firstWeekCard }
    }

    private var firstWeekCard: some View {
        FirstWeekCard(finished: finishedFirstWeekDays) { activeSheet = .firstWeek }
    }

    // MARK: - Stages

    private var trailSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZenSectionTitle("The path")
            Text("Every stage is open. You decide when to move.")
                .font(ZenTheme.font(.subheadline, weight: .medium))
                .foregroundStyle(ZenTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            StageTrail(activeStage: profile.activeStage) { openLaunchSheet(for: $0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func practice(in stage: JhanaStage) -> StagePracticeSummary {
        cachedPractice[stage] ?? StagePracticeEngine.summarize(stage: stage, records: sessions)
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
                                                ZenIconBadge(systemImage: lineage.icon, color: ZenTheme.tone(lineage.accentColorName).fill)
                                                Text(lineage.displayName)
                                                    .font(ZenTheme.font(.headline, weight: .bold))
                                                    .foregroundStyle(ZenTheme.inkPrimary)
                                                Spacer()
                                                Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                                    .font(ZenTheme.font(.title2, weight: .bold))
                                                    .foregroundStyle(chosen ? ZenTheme.actionInk : ZenTheme.cardBorder)
                                            }

                                            Text("\(lineage.teachers) · Typical sit: \(lineage.typicalDurationLabel)")
                                                .font(ZenTheme.font(.caption, weight: .bold))
                                                .foregroundStyle(ZenTheme.ink(lineage.accentColorName))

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
                                            .foregroundStyle(ZenTheme.actionInk)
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
