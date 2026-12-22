import Charts
import SwiftData
import SwiftUI

/// Tab 4: Contemplative Sit Journal (Lazy List, Edit & Delete with HealthKit Sync) +
/// Honest Practice Insights & Daily Gentle Intentions (zero fake bot peers or XP leagues — §1.2, §10, §11.3).
struct JournalAndInsightsView: View {
    let profile: UserProfile
    let healthKitManager: HealthKitManager
    let onJumpToCushion: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \SessionRecord.date, order: .reverse) private var sessions: [SessionRecord]
    @Query private var allIntentions: [DailyIntentionState]

    @State private var selectedSegment: Int = 0
    @State private var editingSession: SessionRecord?
    @State private var sessionToDelete: SessionRecord?
    @State private var deletionError: String?
    @State private var canvasWidth: CGFloat = 0

    private var isWideLayout: Bool {
        AdaptiveLayoutMetrics.isWideGrid(width: canvasWidth, dynamicTypeSize: dynamicTypeSize)
    }

    private var contentMaxWidth: CGFloat {
        AdaptiveLayoutMetrics.containerMaxWidth(isWide: isWideLayout)
    }

    private var todaysIntentions: [DailyIntentionState] {
        let key = ZenGameEngine.todayDayKey()
        return allIntentions.filter { $0.dateDayKey == key }
    }

    private var stats: PracticeRhythmStats {
        PracticeStatsCalculator.compute(from: sessions)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $selectedSegment) {
                    Text("Sit Journal").tag(0)
                    Text("Insights & Rhythm").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, isWideLayout ? 24 : 18)
                .padding(.vertical, 10)
                .duoReadableContainer(maxWidth: contentMaxWidth)

                ScrollView(showsIndicators: false) {
                    if selectedSegment == 0 {
                        sitJournalSection
                    } else {
                        insightsAndRhythmSection
                    }
                }
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Journal")
            .trackCanvasWidth($canvasWidth)
            .sheet(item: $editingSession) { session in
                EditSessionNotesSheet(
                    session: session,
                    onSave: { updatedNotes in
                        session.notes = updatedNotes
                        _ = ZenGameEngine.saveContext(modelContext, operation: "edit-session-notes")
                        editingSession = nil
                    },
                    onCancel: {
                        editingSession = nil
                    }
                )
            }
            .confirmationDialog(
                "Delete this sit?",
                isPresented: Binding(
                    get: { sessionToDelete != nil },
                    set: { if !$0 { sessionToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let target = sessionToDelete {
                    Button("Delete Sit", role: .destructive) {
                        Task {
                            deletionError = await ZenGameEngine.deleteSession(
                                target,
                                context: modelContext,
                                healthKit: healthKitManager
                            )
                            sessionToDelete = nil
                        }
                    }
                }
                Button("Cancel", role: .cancel) { sessionToDelete = nil }
            } message: {
                Text("This permanently removes the sit from your journal and removes its linked Mindful Minutes sample from Apple Health (if synced).")
            }
            .alert("Could Not Delete", isPresented: Binding(
                get: { deletionError != nil },
                set: { if !$0 { deletionError = nil } }
            )) {
                Button("OK") { deletionError = nil }
            } message: {
                Text(deletionError ?? "")
            }
        }
    }

    // MARK: - Segment 0: Lazy Sit Journal & Stage Readiness Strip

    private var sitJournalSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !profile.quietModeEnabled {
                Text("STAGE READINESS (PAÑCA VASĪ)")
                    .font(ZenTheme.font(.caption2, weight: .bold))
                    .foregroundStyle(ZenTheme.inkSecondary)
                    .accessibilityAddTraits(.isHeader)

                if isWideLayout {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)
                        ],
                        spacing: 12
                    ) {
                        ForEach(JhanaStage.allCases) { st in
                            stageReadinessTile(st, flexible: true)
                        }
                    }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(JhanaStage.allCases) { st in
                                stageReadinessTile(st, flexible: false)
                            }
                        }
                    }
                }
            }

            Text("RECENT SITS")
                .font(ZenTheme.font(.caption2, weight: .bold))
                .foregroundStyle(ZenTheme.inkSecondary)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)

            if sessions.isEmpty {
                EmptyPracticeCard(
                    title: "Your journal is ready",
                    message: "Completed sits, clarity checks, vasī observations, and personal notes will appear here. Everything stays privately on your device.",
                    buttonTitle: "Go to Cushion"
                ) {
                    onJumpToCushion()
                }
            } else if isWideLayout {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 14, alignment: .top),
                        GridItem(.flexible(), spacing: 14, alignment: .top)
                    ],
                    spacing: 14
                ) {
                    ForEach(sessions) { sit in
                        sessionRowCard(sit)
                    }
                }
            } else {
                // LazyVStack prevents memory/layout spikes with thousands of sits (§7)
                LazyVStack(spacing: 12) {
                    ForEach(sessions) { sit in
                        sessionRowCard(sit)
                    }
                }
            }
        }
        .padding(isWideLayout ? 24 : 18)
        .padding(.bottom, 24)
        .duoReadableContainer(maxWidth: contentMaxWidth)
    }

    private func stageReadinessTile(_ st: JhanaStage, flexible: Bool) -> some View {
        let rep = ReadinessEngine.evaluate(stage: st, records: sessions)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("S\(st.rawValue)")
                    .font(ZenTheme.font(.caption2, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(rep.isReadyForNextStage ? ZenTheme.primaryAction : ZenTheme.tranquilBlue))
                Spacer()
                Text("\(rep.qualifyingSitsCompleted)/\(rep.recommendedSits)")
                    .font(ZenTheme.font(.caption, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
            }
            Text(st.shortTitle)
                .font(ZenTheme.font(.footnote, weight: .bold))
                .foregroundStyle(ZenTheme.inkPrimary)
            Text(rep.isReadyForNextStage ? "Matured" : "\(rep.distinctDaysPracticed)/\(rep.requiredDistinctDays) days")
                .font(ZenTheme.font(.caption, weight: .semibold))
                .foregroundStyle(rep.isReadyForNextStage ? ZenTheme.lineageGreen : ZenTheme.inkMuted)
        }
        .padding(12)
        .frame(minWidth: flexible ? nil : 158, maxWidth: flexible ? .infinity : nil, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ZenTheme.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ZenTheme.cardBorder, lineWidth: 1.25))
        )
        .accessibilityElement(children: .combine)
    }

    private func sessionRowCard(_ sit: SessionRecord) -> some View {
        ZenCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Stage \(sit.stageNumber): \(sit.title)")
                                .font(ZenTheme.font(.subheadline, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                            if sit.isShortSit {
                                Text("Short Sit")
                                    .font(ZenTheme.font(.caption2, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(ZenTheme.subtleSurface))
                            }
                        }
                        Text("\(sit.lineage.shortBadge) · \(sit.formattedDuration) · \(sit.date.formatted(date: .abbreviated, time: .shortened))")
                            .font(ZenTheme.font(.caption, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                    }
                    Spacer(minLength: 6)

                    Menu {
                        Button {
                            editingSession = sit
                        } label: {
                            Label("Edit Notes", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            sessionToDelete = sit
                        } label: {
                            Label("Delete Sit", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(ZenTheme.font(.body))
                            .foregroundStyle(ZenTheme.inkSecondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .tint(nil)
                    .accessibilityLabel("Sit options")
                }

                HStack(spacing: 8) {
                    Label(sit.clarityQuality.displayName, systemImage: sit.clarityQuality.symbolName)
                        .font(ZenTheme.font(.caption, weight: .bold))
                        .foregroundStyle(sit.hasDullnessIndicator ? ZenTheme.lineageAmber : ZenTheme.lineageGreen)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(sit.hasDullnessIndicator ? ZenTheme.cardWarm : ZenTheme.cardTinted))

                    if sit.flaggedSubtleDullness {
                        Text("Deep-Stage Fog Check")
                            .font(ZenTheme.font(.caption2, weight: .bold))
                            .foregroundStyle(ZenTheme.alertAccent)
                    }
                }

                if let prep = sit.preSitPranayamaName {
                    Label("Pre-Sit Prep: \(prep)", systemImage: "wind")
                        .font(ZenTheme.font(.caption, weight: .semibold))
                        .foregroundStyle(ZenTheme.tranquilBlue)
                }

                if sit.totalHindrancesNoted > 0 {
                    Label("\(sit.totalHindrancesNoted) hindrance\(sit.totalHindrancesNoted == 1 ? "" : "s") eased hands-free", systemImage: "mic.fill")
                        .font(ZenTheme.font(.caption, weight: .semibold))
                        .foregroundStyle(ZenTheme.inkSecondary)
                }

                if !sit.vasiMasteries.isEmpty {
                    Text("Vasī: \(sit.vasiMasteries.map(\.shortLabel).joined(separator: " · "))")
                        .font(ZenTheme.font(.caption, weight: .semibold))
                        .foregroundStyle(ZenTheme.lineageGreen)
                }

                if !sit.factorTags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(sit.factorTags) { f in
                                Label(f.displayName, systemImage: f.symbolName)
                                    .font(ZenTheme.font(.caption2, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(ZenTheme.subtleSurface))
                            }
                        }
                    }
                }

                if !sit.notes.isEmpty {
                    Text(sit.notes)
                        .font(ZenTheme.font(.footnote, weight: .medium))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .padding(.top, 2)
                }
            }
        }
    }

    // MARK: - Segment 1: Honest Insights, Vasī Lab & Gentle Intentions (Zero Fake Bots!)

    private var insightsAndRhythmSection: some View {
        Group {
            if isWideLayout {
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 16) {
                        practiceRhythmCard
                        todaysIntentionsBlock
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 16) {
                        hindrancesAndVasiCards
                        teacherExportCard
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    practiceRhythmCard
                    todaysIntentionsBlock
                    hindrancesAndVasiCards
                    teacherExportCard
                }
            }
        }
        .padding(isWideLayout ? 24 : 18)
        .padding(.bottom, 24)
        .duoReadableContainer(maxWidth: contentMaxWidth)
    }

    private var practiceRhythmCard: some View {
            // Practice Rhythm Card
            ZenCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("PRACTICE RHYTHM")
                        .font(ZenTheme.font(.caption2, weight: .bold))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .accessibilityAddTraits(.isHeader)

                    HStack(spacing: 16) {
                        rhythmMetric(value: "\(stats.daysPracticedLast7)/7", label: "Days (last week)")
                        rhythmMetric(value: "\(stats.daysPracticedLast30)/30", label: "Days (last 30d)")
                        rhythmMetric(value: DurationFormatter.honestShort(seconds: stats.totalSeconds), label: "Total cushion")
                    }

                    Divider()

                    HStack(spacing: 0) {
                        ForEach(stats.currentWeekStrip) { day in
                            VStack(spacing: 5) {
                                Text(day.shortSymbol)
                                    .font(ZenTheme.font(.caption2, weight: day.isToday ? .bold : .semibold))
                                    .foregroundStyle(day.isToday ? ZenTheme.primaryAction : ZenTheme.inkSecondary)
                                Image(systemName: day.hasPracticed ? "leaf.fill" : "circle")
                                    .font(ZenTheme.font(.subheadline, weight: .semibold))
                                    .foregroundStyle(day.hasPracticed ? ZenTheme.primaryAction : ZenTheme.cardBorder)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }

                    Text("Consistency grows through kindness, not streak anxiety. Rest days are built right in.")
                        .font(ZenTheme.font(.caption, weight: .medium))
                        .foregroundStyle(ZenTheme.inkMuted)
                }
            }
    }

    @ViewBuilder
    private var todaysIntentionsBlock: some View {
            // Today's Gentle Intentions (auto-credited, no expiring penalty!)
            if !todaysIntentions.isEmpty {
                Text("TODAY’S GENTLE INTENTIONS")
                    .font(ZenTheme.font(.caption2, weight: .bold))
                    .foregroundStyle(ZenTheme.inkSecondary)
                    .accessibilityAddTraits(.isHeader)

                ForEach(todaysIntentions) { item in
                    ZenCard(padding: 13) {
                        HStack(spacing: 12) {
                            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : item.iconName)
                                .font(ZenTheme.font(.title3, weight: .bold))
                                .foregroundStyle(item.isCompleted ? ZenTheme.primaryAction : ZenTheme.inkSecondary)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                Text(item.subtitle)
                                    .font(ZenTheme.font(.caption, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkSecondary)
                            }
                            Spacer()
                            Text(item.isCompleted ? "Done" : "\(item.currentCount)/\(item.targetCount)")
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(item.isCompleted ? ZenTheme.lineageGreen : ZenTheme.inkSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
    }

    @ViewBuilder
    private var hindrancesAndVasiCards: some View {
            // Hindrance Pattern Insights (Swift Charts — §11.3)
            if stats.totalHindrancesNoted > 0 {
                ZenCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Hindrances Noted Hands-Free")
                            .font(ZenTheme.font(.headline, weight: .bold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                            .accessibilityAddTraits(.isHeader)

                        Chart(HindranceCategory.allCases) { cat in
                            BarMark(
                                x: .value("Count", stats.hindranceBreakdown[cat] ?? 0),
                                y: .value("Hindrance", cat.displayName)
                            )
                            .foregroundStyle(ZenTheme.named(cat.accentColorName))
                            .cornerRadius(6)
                        }
                        .frame(height: 170)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            "Hindrances noted hands-free: " +
                            HindranceCategory.allCases
                                .map { "\($0.displayName): \(stats.hindranceBreakdown[$0] ?? 0)" }
                                .joined(separator: ", ")
                        )
                    }
                }
            }

            // Vasī Lab Summary
            if stats.vasiLab.medianTimeToSettleSeconds != nil || stats.vasiLab.totalEmergenceAttempts > 0 {
                ZenCard(backgroundColor: ZenTheme.cardTinted) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("VASĪ LAB TRENDS", systemImage: "timer")
                            .font(ZenTheme.font(.caption2, weight: .bold))
                            .foregroundStyle(ZenTheme.lineageGreen)
                            .accessibilityAddTraits(.isHeader)

                        if let median = stats.vasiLab.medianTimeToSettleSeconds {
                            Text("• Median time to settle (Samāpajjana): \(DurationFormatter.honestShort(seconds: median))")
                                .font(ZenTheme.font(.footnote, weight: .semibold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                        }
                        if stats.vasiLab.totalTrackedAdhitthana > 0 {
                            Text("• Resolved sits completed (Adhiṭṭhāna): \(stats.vasiLab.resolvedSitsCount) of \(stats.vasiLab.totalTrackedAdhitthana)")
                                .font(ZenTheme.font(.footnote, weight: .semibold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                        }
                        if let acc = stats.vasiLab.recentEmergenceAccuracyText {
                            Text("• \(acc)")
                                .font(ZenTheme.font(.footnote, weight: .semibold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
    }

    private var teacherExportCard: some View {
            // Teacher Interview Export Card
            ZenCard {
                VStack(alignment: .leading, spacing: 8) {
                    Label("SHARE WITH A TEACHER", systemImage: "person.2.fill")
                        .font(ZenTheme.font(.caption2, weight: .bold))
                        .foregroundStyle(ZenTheme.tranquilBlue)
                    Text("Bring a plain-text summary of your recent sits, clarity checks, and notes to a teacher check-in.")
                        .font(ZenTheme.font(.footnote, weight: .medium))
                        .foregroundStyle(ZenTheme.inkSecondary)

                    ShareLink(
                        item: PracticeDataExporter.teacherSummaryReport(profile: profile, sessions: sessions),
                        subject: Text("Jhayi Practice Summary")
                    ) {
                        Label("Export Teacher Summary", systemImage: "square.and.arrow.up")
                            .font(ZenTheme.font(.subheadline, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(ZenTheme.tranquilBlue))
                    }
                    .buttonStyle(.plain)
                }
            }
    }

    private func rhythmMetric(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(ZenTheme.font(.headline, weight: .bold))
                .foregroundStyle(ZenTheme.inkPrimary)
            Text(label)
                .font(ZenTheme.font(.caption2, weight: .semibold))
                .foregroundStyle(ZenTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct EditSessionNotesSheet: View {
    let session: SessionRecord
    let onSave: (String) -> Void
    let onCancel: () -> Void

    @State private var draftNotes: String

    init(session: SessionRecord, onSave: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.session = session
        self.onSave = onSave
        self.onCancel = onCancel
        _draftNotes = State(initialValue: session.notes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Sit Details") {
                    Text("Stage \(session.stageNumber): \(session.title)")
                        .foregroundStyle(ZenTheme.inkPrimary)
                    Text("\(session.lineage.displayName) · \(session.formattedDuration)")
                        .foregroundStyle(ZenTheme.inkSecondary)
                }
                .listRowBackground(ZenTheme.cardBg)

                Section("Personal Notes") {
                    TextField("Add reflection notes…", text: $draftNotes, axis: .vertical)
                        .lineLimit(4...10)
                        .foregroundStyle(ZenTheme.inkPrimary)
                }
                .listRowBackground(ZenTheme.cardBg)
            }
            .scrollContentBackground(.hidden)
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Edit Sit Notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { onCancel() }
                        .font(ZenTheme.font(.body, weight: .semibold))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { onSave(draftNotes) }
                        .font(ZenTheme.font(.body, weight: .bold))
                }
            }
        }
    }
}
