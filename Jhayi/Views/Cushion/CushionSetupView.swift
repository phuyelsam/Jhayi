import Observation
import SwiftData
import SwiftUI

/// Shared observable Sit Setup state so Tab 2 ("Cushion") and Path stage launch sheets
/// stay consistent and never lose user edits on tab switches or sheet dismissals (fixes B20 & B21).
@MainActor
@Observable
final class SitSetupModel {
    var selectedStage: JhanaStage = .foundation
    var durationMinutes: Double = 20
    var preSitPrepID: String = "none"
    var voiceListening: Bool = false
    var emergencePracticeMode: Bool = false
    private var hasInitializedFromProfile = false
    private var lastSyncedProfileStage: JhanaStage?

    func initializeIfNeeded(from profile: UserProfile) {
        if !hasInitializedFromProfile {
            hasInitializedFromProfile = true
            selectedStage = profile.activeStage
            lastSyncedProfileStage = profile.activeStage
            durationMinutes = Double(profile.activeStage.defaultSitMinutes)
            voiceListening = profile.voiceListeningEnabledByDefault
            preSitPrepID = "none"
            emergencePracticeMode = false
        } else if lastSyncedProfileStage != profile.activeStage {
            // Sync when user updates their active stage from Path (fixes F6)
            selectedStage = profile.activeStage
            lastSyncedProfileStage = profile.activeStage
            durationMinutes = Double(profile.activeStage.defaultSitMinutes)
        }
    }

    func buildConfig(
        stage overrideStage: JhanaStage? = nil,
        profile: UserProfile
    ) -> JhanaSitConfig {
        let stage = overrideStage ?? selectedStage
        let prep = preSitPrepID == "none" ? nil : PranayamaCatalog.practice(withID: preSitPrepID)
        return JhanaSitConfig(
            stage: stage,
            lineage: profile.selectedLineage,
            durationMinutes: Int(durationMinutes),
            guidanceDensity: profile.preferredGuidance,
            closingCueEnabled: profile.closingCueEnabled,
            intervalBell: profile.intervalBell,
            soundscape: profile.preferredSoundscape,
            voiceListeningEnabled: voiceListening,
            preSitPranayama: prep,
            emergencePracticeMode: stage.usesCanonicalVasi && emergencePracticeMode
        )
    }
}

/// Tab 2: Cushion — Instant Eyes-Closed Jhāna Sit Launcher using unified `SitSetupFormView`.
struct CushionSetupView: View {
    @Bindable var profile: UserProfile
    @Bindable var setupModel: SitSetupModel
    let voiceListener: VoiceHindranceListener
    let onBeginSit: (JhanaSitConfig) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var canvasWidth: CGFloat = 0

    private var isWideLayout: Bool {
        AdaptiveLayoutMetrics.isWideGrid(width: canvasWidth, dynamicTypeSize: dynamicTypeSize)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                SitSetupFormView(
                    profile: profile,
                    setupModel: setupModel,
                    lockedStage: nil,
                    voiceListener: voiceListener,
                    useTwoColumnLayout: isWideLayout,
                    onBeginSit: onBeginSit
                )
                .padding(isWideLayout ? 24 : 18)
                .padding(.bottom, 24)
                .duoReadableContainer(maxWidth: AdaptiveLayoutMetrics.containerMaxWidth(isWide: isWideLayout))
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Cushion")
            .trackCanvasWidth($canvasWidth)
            .onAppear {
                setupModel.initializeIfNeeded(from: profile)
                voiceListener.refreshAvailabilityAndPermissions()
                if !voiceListener.isOnDeviceAvailable && !voiceListener.isSimulatorEnvironment {
                    setupModel.voiceListening = false
                }
            }
        }
    }
}

/// Reusable Sit Setup form used by BOTH Tab 2 ("Cushion") and Path stage launch sheets (fixes B21).
struct SitSetupFormView: View {
    @Bindable var profile: UserProfile
    @Bindable var setupModel: SitSetupModel
    let lockedStage: JhanaStage?
    let voiceListener: VoiceHindranceListener
    var useTwoColumnLayout: Bool = false
    let onBeginSit: (JhanaSitConfig) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showVoicePermissionPrompt = false

