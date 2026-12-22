import Foundation
import HealthKit
import Observation
import SwiftData
import UIKit

/// Configuration passed into the Eyes-Closed Jhāna Cushion flow.
struct JhanaSitConfig: Identifiable, Hashable, Sendable {
    let id: UUID
    let stage: JhanaStage
    let lineage: JhanaLineage
    let durationMinutes: Int
    let guidanceDensity: GuidanceDensity
    let closingCueEnabled: Bool
    let intervalBell: IntervalBellSchedule
    let soundscape: AmbientSoundscape
    let voiceListeningEnabled: Bool
    let preSitPranayama: PranayamaPractice?
    /// Vasī Lab: Vuṭṭhāna emergence practice (no target bell; safety bell 10 min after target).
    let emergencePracticeMode: Bool
    /// Set for a sit from the guided first week, whose own lines replace the lineage's cues.
    let guidedDay: FirstWeekDay?

    init(
        id: UUID = UUID(),
        stage: JhanaStage,
        lineage: JhanaLineage,
        durationMinutes: Int,
        guidanceDensity: GuidanceDensity,
        closingCueEnabled: Bool = false,
        intervalBell: IntervalBellSchedule = .none,
        soundscape: AmbientSoundscape,
        voiceListeningEnabled: Bool,
        preSitPranayama: PranayamaPractice? = nil,
        emergencePracticeMode: Bool = false,
        guidedDay: FirstWeekDay? = nil
    ) {
        self.id = id
        self.stage = stage
        self.lineage = lineage
        self.durationMinutes = max(1, durationMinutes)
        self.guidanceDensity = guidanceDensity
        self.closingCueEnabled = closingCueEnabled
        self.intervalBell = intervalBell
        self.soundscape = soundscape
        self.voiceListeningEnabled = voiceListeningEnabled
        self.preSitPranayama = preSitPranayama
        self.emergencePracticeMode = emergencePracticeMode
        self.guidedDay = guidedDay
    }

    /// A sit from the guided first week. It belongs to the first stage, whichever stage the meditator has chosen.
    init(guidedDay: FirstWeekDay, profile: UserProfile) {
        self.init(
            stage: .foundation,
            lineage: profile.selectedLineage,
            durationMinutes: FirstWeekDay.minutes,
            guidanceDensity: .openingAndSparse,
            soundscape: profile.preferredSoundscape,
            voiceListeningEnabled: profile.voiceListeningEnabledByDefault,
            guidedDay: guidedDay
        )
    }

    var title: String { guidedDay?.sitTitle ?? stage.shortTitle }
}

enum PauseReason: Equatable, Sendable {
    case userRequested
    case audioInterruption
}

enum PendingVoiceConfirmation: Equatable, Sendable {
    case pause
    case finish
}

enum SitPhase: Equatable {
    case preparing(PranayamaPractice)
    case sitting
    case paused(PauseReason)
    case emerging
    case grounding
    case reflecting
    case summary(SessionCompletionOutcome)
}

/// Single domain owner for the entire Eyes-Closed Sit lifecycle (§3.3).
/// - Wall-clock `SessionClock` (accurate across backgrounding, phone calls, and suspensions)
/// - Data-driven `CueScheduler` honoring `GuidanceDensity` & `IntervalBellSchedule`
/// - System-guaranteed end bell via `BellSchedulerProtocol` (AlarmKit / Time-Sensitive Notification)
/// - Periodic crash-recovery `SessionDraft` saving every 15 seconds
/// - Voice confirmation flow (5s timeout) before pausing or ending a sit
/// - AirPods remote commands, interruption handling, Vasī Lab timers, and grounding safety path
@MainActor
@Observable
final class SessionController {
    let config: JhanaSitConfig
    let curriculum: JhanaStageCurriculum
    let protocolPlan: StageProtocolPlan

