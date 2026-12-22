import Charts
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Lazily serialized file export so ProfileView never re-encodes JSON/CSV on every render
/// and iOS Share Sheet receives a genuine `.json` or `.csv` file (fixes F10).
private struct PracticeExportDocument: Sendable {
    let snapshots: [SessionSnapshot]
    let notesByIndex: [String]
    let titlesByIndex: [String]
    let datesByIndex: [Date]

    @MainActor
    init(sessions: [SessionRecord]) {
        self.snapshots = sessions.map(SessionSnapshot.init(record:))
        self.notesByIndex = sessions.map(\.notes)
        self.titlesByIndex = sessions.map(\.title)
        self.datesByIndex = sessions.map(\.date)
    }

    func serializeJSON() -> String {
        struct Item: Encodable {
            let dateISO8601: String
            let stageNumber: Int
            let stageTitle: String
            let lineage: String
            let durationSeconds: Int
            let plannedDurationSeconds: Int
            let isShortSit: Bool
            let clarity: String
            let factors: [String]
            let vasiMasteries: [String]
            let totalHindrancesNoted: Int
            let notes: String
        }
        struct Payload: Encodable {
            let exportedAtISO8601: String
            let sits: [Item]
        }
        let iso = ISO8601DateFormatter()
        let items = snapshots.indices.map { i -> Item in
            let s = snapshots[i]
            return Item(
                dateISO8601: iso.string(from: datesByIndex[i]),
                stageNumber: s.stage.rawValue,
                stageTitle: titlesByIndex[i],
                lineage: s.lineage.displayName,
                durationSeconds: s.durationSeconds,
                plannedDurationSeconds: s.plannedDurationSeconds,
                isShortSit: s.isShortSit,
                clarity: s.clarityQuality.displayName,
                factors: s.factorTags.map(\.displayName),
                vasiMasteries: s.vasiMasteries.map(\.shortLabel),
                totalHindrancesNoted: s.totalHindrancesNoted,
                notes: notesByIndex[i]
            )
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(Payload(exportedAtISO8601: iso.string(from: Date()), sits: items)),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    func serializeCSV() -> String {
        let iso = ISO8601DateFormatter()
        func esc(_ text: String) -> String {
            let q = text.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(q)\""
        }
        var lines = ["date,stage,title,lineage,duration_seconds,planned_seconds,is_short_sit,clarity,factors,vasi,hindrances,notes"]
        for i in snapshots.indices {
            let s = snapshots[i]
            let row = [
                esc(iso.string(from: datesByIndex[i])),
                "\(s.stage.rawValue)",
                esc(titlesByIndex[i]),
                esc(s.lineage.displayName),
                "\(s.durationSeconds)",
                "\(s.plannedDurationSeconds)",
                s.isShortSit ? "true" : "false",
                esc(s.clarityQuality.displayName),
                esc(s.factorTags.map(\.displayName).joined(separator: "; ")),
                esc(s.vasiMasteries.map(\.shortLabel).joined(separator: "; ")),
                "\(s.totalHindrancesNoted)",
                esc(notesByIndex[i])
            ].joined(separator: ",")
            lines.append(row)
        }
        return lines.joined(separator: "\n")
    }
}

private struct PracticeJSONFile: Transferable, Sendable {
    let doc: PracticeExportDocument
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { item in
            Data(item.doc.serializeJSON().utf8)
        }
        .suggestedFileName("Jhayi_Practice_Export.json")
    }
}

private struct PracticeCSVFile: Transferable, Sendable {
    let doc: PracticeExportDocument
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { item in
            Data(item.doc.serializeCSV().utf8)
        }
        .suggestedFileName("Jhayi_Practice_Export.csv")
    }
}

