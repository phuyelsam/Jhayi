import SwiftData
import SwiftUI
import UIKit

enum ZenTab: String, CaseIterable, Identifiable, Hashable {
    case path = "Path"
    case cushion = "Cushion"
    case breathLab = "Breath Lab"
    case journal = "Journal"
    case profile = "Profile"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .path: return "map.fill"
        case .cushion: return "moon.stars.fill"
        case .breathLab: return "wind"
        case .journal: return "book.pages.fill"
        case .profile: return "person.crop.circle.fill"
        }
    }
}

private enum ActiveFullScreenModal: Identifiable {
    case sit(JhanaSitConfig)
    case pranayama(PranayamaPractice, rounds: Int)

    var id: String {
        switch self {
        case .sit(let config): return "sit-\(config.id.uuidString)"
        case .pranayama(let practice, let rounds): return "pranayama-\(practice.id)-\(rounds)"
        }
    }
}

struct RootTabView: View {
    let storageRecoveryNotice: String?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    /// Only fetch UserProfile at the root — child tabs own their own focused queries (§3.7).
    @Query private var profiles: [UserProfile]

    @State private var selectedTab: ZenTab = .path
    @State private var activeModal: ActiveFullScreenModal?
    @State private var pendingSitAfterModalDismiss: JhanaSitConfig?
    @State private var showOnboarding: Bool = false

    // Shared long-lived services
    @State private var soundscapeEngine = SoundscapeEngine()
    @State private var hapticEngine = HapticBreathEngine()
    @State private var healthKitManager = HealthKitManager()
    @State private var bellScheduler = SystemBellScheduler()
    @State private var voicePermissionProbe = VoiceHindranceListener()
    @State private var sitSetupModel = SitSetupModel()

    // Crash recovery & storage warning alerts
    @State private var recoveredDraft: SessionDraft?
    @State private var showRecoveryAlert: Bool = false
    @State private var activeStorageWarning: String?

    private let draftStore = FileSessionDraftStore()