    private(set) var phase: SitPhase
    private(set) var clock: SessionClock
    private(set) var isMicEnabled: Bool
    private(set) var activeBannerMessage: String
    private(set) var hindranceCounts: [HindranceCategory: Int] = [:]
    private(set) var spokenTriggersCount: Int = 0
    private(set) var timeToSettleSeconds: Int?
    private(set) var emergenceOffsetSeconds: Int?
    private(set) var pendingConfirmation: PendingVoiceConfirmation?
    private(set) var isNightBlackoutActive: Bool = false
    private(set) var completedActiveSeconds: Int = 0

    let voiceListener: VoiceHindranceListener

    private let soundscapeEngine: SoundscapeEngine
    private let hapticEngine: HapticBreathEngine
    private let bellScheduler: BellSchedulerProtocol
    private let draftStore: SessionDraftStoreProtocol
    private let clockProvider: ClockProvider
    private let nightBlackoutEnabled: Bool

    private var scheduler: CueScheduler
    private var interruptionBeganAt: Date?
    private var lastDraftSavedAt: Date = .distantPast
    private var lastInteractionAt: Date
    private var confirmationTimeoutTask: Task<Void, Never>?
    private var emergenceAdvanceTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var groundingFollowUpTask: Task<Void, Never>?
    private var startedFromPrepBridge: Bool = false
    /// The last scheduled line, kept so that pausing in the middle of one does not lose it.
    private var lastLine: (cue: GuidedVoiceCue, duration: TimeInterval, endsAt: TimeInterval)?

    init(
        config: JhanaSitConfig,
        soundscapeEngine: SoundscapeEngine,
        hapticEngine: HapticBreathEngine,
        voiceListener: VoiceHindranceListener = VoiceHindranceListener(),
        bellScheduler: BellSchedulerProtocol = SystemBellScheduler(),
        draftStore: SessionDraftStoreProtocol = FileSessionDraftStore(),
        clockProvider: ClockProvider = SystemClock(),
        nightBlackoutEnabled: Bool = true
    ) {
        self.config = config
        self.curriculum = CurriculumCatalog.curriculum(for: config.stage)
        self.protocolPlan = curriculum.protocolFor(lineage: config.lineage)
        self.soundscapeEngine = soundscapeEngine
        self.hapticEngine = hapticEngine
        self.voiceListener = voiceListener
        self.bellScheduler = bellScheduler
        self.draftStore = draftStore
        self.clockProvider = clockProvider
        self.nightBlackoutEnabled = nightBlackoutEnabled

        let now = clockProvider.now
        let plannedSec = TimeInterval(max(60, config.durationMinutes * 60))
        self.clock = SessionClock(startedAt: now, plannedDuration: plannedSec)
        self.isMicEnabled = config.voiceListeningEnabled
        self.lastInteractionAt = now
        self.activeBannerMessage = "Close your eyes gently and place your phone beside your cushion."

        self.scheduler = Self.makeScheduler(config: config, plan: protocolPlan, plannedDuration: plannedSec, fromPrepBridge: false)

        if let prep = config.preSitPranayama {
            self.phase = .preparing(prep)
        } else {
            self.phase = .sitting
        }
    }

    private static func makeScheduler(
        config: JhanaSitConfig,
        plan: StageProtocolPlan,
        plannedDuration: TimeInterval,
        fromPrepBridge: Bool
    ) -> CueScheduler {
        if let day = config.guidedDay { return CueScheduler(guidedDay: day) }
        return CueScheduler(
            protocolPlan: plan,
            plannedDuration: plannedDuration,
            guidanceDensity: config.guidanceDensity,
            closingCueEnabled: config.closingCueEnabled,
            intervalBell: config.intervalBell,
            startedFromPrepBridge: fromPrepBridge
        )
    }

    // MARK: - Live Wall-Clock Accessors

    func elapsedSeconds(at date: Date? = nil) -> Int {
        Int(clock.elapsed(at: date ?? clockProvider.now))
    }

    func remainingSeconds(at date: Date? = nil) -> Int {
        Int(ceil(clock.remaining(at: date ?? clockProvider.now)))
    }

    var minimumQualifyingSeconds: Int {
        RewardPolicy.minimumQualifyingSeconds(plannedDurationSeconds: Int(clock.plannedDuration))
    }

