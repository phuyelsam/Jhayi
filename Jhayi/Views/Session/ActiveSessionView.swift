import SwiftData
import SwiftUI

/// Thin SwiftUI presentation layer driven by `SessionController` (§3.1 & §3.3).
/// - Wall-clock `TimelineView` (never increments a counter!)
/// - True-black OLED Night-Sit screen (fades after 10s, tap anywhere to wake)
/// - Voice confirmation banner for pause/finish (5s auto-cancel)
/// - "Need Grounding" safety screen with crisis & contemplative resources (§9 #2)
/// - Vasī Lab: "Settled" (Samāpajjana) & "Emerge" (Vuṭṭhāna) markers
/// - Gentle Emergence before Post-Sit Reflection (zero confetti or jarring chords — §10)
struct ActiveSessionFlowView: View {
    let config: JhanaSitConfig
    let profile: UserProfile
    let soundscapeEngine: SoundscapeEngine
    let hapticEngine: HapticBreathEngine
    let healthKitManager: HealthKitManager
    let bellScheduler: BellSchedulerProtocol

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .largeTitle) private var groundingIconSize: CGFloat = 52

    @State private var controller: SessionController
    @State private var showAudioMixer = false
    @State private var showWhisperGuide = false
    @State private var showExitConfirm = false
    @State private var hasEmerged = false

    init(
        config: JhanaSitConfig,
        profile: UserProfile,
        soundscapeEngine: SoundscapeEngine,
        hapticEngine: HapticBreathEngine,
        healthKitManager: HealthKitManager,
        bellScheduler: BellSchedulerProtocol
    ) {
        self.config = config
        self.profile = profile
        self.soundscapeEngine = soundscapeEngine
        self.hapticEngine = hapticEngine
        self.healthKitManager = healthKitManager
        self.bellScheduler = bellScheduler
        _controller = State(initialValue: SessionController(
            config: config,
            soundscapeEngine: soundscapeEngine,
            hapticEngine: hapticEngine,
            bellScheduler: bellScheduler,
            nightBlackoutEnabled: profile.nightBlackoutEnabled
        ))
    }

    var body: some View {
        ZStack {
            (controller.isNightBlackoutActive ? Color.black : ZenTheme.sitCanvas)
                .ignoresSafeArea()

            switch controller.phase {
            case .preparing(let pranayama):
                PranayamaSessionView(
                    practice: pranayama,
                    plannedRounds: pranayama.defaultRounds,
                    profile: profile,
                    soundscapeEngine: soundscapeEngine,
                    hapticEngine: hapticEngine,
                    chainedModeTitle: "Flow into \(config.durationMinutes)m \(config.stage.shortTitle)",
                    onComplete: {
                        controller.completePreSitPrepAndBeginSit(profile: profile)
                    },
                    onCancel: {
                        controller.cleanupAndDiscard()
                        dismiss()
                    }
                )

            case .sitting, .paused:
                activeSitTimelineContent

            case .emerging:
                gentleEmergenceView

            case .grounding:
                groundingSafetyView

            case .reflecting:
                SessionReflectionView(
                    stage: config.stage,
                    lineage: config.lineage,
                    elapsedSeconds: controller.completedActiveSeconds,
                    plannedSeconds: Int(controller.clock.plannedDuration),
                    hindranceCounts: controller.hindranceCounts,
                    spokenTriggersCount: controller.spokenTriggersCount,
                    timeToSettleSeconds: controller.timeToSettleSeconds,
                    emergenceOffsetSeconds: controller.emergenceOffsetSeconds,
                    healthKitEnabled: profile.healthKitSyncEnabled && healthKitManager.isAuthorized,
                    onSaveReview: { clarity, factors, readinessSigns, vasiMasteries, notes, valence, labels in
                        Task {
                            await controller.saveReflection(
                                clarity: clarity,
                                factors: factors,
                                readinessSigns: readinessSigns,
                                vasiMasteries: vasiMasteries,
                                notes: notes,
                                stateOfMindValence: valence,
                                stateOfMindLabels: labels,
                                profile: profile,
                                context: modelContext,
                                healthKit: healthKitManager
                            )
                        }
                    }
                )

            case .summary(let outcome):
                SessionCelebrationView(
                    outcome: outcome,
                    profile: profile,
                    onContinue: {
                        controller.cleanupAndDiscard(clearDraft: true)
                        dismiss()
                    }
                )
            }
        }
        .onAppear {
            controller.startIfSitting(profile: profile)
        }
        .onDisappear {
            controller.cleanupAndDiscard(clearDraft: false)
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active: controller.handleScenePhaseChange(.active)
            case .inactive: controller.handleScenePhaseChange(.inactive)
            case .background: controller.handleScenePhaseChange(.background)
            @unknown default: break
            }
        }
        .sheet(isPresented: $showAudioMixer) {
            CushionAudioMixerSheet(soundscapeEngine: soundscapeEngine, profile: profile)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationSizing(.page)
        }
        .sheet(isPresented: $showWhisperGuide) {
            VoiceWhisperSheet(
                lineage: config.lineage,
                isSimulator: controller.voiceListener.isSimulatorEnvironment,
                onTriggerPhrase: { phrase in
                    showWhisperGuide = false
                    controller.voiceListener.simulateSpokenPhrase(phrase)
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationSizing(.page)
        }
        .confirmationDialog("End this sit?", isPresented: $showExitConfirm, titleVisibility: .visible) {
            if controller.hasReachedMinimumEffort {
                Button("Finish & Review Sit") {
                    controller.finishSitEarlyToReview()
                }
            } else if controller.elapsedSeconds() >= 15 {
                Button("Save as Short Sit (\(DurationFormatter.honestShort(seconds: controller.elapsedSeconds())))") {
                    controller.finishSitEarlyToReview()
                }
            }
            Button("I Need Grounding Support") {
                controller.triggerGroundingSupport()
            }
            Button("Leave Without Saving", role: .destructive) {
                controller.cleanupAndDiscard(clearDraft: true)
                dismiss()
            }
            Button("Keep Sitting", role: .cancel) {}
        } message: {
            if controller.hasReachedMinimumEffort {
                Text("You can finish now to complete your post-sit review, or remain in stillness.")
            } else {
                Text("Sits shorter than \(DurationFormatter.honestShort(seconds: controller.minimumQualifyingSeconds)) can be saved honestly as a short sit (without readiness or reward credit), or you can leave without saving.")
            }
        }
    }

    // MARK: - Wall-Clock Active Sit View (OLED Blackout + Normal Dark Sanctuary)

    private var activeSitTimelineContent: some View {
        TimelineView(.periodic(from: controller.clock.startedAt, by: 1.0)) { context in
            let now = context.date
            let remaining = controller.remainingSeconds(at: now)
            let elapsed = controller.elapsedSeconds(at: now)
            let isPaused: Bool = {
                if case .paused = controller.phase { return true }
                return false
            }()

            ZStack {
                if controller.isNightBlackoutActive && !isPaused {
                    // True-black OLED night-sit surface (minimal dim clock, tap anywhere to wake)
                    VStack(spacing: 12) {
                        Spacer()
                        Text(config.emergencePracticeMode
                             ? DurationFormatter.clockString(seconds: elapsed)
                             : DurationFormatter.clockString(seconds: remaining))
                            .font(ZenTheme.font(.largeTitle, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.28))
                            .accessibilityLabel(config.emergencePracticeMode ? "Elapsed time" : "Time remaining")
                            .accessibilityValue(DurationFormatter.honestShort(seconds: config.emergencePracticeMode ? elapsed : remaining))
                            .accessibilityAddTraits(.updatesFrequently)

                        Text("Tap anywhere to wake controls")
                            .font(ZenTheme.font(.caption2, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.20))
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        controller.registerUserInteraction()
                    }
                } else {
                    sanctuaryControlsView(elapsed: elapsed, remaining: remaining, isPaused: isPaused)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            controller.registerUserInteraction()
                        }
                }
            }
        }
    }

    private func sanctuaryControlsView(elapsed: Int, remaining: Int, isPaused: Bool) -> some View {
        VStack(spacing: 6) {
            // Top bar
            HStack(spacing: 12) {
                Button {
                    controller.registerUserInteraction()
                    showExitConfirm = true
                } label: {
                    Image(systemName: "xmark")
                        .font(ZenTheme.font(.body, weight: .bold))
                        .foregroundStyle(ZenTheme.sitTextPrimary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(ZenTheme.sitCard))
                }
                .accessibilityLabel("End Sit")

                VStack(spacing: 2) {
                    Text(config.stage.shortTitle.uppercased())
                        .font(ZenTheme.font(.caption2, weight: .bold))
                        .foregroundStyle(ZenTheme.sitTextPrimary)
                    Text("\(config.lineage.shortBadge) · \(config.guidanceDensity.displayName)")
                        .font(ZenTheme.font(.caption2, weight: .semibold))
                        .foregroundStyle(ZenTheme.sitTextSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)

                Button {
                    controller.registerUserInteraction()
                    showAudioMixer = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(ZenTheme.font(.body, weight: .bold))
                        .foregroundStyle(ZenTheme.sitTextPrimary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(ZenTheme.sitCard))
                }
                .accessibilityLabel("Sound and Voice Mixer")
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .duoReadableContainer(maxWidth: 1160)

            DuoAdaptiveSplitPane { metrics in
                let auraSize = 232 * metrics.centerpieceScale
                let mascotSize = 118 * metrics.centerpieceScale

                VStack(spacing: metrics.isCompactHeight || metrics.isLandscape ? 6 : 10) {
                    // Wall-clock timer display
                    VStack(spacing: 3) {
                        Text(config.emergencePracticeMode
                             ? DurationFormatter.clockString(seconds: elapsed)
                             : DurationFormatter.clockString(seconds: remaining))
                            .font(.system(.largeTitle, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(ZenTheme.sitTextPrimary)
                            .accessibilityLabel(config.emergencePracticeMode ? "Time elapsed" : "Time remaining")
                            .accessibilityValue(DurationFormatter.honestShort(seconds: config.emergencePracticeMode ? elapsed : remaining))
                            .accessibilityAddTraits(.updatesFrequently)

                        Text(isPaused
                             ? "Sit Paused — Rest Gently"
                             : (config.emergencePracticeMode ? "Vuṭṭhāna Practice · Target \(config.durationMinutes)m" : "Eyes Closed · Hands-Free Stillness"))
                            .font(ZenTheme.font(.footnote, weight: .semibold))
                            .foregroundStyle(ZenTheme.sitTextSecondary)
                            .multilineTextAlignment(.center)
                    }

                    // Centerpiece Aura + Zenny
                    ZStack {
                        BreathAuroraView(
                            breathIntensity: 0.55,
                            isHolding: controller.voiceListener.inputAudioLevel > 0.12,
                            stage: config.stage.visualStage,
                            isDeepSitMode: true
                        )
                        .frame(width: auraSize, height: auraSize)

                        ZennyMascotView(
                            mood: .meditating,
                            size: mascotSize,
                            showCloud: true,
                            stage: config.stage.visualStage,
                            // Looks at you as the sit begins, then closes his eyes with you.
                            eyesOpen: isPaused || elapsed < 5,
                            sighTrigger: controller.spokenTriggersCount
                        )
                        .opacity(0.84)
                    }
                    .frame(maxHeight: auraSize)
                }
                .padding(.vertical, 2)
            } secondary: { metrics in
                VStack(spacing: metrics.isLandscape ? 8 : (metrics.isCompactHeight ? 10 : 13)) {
                    // Pending Voice Confirmation Safety Banner (§8.2 #5)
                    if let pending = controller.pendingConfirmation {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pending == .finish ? "Finish this sit?" : "Pause this sit?")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                    .foregroundStyle(ZenTheme.sitTextPrimary)
                                Text("Say “yes” or tap Confirm — stays active if silent.")
                                    .font(ZenTheme.font(.caption, weight: .medium))
                                    .foregroundStyle(ZenTheme.sitTextSecondary)
                            }
                            Spacer()
                            Button("Confirm") { controller.executePendingConfirmation() }
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .background(Capsule().fill(ZenTheme.primaryAction).padding(.vertical, 5))
                                .contentShape(Rectangle())
                            Button("Cancel") { controller.cancelPendingConfirmation(announce: true) }
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(ZenTheme.sitTextPrimary)
                                .padding(.horizontal, 10)
                                .frame(minHeight: 44)
                                .background(Capsule().fill(ZenTheme.sitBorder).padding(.vertical, 5))
                                .contentShape(Rectangle())
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(ZenTheme.sitCard).overlay(RoundedRectangle(cornerRadius: 14).stroke(ZenTheme.lotusGold, lineWidth: 1.5)))
                        .padding(.horizontal, 18)
                    }

                    // Private On-Device Voice Status Card
                    VStack(spacing: 8) {
                        HStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(micIndicatorColor.opacity(0.22))
                                    .frame(width: 36, height: 36)
                                    .scaleEffect(1.0 + CGFloat(controller.voiceListener.inputAudioLevel * 0.30))
                                Image(systemName: controller.isMicEnabled ? (controller.voiceListener.isMicGatedForOutput ? "speaker.wave.2.fill" : "mic.fill") : "mic.slash.fill")
                                    .font(ZenTheme.font(.subheadline, weight: .bold))
                                    .foregroundStyle(micIndicatorColor)
                                    .accessibilityHidden(true)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(micStatusTitle)
                                    .font(ZenTheme.font(.footnote, weight: .bold))
                                    .foregroundStyle(ZenTheme.sitTextPrimary)
                                Text(micStatusSubtitle)
                                    .font(ZenTheme.font(.caption, weight: .medium))
                                    .foregroundStyle(ZenTheme.sitTextSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer(minLength: 4)

                            Button {
                                controller.registerUserInteraction()
                                controller.toggleMic()
                            } label: {
                                Text(controller.isMicEnabled ? "Mute" : "Listen")
                                    .font(ZenTheme.font(.caption, weight: .bold))
                                    .foregroundStyle(controller.isMicEnabled ? ZenTheme.sitTextPrimary : .white)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 44)
                                    .background(Capsule().fill(controller.isMicEnabled ? ZenTheme.sitBorder : ZenTheme.primaryAction).padding(.vertical, 5))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!controller.voiceListener.isOnDeviceAvailable && !controller.voiceListener.isSimulatorEnvironment && !controller.isMicEnabled)
                        }

                        if !metrics.isLandscape || metrics.isLargeCanvas {
                            Text("Whisper: “sleepy” · “restless” · “frustrated” · “craving” · “doubt” · “settled” · “how much time” · “help”")
                                .font(ZenTheme.font(.caption2, weight: .semibold))
                                .foregroundStyle(ZenTheme.sitTextSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(metrics.isLandscape ? 11 : 14)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(ZenTheme.sitCard)
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(ZenTheme.sitBorder, lineWidth: 1.2))
                    )
                    .padding(.horizontal, 18)

                    // Latest Guidance Banner (exact manifest text matching audio!)
                    Text(controller.activeBannerMessage)
                        .font(ZenTheme.font(.footnote, weight: .medium))
                        .foregroundStyle(ZenTheme.sitTextPrimary.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 24)
                        .lineLimit(3)

                    // Vasī Lab & Grounding Quick Strip
                    HStack(spacing: 10) {
                        if config.stage.usesCanonicalVasi && controller.timeToSettleSeconds == nil {
                            Button {
                                controller.registerUserInteraction()
                                controller.markSettled()
                            } label: {
                                Label("Mark Settled", systemImage: "scope")
                                    .font(ZenTheme.font(.caption, weight: .bold))
                                    .foregroundStyle(ZenTheme.sitTextPrimary)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 44)
                                    .background(Capsule().fill(ZenTheme.sitCard).overlay(Capsule().stroke(ZenTheme.sitBorder, lineWidth: 1)).padding(.vertical, 4))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }

                        if config.emergencePracticeMode {
                            Button {
                                controller.completeEmergencePractice()
                            } label: {
                                Label("Emerge Now", systemImage: "sunrise.fill")
                                    .font(ZenTheme.font(.caption, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 44)
                                    .background(Capsule().fill(ZenTheme.primaryAction).padding(.vertical, 4))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            controller.triggerGroundingSupport()
                        } label: {
                            Label("Need Grounding", systemImage: "hand.raised.fill")
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(ZenTheme.sitTextPrimary)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(Capsule().fill(ZenTheme.sitCard).overlay(Capsule().stroke(ZenTheme.sitBorder, lineWidth: 1)).padding(.vertical, 4))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    // Bottom Controls
                    HStack(spacing: 12) {
                        ZenPrimaryButton(
                            title: isPaused ? "Resume" : "Pause",
                            color: ZenTheme.sitCard,
                            bevelColor: Color.black.opacity(0.4),
                            textColor: ZenTheme.sitTextPrimary,
                            borderColor: ZenTheme.sitBorder
                        ) {
                            controller.registerUserInteraction()
                            controller.togglePause()
                        }

                        ZenPrimaryButton(
                            title: "Voice Guide",
                            systemImage: "waveform.badge.mic",
                            color: ZenTheme.primaryAction,
                            bevelColor: ZenTheme.primaryBevel
                        ) {
                            controller.registerUserInteraction()
                            showWhisperGuide = true
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, metrics.isLandscape ? 6 : 14)
                }
            }
        }
    }

    // MARK: - Gentle Emergence Screen (Calm, Zero Confetti — §10)

    private var gentleEmergenceView: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    Spacer(minLength: 16)
                    ZennyMascotView(
                        mood: .meditating,
                        size: proxy.size.height < 520 ? 88 : 120,
                        showCloud: true,
                        stage: config.stage.visualStage,
                        eyesOpen: hasEmerged,
                        isInteractive: hasEmerged
                    )
                    .task {
                        // Stay with closed eyes for a moment after the bell before looking up.
                        try? await Task.sleep(for: .seconds(4))
                        hasEmerged = true
                    }

                    Text("Sit Complete")
                        .font(ZenTheme.font(.title, weight: .bold))
                        .foregroundStyle(ZenTheme.sitTextPrimary)
                        .accessibilityAddTraits(.isHeader)

                    Text("Take an unhurried breath. Feel the weight of your hands and body before opening your eyes fully.")
                        .font(ZenTheme.font(.body, weight: .medium))
                        .foregroundStyle(ZenTheme.sitTextSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)

                    Text("“May any calm cultivated here be shared for the well-being of all beings.”")
                        .font(ZenTheme.font(.footnote, weight: .medium))
                        .italic()
                        .foregroundStyle(ZenTheme.sitTextSecondary.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)

                    Spacer(minLength: 16)

                    ZenPrimaryButton(title: "Continue to Review", systemImage: "arrow.right") {
                        controller.proceedFromEmergenceToReflection()
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 22)
                }
                .duoReadableContainer(maxWidth: 580)
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    // MARK: - Safety Grounding Screen (§9 #2 & #4)

    private var groundingSafetyView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Spacer()
                    Image(systemName: "hand.raised.circle.fill")
                        .font(.system(size: groundingIconSize))
                        .foregroundStyle(ZenTheme.lotusGold)
                        .accessibilityHidden(true)
                    Spacer()
                }
                .padding(.top, 20)

                Text("Take a Grounding Pause")
                    .font(ZenTheme.font(.title2, weight: .bold))
                    .foregroundStyle(ZenTheme.sitTextPrimary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: 10) {
                    groundingStep("1. Open your eyes and look gently around the room.")
                    groundingStep("2. Place both feet firmly on the floor and feel solid support beneath you.")
                    groundingStep("3. Quietly name 5 things you can see, 4 things you can touch, and 3 ordinary sounds.")
                    groundingStep("4. Take slow, natural breaths — meditation is completely set aside for now.")
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16).fill(ZenTheme.sitCard))

                VStack(alignment: .leading, spacing: 8) {
                    Text("SUPPORT RESOURCES")
                        .font(ZenTheme.font(.caption2, weight: .bold))
                        .foregroundStyle(ZenTheme.sitTextSecondary)
                    Text("• US & Canada Crisis Line: Call or text 988 (24/7, free, confidential)")
                        .font(ZenTheme.font(.footnote, weight: .semibold))
                        .foregroundStyle(ZenTheme.sitTextPrimary)
                    Text("• International crisis helplines: findahelpline.com")
                        .font(ZenTheme.font(.footnote, weight: .semibold))
                        .foregroundStyle(ZenTheme.sitTextPrimary)
                    Text("• Meditation-specific support: Cheetah House (cheetahhouse.org)")
                        .font(ZenTheme.font(.footnote, weight: .semibold))
                        .foregroundStyle(ZenTheme.sitTextPrimary)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16).fill(ZenTheme.sitCard))

                VStack(spacing: 10) {
                    ZenPrimaryButton(title: "End Sit Gently") {
                        controller.cleanupAndDiscard(clearDraft: true)
                        dismiss()
                    }
                    if controller.completedActiveSeconds >= 60 {
                        Button("Log Sit Before Closing") {
                            controller.proceedFromEmergenceToReflection()
                        }
                        .font(ZenTheme.font(.subheadline, weight: .bold))
                        .foregroundStyle(ZenTheme.sitTextSecondary)
                        .padding(.vertical, 6)
                    }
                }
            }
            .padding(20)
            .duoReadableContainer()
        }
    }

    private func groundingStep(_ text: String) -> some View {
        Text(text)
            .font(ZenTheme.font(.subheadline, weight: .semibold))
            .foregroundStyle(ZenTheme.sitTextPrimary)
    }

    private var micIndicatorColor: Color {
        if !controller.isMicEnabled { return ZenTheme.sitTextSecondary }
        if controller.voiceListener.isMicGatedForOutput { return ZenTheme.lotusGold }
        return ZenTheme.primaryAction
    }

    private var micStatusTitle: String {
        if !controller.isMicEnabled { return "Silent Cushion Mode (Mic Off)" }
        if controller.voiceListener.isMicGatedForOutput { return "\(profile.selectedVoiceGuide.shortName) Speaking — Mic Muted" }
        if controller.voiceListener.isSimulatorEnvironment { return "Voice Commands Ready (Simulator)" }
        return controller.voiceListener.isListening ? "Private On-Device Mic Listening" : "On-Device Mic Standby"
    }

    private var micStatusSubtitle: String {
        if !controller.voiceListener.lastDetectedSummary.isEmpty {
            return controller.voiceListener.lastDetectedSummary
        }
        return controller.voiceListener.permissionStatusText
    }
}