    private var effectiveStage: JhanaStage {
        lockedStage ?? setupModel.selectedStage
    }

    private var stageCurriculum: JhanaStageCurriculum {
        CurriculumCatalog.curriculum(for: effectiveStage)
    }

    /// Changes whenever the sit does, so Zenny glances down at what was picked.
    private var choicesHash: Int {
        var hasher = Hasher()
        hasher.combine(effectiveStage)
        hasher.combine(setupModel.durationMinutes)
        hasher.combine(profile.selectedLineage)
        return hasher.finalize()
    }

    var body: some View {
        VStack(spacing: 16) {
            // Serene Cushion Header
            ZenCard(backgroundColor: ZenTheme.cardTinted) {
                if dynamicTypeSize >= .xxLarge {
                    VStack(alignment: .leading, spacing: 10) {
                        ZennyMascotView(
                            mood: .idle,
                            size: 76,
                            isInteractive: true,
                            greetsOnAppear: true,
                            glanceTrigger: choicesHash
                        )
                        cushionHeaderCopy
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 14) {
                        ZennyMascotView(
                            mood: .idle,
                            size: 92,
                            isInteractive: true,
                            greetsOnAppear: true,
                            glanceTrigger: choicesHash
                        )
                        cushionHeaderCopy
                        Spacer(minLength: 0)
                    }
                }
            }

            if useTwoColumnLayout {
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 16) {
                        stageAndLineageSection
                        sitDurationCard
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 16) {
                        sitPreferencesCard
                        beginSitButton
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                stageAndLineageSection
                sitDurationCard
                sitPreferencesCard
                beginSitButton
            }
        }
        .alert("Private On-Device Voice Access", isPresented: $showVoicePermissionPrompt) {
            Button("Allow Mic & Speech") {
                Task {
                    let granted = await voiceListener.requestPermissionsUpfront()
                    setupModel.voiceListening = granted
                }
            }
            Button("Not Now", role: .cancel) {
                setupModel.voiceListening = false
            }
        } message: {
            Text("Jhayi processes whispered hindrances strictly on this device so you can keep your eyes closed. Audio and transcripts are never stored or sent off-device.")
        }
    }