    var hasReachedMinimumEffort: Bool {
        elapsedSeconds() >= minimumQualifyingSeconds
    }

    // MARK: - Sit Lifecycle

    func startIfSitting(profile: UserProfile) {
        if case .sitting = phase {
            beginEyesClosedSit(profile: profile, fromPrepBridge: false)
        }
    }

    func completePreSitPrepAndBeginSit(profile: UserProfile) {
        startedFromPrepBridge = true
        phase = .sitting
        beginEyesClosedSit(profile: profile, fromPrepBridge: true)
    }

    private func beginEyesClosedSit(profile: UserProfile, fromPrepBridge: Bool) {
        let now = clockProvider.now
        let plannedSec = TimeInterval(max(60, config.durationMinutes * 60))
        clock = SessionClock(startedAt: now, plannedDuration: plannedSec)
        lastInteractionAt = now
        isNightBlackoutActive = false
        hindranceCounts = [:]
        spokenTriggersCount = 0
        timeToSettleSeconds = nil
        emergenceOffsetSeconds = nil

        scheduler = Self.makeScheduler(config: config, plan: protocolPlan, plannedDuration: plannedSec, fromPrepBridge: fromPrepBridge)
        lastLine = nil

        hapticEngine.isEnabled = profile.hapticsEnabled
        soundscapeEngine.ambientVolume = profile.ambientVolume
        soundscapeEngine.chimeAndVoiceVolume = profile.chimeAndVoiceVolume
        // Choosing a guided sit is asking to be spoken to, even with spoken guidance turned off elsewhere.
        soundscapeEngine.voiceGuidanceEnabled = profile.voiceGuidanceEnabled || config.guidedDay != nil
        soundscapeEngine.activeVoiceGuide = profile.selectedVoiceGuide
        soundscapeEngine.mixWithOtherAudio = profile.mixWithOtherAudio

        // Wire single-engine output gating, system audio events, and AirPods remote commands
        soundscapeEngine.onOutputPlaybackStarted = { [weak self] duration in
            self?.voiceListener.suppressListening(forSeconds: duration)
        }
        soundscapeEngine.onOutputPlaybackEnded = { [weak self] in
            self?.voiceListener.releaseGateNow()
        }
        soundscapeEngine.onSystemAudioEvent = { [weak self] event in
            self?.handleSystemAudioEvent(event)
        }
        soundscapeEngine.onRemoteHeadphoneCommand = { [weak self] command in
            self?.handleRemoteHeadphoneCommand(command)
        }
        voiceListener.onEventDetected = { [weak self] event in
            self?.handleVoiceEvent(event)
        }

        soundscapeEngine.configureSessionForSit(
            micEnabled: isMicEnabled,
            mixWithOthers: profile.mixWithOtherAudio
        )
        refreshScheduledGuidanceHold(elapsed: 0)
        soundscapeEngine.start(soundscape: config.soundscape)
        soundscapeEngine.playBell(.opening)
        startHeartbeat()
        updateNowPlayingAndIdleTimer()

        if config.guidanceDensity == .bellsOnly {
            activeBannerMessage = config.emergencePracticeMode
                ? "Vuṭṭhāna emergence practice — emerge when your resolved time feels complete (safety bell +10 min)."
                : "Silent cushion — gentle bells mark the opening and closing."
        }

        if isMicEnabled {
            Task { [weak self] in
                guard let self else { return }
                await self.voiceListener.startListening(using: self.soundscapeEngine)
                self.updateNowPlayingAndIdleTimer()
            }
        }

        // Schedule system-guaranteed end bell (AlarmKit on iOS 26+ or Time-Sensitive Notification)
        let bellDelay = config.emergencePracticeMode ? (plannedSec + 600) : plannedSec
        Task { [weak self] in
            guard let self else { return }
            await self.bellScheduler.scheduleEndBell(after: bellDelay, stageTitle: self.config.title)
        }

        persistDraft(now: now)
    }

