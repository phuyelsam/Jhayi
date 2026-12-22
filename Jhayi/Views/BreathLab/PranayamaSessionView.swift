import SwiftData
import SwiftUI
import UIKit

private enum BreathworkPhaseState: Equatable {
    case safetyGate
    case intro
    case active
    case finished
}

/// Eyes-Closed-Friendly Wall-Clock Prāṇāyāma & Breathwork Player:
/// - Plays intro voice BEFORE Round 1 Step 1 starts (fixes B18)
/// - Wall-clock timing (zero counter drift — §1.5)
/// - Tonal phase cues + spoken nostril announcements + VoiceOver announcements (fixes B18)
/// - Keeps screen awake during active practice (fixes B18)
/// - Records TRUE active duration and TRUE completed rounds (fixes §1.4 & removes `max(..., 30)`)
/// - Tailored completion message per practice (Kapālabhāti gets its own awakening/settling text — fixes B17)
struct PranayamaSessionView: View {
    let practice: PranayamaPractice
    let plannedRounds: Int
    let profile: UserProfile
    let soundscapeEngine: SoundscapeEngine
    let hapticEngine: HapticBreathEngine
    var chainedModeTitle: String? = nil
    var onChainIntoJhanaSit: (() -> Void)? = nil
    let onComplete: () -> Void
    let onCancel: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var safetySymbolSize: CGFloat = 48

    @State private var viewPhase: BreathworkPhaseState = .intro
    @State private var currentRound: Int = 1
    @State private var completedRounds: Int = 0
    @State private var stepIndex: Int = 0
    @State private var stepStartedAt: Date = Date()
    @State private var practiceStartedAt: Date = Date()
    @State private var pausedAccumulated: TimeInterval = 0
    @State private var pausedAt: Date? = nil
    @State private var stepPausedAccumulated: TimeInterval = 0
    @State private var breathScale: CGFloat = 1.0
    @State private var isHoldingSync: Bool = false
    @State private var introAutoAdvanceTask: Task<Void, Never>?
    @State private var lastPumpPulseSecond: Int = -1
    @State private var spokenNostrilCuesEnabled: Bool = true
    @State private var didCompleteChainedTransition: Bool = false

    private var isPaused: Bool { pausedAt != nil }

    private var currentStep: PranayamaStep {
        practice.stepsPerRound[stepIndex % practice.stepsPerRound.count]
    }

    private var tone: ZenTone { ZenTheme.tone(practice.accentColorName) }

    private var accentInk: Color { ZenTheme.ink(practice.accentColorName) }

    /// How far through the whole practice this step is.
    private var practiceFraction: Double {
        let steps = Double(practice.stepsPerRound.count)
        return (Double(currentRound - 1) + Double(stepIndex % practice.stepsPerRound.count) / steps) / Double(max(1, plannedRounds))
    }

    var body: some View {
        ZStack {
            ZenTheme.parchmentBg.ignoresSafeArea()

            switch viewPhase {
            case .safetyGate:
                safetyGateView
            case .intro:
                introView
            case .active:
                activeBreathworkView
            case .finished:
                finishedView
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            if practice.isHighEnergy {
                viewPhase = .safetyGate
            } else {
                beginIntro()
            }
        }
        .onDisappear {
            introAutoAdvanceTask?.cancel()
            hapticEngine.stop()
            if didCompleteChainedTransition {
                // Active sit has already taken ownership of audio & idle timer (fixes F2)
                return
            }
            UIApplication.shared.isIdleTimerDisabled = false
            if chainedModeTitle == nil {
                soundscapeEngine.stop()
            } else {
                soundscapeEngine.narrationEngine.stop()
            }
        }
    }

    // MARK: - Safety Contraindication Gate (Kapālabhāti)

    private var safetyGateView: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: practice.symbolName)
                    .font(.system(size: safetySymbolSize, weight: .bold))
                    .foregroundStyle(accentInk)
                    .padding(.top, 24)
                    .accessibilityHidden(true)