    var body: some View {
        Group {
            if let profile = profiles.first {
                TabView(selection: $selectedTab) {
                    Tab("Path", systemImage: ZenTab.path.systemImage, value: ZenTab.path) {
                        PathHomeView(
                            profile: profile,
                            soundscapeEngine: soundscapeEngine,
                            voiceListener: voicePermissionProbe,
                            onBeginSit: { config in
                                activeModal = .sit(config)
                            },
                            onJumpToTab: { tab in
                                selectedTab = tab
                            }
                        )
                    }

                    Tab("Cushion", systemImage: ZenTab.cushion.systemImage, value: ZenTab.cushion) {
                        CushionSetupView(
                            profile: profile,
                            setupModel: sitSetupModel,
                            voiceListener: voicePermissionProbe,
                            onBeginSit: { config in
                                activeModal = .sit(config)
                            }
                        )
                    }

                    Tab("Breath Lab", systemImage: ZenTab.breathLab.systemImage, value: ZenTab.breathLab) {
                        BreathLabView(
                            profile: profile,
                            onLaunchPranayama: { practice, rounds in
                                activeModal = .pranayama(practice, rounds: rounds)
                            },
                            onLaunchPrepAndSit: { practice in
                                activeModal = .sit(JhanaSitConfig(
                                    stage: profile.activeStage,
                                    lineage: profile.selectedLineage,
                                    durationMinutes: profile.activeStage.defaultSitMinutes,
                                    guidanceDensity: profile.preferredGuidance,
                                    closingCueEnabled: profile.closingCueEnabled,
                                    intervalBell: profile.intervalBell,
                                    soundscape: profile.preferredSoundscape,
                                    voiceListeningEnabled: profile.voiceListeningEnabledByDefault,
                                    preSitPranayama: practice
                                ))
                            }
                        )
                    }

                    Tab("Journal", systemImage: ZenTab.journal.systemImage, value: ZenTab.journal) {
                        JournalAndInsightsView(
                            profile: profile,
                            healthKitManager: healthKitManager,
                            onJumpToCushion: { selectedTab = .cushion }
                        )
                    }

                    Tab("Profile", systemImage: ZenTab.profile.systemImage, value: ZenTab.profile) {
                        ProfileView(
                            profile: profile,
                            healthKitManager: healthKitManager,
                            soundscapeEngine: soundscapeEngine,
                            bellScheduler: bellScheduler,
                            voiceListener: voicePermissionProbe,
                            onOpenOnboarding: { showOnboarding = true }
                        )
                    }
                }
                .tabViewStyle(.sidebarAdaptable)
                .tint(ZenTheme.primaryAction)
                .fullScreenCover(item: $activeModal, onDismiss: {
                    if let nextSit = pendingSitAfterModalDismiss {
                        pendingSitAfterModalDismiss = nil
                        activeModal = .sit(nextSit)
                    }
                }) { modal in
                    switch modal {
                    case .sit(let config):
                        ActiveSessionFlowView(
                            config: config,
                            profile: profile,
                            soundscapeEngine: soundscapeEngine,
                            hapticEngine: hapticEngine,
                            healthKitManager: healthKitManager,
                            bellScheduler: bellScheduler
                        )
                    case .pranayama(let practice, let rounds):
                        PranayamaSessionView(
                            practice: practice,
                            plannedRounds: rounds,
                            profile: profile,
                            soundscapeEngine: soundscapeEngine,
                            hapticEngine: hapticEngine,
                            onChainIntoJhanaSit: {
                                pendingSitAfterModalDismiss = JhanaSitConfig(
                                    stage: profile.activeStage,
                                    lineage: profile.selectedLineage,
                                    durationMinutes: profile.activeStage.defaultSitMinutes,
                                    guidanceDensity: profile.preferredGuidance,
                                    closingCueEnabled: profile.closingCueEnabled,
                                    intervalBell: profile.intervalBell,
                                    soundscape: profile.preferredSoundscape,
                                    voiceListeningEnabled: profile.voiceListeningEnabledByDefault,
                                    preSitPranayama: nil
                                )
                                activeModal = nil
                            },
                            onComplete: { activeModal = nil },
                            onCancel: { activeModal = nil }
                        )
                    }
                }
                .fullScreenCover(isPresented: $showOnboarding) {
                    OnboardingView(
                        profile: profile,
                        soundscapeEngine: soundscapeEngine,
                        bellScheduler: bellScheduler,
                        voiceListener: voicePermissionProbe,
                        healthKitManager: healthKitManager,
                        onFinish: {
                            profile.hasCompletedOnboarding = true
                            _ = ZenGameEngine.saveContext(modelContext, operation: "onboarding-complete")
                            showOnboarding = false
                        }
                    )
                }
                .onAppear {
                    handleProfileAppeared(profile)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        refreshDayAndPermissions(profile: profile)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                    refreshDayAndPermissions(profile: profile)
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    refreshDayAndPermissions(profile: profile)
                }
                .alert(
                    "Unfinished Sit Found",
                    isPresented: $showRecoveryAlert,
                    presenting: recoveredDraft
                ) { draft in
                    Button("Save Sit (\(DurationFormatter.honestShort(seconds: draft.elapsedAtSave)))") {
                        Task {
                            await ZenGameEngine.saveRecoveredDraft(
                                draft,
                                profile: profile,
                                context: modelContext,
                                healthKit: healthKitManager
                            )
                            draftStore.clear()
                            recoveredDraft = nil
                        }
                    }
                    Button("Discard", role: .destructive) {
                        draftStore.clear()
                        recoveredDraft = nil
                    }
                } message: { draft in
                    Text("You had been sitting in \(draft.stage.shortTitle) for \(DurationFormatter.honestShort(seconds: draft.elapsedAtSave)) when Jhayi closed. Would you like to save this sit to your journal?")
                }
                .alert(
                    "Storage Recovery Notice",
                    isPresented: Binding(
                        get: { activeStorageWarning != nil },
                        set: { if !$0 { activeStorageWarning = nil } }
                    )
                ) {
                    Button("OK") { activeStorageWarning = nil }
                } message: {
                    Text(activeStorageWarning ?? "")
                }
            } else {
                ZStack {
                    ZenTheme.parchmentBg.ignoresSafeArea()
                    VStack(spacing: 14) {
                        ZennyMascotView(mood: .meditating, size: 112, showCloud: true)
                        Text("Preparing your cushion…")
                            .font(ZenTheme.font(.headline, weight: .bold))
                            .foregroundStyle(ZenTheme.inkSecondary)
                    }
                }
            }
        }
        .onAppear {
            if let notice = storageRecoveryNotice {
                activeStorageWarning = notice
            }
            if let err = ZenGameEngine.bootstrapIfNeeded(context: modelContext) {
                activeStorageWarning = err
            }
        }
    }

    private func handleProfileAppeared(_ profile: UserProfile) {
        refreshDayAndPermissions(profile: profile)

        let skipOnboarding = ProcessInfo.processInfo.arguments.contains("-ZPSkipOnboarding")
        if !profile.hasCompletedOnboarding && !skipOnboarding {
            showOnboarding = true
        }

        // Check for crash recovery draft (>= 60 seconds active)
        if let draft = draftStore.load() {
            if draft.elapsedAtSave >= 60 {
                recoveredDraft = draft
                showRecoveryAlert = true
            } else {
                draftStore.clear()
            }
        }
    }

    private func refreshDayAndPermissions(profile: UserProfile) {
        _ = ZenGameEngine.refreshForCurrentDay(profile: profile, context: modelContext)
        healthKitManager.refreshAuthorizationStatus()
        if profile.healthKitSyncEnabled && !healthKitManager.isAuthorized {
            profile.healthKitSyncEnabled = false
            _ = ZenGameEngine.saveContext(modelContext, operation: "sync-healthkit-toggle")
        }
        voicePermissionProbe.refreshAvailabilityAndPermissions()
    }
}