    // MARK: - Periodic Wall-Clock Evaluation (Driven by the Controller, NOT by a View!)

    /// Ticks once a second for as long as a sit is open. SwiftUI stops updating views when the phone locks,
    /// so the sit itself has to own this or spoken guidance and interval bells go quiet.
    private func startHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                self.evaluateTick()
            }
        }
    }

    /// Keeps the audio engine (and so the app) running behind a locked screen only while
    /// something audible is still to come. After the last cue, the system end bell takes over.
    private func refreshScheduledGuidanceHold(elapsed: TimeInterval) {
        let voiceAudible = soundscapeEngine.voiceGuidanceEnabled && soundscapeEngine.chimeAndVoiceVolume > 0.05
        soundscapeEngine.holdsEngineForScheduledGuidance = scheduler.hasUpcomingAudibleEvent(
            after: elapsed,
            voiceAudible: voiceAudible
        )
    }

    func evaluateTick(at date: Date? = nil) {
        let now = date ?? clockProvider.now
        guard case .sitting = phase else { return }

        let elapsed = clock.elapsed(at: now)

        // 1. Night-sit true-black screen fade after 10s without touch
        if nightBlackoutEnabled && !isNightBlackoutActive && now.timeIntervalSince(lastInteractionAt) >= 10.0 {
            isNightBlackoutActive = true
        }

        // 2. Crash recovery draft every 15s
        if now.timeIntervalSince(lastDraftSavedAt) >= 15.0 {
            persistDraft(now: now)
        }

        // 3. Data-driven scheduled voice cues & interval bells
        let due = scheduler.dueEvents(at: elapsed)
        for event in due {
            switch event.kind {
            case .voiceCue(let cueID):
                let cue = ContentManifest.shared.cue(for: cueID)
                activeBannerMessage = cue.text
                let duration = soundscapeEngine.speakGuidedCue(cue)
                lastLine = (cue, duration, elapsed + duration)
            case .intervalBell:
                soundscapeEngine.playBell(.interval)
            }
        }
        refreshScheduledGuidanceHold(elapsed: elapsed)

        // 4. Completion check
        if config.emergencePracticeMode {
            // In Vuṭṭhāna practice, allow sitting up to safety bell (+10 min past target)
            if elapsed >= clock.plannedDuration + 600 {
                completeEmergencePractice(at: now.addingTimeInterval(clock.plannedDuration + 600 - elapsed))
            }
        } else if elapsed >= clock.plannedDuration {
            // If the app was suspended past the end, credit the planned sit, not the time until the phone was unlocked.
            let overtime = elapsed - clock.plannedDuration
            beginGentleEmergence(at: now.addingTimeInterval(-overtime), playClosingBell: overtime < 5)
        }
    }

    func registerUserInteraction() {
        lastInteractionAt = clockProvider.now
        if isNightBlackoutActive {
            isNightBlackoutActive = false
        }
    }

    func handleScenePhaseChange(_ scenePhase: ScenePhaseSnapshot) {
        switch scenePhase {
        case .background, .inactive:
            if case .sitting = phase {
                persistDraft(now: clockProvider.now)
            }
        case .active:
            evaluateTick(at: clockProvider.now)
        }
    }

    enum ScenePhaseSnapshot {
        case active, inactive, background
    }

    // MARK: - Pause / Resume (Keeps Lightweight Voice Resume Alive — Fixes B11!)

    func pauseSit(reason: PauseReason = .userRequested) {
        guard case .sitting = phase else { return }
        let now = clockProvider.now
        clock.pause(at: now)
        phase = .paused(reason)
        cancelPendingConfirmation()
        soundscapeEngine.pause()

        if reason == .audioInterruption {
            interruptionBeganAt = now
            activeBannerMessage = "Paused by an audio interruption — tap Resume or say “resume sit” when ready."
            voiceListener.stopListening(restorePlaybackSession: false)
        } else {
            activeBannerMessage = "Sit paused — tap Resume or say “resume sit” when ready."
            // Keep lightweight command listening active when user-paused so voice can resume! (B11)
        }

        Task { await bellScheduler.cancelEndBell() }
        persistDraft(now: now)
        updateNowPlayingAndIdleTimer()
    }

    func resumeSit() {
        guard case .paused = phase else { return }
        let now = clockProvider.now
        clock.resume(at: now)
        interruptionBeganAt = nil
        phase = .sitting
        lastInteractionAt = now
        activeBannerMessage = "Returning gently to stillness."

        soundscapeEngine.start(soundscape: config.soundscape)
        repeatInterruptedLine(elapsed: clock.elapsed(at: now))
        if isMicEnabled && !voiceListener.isListening {
            Task { [weak self] in
                guard let self else { return }
                await self.voiceListener.startListening(using: self.soundscapeEngine)
            }
        }

        let remaining = clock.remaining(at: now)
        let bellDelay = config.emergencePracticeMode ? max(5, remaining + 600) : remaining
        if bellDelay >= 5 {
            Task { [weak self] in
                guard let self else { return }
                await self.bellScheduler.scheduleEndBell(after: bellDelay, stageTitle: self.config.title)
            }
        }
        updateNowPlayingAndIdleTimer()
    }

    /// Says a line again if the pause cut it short, unless that would run into the next one.
    private func repeatInterruptedLine(elapsed: TimeInterval) {
        guard let line = lastLine, elapsed < line.endsAt else { return }
        let end = elapsed + line.duration
        let nextStart = scheduler.events.first { $0.fireAtSeconds > elapsed }?.fireAtSeconds ?? clock.plannedDuration
        guard end + 1 < nextStart else { return }
        activeBannerMessage = line.cue.text
        soundscapeEngine.speakGuidedCue(line.cue)
        lastLine = (line.cue, line.duration, end)
    }

    func togglePause() {
        switch phase {
        case .sitting: pauseSit(reason: .userRequested)
        case .paused: resumeSit()
        default: break
        }
    }

    func toggleMic() {
        isMicEnabled.toggle()
        if isMicEnabled {
            Task { [weak self] in
                guard let self else { return }
                await self.voiceListener.startListening(using: self.soundscapeEngine)
                self.updateNowPlayingAndIdleTimer()
            }
        } else {
            voiceListener.stopListening(restorePlaybackSession: true)
            updateNowPlayingAndIdleTimer()
        }
    }

    // MARK: - Vasī Lab Markers (Samāpajjana & Vuṭṭhāna)

    func markSettled() {
        guard case .sitting = phase else { return }
        let elapsed = elapsedSeconds()
        if timeToSettleSeconds == nil {
            timeToSettleSeconds = elapsed
            hapticEngine.playNotingTap()
            activeBannerMessage = "Settled noted at \(DurationFormatter.honestShort(seconds: elapsed)) (Samāpajjana)."
        }
    }

    func completeEmergencePractice(at date: Date? = nil) {
        let now = date ?? clockProvider.now
        let elapsed = Int(clock.elapsed(at: now))
        emergenceOffsetSeconds = elapsed - Int(clock.plannedDuration)
        beginGentleEmergence(at: now)
    }

    // MARK: - Safety Grounding Path (§9 #2)

    func triggerGroundingSupport() {
        heartbeatTask?.cancel()
        soundscapeEngine.holdsEngineForScheduledGuidance = false
        cancelPendingConfirmation()
        emergenceAdvanceTask?.cancel()
        clock.pause(at: clockProvider.now)
        completedActiveSeconds = elapsedSeconds()
        voiceListener.stopListening(restorePlaybackSession: true)
        Task { await bellScheduler.cancelEndBell() }
        phase = .grounding
        isNightBlackoutActive = false

        let groundingCue = ContentManifest.shared.cue(for: "safety_grounding")
        activeBannerMessage = groundingCue.text
        soundscapeEngine.narrationEngine.stop()
        let duration = speakSupport(groundingCue)
        updateNowPlayingAndIdleTimer()

        // Someone still on this screen a little later hears that they have not been left alone.
        groundingFollowUpTask?.cancel()
        groundingFollowUpTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration + 25))
            guard let self, !Task.isCancelled, case .grounding = self.phase else { return }
            self.speakSupport(ContentManifest.shared.cue(for: "safety_grounding_followup"))
        }
    }

    /// Grounding is always spoken. Someone who asks for help should hear it even if they turned guidance off for quiet sits.
    @discardableResult
    private func speakSupport(_ cue: GuidedVoiceCue) -> TimeInterval {
        soundscapeEngine.previewGuidedCue(
            cue,
            guide: soundscapeEngine.activeVoiceGuide,
            volume: soundscapeEngine.chimeAndVoiceVolume
        )
    }

    // MARK: - Gentle Emergence & Finishing (§10)

    func finishSitEarlyToReview() {
        let now = clockProvider.now
        if config.emergencePracticeMode && emergenceOffsetSeconds == nil {
            emergenceOffsetSeconds = Int(clock.elapsed(at: now)) - Int(clock.plannedDuration)
        }
        beginGentleEmergence(at: now, immediateToReview: true)
    }

    private func beginGentleEmergence(at now: Date, immediateToReview: Bool = false, playClosingBell: Bool = true) {
        heartbeatTask?.cancel()
        soundscapeEngine.holdsEngineForScheduledGuidance = false
        cancelPendingConfirmation()
        clock.pause(at: now)
        completedActiveSeconds = Int(clock.elapsed(at: now))
        voiceListener.stopListening(restorePlaybackSession: true)
        Task { await bellScheduler.cancelEndBell() }
        isNightBlackoutActive = false

        if playClosingBell {
            soundscapeEngine.playBell(.closing)
        }
        hapticEngine.playGentleCompletion()
        updateNowPlayingAndIdleTimer()

        if immediateToReview {
            phase = .reflecting
        } else {
            // Calm emergence screen before reflection (zero confetti, zero loud chords!)
            phase = .emerging
        }
    }

    func proceedFromEmergenceToReflection() {
        emergenceAdvanceTask?.cancel()
        groundingFollowUpTask?.cancel()
        phase = .reflecting
    }

    func saveReflection(
        clarity: ClarityQuality,
        factors: [JhanaFactorTag],
        readinessSigns: [ReadinessSign],
        vasiMasteries: [VasiMastery],
        notes: String,
        stateOfMindValence: Double?,
        stateOfMindLabels: [HKStateOfMind.Label],
        profile: UserProfile,
        context: ModelContext,
        healthKit: HealthStoreProtocol
    ) async {
        let now = clockProvider.now
        let activeIntervals = clock.activeDateIntervals(endingAt: now)
        let exactElapsed = completedActiveSeconds > 0 ? completedActiveSeconds : Int(clock.elapsed(at: now))
        let pausedSec = Int(clock.totalPaused(at: now))
        let plannedSec = Int(clock.plannedDuration)
        let resolvedCompleted = exactElapsed >= plannedSec - 30

        let outcome = await ZenGameEngine.recordCompletedSit(
            stage: config.stage,
            lineage: config.lineage,
            title: config.title,
            actualActiveSeconds: exactElapsed,
            plannedDurationSeconds: plannedSec,
            pausedSeconds: pausedSec,
            activeIntervals: activeIntervals,
            clarityQuality: clarity,
            factorTags: factors,
            readinessSigns: readinessSigns,
            vasiMasteries: vasiMasteries,
            hindranceCounts: hindranceCounts,
            spokenVoiceTriggersCount: spokenTriggersCount,
            preSitPranayamaName: config.preSitPranayama?.title,
            soundscape: soundscapeEngine.currentSoundscape,
            notes: notes,
            timeToSettleSeconds: timeToSettleSeconds,
            resolvedDurationCompleted: resolvedCompleted,
            emergenceOffsetSeconds: emergenceOffsetSeconds,
            stateOfMindValence: stateOfMindValence,
            stateOfMindLabels: stateOfMindLabels,
            profile: profile,
            context: context,
            healthKit: healthKit,
            clock: clockProvider
        )

        draftStore.clear()
        phase = .summary(outcome)
    }

    func cleanupAndDiscard(clearDraft: Bool = true) {
        heartbeatTask?.cancel()
        heartbeatTask = nil
        soundscapeEngine.holdsEngineForScheduledGuidance = false
        confirmationTimeoutTask?.cancel()
        emergenceAdvanceTask?.cancel()
        groundingFollowUpTask?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
        voiceListener.stopListening(restorePlaybackSession: false)
        soundscapeEngine.onOutputPlaybackStarted = nil
        soundscapeEngine.onOutputPlaybackEnded = nil
        soundscapeEngine.onSystemAudioEvent = nil
        soundscapeEngine.onRemoteHeadphoneCommand = nil
        soundscapeEngine.stop()
        hapticEngine.stop()
        Task { await bellScheduler.cancelEndBell() }
        if clearDraft {
            draftStore.clear()
        }
    }

    // MARK: - Voice Event & Confirmation Handling (§8.2 & B10/B11)

    func handleVoiceEvent(_ event: VoiceDetectedEvent) {
        // While paused, ONLY allow resume, finish, time check, confirmation, or grounding!
        if case .paused = phase {
            switch event {
            case .resumeSit:
                resumeSit()
            case .finishSit:
                requestVoiceConfirmation(.finish)
            case .confirmAction:
                executePendingConfirmation()
            case .cancelAction:
                cancelPendingConfirmation(announce: true)
            case .timeRemainingQuery:
                announceTimeRemaining()
            case .groundingHelp:
                triggerGroundingSupport()
            default:
                return
            }
            return
        }

        guard case .sitting = phase else { return }

        switch event {
        case .groundingHelp:
            triggerGroundingSupport()

        case .confirmAction:
            executePendingConfirmation()

        case .cancelAction:
            cancelPendingConfirmation(announce: true)

        case .hindrance(let hindrance, _):
            spokenTriggersCount += 1
            hindranceCounts[hindrance, default: 0] += 1
            hapticEngine.playNotingTap()
            soundscapeEngine.playBell(.noting)
            let cue = hindrance.antidoteCue(for: config.lineage)
            activeBannerMessage = "\(hindrance.paliName): \(cue.text)"
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                self?.soundscapeEngine.speakGuidedCue(cue)
            }

        case .stateWhisper(let whisper, _):
            spokenTriggersCount += 1
            hapticEngine.playNotingTap()
            let cue = whisper.guidedCue
            activeBannerMessage = cue.text
            soundscapeEngine.speakGuidedCue(cue)

        case .markSettled:
            spokenTriggersCount += 1
            markSettled()

        case .timeRemainingQuery:
            spokenTriggersCount += 1
            announceTimeRemaining()

        case .pauseSit:
            requestVoiceConfirmation(.pause)

        case .resumeSit:
            break

        case .finishSit:
            requestVoiceConfirmation(.finish)
        }
    }

    private func requestVoiceConfirmation(_ action: PendingVoiceConfirmation) {
        pendingConfirmation = action
        voiceListener.awaitingConfirmation = true
        let cue = ContentManifest.shared.cue(for: action == .finish ? "ask_finish" : "ask_pause")
        activeBannerMessage = cue.text
        let promptDuration = soundscapeEngine.speakGuidedCue(cue)

        confirmationTimeoutTask?.cancel()
        confirmationTimeoutTask = Task { @MainActor [weak self] in
            // The mic is closed while the prompt plays, so the time to answer starts after it.
            try? await Task.sleep(for: .seconds(max(6.5, promptDuration + 5)))
            guard let self, !Task.isCancelled, self.pendingConfirmation == action else { return }
            self.cancelPendingConfirmation(announce: false)
        }
    }

    func executePendingConfirmation() {
        guard let pending = pendingConfirmation else { return }
        cancelPendingConfirmation(announce: false)
        switch pending {
        case .pause:
            pauseSit(reason: .userRequested)
        case .finish:
            finishSitEarlyToReview()
        }
    }

    func cancelPendingConfirmation(announce: Bool = false) {
        confirmationTimeoutTask?.cancel()
        confirmationTimeoutTask = nil
        pendingConfirmation = nil
        voiceListener.awaitingConfirmation = false
        if announce {
            activeBannerMessage = "Continuing in stillness."
        }
    }

    private func announceTimeRemaining() {
        let rem = remainingSeconds()
        let mins = max(1, Int(ceil(Double(rem) / 60.0)))
        let cue = Self.timeLeftCue(minutes: mins)
        activeBannerMessage = cue.text
        soundscapeEngine.speakGuidedCue(cue)
    }

    /// Recorded for each of the last ten minutes, and for every fifth minute before that.
    static func timeLeftCue(minutes: Int) -> GuidedVoiceCue {
        let spoken = minutes <= 10 ? minutes : Int((Double(minutes) / 5).rounded()) * 5
        return ContentManifest.shared.cue(
            for: String(format: "time_left_%02d", spoken),
            fallbackText: "About \(spoken) minutes left."
        )
    }

    // MARK: - System Audio Events & AirPods Presses (§1.5, §1.6, §8.4)

    private func handleSystemAudioEvent(_ event: AudioSystemEvent) {
        switch event {
        case .interruptionBegan:
            if case .sitting = phase {
                pauseSit(reason: .audioInterruption)
            }
        case .interruptionEnded(let shouldResume):
            if case .paused(.audioInterruption) = phase {
                let pausedDur = interruptionBeganAt.map { clockProvider.now.timeIntervalSince($0) } ?? 999
                if shouldResume && pausedDur < 30.0 {
                    resumeSit()
                }
            }
        case .headphonesDisconnected:
            activeBannerMessage = "Headphones disconnected — narration paused; your end bell remains scheduled."
        case .engineConfigurationChanged, .mediaServicesReset:
            if case .sitting = phase {
                soundscapeEngine.start(soundscape: config.soundscape)
            }
        }
    }

    private func handleRemoteHeadphoneCommand(_ command: RemoteHeadphoneCommand) {
        switch command {
        case .singlePress:
            if case .paused = phase {
                resumeSit()
            } else if case .sitting = phase {
                // "I'm drifting" -> plays lineage's gentle cue for returning to the object (§8.4)
                let cue = ContentManifest.shared.cue(for: config.lineage.returnToObjectCueID)
                activeBannerMessage = cue.text
                soundscapeEngine.speakGuidedCue(cue)
            }
        case .doublePress:
            announceTimeRemaining()
        case .triplePress:
            togglePause()
        }
    }

    // MARK: - Idle Timer, Now Playing & Draft Persistence

    private func updateNowPlayingAndIdleTimer() {
        let isSittingActive: Bool
        if case .sitting = phase { isSittingActive = true } else { isSittingActive = false }

        // Only keep screen awake if live mic capture is active (when mic is off, let iPhone lock — bell is guaranteed by system!)
        UIApplication.shared.isIdleTimerDisabled = isSittingActive && isMicEnabled && voiceListener.isListening

        soundscapeEngine.updateNowPlaying(
            stageTitle: config.title,
            lineageName: config.lineage.shortBadge,
            plannedDuration: clock.plannedDuration,
            elapsed: clock.elapsed(at: clockProvider.now),
            isPaused: !isSittingActive
        )
    }

    private func persistDraft(now: Date) {
        lastDraftSavedAt = now
        let draft = SessionDraft(
            id: config.id,
            stage: config.stage,
            lineage: config.lineage,
            guidanceDensity: config.guidanceDensity,
            soundscape: config.soundscape,
            clock: clock,
            hindranceCounts: hindranceCounts,
            spokenTriggersCount: spokenTriggersCount,
            preSitPranayamaName: config.preSitPranayama?.title,
            timeToSettleSeconds: timeToSettleSeconds,
            emergencePracticeMode: config.emergencePracticeMode,
            savedAt: now
        )
        draftStore.save(draft)
    }
}
