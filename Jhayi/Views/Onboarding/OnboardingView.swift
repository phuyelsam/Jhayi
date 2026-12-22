import SwiftUI

/// Calm 4-step Onboarding Flow (§9 & §11.7):
/// 1. Intention & Honest Promise (zero fake data, zero streak guilt, private on-device)
/// 2. Lineage Explorer (with studio audio preview)
/// 3. Practice Safely (optional private on-device check that adapts breathwork/sit suggestions)
/// 4. Optional Permissions (Bell alarms/notifications, On-Device Voice Mic, Apple Health)
struct OnboardingView: View {
    @Bindable var profile: UserProfile
    let soundscapeEngine: SoundscapeEngine
    let bellScheduler: BellSchedulerProtocol
    let voiceListener: VoiceHindranceListener
    let healthKitManager: HealthKitManager
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Int = 0
    @State private var isGoingBack = false
    @State private var bellEnabled = false
    @State private var voiceEnabled = false
    @State private var healthEnabled = false

    // Private on-device safety checkboxes (only used to set gentle local preferences)
    @State private var historyTraumaOrDissociation = false
    @State private var historyPsychosisOrBipolar = false
    @State private var historySeizuresOrPregnancy = false

    private let totalSteps = 4

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ZenProgressBar(value: Double(step + 1) / Double(totalSteps))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .duoReadableContainer()
                    .accessibilityElement(children: .ignore)
                    .accessibilityHidden(false)
                    .accessibilityLabel("Onboarding step \(step + 1) of \(totalSteps)")

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        switch step {
                        case 0: welcomeStep
                        case 1: lineageStep
                        case 2: safetyStep
                        default: permissionsStep
                        }
                    }
                    .padding(20)
                    .duoReadableContainer()
                }
                .id(step)
                .transition(stepTransition)

                VStack(spacing: 10) {
                    Divider().overlay(ZenTheme.cardBorder)
                    HStack(spacing: 12) {
                        if step > 0 {
                            ZenPrimaryButton(
                                title: "Back",
                                color: ZenTheme.cardBg,
                                bevelColor: ZenTheme.cardBorder,
                                textColor: ZenTheme.inkPrimary,
                                borderColor: ZenTheme.cardBorder
                            ) {
                                goTo(step - 1)
                            }
                            .frame(maxWidth: 110)
                        }

                        ZenPrimaryButton(
                            title: step == totalSteps - 1 ? "Begin Practice" : "Continue",
                            systemImage: step == totalSteps - 1 ? "moon.stars.fill" : "arrow.right"
                        ) {
                            if step == 2 {
                                applySafetyPreferences()
                            }
                            if step < totalSteps - 1 {
                                goTo(step + 1)
                            } else {
                                soundscapeEngine.narrationEngine.stop()
                                onFinish()
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    .duoReadableContainer()
                }
                .background(ZenTheme.parchmentBg.ignoresSafeArea(edges: .bottom))
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Skip") {
                        soundscapeEngine.narrationEngine.stop()
                        onFinish()
                    }
                    .font(ZenTheme.font(.callout, weight: .bold))
                    .foregroundStyle(ZenTheme.inkSecondary)
                }
            }
            .onAppear {
                // Hydrate existing safety preferences when revisiting Onboarding from Profile (fixes F4)
                historyTraumaOrDissociation = profile.preferGentleGroundedSits
                historySeizuresOrPregnancy = profile.avoidBreathHoldsAndHighEnergy && !profile.preferGentleGroundedSits
            }
        }
    }

    private var stepTransition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .move(edge: isGoingBack ? .leading : .trailing).combined(with: .opacity),
            removal: .move(edge: isGoingBack ? .trailing : .leading).combined(with: .opacity)
        )
    }

    private func goTo(_ newStep: Int) {
        isGoingBack = newStep < step
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.82)) {
            step = newStep
        }
    }

    /// Zenny introduces each step in a speech bubble.
    private func zennyIntroduces(title: String, detail: String) -> some View {
        ZennySays(greets: false, glanceTrigger: step) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(ZenTheme.font(.title3, weight: .heavy))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(detail)
                    .font(ZenTheme.font(.subheadline, weight: .medium))
                    .foregroundStyle(ZenTheme.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Step 0: Welcome & Honest Principles

    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 6) {
                Text("Hi, I’m Zenny. Let’s sit together.")
                    .font(ZenTheme.font(.title3, weight: .heavy))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                    .padding(.bottom, 14 + 12)
                    .background(
                        ZenSpeechBubbleShape(tail: .bottom)
                            .fill(ZenTheme.cardBg)
                            .strokeBorder(ZenTheme.cardBorder, lineWidth: 2)
                    )
                ZennyMascotView(mood: .idle, size: 190, isInteractive: true, greetsOnAppear: true)
            }
            .frame(maxWidth: .infinity)

            Text("Welcome to Jhayi")
                .font(ZenTheme.font(.largeTitle, weight: .heavy))
                .foregroundStyle(ZenTheme.inkPrimary)
                .accessibilityAddTraits(.isHeader)

            Text("Jhāyī (Pāli) — one who practices jhāna and abides in stillness. An eyes-closed companion for Early Buddhist concentration practice — honest, lineage-aware, and private by design.")
                .font(ZenTheme.font(.body, weight: .medium))
                .foregroundStyle(ZenTheme.inkSecondary)

            ZenCard {
                VStack(alignment: .leading, spacing: 14) {
                    principleRow(icon: "lock.shield.fill", title: "Private on your iPhone", detail: "No account, no analytics, no cloud voice transcripts. Export or delete anytime.")
                    principleRow(icon: "bell.badge.fill", color: ZenTheme.tranquilBlue, title: "Built for eyes-closed sits", detail: "System-backed end bells, true-black night screen, headphone presses, and optional on-device whispers.")
                    principleRow(icon: "leaf.fill", color: ZenTone.stage(2).fill, title: "Calm rhythm, no streak guilt", detail: "Rest days are welcome. Readiness follows traditional mastery (vasī), never shortcuts.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - Step 1: Lineage Explorer

    private var lineageStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            zennyIntroduces(
                title: "Choose a lineage",
                detail: "Lineages genuinely describe jhāna differently, from lighter sutta-style absorption to deep stillness. Pick one to start. You can switch anytime."
            )

            ForEach(JhanaLineage.allCases) { lineage in
                let chosen = profile.selectedLineage == lineage
                ZenCard(padding: 14, backgroundColor: chosen ? ZenTheme.cardTinted : ZenTheme.cardBg) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Button {
                                profile.selectedLineage = lineage
                            } label: {
                                HStack(spacing: 8) {
                                    ZenIconBadge(systemImage: lineage.icon, color: ZenTheme.tone(lineage.accentColorName).fill)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(lineage.displayName)
                                            .font(ZenTheme.font(.headline, weight: .bold))
                                            .foregroundStyle(ZenTheme.inkPrimary)
                                        Text(lineage.teachers)
                                            .font(ZenTheme.font(.caption, weight: .semibold))
                                            .foregroundStyle(ZenTheme.ink(lineage.accentColorName))
                                    }
                                    Spacer()
                                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                        .font(ZenTheme.font(.title2, weight: .bold))
                                        .foregroundStyle(chosen ? ZenTheme.actionInk : ZenTheme.cardBorder)
                                }
                            }
                            .buttonStyle(.plain)
                        }

                        Text(lineage.doorwaySummary)
                            .font(ZenTheme.font(.footnote, weight: .medium))
                            .foregroundStyle(ZenTheme.inkSecondary)

                        Button {
                            soundscapeEngine.previewGuidedCue(
                                ContentManifest.shared.cue(for: lineage.introVoiceCueID),
                                guide: profile.selectedVoiceGuide,
                                volume: profile.chimeAndVoiceVolume
                            )
                        } label: {
                            Label("Preview voice guidance", systemImage: "play.circle.fill")
                                .font(ZenTheme.font(.caption, weight: .bold))
                                .foregroundStyle(ZenTheme.actionInk)
                                .frame(minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Text("Inspired by the publicly available teachings of these teachers; Jhayi is independent and not affiliated with or endorsed by them.")
                .font(ZenTheme.font(.caption, weight: .medium))
                .foregroundStyle(ZenTheme.inkMuted)
        }
    }

    // MARK: - Step 2: Practice Safely (§9 #1)

    private var safetyStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            zennyIntroduces(
                title: "Practice safely",
                detail: "Three optional questions, so I can suggest what suits you. Your answers stay on this device."
            )

            Text("Concentration practice is generally gentle, yet research shows meditation can occasionally bring intense energy, anxiety, or disorientation.")
                .font(ZenTheme.font(.subheadline, weight: .medium))
                .foregroundStyle(ZenTheme.inkSecondary)

            ZenCard {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle(isOn: $historyTraumaOrDissociation) {
                        Text("History of trauma, PTSD, or dissociation")
                            .font(ZenTheme.font(.subheadline, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                    }
                    .tint(ZenTheme.primaryAction)

                    Divider()

                    Toggle(isOn: $historyPsychosisOrBipolar) {
                        Text("History of psychosis or bipolar episodes")
                            .font(ZenTheme.font(.subheadline, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                    }
                    .tint(ZenTheme.primaryAction)

                    Divider()

                    Toggle(isOn: $historySeizuresOrPregnancy) {
                        Text("Currently pregnant, or history of seizures or uncontrolled high blood pressure")
                            .font(ZenTheme.font(.subheadline, weight: .semibold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                    }
                    .tint(ZenTheme.primaryAction)
                }
            }

            if historyTraumaOrDissociation || historyPsychosisOrBipolar || historySeizuresOrPregnancy {
                ZenCard(backgroundColor: ZenTheme.cardWarm) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Gentle Adaptations Enabled", systemImage: "heart.text.square.fill")
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(ZenTheme.lineageAmber)
                        Text("We will highlight gentle, non-retention breathwork, recommend shorter or eyes-open grounding sits, and keep the “Need Grounding” button within reach during every sit. Consider practicing alongside a qualified teacher or clinician.")
                            .font(ZenTheme.font(.footnote, weight: .medium))
                            .foregroundStyle(ZenTheme.inkPrimary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Text("Jhayi is a meditation practice tool — not medical advice, therapy, or clinical treatment. If you experience distressing symptoms, please stop practicing and consult a qualified clinician.")
                .font(ZenTheme.font(.caption, weight: .medium))
                .foregroundStyle(ZenTheme.inkMuted)
        }
    }

    // MARK: - Step 3: Optional Permissions (Explained First, Never Sprung Mid-Sit — B16)

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            zennyIntroduces(
                title: "A few helpers",
                detail: "Every permission is optional. Enable only what serves your sit. You can change any of these later in Profile or iOS Settings."
            )

            permissionCard(
                icon: "bell.badge.fill",
                tone: .green,
                title: "Reliable End Bell",
                subtitle: "Lets iOS ring your singing bowl bell even if your screen locks or Jhayi goes to the background.",
                isEnabled: bellEnabled,
                buttonTitle: bellEnabled ? "Enabled" : "Enable End Bell"
            ) {
                Task {
                    bellEnabled = await bellScheduler.requestAuthorization()
                }
            }

            permissionCard(
                icon: "mic.fill",
                tone: .blue,
                title: "On-Device Voice Whispers",
                subtitle: voiceListener.isOnDeviceAvailable
                    ? "Whisper a hindrance (like “sleepy”) eyes-closed to hear a gentle spoken pointer. Processed strictly on this iPhone; transcripts are never stored."
                    : voiceListener.permissionStatusText,
                isEnabled: voiceEnabled,
                buttonTitle: voiceEnabled ? "Enabled" : "Enable On-Device Mic",
                disabled: !voiceListener.isOnDeviceAvailable && !voiceListener.isSimulatorEnvironment
            ) {
                Task {
                    let granted = await voiceListener.requestPermissionsUpfront()
                    voiceEnabled = granted
                    profile.voiceListeningEnabledByDefault = granted
                }
            }

            permissionCard(
                icon: "heart.fill",
                tone: .alert,
                title: "Apple Health Mindful Minutes",
                subtitle: "Write-only: logs your true active sit intervals to Apple Health. Jhayi never reads your Health records.",
                isEnabled: healthEnabled,
                buttonTitle: healthEnabled ? "Connected" : "Connect Apple Health",
                disabled: !healthKitManager.isAvailable
            ) {
                Task {
                    let granted = await healthKitManager.requestAuthorization()
                    healthEnabled = granted
                    profile.healthKitSyncEnabled = granted
                }
            }
        }
    }

    private func applySafetyPreferences() {
        profile.preferGentleGroundedSits = historyTraumaOrDissociation || historyPsychosisOrBipolar
        profile.avoidBreathHoldsAndHighEnergy = historySeizuresOrPregnancy || historyTraumaOrDissociation || historyPsychosisOrBipolar
    }

    private func principleRow(icon: String, color: Color = ZenTheme.primaryAction, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZenIconBadge(systemImage: icon, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(ZenTheme.font(.subheadline, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                Text(detail)
                    .font(ZenTheme.font(.footnote, weight: .medium))
                    .foregroundStyle(ZenTheme.inkSecondary)
            }
        }
    }

    private func permissionCard(
        icon: String,
        tone: ZenTone,
        title: String,
        subtitle: String,
        isEnabled: Bool,
        buttonTitle: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        ZenCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    ZenIconBadge(systemImage: icon, color: tone.fill)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(ZenTheme.font(.headline, weight: .bold))
                            .foregroundStyle(ZenTheme.inkPrimary)
                        Text(subtitle)
                            .font(ZenTheme.font(.footnote, weight: .medium))
                            .foregroundStyle(ZenTheme.inkSecondary)
                    }
                }
                Button(action: action) {
                    Text(buttonTitle)
                        .font(ZenTheme.font(.subheadline, weight: .bold))
                        .foregroundStyle(isEnabled ? ZenTheme.actionInk : (disabled ? ZenTheme.inkSecondary : .white))
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(ZenChunkyButtonStyle(
                    fill: isEnabled ? ZenTheme.cardTinted : (disabled ? ZenTheme.subtleSurface : tone.fill),
                    lip: isEnabled || disabled ? ZenTheme.cardBorder : tone.lip,
                    radius: 14,
                    depth: 4
                ))
                .disabled(isEnabled || disabled)
            }
        }
    }
}