/// Tab 5: Practitioner Profile — Derived Honest Stats, Dual-Teacher Studio Voices (zero vendor jargon),
/// Quiet Mode, Night Blackout, Audio Mixing, Refreshed Apple Health Toggle, Export (JSON/CSV),
/// Delete All Data, Privacy Policy, Pāli Glossary, and About & Disclaimers.
struct ProfileView: View {
    @Bindable var profile: UserProfile
    let healthKitManager: HealthKitManager
    let soundscapeEngine: SoundscapeEngine
    let bellScheduler: BellSchedulerProtocol
    let voiceListener: VoiceHindranceListener
    let onOpenOnboarding: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \SessionRecord.date, order: .reverse) private var sessions: [SessionRecord]

    @State private var showEditNameAlert = false
    @State private var editedNameDraft = ""
    @State private var showPrivacySheet = false
    @State private var showAboutSheet = false
    @State private var showGlossarySheet = false
    @State private var showDeleteAllConfirm = false
    @State private var statusBanner: String?
    @State private var canvasWidth: CGFloat = 0

    private var isWideLayout: Bool {
        AdaptiveLayoutMetrics.isWideGrid(width: canvasWidth, dynamicTypeSize: dynamicTypeSize)
    }

    private var contentMaxWidth: CGFloat {
        AdaptiveLayoutMetrics.containerMaxWidth(isWide: isWideLayout)
    }

    private var stats: PracticeRhythmStats {
        PracticeStatsCalculator.compute(from: sessions)
    }

    private func factorCount(_ tag: JhanaFactorTag) -> Int {
        sessions.filter { $0.factorTags.contains(tag) }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    if let statusBanner {
                        ZenCard(padding: 12, backgroundColor: ZenTheme.cardTinted) {
                            HStack {
                                Text(statusBanner)
                                    .font(ZenTheme.font(.footnote, weight: .semibold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                Spacer()
                                Button("Dismiss") { self.statusBanner = nil }
                                    .font(ZenTheme.font(.caption, weight: .bold))
                                    .foregroundStyle(ZenTheme.primaryAction)
                            }
                        }
                    }

                    // Practitioner Header Card (with Edit Name!)
                    ZenCard {
                        if dynamicTypeSize >= .xxLarge {
                            VStack(alignment: .leading, spacing: 10) {
                                ZennyMascotView(mood: .idle, size: 60, isInteractive: true)
                                practitionerHeaderBody
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            HStack(alignment: .center, spacing: 14) {
                                ZennyMascotView(mood: .idle, size: 84, isInteractive: true)
                                practitionerHeaderBody
                            }
                        }
                    }

                    // Honest Computed Stats & Weekly Chart (hidden in Quiet Mode)
                    if !profile.quietModeEnabled {
                        if dynamicTypeSize >= .xxLarge {
                            VStack(spacing: 12) {
                                statCard(icon: "calendar.badge.checkmark", tint: ZenTheme.primaryAction, value: "\(stats.daysPracticedLast7) of 7", label: "Last 7 Days")
                                statCard(icon: "clock.fill", tint: ZenTheme.tranquilBlue, value: DurationFormatter.honestShort(seconds: stats.totalSeconds), label: "Time on Cushion")
                                statCard(icon: "mic.fill", tint: ZenTheme.lineageGreen, value: "\(stats.totalHindrancesNoted)", label: "Hindrances Eased")
                                statCard(icon: "calendar", tint: ZenTheme.lineageViolet, value: "\(stats.daysPracticedLast30) of 30", label: "Last 30 Days")
                            }
                        } else if isWideLayout {
                            HStack(spacing: 14) {
                                statCard(icon: "calendar.badge.checkmark", tint: ZenTheme.primaryAction, value: "\(stats.daysPracticedLast7) of 7", label: "Last 7 Days")
                                statCard(icon: "clock.fill", tint: ZenTheme.tranquilBlue, value: DurationFormatter.honestShort(seconds: stats.totalSeconds), label: "Time on Cushion")
                                statCard(icon: "mic.fill", tint: ZenTheme.lineageGreen, value: "\(stats.totalHindrancesNoted)", label: "Hindrances Eased")
                                statCard(icon: "calendar", tint: ZenTheme.lineageViolet, value: "\(stats.daysPracticedLast30) of 30", label: "Last 30 Days")
                            }
                        } else {
                            VStack(spacing: 12) {
                                HStack(spacing: 12) {
                                    statCard(icon: "calendar.badge.checkmark", tint: ZenTheme.primaryAction, value: "\(stats.daysPracticedLast7) of 7", label: "Last 7 Days")
                                    statCard(icon: "clock.fill", tint: ZenTheme.tranquilBlue, value: DurationFormatter.honestShort(seconds: stats.totalSeconds), label: "Time on Cushion")
                                }
                                HStack(spacing: 12) {
                                    statCard(icon: "mic.fill", tint: ZenTheme.lineageGreen, value: "\(stats.totalHindrancesNoted)", label: "Hindrances Eased")
                                    statCard(icon: "calendar", tint: ZenTheme.lineageViolet, value: "\(stats.daysPracticedLast30) of 30", label: "Last 30 Days")
                                }
                            }
                        }

                        if isWideLayout {
                            HStack(alignment: .top, spacing: 18) {
                                weeklyChartCard
                                    .frame(maxWidth: .infinity)
                                observedFactorsCard
                                    .frame(maxWidth: .infinity)
                            }
                        } else {
                            weeklyChartCard
                            observedFactorsCard
                        }
                    }

                    if isWideLayout {
                        HStack(alignment: .top, spacing: 18) {
                            VStack(spacing: 18) {
                                studioVoicesCard
                                dataPrivacyAboutCard
                            }
                            .frame(maxWidth: .infinity)

                            practiceSettingsCard
                                .frame(maxWidth: .infinity)
                        }
                    } else {
                        studioVoicesCard
                        practiceSettingsCard
                        dataPrivacyAboutCard
                    }
                }
                .padding(isWideLayout ? 24 : 18)
                .padding(.bottom, 24)
                .duoReadableContainer(maxWidth: contentMaxWidth)
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Profile")
            .trackCanvasWidth($canvasWidth)
            .onAppear {
                healthKitManager.refreshAuthorizationStatus()
                voiceListener.refreshAvailabilityAndPermissions()
            }
            .alert("Edit Display Name", isPresented: $showEditNameAlert) {
                TextField("Your name", text: $editedNameDraft)
                Button("Save") {
                    let trimmed = editedNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        profile.displayName = trimmed
                        _ = ZenGameEngine.saveContext(modelContext, operation: "rename-profile")
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Delete all local practice data?", isPresented: $showDeleteAllConfirm, titleVisibility: .visible) {
                Button("Delete Everything Permanently", role: .destructive) {
                    Task {
                        let err = await ZenGameEngine.deleteAllUserData(context: modelContext, healthKit: healthKitManager)
                        statusBanner = err ?? "All practice history and linked Apple Health samples have been deleted."
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently erases your sits, breathwork history, notes, and any Apple Health samples written by Jhayi. Export your data first if you want a backup.")
            }
            .sheet(isPresented: $showPrivacySheet) {
                PrivacyPolicySheet()
                    .presentationSizing(.page)
            }
            .sheet(isPresented: $showAboutSheet) {
                AboutJhayiSheet()
                    .presentationSizing(.page)
            }
            .sheet(isPresented: $showGlossarySheet) {
                PaliGlossaryView()
                    .presentationSizing(.page)
            }
        }
    }

    private var weeklyChartCard: some View {
                        ZenCard {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("Weekly Sit Minutes")
                                        .font(ZenTheme.font(.headline, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                        .accessibilityAddTraits(.isHeader)
                                    Spacer()
                                    Text("Last 7 days")
                                        .font(ZenTheme.font(.caption, weight: .semibold))
                                        .foregroundStyle(ZenTheme.inkMuted)
                                }

                                Chart(stats.last7DaysChart) { point in
                                    BarMark(
                                        x: .value("Day", point.label),
                                        y: .value("Minutes", point.minutes)
                                    )
                                    .foregroundStyle(ZenTheme.primaryAction)
                                    .cornerRadius(6)
                                }
                                .frame(height: 148)
                                .chartYAxis { AxisMarks(position: .leading) }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(weeklyChartAccessibilitySummary)
                            }
                        }
    }

    private var observedFactorsCard: some View {
                        // Observed Factors
                        ZenCard {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Jhāna Factors Observed")
                                    .font(ZenTheme.font(.headline, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                    .accessibilityAddTraits(.isHeader)

                                let observedTags: [JhanaFactorTag] = [
                                    .wholeBodyEase, .vitakkaVicara, .piti,
                                    .sukha, .ekaggata, .upekkha
                                ]
                                if dynamicTypeSize >= .xxLarge {
                                    VStack(spacing: 10) {
                                        HStack(spacing: 10) {
                                            factorTile(observedTags[0])
                                            factorTile(observedTags[1])
                                        }
                                        HStack(spacing: 10) {
                                            factorTile(observedTags[2])
                                            factorTile(observedTags[3])
                                        }
                                        HStack(spacing: 10) {
                                            factorTile(observedTags[4])
                                            factorTile(observedTags[5])
                                        }
                                    }
                                } else {
                                    VStack(spacing: 10) {
                                        HStack(spacing: 10) {
                                            factorTile(observedTags[0])
                                            factorTile(observedTags[1])
                                            factorTile(observedTags[2])
                                        }
                                        HStack(spacing: 10) {
                                            factorTile(observedTags[3])
                                            factorTile(observedTags[4])
                                            factorTile(observedTags[5])
                                        }
                                    }
                                }
                            }
                        }
    }

    private var studioVoicesCard: some View {
                    // Dual-Teacher Studio Voices (Zero Vendor Jargon — §5.7)
                    ZenCard(backgroundColor: ZenTheme.cardTinted) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 12) {
                                Image(systemName: "waveform.badge.mic")
                                    .font(ZenTheme.font(.title3, weight: .bold))
                                    .foregroundStyle(ZenTheme.primaryAction)
                                    .frame(width: 42, height: 42)
                                    .background(Circle().fill(ZenTheme.primaryAction.opacity(0.14)))
                                    .accessibilityHidden(true)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(soundscapeEngine.narrationEngine.engineDisplayName)
                                        .font(ZenTheme.font(.headline, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                    Text(soundscapeEngine.narrationEngine.statusDescription(for: profile.selectedVoiceGuide))
                                        .font(ZenTheme.font(.caption, weight: .semibold))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                }
                                Spacer(minLength: 0)
                            }

                            HStack(spacing: 10) {
                                ForEach(MeditationVoiceGuide.allCases) { guide in
                                    let chosen = profile.selectedVoiceGuide == guide
                                    Button {
                                        profile.selectedVoiceGuide = guide
                                        soundscapeEngine.activeVoiceGuide = guide
                                        _ = ZenGameEngine.saveContext(modelContext, operation: "select-voice")
                                    } label: {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 5) {
                                                Image(systemName: guide.icon)
                                                    .font(ZenTheme.font(.caption, weight: .bold))
                                                    .foregroundStyle(chosen ? .white : ZenTheme.primaryAction)
                                                    .accessibilityHidden(true)
                                                Text(guide.shortName)
                                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                                    .foregroundStyle(chosen ? .white : ZenTheme.inkPrimary)
                                                Spacer()
                                            }
                                            Text(guide.subtitle)
                                                .font(ZenTheme.font(.caption2, weight: .semibold))
                                                .foregroundStyle(chosen ? .white.opacity(0.92) : ZenTheme.inkSecondary)
                                        }
                                        .padding(11)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(
                                            RoundedRectangle(cornerRadius: 13)
                                                .fill(chosen ? ZenTheme.primaryAction : ZenTheme.cardBg)
                                                .overlay(RoundedRectangle(cornerRadius: 13).stroke(chosen ? ZenTheme.primaryBevel : ZenTheme.cardBorder, lineWidth: 1.25))
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(chosen ? .isSelected : [])
                                }
                            }

                            if isWideLayout {
                                LazyVGrid(
                                    columns: [
                                        GridItem(.flexible(), spacing: 8),
                                        GridItem(.flexible(), spacing: 8)
                                    ],
                                    spacing: 8
                                ) {
                                    sampleVoiceButton(title: "Active Lineage", cueID: profile.selectedLineage.introVoiceCueID, fullWidth: true)
                                    sampleVoiceButton(title: "TWIM 6Rs", cueID: "twim_6rs_antidote", fullWidth: true)
                                    sampleVoiceButton(title: "Nimitta Cue", cueID: "state_nimitta_stabilize", fullWidth: true)
                                    sampleVoiceButton(title: "Clarity Check", cueID: "state_dullness_clarity", fullWidth: true)
                                }
                            } else {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        sampleVoiceButton(title: "Active Lineage", cueID: profile.selectedLineage.introVoiceCueID)
                                        sampleVoiceButton(title: "TWIM 6Rs", cueID: "twim_6rs_antidote")
                                        sampleVoiceButton(title: "Nimitta Cue", cueID: "state_nimitta_stabilize")
                                        sampleVoiceButton(title: "Clarity Check", cueID: "state_dullness_clarity")
                                    }
                                }
                            }
                        }
                    }
    }

    private var practiceSettingsCard: some View {
                    // Practice, Audio & Privacy Settings
                    ZenCard {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("PRACTICE, SENSORY & APPLE HEALTH")
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.inkSecondary)
                                .accessibilityAddTraits(.isHeader)

                            Toggle(isOn: $profile.quietModeEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Label("Quiet Mode", systemImage: "eye.slash.fill")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                    Text("Hide counts, metrics, and progress bars for a purely contemplative view.")
                                        .font(ZenTheme.font(.caption, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .tint(ZenTheme.primaryAction)

                            Divider()

                            Toggle(isOn: $profile.nightBlackoutEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Label("True-Black Night Screen", systemImage: "moon.fill")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                    Text("Fade active sit screen to pure black after 10 seconds to save OLED battery.")
                                        .font(ZenTheme.font(.caption, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .tint(ZenTheme.primaryAction)

                            Divider()

                            Toggle(isOn: $profile.voiceListeningEnabledByDefault) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Label("On-Device Voice Mic by Default", systemImage: "mic.fill")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                    Text(voiceListener.permissionStatusText)
                                        .font(ZenTheme.font(.caption, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .tint(ZenTheme.primaryAction)
                            .disabled(!voiceListener.isOnDeviceAvailable && !voiceListener.isSimulatorEnvironment)

                            Divider()

                            Toggle(isOn: $profile.mixWithOtherAudio) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Label("Mix With Other Audio Apps", systemImage: "music.note")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                    Text("Off by default so AirPods presses and Lock Screen controls work during sits.")
                                        .font(ZenTheme.font(.caption, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .tint(ZenTheme.primaryAction)

                            Divider()

                            Toggle(isOn: Binding(
                                get: { profile.healthKitSyncEnabled && healthKitManager.isAuthorized },
                                set: { newValue in
                                    if newValue {
                                        Task {
                                            let granted = await healthKitManager.requestAuthorization()
                                            profile.healthKitSyncEnabled = granted
                                            _ = ZenGameEngine.saveContext(modelContext, operation: "toggle-healthkit")
                                        }
                                    } else {
                                        profile.healthKitSyncEnabled = false
                                        _ = ZenGameEngine.saveContext(modelContext, operation: "toggle-healthkit")
                                    }
                                }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Label("Apple Health Mindful Minutes", systemImage: "heart.fill")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                    Text(healthKitManager.lastStatusMessage)
                                        .font(ZenTheme.font(.caption, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .tint(ZenTheme.primaryAction)

                            Divider()

                            Toggle(isOn: $profile.hapticsEnabled) {
                                Label("Tactile Breath Haptics", systemImage: "iphone.radiowaves.left.and.right")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                            }
                            .tint(ZenTheme.primaryAction)

                            Toggle(isOn: $profile.voiceGuidanceEnabled) {
                                Label("Spoken Meditation Guidance", systemImage: "waveform.circle.fill")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                            }
                            .tint(ZenTheme.primaryAction)

                            Divider()

                            Button {
                                Task {
                                    let ok = await bellScheduler.requestAuthorization()
                                    statusBanner = ok
                                        ? "End bell notifications and system alarms are ready."
                                        : "Enable notifications in iOS Settings > Jhayi for guaranteed end bells."
                                }
                            } label: {
                                Label("Check System End Bell Permission", systemImage: "bell.badge.fill")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                    .foregroundStyle(ZenTheme.primaryAction)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
    }

    private var dataPrivacyAboutCard: some View {
                    // Data Control, Privacy Policy, Glossary & About (§1.8 & §12)
                    ZenCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("DATA, PRIVACY & ABOUT")
                                .font(ZenTheme.font(.caption2, weight: .bold))
                                .foregroundStyle(ZenTheme.inkSecondary)
                                .accessibilityAddTraits(.isHeader)

                            HStack(spacing: 10) {
                                ShareLink(
                                    item: PracticeJSONFile(doc: PracticeExportDocument(sessions: sessions)),
                                    subject: Text("Jhayi Journal Export (JSON)"),
                                    preview: SharePreview("Jhayi_Practice_Export.json", image: Image(systemName: "doc.text"))
                                ) {
                                    Label("Export JSON", systemImage: "doc.text")
                                        .font(ZenTheme.font(.footnote, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(ZenTheme.subtleSurface))
                                }
                                .buttonStyle(.plain)

                                ShareLink(
                                    item: PracticeCSVFile(doc: PracticeExportDocument(sessions: sessions)),
                                    subject: Text("Jhayi Journal Export (CSV)"),
                                    preview: SharePreview("Jhayi_Practice_Export.csv", image: Image(systemName: "tablecells"))
                                ) {
                                    Label("Export CSV", systemImage: "tablecells")
                                        .font(ZenTheme.font(.footnote, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(ZenTheme.subtleSurface))
                                }
                                .buttonStyle(.plain)
                            }

                            Divider()

                            profileNavButton(icon: "hand.raised.fill", title: "Privacy Policy & Data Promises") {
                                showPrivacySheet = true
                            }
                            profileNavButton(icon: "character.book.closed.fill", title: "Pāli Glossary") {
                                showGlossarySheet = true
                            }
                            profileNavButton(icon: "info.circle.fill", title: "About, Sources & Safety Disclaimers") {
                                showAboutSheet = true
                            }
                            profileNavButton(icon: "sparkles", title: "Revisit Onboarding & Safety Check") {
                                onOpenOnboarding()
                            }

                            Divider()

                            Button(role: .destructive) {
                                showDeleteAllConfirm = true
                            } label: {
                                Label("Delete All Practice Data", systemImage: "trash.fill")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                    .foregroundStyle(ZenTheme.alertAccent)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
    }

    private func profileNavButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: icon)
                    .font(ZenTheme.font(.subheadline, weight: .semibold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(ZenTheme.font(.caption, weight: .bold))
                    .foregroundStyle(ZenTheme.inkMuted)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sampleVoiceButton(title: String, cueID: String, fullWidth: Bool = false) -> some View {
        Button {
            soundscapeEngine.previewGuidedCue(
                ContentManifest.shared.cue(for: cueID, fallbackText: title),
                guide: profile.selectedVoiceGuide,
                volume: profile.chimeAndVoiceVolume
            )
        } label: {
            Label(title, systemImage: "play.fill")
                .font(ZenTheme.font(.caption, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 44)
                .background(Capsule().fill(ZenTheme.primaryAction).padding(.vertical, 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var editNameButton: some View {
        Button {
            editedNameDraft = profile.displayName
            showEditNameAlert = true
        } label: {
            Image(systemName: "pencil.circle.fill")
                .font(ZenTheme.font(.body))
                .foregroundStyle(ZenTheme.inkSecondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit display name")
    }

    private var practitionerHeaderBody: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 6) {
                Text(profile.displayName)
                    .font(ZenTheme.font(.title3, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                editNameButton
            }
            practitionerHeaderSublines
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var practitionerHeaderSublines: some View {
        Text("\(profile.selectedLineage.displayName) · Stage \(profile.activeStageNumber)")
            .font(ZenTheme.font(.caption, weight: .bold))
            .foregroundStyle(ZenTheme.named(profile.selectedLineage.accentColorName))
            .fixedSize(horizontal: false, vertical: true)

        if !profile.quietModeEnabled {
            Text("\(stats.totalSits) sits · \(DurationFormatter.honestShort(seconds: stats.totalSeconds)) on cushion")
                .font(ZenTheme.font(.caption, weight: .semibold))
                .foregroundStyle(ZenTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var weeklyChartAccessibilitySummary: String {
        let daySummaries = stats.last7DaysChart.map { "\($0.label): \($0.minutes) minutes" }.joined(separator: ", ")
        return "Weekly sit minutes for the last 7 days: \(daySummaries)"
    }

    private func factorTile(_ tag: JhanaFactorTag) -> some View {
        VStack(spacing: 4) {
            Image(systemName: tag.symbolName)
                .font(ZenTheme.font(.body, weight: .bold))
                .foregroundStyle(ZenTheme.tranquilBlue)
                .accessibilityHidden(true)
            Text("\(factorCount(tag))")
                .font(ZenTheme.font(.headline, weight: .bold))
                .foregroundStyle(ZenTheme.inkPrimary)
            Text(tag.displayName)
                .font(ZenTheme.font(.caption, weight: .semibold))
                .foregroundStyle(ZenTheme.inkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 13).fill(ZenTheme.subtleSurface))
        .accessibilityElement(children: .combine)
    }

    private func statCard(icon: String, tint: Color, value: String, label: String) -> some View {
        ZenCard(padding: 14) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(ZenTheme.font(.title3, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(tint.opacity(0.14)))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(value)
                        .font(ZenTheme.font(.subheadline, weight: .bold))
                        .foregroundStyle(ZenTheme.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(label)
                        .font(ZenTheme.font(.caption, weight: .semibold))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Privacy Policy Sheet (§12 #1)

private struct PrivacyPolicySheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Privacy by Design")
                        .font(ZenTheme.font(.title2, weight: .bold))
                        .foregroundStyle(ZenTheme.inkPrimary)
                        .accessibilityAddTraits(.isHeader)

                    policyBlock(
                        title: "1. Data Stays on Your Device",
                        body: "Jhayi stores your sits, notes, breathwork logs, and safety preferences exclusively in a local database on your device. We run no user accounts, no cloud servers, no ads, and no third-party analytics SDKs."
                    )
                    policyBlock(
                        title: "2. Microphone & On-Device Speech Recognition",
                        body: "When you opt in to hands-free voice whispers, Jhayi requires Apple’s on-device speech recognition and refuses to send audio to external servers. Spoken words are matched in memory to play a gentle guidance clip and are never saved to disk or transmitted."
                    )
                    policyBlock(
                        title: "3. Apple Health (Write-Only)",
                        body: "If you enable Apple Health sync, Jhayi writes only your exact active meditation intervals as Mindful Minutes (and optional post-sit State of Mind check-ins). Jhayi never requests read access to your Apple Health records and never syncs health data to iCloud."
                    )
                    policyBlock(
                        title: "4. Retention, Export & Deletion",
                        body: "Your data remains on your device for as long as you choose. You can export your complete journal as JSON or CSV, delete individual sits (along with linked Apple Health samples), or permanently erase all data at any time from Profile."
                    )
                }
                .padding(20)
                .duoReadableContainer()
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Privacy Policy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(ZenTheme.font(.body, weight: .bold))
                }
            }
        }
    }

    private func policyBlock(title: String, body: String) -> some View {
        ZenCard(padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(ZenTheme.font(.subheadline, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                Text(body)
                    .font(ZenTheme.font(.footnote, weight: .medium))
                    .foregroundStyle(ZenTheme.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - About, Attributions & Safety Disclaimers Sheet (§12 #21 & §5.8 & §9 #6)

private struct AboutJhayiSheet: View {
    @Environment(\.dismiss) private var dismiss

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Jhayi")
                            .font(ZenTheme.font(.title2, weight: .bold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                        Text("Jhāyī · Pāli for one who practices jhāna and abides in stillness")
                            .font(ZenTheme.font(.footnote, weight: .semibold))
                            .foregroundStyle(ZenTheme.lineageGreen)
                        Text(appVersion)
                            .font(ZenTheme.font(.caption, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                    }

                    ZenCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Lineage & Teacher Non-Affiliation")
                                .font(ZenTheme.font(.subheadline, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                            Text("Lineage tracks are inspired by the publicly available teachings of Leigh Brasington, Ven. Ayya Khema, Ajahn Brahm, Ṭhānissaro Bhikkhu, and Bhante Vimalaramsi. Jhayi is an independent practice tool and is not affiliated with or endorsed by these teachers or their organizations.")
                                .font(ZenTheme.font(.footnote, weight: .medium))
                                .foregroundStyle(ZenTheme.inkSecondary)
                        }
                    }

                    ZenCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Sutta Translations & Scientific Citations")
                                .font(ZenTheme.font(.subheadline, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                            Text("• Sāmaññaphala Sutta (DN 2) quotations: translated by Bhikkhu Sujato, published on SuttaCentral under CC0 (public domain).\n• Cyclic Sighing: Balban et al., Cell Reports Medicine (2023).\n• Nasal Nitric Oxide in Humming (Bhramari): Weitzberg & Lundberg, Am J Respir Crit Care Med (2002).\n• Five Masteries (Pañca Vasī): Visuddhimagga XXIII.27 & Ven. H. Gunaratana.")
                                .font(ZenTheme.font(.footnote, weight: .medium))
                                .foregroundStyle(ZenTheme.inkSecondary)
                        }
                    }

                    ZenCard(padding: 14, backgroundColor: ZenTheme.cardWarm) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Health & Safety Disclaimer")
                                .font(ZenTheme.font(.subheadline, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                            Text("Jhayi is designed for contemplative practice and personal reflection. It is not therapy, medical advice, diagnosis, or treatment. Meditation can occasionally surface difficult or intense experiences — if you feel distressed, please stop practicing and consult a qualified healthcare professional or reach out to support resources such as 988 (US/Canada), findahelpline.com, or Cheetah House.")
                                .font(ZenTheme.font(.footnote, weight: .medium))
                                .foregroundStyle(ZenTheme.inkSecondary)
                        }
                    }
                }
                .padding(20)
                .duoReadableContainer()
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(ZenTheme.font(.body, weight: .bold))
                }
            }
        }
    }
}