// MARK: - Voice Commands Reference & Simulator Whisper Sheet

private struct VoiceWhisperSheet: View {
    let lineage: JhanaLineage
    let isSimulator: Bool
    let onTriggerPhrase: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private let stateWhispers: [(String, String, String)] = [
        ("“I feel pleasant warmth”", "Pīti / rapture stabilizing pointer", "pleasant warmth"),
        ("“Pure bliss”", "Sukha / quiet contentment pointer", "bliss"),
        ("“A bright nimitta light”", "Nimitta non-grasping pointer", "nimitta"),
        ("“Check dullness”", "Clarity vs. subtle dullness check", "check dullness"),
        ("“Settled”", "Mark Vasī Lab time to settle", "settled"),
        ("“How much time is left?”", "Speaks remaining minutes", "how much time"),
        ("“Help”", "Opens Grounding Safety mode", "help")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(isSimulator
                         ? "Tap any phrase below to test the hands-free spoken guidance response:"
                         : "Speak any phrase softly with eyes closed — or tap below to test. All recognition stays on this iPhone and transcripts are never stored.")
                        .font(ZenTheme.font(.footnote, weight: .medium))
                        .foregroundStyle(ZenTheme.inkSecondary)

                    Text("FIVE HINDRANCES (PAÑCA NĪVARAṆĀNI)")
                        .font(ZenTheme.font(.caption2, weight: .bold))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .accessibilityAddTraits(.isHeader)

                    ForEach(HindranceCategory.allCases) { h in
                        Button {
                            onTriggerPhrase(h.displayName.lowercased())
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: h.icon)
                                    .foregroundStyle(ZenTheme.named(h.accentColorName))
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(ZenTheme.named(h.accentColorName).opacity(0.14)))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(h.displayName) (\(h.paliName))")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                    Text("Say: \(h.spokenExamples)")
                                        .font(ZenTheme.font(.caption, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                }
                                Spacer()
                                Image(systemName: "waveform")
                                    .foregroundStyle(ZenTheme.primaryAction)
                                    .accessibilityHidden(true)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(ZenTheme.cardBg).overlay(RoundedRectangle(cornerRadius: 14).stroke(ZenTheme.cardBorder, lineWidth: 1.2)))
                        }
                        .buttonStyle(.plain)
                    }

                    Text("CONTEMPLATIVE STATE & SIT COMMANDS")
                        .font(ZenTheme.font(.caption2, weight: .bold))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .padding(.top, 4)
                        .accessibilityAddTraits(.isHeader)

                    ForEach(stateWhispers, id: \.2) { item in
                        Button {
                            onTriggerPhrase(item.2)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.0)
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                    Text(item.1)
                                        .font(ZenTheme.font(.caption, weight: .medium))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                }
                                Spacer()
                                Image(systemName: "play.circle.fill")
                                    .foregroundStyle(ZenTheme.tranquilBlue)
                                    .accessibilityHidden(true)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(ZenTheme.cardBg).overlay(RoundedRectangle(cornerRadius: 14).stroke(ZenTheme.cardBorder, lineWidth: 1.2)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
                .duoReadableContainer()
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Hands-Free Voice Commands")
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

// MARK: - Cushion Audio Mixer

private struct CushionAudioMixerSheet: View {
    @Bindable var soundscapeEngine: SoundscapeEngine
    let profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 10) {
                        ForEach(MeditationVoiceGuide.allCases) { guide in
                            let selected = soundscapeEngine.activeVoiceGuide == guide
                            Button {
                                soundscapeEngine.activeVoiceGuide = guide
                                profile.selectedVoiceGuide = guide
                                _ = ZenGameEngine.saveContext(modelContext, operation: "mixer-voice-guide")
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: guide.icon)
                                        .accessibilityHidden(true)
                                    Text(guide.shortName)
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                }
                                .foregroundStyle(selected ? .white : ZenTheme.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(selected ? ZenTheme.primaryAction : ZenTheme.cardBg)
                                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? ZenTheme.primaryBevel : ZenTheme.cardBorder, lineWidth: 1.25))
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(AmbientSoundscape.allCases) { scape in
                            let selected = soundscapeEngine.currentSoundscape == scape
                            Button {
                                soundscapeEngine.currentSoundscape = scape
                                profile.preferredSoundscape = scape
                                _ = ZenGameEngine.saveContext(modelContext, operation: "mixer-soundscape")
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: scape.systemImage)
                                        .foregroundStyle(selected ? .white : ZenTheme.tranquilBlue)
                                        .accessibilityHidden(true)
                                    Text(scape.displayName)
                                        .font(ZenTheme.font(.footnote, weight: .bold))
                                        .foregroundStyle(selected ? .white : ZenTheme.inkPrimary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(selected ? ZenTheme.tranquilBlue : ZenTheme.cardBg)
                                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(selected ? ZenTheme.tranquilBevel : ZenTheme.cardBorder, lineWidth: 1.25))
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }

                    ZenCard {
                        VStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Label("Ambient Volume", systemImage: "waveform")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                    Spacer()
                                    Text("\(Int(soundscapeEngine.ambientVolume * 100))%")
                                        .font(ZenTheme.font(.caption, weight: .bold))
                                }
                                Slider(value: $soundscapeEngine.ambientVolume, in: 0...1)
                                    .tint(ZenTheme.primaryAction)
                                    .onChange(of: soundscapeEngine.ambientVolume) { _, v in profile.ambientVolume = v }
                            }
                            Divider()
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Label("Teacher Voice & Bells", systemImage: "bell.fill")
                                        .font(ZenTheme.font(.subheadline, weight: .bold))
                                    Spacer()
                                    Text("\(Int(soundscapeEngine.chimeAndVoiceVolume * 100))%")
                                        .font(ZenTheme.font(.caption, weight: .bold))
                                }
                                Slider(value: $soundscapeEngine.chimeAndVoiceVolume, in: 0...1)
                                    .tint(ZenTheme.tranquilBlue)
                                    .onChange(of: soundscapeEngine.chimeAndVoiceVolume) { _, v in profile.chimeAndVoiceVolume = v }
                            }
                        }
                    }
                }
                .padding(18)
                .duoReadableContainer()
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Sound & Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        _ = ZenGameEngine.saveContext(modelContext, operation: "mixer-dismiss")
                        dismiss()
                    }
                    .font(ZenTheme.font(.body, weight: .bold))
                }
            }
        }
    }
}
