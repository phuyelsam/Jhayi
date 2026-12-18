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

    func initializeIfNeeded(from profile: UserProfile) {
        guard !hasInitializedFromProfile else { return }
        hasInitializedFromProfile = true
        selectedStage = profile.activeStage
        durationMinutes = Double(profile.activeStage.defaultSitMinutes)
        voiceListening = profile.voiceListeningEnabledByDefault
        preSitPrepID = "none"
        emergencePracticeMode = false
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

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                SitSetupFormView(
                    profile: profile,
                    setupModel: setupModel,
                    lockedStage: nil,
                    voiceListener: voiceListener,
                    onBeginSit: onBeginSit
                )
                .padding(18)
                .padding(.bottom, 24)
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Cushion")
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

    var body: some View {
        VStack(spacing: 16) {
            // Serene Cushion Header
            ZenCard(backgroundColor: ZenTheme.cardTinted) {
                if dynamicTypeSize >= .xxLarge {
                    VStack(alignment: .leading, spacing: 10) {
                        ZennyMascotView(
                            mood: .meditating,
                            size: 64,
                            showCloud: false,
                            stage: effectiveStage.visualStage
                        )
                        cushionHeaderCopy
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 14) {
                        ZennyMascotView(
                            mood: .meditating,
                            size: 74,
                            showCloud: false,
                            stage: effectiveStage.visualStage
                        )
                        cushionHeaderCopy
                        Spacer(minLength: 0)
                    }
                }
            }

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

                        adaptivePickerRow(title: "Stage Focus", systemImage: "map.fill") {
                            Picker("Stage", selection: $setupModel.selectedStage) {
                                ForEach(JhanaStage.allCases) { st in
                                    Text("Stage \(st.rawValue): \(st.shortTitle)").tag(st)
                                }
                            }
                            .pickerStyle(.menu)
                            .onChange(of: setupModel.selectedStage) { _, newStage in
                                setupModel.durationMinutes = Double(newStage.defaultSitMinutes)
                            }
                        }
                    }
                }
            }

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

                    adaptivePickerRow(title: "Pre-Sit Breathwork", systemImage: "wind") {
                        Picker("Pre-Sit Warm-Up", selection: $setupModel.preSitPrepID) {
                            Text("None").tag("none")
                            ForEach(PranayamaCatalog.preSitRecommendedPractices) { p in
                                Text("\(p.title) (\(p.formattedDuration()))").tag(p.id)
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    Divider()

                    adaptivePickerRow(title: "Teacher Voice", systemImage: "person.wave.2.fill") {
                        Picker("Teacher Voice", selection: $profile.selectedVoiceGuide) {
                            ForEach(MeditationVoiceGuide.allCases) { guide in
                                Text(guide.displayName).tag(guide)
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    Divider()

                    adaptivePickerRow(title: "Guidance", systemImage: "waveform") {
                        Picker("Guidance", selection: $profile.preferredGuidance) {
                            ForEach(GuidanceDensity.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    if profile.preferredGuidance == .openingOnly {
                        Toggle(isOn: $profile.closingCueEnabled) {
                            Text("Spoken closing pointer before end bell")
                                .font(ZenTheme.font(.footnote, weight: .semibold))
                                .foregroundStyle(ZenTheme.inkPrimary)
                        }
                        .tint(ZenTheme.primaryAction)
                    }

                    Divider()

                    adaptivePickerRow(title: "Interval Bells", systemImage: "bell.fill") {
                        Picker("Interval Bells", selection: $profile.intervalBell) {
                            ForEach(IntervalBellSchedule.allCases) { bell in
                                Text(bell.displayName).tag(bell)
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    Divider()

                    adaptivePickerRow(title: "Soundscape", systemImage: "speaker.wave.2.fill") {
                        Picker("Soundscape", selection: $profile.preferredSoundscape) {
                            ForEach(AmbientSoundscape.allCases) { scape in
                                Text(scape.displayName).tag(scape)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }
            }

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
            Text("ZenPath processes whispered hindrances strictly on this iPhone so you can keep your eyes closed. Audio and transcripts are never stored or sent off-device.")
        }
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

    @ViewBuilder
    private func adaptivePickerRow<Control: View>(
        title: String,
        systemImage: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        if dynamicTypeSize >= .xxLarge {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: systemImage)
                    .font(ZenTheme.font(.subheadline, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                control()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 8) {
                Label(title, systemImage: systemImage)
                    .font(ZenTheme.font(.subheadline, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                control()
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