                Text("\(practice.title) Safety Check")
                    .font(ZenTheme.font(.title2, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .accessibilityAddTraits(.isHeader)

                ZenCard(backgroundColor: ZenTheme.cardWarm) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("CONTRAINDICATIONS & SAFETY", systemImage: "exclamationmark.triangle.fill")
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(ZenTheme.alertInk)
                        Text(practice.safetyNotice ?? "")
                            .font(ZenTheme.font(.subheadline, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                            .lineSpacing(3)
                    }
                }

                VStack(spacing: 10) {
                    ZenPrimaryButton(
                        title: "I Have Reviewed & Am Safe to Practice",
                        color: tone.fill,
                        bevelColor: tone.lip
                    ) {
                        beginIntro()
                    }
                    Button("Go Back") { onCancel() }
                        .font(ZenTheme.font(.body, weight: .bold))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .padding(.vertical, 8)
                }
            }
            .padding(20)
            .duoReadableContainer()
        }
    }

    // MARK: - Intro View (Intro Audio Finishes Before Step 1 Begins — Fixes B18)

    private var introView: some View {
        VStack(spacing: 0) {
            HStack {
                Button { onCancel() } label: {
                    Image(systemName: "xmark")
                        .font(ZenTheme.font(.body, weight: .bold))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(ZenTheme.cardBg).overlay(Circle().strokeBorder(ZenTheme.cardBorder, lineWidth: 2)).padding(2))
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Cancel breathwork")
                Spacer()
                Button("Skip Intro") {
                    introAutoAdvanceTask?.cancel()
                    soundscapeEngine.narrationEngine.stop()
                    startFirstRound()
                }
                .font(ZenTheme.font(.subheadline, weight: .bold))
                .foregroundStyle(ZenTheme.actionInk)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .duoReadableContainer()

            GeometryReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        Spacer(minLength: 12)

                        ZennyMascotView(mood: .meditating, size: proxy.size.height < 480 ? 90 : 150, showCloud: true)

                        Text("Preparing: \(practice.title)")
                            .font(ZenTheme.font(.title2, weight: .bold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)

                        Text(practice.preSitGuidance)
                            .font(ZenTheme.font(.body, weight: .medium))
                            .foregroundStyle(ZenTheme.inkSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 26)

                        Text("Round 1 begins automatically after this brief introduction.")
                            .font(ZenTheme.font(.caption, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkMuted)
                            .multilineTextAlignment(.center)

                        Spacer(minLength: 12)

                        ZenPrimaryButton(title: "Start Now", systemImage: "play.fill") {
                            introAutoAdvanceTask?.cancel()
                            soundscapeEngine.narrationEngine.stop()
                            startFirstRound()
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 18)
                    }
                    .duoReadableContainer(maxWidth: 580)
                    .frame(minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    // MARK: - Active Wall-Clock Breathwork View

    private var activeBreathworkView: some View {
        TimelineView(.periodic(from: stepStartedAt, by: 0.25)) { context in
            let now = context.date
            let stepElapsed = currentStepElapsed(at: now)
            let stepRemaining = max(1, Int(ceil(TimeInterval(currentStep.durationSeconds) - stepElapsed)))

            VStack(spacing: 6) {
                // Top bar
                HStack {
                    Button { onCancel() } label: {
                        Image(systemName: "xmark")
                            .font(ZenTheme.font(.body, weight: .bold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(ZenTheme.cardBg).overlay(Circle().strokeBorder(ZenTheme.cardBorder, lineWidth: 2)).padding(2))
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Cancel breathwork")

                    Spacer()

                    VStack(spacing: 2) {
                        Text(practice.title)
                            .font(ZenTheme.font(.subheadline, weight: .bold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                        Text("Round \(currentRound) of \(plannedRounds) · \(practice.ratioBadge)")
                            .font(ZenTheme.font(.caption, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                    }

                    Spacer()

                    Button {
                        finishPractice(at: now, chained: chainedModeTitle != nil)
                    } label: {
                        Text(chainedModeTitle != nil ? "Skip" : "Done")
                            .font(ZenTheme.font(.footnote, weight: .bold))
                            .foregroundStyle(ZenTheme.actionInk)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(ZenTheme.cardTinted).padding(.vertical, 5))
                            .contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .duoReadableContainer(maxWidth: 1160)

                ZenProgressBar(value: practiceFraction, tint: tone.fill, height: 14)
                    .padding(.horizontal, 20)
                    .duoReadableContainer(maxWidth: 1160)

                DuoAdaptiveSplitPane { metrics in
                    let auraSize = 250 * metrics.centerpieceScale
                    let ringSize = 192 * metrics.centerpieceScale
                    let mascotSize = 124 * metrics.centerpieceScale

                    VStack(spacing: metrics.isCompactHeight || metrics.isLandscape ? 8 : 12) {
                        // Phase Label + Countdown
                        VStack(spacing: 4) {
                            Text(isPaused ? "Paused" : "\(currentStep.label) · \(stepRemaining)s")
                                .font(ZenTheme.font(metrics.isCompactHeight ? .title : .largeTitle, weight: .heavy))
                                .foregroundStyle(ZenTheme.inkPrimary)
                                .monospacedDigit()
                                .accessibilityAddTraits(.updatesFrequently)

                            Text(currentStep.instruction)
                                .font(ZenTheme.font(.subheadline, weight: .medium))
                                .foregroundStyle(ZenTheme.inkSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)
                        }

                        // Nostril or Hum Indicator
                        if practice.id == "nadi-shodhana" {
                            HStack(spacing: 14) {
                                nostrilBadge(title: "LEFT NOSTRIL", active: currentStep.nostril == .left)
                                Image(systemName: "arrow.left.arrow.right")
                                    .font(ZenTheme.font(.caption, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkSecondary)
                                    .accessibilityHidden(true)
                                nostrilBadge(title: "RIGHT NOSTRIL", active: currentStep.nostril == .right)
                            }
                        } else if currentStep.isHumming {
                            Label("Soft Bhramari Hum Active", systemImage: "waveform")
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(accentInk)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(ZenTheme.subtleSurface))
                        }

                        // Visual Breath Centerpiece
                        ZStack {
                            let norm = max(0.0, min(1.0, (Double(breathScale) - 0.86) / 0.40))
                            BreathAuroraView(
                                breathIntensity: norm,
                                isHolding: isHoldingSync || currentStep.isHumming,
                                stage: practice.isHighEnergy ? .firstJhana : .foundation,
                                isDeepSitMode: false
                            )
                            .frame(width: auraSize, height: auraSize)

                            Circle()
                                .stroke(tone.fill.opacity(0.6), lineWidth: 8)
                                .frame(width: ringSize, height: ringSize)
                                .scaleEffect(reduceMotion ? 1.0 : breathScale)
                                .animation(reduceMotion ? nil : .easeInOut(duration: Double(max(1, currentStep.durationSeconds))), value: breathScale)
                                .accessibilityHidden(true)

                            ZennyMascotView(
                                mood: .meditating,
                                size: mascotSize,
                                showCloud: true,
                                stage: .foundation,
                                breath: isPaused ? nil : ZennyBreath(
                                    fullness: norm,
                                    duration: currentStep.isRapidPump ? 0.32 : TimeInterval(currentStep.durationSeconds)
                                )
                            )
                        }
                        .frame(maxHeight: auraSize)
                    }
                    .padding(.vertical, 4)
                } secondary: { _ in
                    VStack(spacing: 12) {
                        if let safety = practice.safetyNotice {
                            Text(safety)
                                .font(ZenTheme.font(.caption2, weight: .medium))
                                .foregroundStyle(ZenTheme.inkSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 22)
                        }

                        // Pause + Tactile Hold Sync
                        HStack(spacing: 12) {
                            ZenPrimaryButton(
                                title: isPaused ? "Resume" : "Pause",
                                color: ZenTheme.cardBg,
                                bevelColor: ZenTheme.cardBorder,
                                textColor: ZenTheme.inkPrimary,
                                borderColor: ZenTheme.cardBorder
                            ) {
                                togglePause(at: now)
                            }

                            HoldToBreatheButton(
                                title: isHoldingSync ? "In Rhythm" : "Feel Breath",
                                isHolding: $isHoldingSync
                            ) { holding in
                                if holding {
                                    hapticEngine.playBreathPhase(
                                        isInhale: currentStep.isInhale,
                                        isHold: currentStep.isHold,
                                        duration: TimeInterval(max(1, stepRemaining))
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 14)
                    }
                }
            }
            .onChange(of: now) { _, tickTime in
                guard !isPaused else { return }
                evaluateBreathProgress(at: tickTime)
            }
        }
    }

    private func nostrilBadge(title: String, active: Bool) -> some View {
        Text(title)
            .font(ZenTheme.font(.caption2, weight: .bold))
            .foregroundStyle(active ? .white : ZenTheme.inkSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(active ? tone.fill : ZenTheme.cardBg)
                    .overlay(Capsule().strokeBorder(active ? tone.lip : ZenTheme.cardBorder, lineWidth: 2))
            )
            .accessibilityAddTraits(active ? .isSelected : [])
    }

    // MARK: - Finished View (Per-Practice Completion Text — Fixes B17)

    private var finishedView: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    Spacer(minLength: 14)
                    ZennyMascotView(mood: .idle, size: proxy.size.height < 520 ? 96 : 170, isInteractive: true, bowsOnAppear: true)

                    Text(completedRounds > 0 ? "\(practice.title) Complete" : "\(practice.title) Ended Early")
                        .font(ZenTheme.font(.title2, weight: .bold))
                        .foregroundStyle(ZenTheme.inkPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)

                    Text(completedRounds > 0
                         ? practice.completionMessage
                         : "Even a brief pause with the breath settles the mind. Complete at least one round whenever you’d like a fuller warm-up.")
                        .font(ZenTheme.font(.body, weight: .medium))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 26)

                    Text("Completed \(completedRounds) of \(plannedRounds) round\(plannedRounds == 1 ? "" : "s")")
                        .font(ZenTheme.font(.caption, weight: .bold))
                        .foregroundStyle(ZenTheme.inkMuted)

                    Spacer(minLength: 14)

                    VStack(spacing: 12) {
                        if let onChainIntoJhanaSit {
                            ZenPrimaryButton(
                                title: "Flow Into Eyes-Closed Sit",
                                systemImage: "moon.stars.fill"
                            ) {
                                onChainIntoJhanaSit()
                            }
                        }

                        ZenPrimaryButton(
                            title: "Done for Now",
                            color: ZenTheme.cardBg,
                            bevelColor: ZenTheme.cardBorder,
                            textColor: ZenTheme.inkPrimary,
                            borderColor: ZenTheme.cardBorder
                        ) {
                            onComplete()
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                }
                .duoReadableContainer(maxWidth: 580)
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    // MARK: - Wall-Clock Progression Logic

    private func beginIntro() {
        viewPhase = .intro
        hapticEngine.isEnabled = profile.hapticsEnabled
        soundscapeEngine.chimeAndVoiceVolume = profile.chimeAndVoiceVolume
        soundscapeEngine.voiceGuidanceEnabled = profile.voiceGuidanceEnabled
        soundscapeEngine.activeVoiceGuide = profile.selectedVoiceGuide
        soundscapeEngine.configureSessionForSit(micEnabled: false, mixWithOthers: profile.mixWithOtherAudio)
        soundscapeEngine.playBell(.opening)

        let introCue = ContentManifest.shared.cue(for: practice.introVoiceCueID, fallbackText: practice.preSitGuidance)
        if profile.voiceGuidanceEnabled {
            let fallbackDur = soundscapeEngine.speakGuidedCue(introCue) {
                Task { @MainActor in
                    if viewPhase == .intro {
                        startFirstRound()
                    }
                }
            }
            // Safety auto-advance in case audio callback doesn't fire (e.g., muted volume)
            introAutoAdvanceTask?.cancel()
            introAutoAdvanceTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(max(2.5, fallbackDur + 1.0)))
                if !Task.isCancelled && viewPhase == .intro {
                    startFirstRound()
                }
            }
        } else {
            introAutoAdvanceTask?.cancel()
            introAutoAdvanceTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(2.2))
                if !Task.isCancelled && viewPhase == .intro {
                    startFirstRound()
                }
            }
        }
    }

    private func startFirstRound() {
        introAutoAdvanceTask?.cancel()
        let now = Date()
        practiceStartedAt = now
        stepStartedAt = now
        pausedAccumulated = 0
        stepPausedAccumulated = 0
        pausedAt = nil
        currentRound = 1
        completedRounds = 0
        stepIndex = 0
        lastPumpPulseSecond = -1
        viewPhase = .active

        let first = practice.stepsPerRound[0]
        breathScale = first.targetScale
        triggerStepFeedback(first)
    }

    private func currentStepElapsed(at now: Date) -> TimeInterval {
        let ref = pausedAt ?? now
        return max(0, ref.timeIntervalSince(stepStartedAt) - stepPausedAccumulated)
    }

    private func totalActiveElapsedSeconds(at now: Date) -> Int {
        let ref = pausedAt ?? now
        return max(0, Int(ref.timeIntervalSince(practiceStartedAt) - pausedAccumulated))
    }

    private func togglePause(at now: Date) {
        if let p = pausedAt {
            let delta = now.timeIntervalSince(p)
            pausedAccumulated += delta
            stepPausedAccumulated += delta
            pausedAt = nil
        } else {
            pausedAt = now
            hapticEngine.stop()
        }
    }

    private func evaluateBreathProgress(at now: Date) {
        let elapsed = currentStepElapsed(at: now)

        if currentStep.isRapidPump {
            let sec = Int(elapsed)
            if sec != lastPumpPulseSecond {
                lastPumpPulseSecond = sec
                hapticEngine.playButtonTap()
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 0.32)) {
                        breathScale = breathScale > 1.05 ? 0.96 : 1.14
                    }
                }
            }
        }

        if elapsed >= TimeInterval(currentStep.durationSeconds) {
            if stepIndex + 1 < practice.stepsPerRound.count {
                stepIndex += 1
            } else {
                completedRounds += 1
                if currentRound < plannedRounds {
                    currentRound += 1
                    stepIndex = 0
                } else {
                    finishPractice(at: now, chained: chainedModeTitle != nil)
                    return
                }
            }

            stepStartedAt = now
            stepPausedAccumulated = 0
            lastPumpPulseSecond = -1
            let nextStep = currentStep
            breathScale = nextStep.targetScale
            triggerStepFeedback(nextStep)
        }
    }

    private func triggerStepFeedback(_ step: PranayamaStep) {
        // 1. Tactile haptics
        hapticEngine.playBreathPhase(
            isInhale: step.isInhale,
            isHold: step.isHold,
            duration: TimeInterval(step.durationSeconds)
        )

        // 2. Eyes-closed tonal / audio cues (Nāḍī Śodhana gets gentle spoken nostril cues since both hands are busy!)
        if step.isHumming {
            soundscapeEngine.playBell(.bhramariHum)
        } else if let cueID = step.voiceCueID, profile.voiceGuidanceEnabled, spokenNostrilCuesEnabled {
            soundscapeEngine.speakGuidedCue(ContentManifest.shared.cue(for: cueID, fallbackText: step.spokenCue))
        } else if step.isInhale {
            soundscapeEngine.playBell(.breathInhale)
        } else if step.isHold {
            soundscapeEngine.playBell(.breathHold)
        } else {
            soundscapeEngine.playBell(.breathExhale)
        }

        // 3. VoiceOver announcement on phase change (fixes B18)
        if UIAccessibility.isVoiceOverRunning {
            AccessibilityNotification.Announcement("\(step.spokenCue), \(step.durationSeconds) seconds").post()
        }
    }

    private func finishPractice(at now: Date, chained: Bool) {
        introAutoAdvanceTask?.cancel()
        hapticEngine.stop()
        let exactElapsed = totalActiveElapsedSeconds(at: now)

        ZenGameEngine.recordPranayamaSession(
            practice: practice,
            actualElapsedSeconds: exactElapsed,
            roundsCompleted: completedRounds,
            plannedRounds: plannedRounds,
            chainedIntoSit: chained,
            profile: profile,
            context: modelContext
        )

        if chainedModeTitle != nil {
            didCompleteChainedTransition = true
            onComplete()
        } else {
            soundscapeEngine.playBell(.closing)
            viewPhase = .finished
        }
    }
}