    @ViewBuilder
    private var stageAndLineageSection: some View {
            // Protocol preview when opened from a specific stage on Path
            if let lockedStage {
                let proto = stageCurriculum.protocolFor(lineage: profile.selectedLineage)
                ZenCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(profile.selectedLineage.shortBadge.uppercased()) PROTOCOL")
                            .font(ZenTheme.font(.caption2, weight: .bold))
                            .foregroundStyle(ZenTheme.named(stageCurriculum.accentColorName))
                        Text(proto.protocolTitle)
                            .font(ZenTheme.font(.headline, weight: .bold))
                            .foregroundStyle(ZenTheme.inkPrimary)

                        ForEach(Array(proto.stepInstructions.enumerated()), id: \.offset) { idx, line in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(idx + 1).")
                                    .font(ZenTheme.font(.footnote, weight: .bold))
                                    .foregroundStyle(ZenTheme.primaryAction)
                                Text(line)
                                    .font(ZenTheme.font(.footnote, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkSecondary)
                            }
                        }

                        if lockedStage != profile.activeStage {
                            Divider()
                            Button {
                                profile.activeStage = lockedStage
                                _ = ZenGameEngine.saveContext(modelContext, operation: "set-active-stage")
                            } label: {
                                Label("Set Stage \(lockedStage.rawValue) as my active focus", systemImage: "flag.fill")
                                    .font(ZenTheme.font(.footnote, weight: .bold))
                                    .foregroundStyle(ZenTheme.primaryAction)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else {
                // Lineage & Stage selector (when opened from Tab 2)
                ZenCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("LINEAGE & STAGE")
                            .font(ZenTheme.font(.caption2, weight: .bold))
                            .foregroundStyle(ZenTheme.inkSecondary)

                        if dynamicTypeSize >= .xxLarge {
                            VStack(spacing: 8) {
                                ForEach(JhanaLineage.allCases) { lineage in
                                    lineagePillButton(lineage)
                                }
                            }
                        } else {
                            let all = JhanaLineage.allCases
                            VStack(spacing: 8) {
                                HStack(spacing: 8) {
                                    if all.indices.contains(0) { lineagePillButton(all[0]) }
                                    if all.indices.contains(1) { lineagePillButton(all[1]) }
                                }
                                HStack(spacing: 8) {
                                    if all.indices.contains(2) { lineagePillButton(all[2]) }
                                    if all.indices.contains(3) { lineagePillButton(all[3]) }
                                }
                            }
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 6) {
                            Label("Stage Focus", systemImage: "map.fill")
                                .font(ZenTheme.font(.subheadline, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)

                            Menu {
                                ForEach(JhanaStage.allCases) { st in
                                    Button {
                                        setupModel.selectedStage = st
                                        setupModel.durationMinutes = Double(st.defaultSitMinutes)
                                    } label: {
                                        if setupModel.selectedStage == st {
                                            Label("Stage \(st.rawValue): \(st.shortTitle)", systemImage: "checkmark")
                                        } else {
                                            Text("Stage \(st.rawValue): \(st.shortTitle)")
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text("Stage \(setupModel.selectedStage.rawValue): \(setupModel.selectedStage.shortTitle)")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                        .foregroundStyle(ZenTheme.lineageGreen)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 6)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(ZenTheme.font(.caption, weight: .bold))
                                        .foregroundStyle(ZenTheme.lineageGreen)
                                        .accessibilityHidden(true)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(ZenTheme.subtleSurface)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(ZenTheme.cardBorder, lineWidth: 1)
                                        )
                                )
                                .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Stage Focus: Stage \(setupModel.selectedStage.rawValue), \(setupModel.selectedStage.shortTitle)")
                            .accessibilityHint("Double tap to choose a meditation stage.")
                        }
                    }
                }
            }
    }

    private var sitDurationCard: some View {
            // Sit Duration (5–90 min)
            ZenCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Sit Length", systemImage: "clock.fill")
                            .font(ZenTheme.font(.subheadline, weight: .bold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                        Spacer()
                        Text("\(Int(setupModel.durationMinutes)) minutes")
                            .font(ZenTheme.font(.headline, weight: .bold))
                            .foregroundStyle(ZenTheme.primaryAction)
                    }

                    Slider(value: $setupModel.durationMinutes, in: 5...90, step: 5)
                        .tint(ZenTheme.primaryAction)
                        .accessibilityLabel("Sit duration in minutes")
                        .accessibilityValue("\(Int(setupModel.durationMinutes)) minutes")

                    HStack(spacing: 8) {
                        ForEach([15, 20, 30, 45, 60], id: \.self) { m in
                            let selected = Int(setupModel.durationMinutes) == m
                            Button("\(m)m") { setupModel.durationMinutes = Double(m) }
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(selected ? .white : ZenTheme.inkPrimary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    Capsule()
                                        .fill(selected ? ZenTheme.primaryAction : ZenTheme.subtleSurface)
                                        .padding(.vertical, 4)
                                )
                                .contentShape(Rectangle())
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(m) minutes")
                                .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }

                    if effectiveStage.usesCanonicalVasi {
                        Divider()
                        Toggle(isOn: $setupModel.emergencePracticeMode) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label("Vuṭṭhāna Emergence Practice", systemImage: "timer")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                Text("No target bell (safety bell +10 min) — emerge when you resolved to and measure accuracy.")
                                    .font(ZenTheme.font(.caption, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkSecondary)
                            }
                        }
                        .tint(ZenTheme.primaryAction)
                    }
                }
            }
    }

    private var sitPreferencesCard: some View {
            // Guidance, Bells, Pre-Sit Breathwork & Private Voice Mic
            ZenCard {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: Binding(
                        get: { setupModel.voiceListening },
                        set: { newValue in
                            if newValue {
                                handleEnablingVoiceMic()
                            } else {
                                setupModel.voiceListening = false
                            }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Hands-Free Voice Whispers", systemImage: "mic.fill")
                                .font(ZenTheme.font(.subheadline, weight: .bold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                            Text(voiceMicSubtitle)
                                .font(ZenTheme.font(.caption, weight: .medium))
                                .foregroundStyle(ZenTheme.inkSecondary)
                        }
                    }
                    .tint(ZenTheme.primaryAction)
                    .disabled(!voiceListener.isOnDeviceAvailable && !voiceListener.isSimulatorEnvironment)

                    Divider()

                    menuSettingRow(
                        title: "Pre-Sit Breathwork",
                        systemImage: "wind",
                        selectedLabel: selectedPreSitLabel
                    ) {
                        Button {
                            setupModel.preSitPrepID = "none"
                        } label: {
                            if setupModel.preSitPrepID == "none" {
                                Label("None", systemImage: "checkmark")
                            } else {
                                Text("None")
                            }
                        }
                        ForEach(PranayamaCatalog.preSitRecommendedPractices) { p in
                            let holdTag = (profile.avoidBreathHoldsAndHighEnergy && p.hasBreathHold) ? " · breath hold" : ""
                            let optionLabel = "\(p.title) (\(p.formattedDuration()))\(holdTag)"
                            Button {
                                setupModel.preSitPrepID = p.id
                            } label: {
                                if setupModel.preSitPrepID == p.id {
                                    Label(optionLabel, systemImage: "checkmark")
                                } else {
                                    Text(optionLabel)
                                }
                            }
                        }
                    }

                    Divider()

                    menuSettingRow(
                        title: "Teacher Voice",
                        systemImage: "person.wave.2.fill",
                        selectedLabel: profile.selectedVoiceGuide.shortName
                    ) {
                        ForEach(MeditationVoiceGuide.allCases) { guide in
                            Button {
                                profile.selectedVoiceGuide = guide
                                _ = ZenGameEngine.saveContext(modelContext, operation: "select-voice-guide")
                            } label: {
                                if profile.selectedVoiceGuide == guide {
                                    Label(guide.displayName, systemImage: "checkmark")
                                } else {
                                    Text(guide.displayName)
                                }
                            }
                        }
                    }

                    Divider()

                    menuSettingRow(
                        title: "Guidance",
                        systemImage: "waveform",
                        selectedLabel: profile.preferredGuidance.compactLabel
                    ) {
                        ForEach(GuidanceDensity.allCases) { mode in
                            Button {
                                profile.preferredGuidance = mode
                                _ = ZenGameEngine.saveContext(modelContext, operation: "select-guidance")
                            } label: {
                                if profile.preferredGuidance == mode {
                                    Label(mode.displayName, systemImage: "checkmark")
                                } else {
                                    Text(mode.displayName)
                                }
                            }
                        }
                    }

                    if profile.preferredGuidance == .openingOnly {
                        Toggle(isOn: Binding(
                            get: { profile.closingCueEnabled },
                            set: { newValue in
                                profile.closingCueEnabled = newValue
                                _ = ZenGameEngine.saveContext(modelContext, operation: "toggle-closing-cue")
                            }
                        )) {
                            Text("Spoken closing pointer before end bell")
                                .font(ZenTheme.font(.footnote, weight: .semibold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                        }
                        .tint(ZenTheme.primaryAction)
                    }

                    Divider()

                    menuSettingRow(
                        title: "Interval Bells",
                        systemImage: "bell.fill",
                        selectedLabel: profile.intervalBell.compactLabel
                    ) {
                        ForEach(IntervalBellSchedule.allCases) { bell in
                            Button {
                                profile.intervalBell = bell
                                _ = ZenGameEngine.saveContext(modelContext, operation: "select-interval-bell")
                            } label: {
                                if profile.intervalBell == bell {
                                    Label(bell.displayName, systemImage: "checkmark")
                                } else {
                                    Text(bell.displayName)
                                }
                            }
                        }
                    }

                    Divider()

                    menuSettingRow(
                        title: "Soundscape",
                        systemImage: "speaker.wave.2.fill",
                        selectedLabel: profile.preferredSoundscape.displayName
                    ) {
                        ForEach(AmbientSoundscape.allCases) { scape in
                            Button {
                                profile.preferredSoundscape = scape
                                _ = ZenGameEngine.saveContext(modelContext, operation: "select-soundscape")
                            } label: {
                                if profile.preferredSoundscape == scape {
                                    Label(scape.displayName, systemImage: "checkmark")
                                } else {
                                    Text(scape.displayName)
                                }
                            }
                        }
                    }
                }
            }
    }

    private var beginSitButton: some View {
            ZenPrimaryButton(
                title: setupModel.preSitPrepID == "none"
                    ? "Begin \(Int(setupModel.durationMinutes))-Min Eyes-Closed Sit"
                    : "Start Prep → \(Int(setupModel.durationMinutes))-Min Sit",
                systemImage: "moon.stars.fill"
            ) {
                _ = ZenGameEngine.saveContext(modelContext, operation: "save-sit-preferences")
                onBeginSit(setupModel.buildConfig(stage: lockedStage, profile: profile))
            }
            .padding(.top, 4)
    }

    private func lineagePillButton(_ lineage: JhanaLineage) -> some View {
        let active = profile.selectedLineage == lineage
        return Button {
            profile.selectedLineage = lineage
            _ = ZenGameEngine.saveContext(modelContext, operation: "select-lineage")
        } label: {
            Text(lineage.shortBadge)
                .font(ZenTheme.font(.footnote, weight: .bold))
                .foregroundStyle(active ? .white : ZenTheme.inkPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(active ? ZenTheme.primaryAction : ZenTheme.subtleSurface)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var cushionHeaderCopy: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("EYES-CLOSED CUSHION")
                .font(ZenTheme.font(.caption, weight: .bold))
                .foregroundStyle(ZenTheme.lineageGreen)
            Text("\(Int(setupModel.durationMinutes)) min · \(effectiveStage.shortTitle)")
                .font(ZenTheme.font(.title3, weight: .bold))
                .foregroundStyle(ZenTheme.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Set your phone beside your cushion and close your eyes. Your end bell is scheduled with iOS.")
                .font(ZenTheme.font(.footnote, weight: .medium))
                .foregroundStyle(ZenTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var selectedPreSitLabel: String {
        if setupModel.preSitPrepID == "none" { return "None" }
        return PranayamaCatalog.practice(withID: setupModel.preSitPrepID)?.title ?? "None"
    }

    @ViewBuilder
    private func menuSettingRow<MenuContent: View>(
        title: String,
        systemImage: String,
        selectedLabel: String,
        @ViewBuilder menuContent: () -> MenuContent
    ) -> some View {
        let menuTrigger = Menu {
            menuContent()
        } label: {
            HStack(spacing: 6) {
                Text(selectedLabel)
                    .font(ZenTheme.font(.footnote, weight: .bold))
                    .foregroundStyle(ZenTheme.lineageGreen)
                    .multilineTextAlignment(dynamicTypeSize >= .xxLarge ? .leading : .trailing)
                    .fixedSize(horizontal: false, vertical: true)
                if dynamicTypeSize >= .xxLarge {
                    Spacer(minLength: 6)
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(ZenTheme.font(.caption, weight: .bold))
                    .foregroundStyle(ZenTheme.lineageGreen)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: dynamicTypeSize >= .xxLarge ? .infinity : nil, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ZenTheme.subtleSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(ZenTheme.cardBorder, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(title): \(selectedLabel)")
        .accessibilityHint("Double tap to choose \(title.lowercased()).")

        if dynamicTypeSize >= .xxLarge {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: systemImage)
                    .font(ZenTheme.font(.subheadline, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                menuTrigger
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .center, spacing: 10) {
                Label(title, systemImage: systemImage)
                    .font(ZenTheme.font(.subheadline, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                menuTrigger
            }
        }
    }

    private var voiceMicSubtitle: String {
        if voiceListener.isSimulatorEnvironment {
            return "Simulator mode · use Voice Guide inside the sit"
        }
        if !voiceListener.isOnDeviceAvailable {
            return "Unavailable on-device for this language (disabled for privacy)"
        }
        return "Private: processed on this iPhone · whisper a hindrance to hear a gentle spoken antidote"
    }

    private func handleEnablingVoiceMic() {
        voiceListener.refreshAvailabilityAndPermissions()
        if voiceListener.isSimulatorEnvironment || voiceListener.permissionState == .authorized {
            setupModel.voiceListening = true
            return
        }
        guard voiceListener.isOnDeviceAvailable else {
            setupModel.voiceListening = false
            return
        }
        showVoicePermissionPrompt = true
    }
}
