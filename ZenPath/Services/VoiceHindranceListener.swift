import AVFoundation
import Foundation
import Observation
@preconcurrency import Speech
import Synchronization
import UIKit

enum SpeechPermissionState: Equatable, Sendable {
    case unknown
    case authorized
    case deniedSpeech
    case deniedMicrophone
    case onDeviceUnsupported
    case simulatorMode
}

private struct SpeechSegmentSnapshot: Sendable {
    let substring: String
    let timestamp: TimeInterval
    let duration: TimeInterval
}

private final class AtomicBoolFlag: Sendable {
    let value = Atomic<Bool>(false)
}

private final class VoiceOverObserverHolder {
    private var token: NSObjectProtocol?
    func store(_ token: NSObjectProtocol) { self.token = token }
    deinit {
        if let token {
            NotificationCenter.default.removeObserver(token)
        }
    }
}

/// Strictly 100% On-Device Eyes-Closed Voice Hindrance Listener.
/// - On iOS 26+ (real devices): prefers `SpeechAnalyzer` + `SpeechTranscriber` (on-device, no 60s cap)
/// - On iOS 18–25 (or fallback): uses `SFSpeechRecognizer` ONLY when `supportsOnDeviceRecognition == true`
///   and ALWAYS sets `requiresOnDeviceRecognition = true`. Never falls back to cloud servers.
/// - Attaches to the shared `SoundscapeEngine` inputNode (single AVAudioEngine with true AEC!)
/// - Uses `Synchronization.Atomic` for gate & timestamp (zero `@unchecked Sendable`)
/// - Mutes automatically during VoiceOver announcements and playback
/// - Never persists or transmits transcripts
@MainActor
@Observable
final class VoiceHindranceListener {
    private(set) var isListening: Bool = false
    private(set) var isMicGatedForOutput: Bool = false
    private(set) var isOnDeviceAvailable: Bool = false
    private(set) var permissionState: SpeechPermissionState = .unknown
    private(set) var permissionStatusText: String = "Private on-device voice listening is off."
    private(set) var lastDetectedSummary: String = ""
    private(set) var inputAudioLevel: Float = 0.0
    private(set) var isSimulatorEnvironment: Bool = {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }()

    var awaitingConfirmation: Bool = false
    var onEventDetected: ((VoiceDetectedEvent) -> Void)?

    private weak var audioGraph: SoundscapeEngine?
    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var recycleTask: Task<Void, Never>?
    private var rmsPollTask: Task<Void, Never>?
    private var gateReleaseTask: Task<Void, Never>?
    private var analyzerTask: Task<Void, Never>?
    private let voiceOverObserverHolder = VoiceOverObserverHolder()

    private var lastTriggerDate: Date = .distantPast
    private var gateReleasedAtAudioTime: TimeInterval = 0
    private var cycleStartedAt: Date = .distantPast
    private var processedSegmentEndTimestamp: TimeInterval = 0
    private let cooldownSeconds: TimeInterval = 5.0

    // Lock-free atomic gate (zero @unchecked Sendable!)
    private let gateAtomic = AtomicBoolFlag()

    init() {
        self.speechRecognizer = Self.resolveOnDeviceRecognizer()
        refreshAvailabilityAndPermissions()
        installVoiceOverObserver()
    }

    // MARK: - Locale & On-Device Verification (Never Hard-Codes en-US, Never Uses Cloud)

    static func resolveOnDeviceRecognizer(preferredLocale: Locale = .current) -> SFSpeechRecognizer? {
        // 1. Try user's current locale first (supports en-GB, en-AU, en-IN, en-SG, en-US, etc.)
        if let direct = SFSpeechRecognizer(locale: preferredLocale), direct.supportsOnDeviceRecognition {
            return direct
        }
        // 2. Try matching language among supported locales with on-device support
        let langCode = preferredLocale.language.languageCode?.identifier ?? "en"
        for candidate in SFSpeechRecognizer.supportedLocales() {
            if candidate.language.languageCode?.identifier == langCode,
               let rec = SFSpeechRecognizer(locale: candidate),
               rec.supportsOnDeviceRecognition {
                return rec
            }
        }
        // 3. Fallback to any English on-device locale if available
        for fallbackID in ["en-US", "en-GB", "en-AU"] {
            if let rec = SFSpeechRecognizer(locale: Locale(identifier: fallbackID)),
               rec.supportsOnDeviceRecognition {
                return rec
            }
        }
        return nil
    }

    func refreshAvailabilityAndPermissions() {
        if isSimulatorEnvironment {
            isOnDeviceAvailable = false
            permissionState = .simulatorMode
            permissionStatusText = "Simulator mode: tap Voice Guide to test spoken commands (live on-device mic runs on iPhone)."
            return
        }

        let hasOnDeviceSupport: Bool
        if #available(iOS 26.0, *) {
            hasOnDeviceSupport = SpeechTranscriber.isAvailable || (speechRecognizer?.supportsOnDeviceRecognition == true)
        } else {
            hasOnDeviceSupport = (speechRecognizer?.supportsOnDeviceRecognition == true)
        }
        isOnDeviceAvailable = hasOnDeviceSupport

        guard hasOnDeviceSupport else {
            permissionState = .onDeviceUnsupported
            permissionStatusText = "On-device speech recognition isn’t supported for this language on this iPhone, so voice listening is disabled to protect your privacy."
            return
        }

        let speechAuth = SFSpeechRecognizer.authorizationStatus()
        let micAuth = AVAudioApplication.shared.recordPermission

        switch (speechAuth, micAuth) {
        case (.authorized, .granted):
            permissionState = .authorized
            permissionStatusText = "Private: processed on this iPhone. Transcripts are never stored."
        case (.denied, _), (.restricted, _):
            permissionState = .deniedSpeech
            permissionStatusText = "Speech recognition is off. Enable it in iOS Settings > ZenPath."
        case (_, .denied):
            permissionState = .deniedMicrophone
            permissionStatusText = "Microphone access is off. Enable it in iOS Settings > ZenPath."
        default:
            permissionState = .unknown
            permissionStatusText = "Grant microphone and on-device speech access in Setup before sitting."
        }
    }

    private nonisolated static func requestSpeechAuthNonIsolated() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    private nonisolated static func startRecognitionTaskNonIsolated(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        onResult: @escaping @Sendable ([SpeechSegmentSnapshot], Bool, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let segments: [SpeechSegmentSnapshot] = result?.bestTranscription.segments.map {
                SpeechSegmentSnapshot(substring: $0.substring, timestamp: $0.timestamp, duration: $0.duration)
            } ?? []
            onResult(segments, result?.isFinal ?? false, error != nil)
        }
    }

    /// Requests Microphone + Speech Recognition explicitly BEFORE a sit (during Onboarding or Setup — fixes B16).
    func requestPermissionsUpfront() async -> Bool {
        refreshAvailabilityAndPermissions()
        if isSimulatorEnvironment { return false }
        guard isOnDeviceAvailable else { return false }

        let speechStatus = await Self.requestSpeechAuthNonIsolated()
        guard speechStatus == .authorized else {
            refreshAvailabilityAndPermissions()
            return false
        }

        let micGranted = await AVAudioApplication.requestRecordPermission()
        refreshAvailabilityAndPermissions()
        return micGranted && permissionState == .authorized
    }

    // MARK: - Mic Gating (Driven by Real Output Duration + VoiceOver)

    func suppressListening(forSeconds duration: TimeInterval) {
        gateReleaseTask?.cancel()
        setGateClosed(true)
        gateReleaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0.4, duration)))
            guard let self, !Task.isCancelled else { return }
            self.releaseGateNow()
        }
    }

    func releaseGateNow() {
        gateReleaseTask?.cancel()
        setGateClosed(false)
        gateReleasedAtAudioTime = Date().timeIntervalSince(cycleStartedAt)
    }

    private func setGateClosed(_ closed: Bool) {
        gateAtomic.value.store(closed, ordering: .relaxed)
        isMicGatedForOutput = closed
        audioGraph?.setMicGateClosed(closed)
    }

    // MARK: - Start / Stop Listening on Shared AudioGraph

    func startListening(using audioGraph: SoundscapeEngine) async {
        guard !isListening else { return }
        self.audioGraph = audioGraph
        refreshAvailabilityAndPermissions()

        guard !isSimulatorEnvironment else { return }
        guard isOnDeviceAvailable else {
            ZenLogger.speech.info("On-device speech unavailable — refusing to fall back to cloud servers")
            return
        }

        // Only start if permissions were already granted upfront (never pop system dialogs mid-sit!)
        guard permissionState == .authorized else {
            ZenLogger.speech.info("Speech/Mic permissions not yet granted; skipping live mic start mid-sit")
            return
        }

        audioGraph.configureSessionForSit(micEnabled: true, mixWithOthers: audioGraph.mixWithOtherAudio)
        isListening = true
        startRMSPolling()

        #if !targetEnvironment(simulator)
        if #available(iOS 26.0, *), SpeechTranscriber.isAvailable {
            let startedAnalyzer = await startSpeechAnalyzer(using: audioGraph)
            if startedAnalyzer {
                return
            }
        }
        #endif

        beginOnDeviceSFSpeechCycle(using: audioGraph)
    }

    func stopListening(restorePlaybackSession: Bool = true) {
        isListening = false
        recycleTask?.cancel()
        recycleTask = nil
        rmsPollTask?.cancel()
        rmsPollTask = nil
        gateReleaseTask?.cancel()
        gateReleaseTask = nil
        analyzerTask?.cancel()
        analyzerTask = nil
        teardownSFSpeechRequestOnly()
        setGateClosed(false)
        inputAudioLevel = 0

        if restorePlaybackSession {
            audioGraph?.restorePlaybackSessionAfterMicStops()
        } else {
            audioGraph?.removeMicTap()
        }
    }

    /// Simulates a spoken command (for Voice Guide sheet, Simulator, and unit tests).
    func simulateSpokenPhrase(_ phrase: String) {
        if let event = HindranceLexicon.match(in: phrase, awaitingConfirmation: awaitingConfirmation) {
            dispatchDetectedEvent(event)
        }
    }

    // MARK: - iOS 26+ SpeechAnalyzer Backend (100% On-Device, Continuous Live Audio)

    @available(iOS 26.0, *)
    private func startSpeechAnalyzer(using audioGraph: SoundscapeEngine) async -> Bool {
        let equivalent = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
        let installed = await SpeechTranscriber.installedLocales
        guard let supportedLocale = equivalent ?? installed.first else {
            return false
        }

        let transcriber = SpeechTranscriber(locale: supportedLocale, preset: .progressiveTranscription)
        let analyzer = SpeechAnalyzer(modules: [transcriber])

        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        let gateRef = gateAtomic

        guard let tapFormat = audioGraph.installMicTap(bufferHandler: { buffer, _ in
            guard !gateRef.value.load(ordering: .relaxed) else { return }
            continuation.yield(AnalyzerInput(buffer: buffer))
        }) else {
            continuation.finish()
            return false
        }

        do {
            try await analyzer.prepareToAnalyze(in: tapFormat)
            try await analyzer.start(inputSequence: stream)
        } catch {
            ZenLogger.speech.warning("SpeechAnalyzer failed to start (\(error.localizedDescription, privacy: .public)); falling back to on-device SFSpeechRecognizer")
            continuation.finish()
            audioGraph.removeMicTap()
            return false
        }

        cycleStartedAt = Date()
        processedSegmentEndTimestamp = 0

        analyzerTask = Task { @MainActor [weak self] in
            defer { continuation.finish() }
            do {
                for try await result in transcriber.results {
                    guard let self, self.isListening else { break }
                    let text = String(result.text.characters)
                    let segEnd = result.range.end.seconds
                    self.handleRecognizedSnippet(text, segmentEndTimestamp: segEnd.isFinite ? segEnd : nil)
                }
            } catch {
                ZenLogger.speech.warning("SpeechAnalyzer stream ended: \(error.localizedDescription, privacy: .public)")
            }
        }

        ZenLogger.speech.info("Started iOS 26+ on-device SpeechAnalyzer (\(supportedLocale.identifier, privacy: .public))")
        return true
    }

    // MARK: - iOS 18–25 On-Device SFSpeechRecognizer Backend (Recycles Request Only — Fixes B14 & B15)

    private func beginOnDeviceSFSpeechCycle(using audioGraph: SoundscapeEngine) {
        teardownSFSpeechRequestOnly()
        guard isListening, let recognizer = speechRecognizer,
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            permissionStatusText = "On-device speech recognizer unavailable; mic paused."
            isListening = false
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // Strictly required — NEVER fall back to Apple cloud servers (§1.3)!
        request.requiresOnDeviceRecognition = true
        request.contextualStrings = [
            "sleepy", "drowsy", "torpor", "restless", "planning", "craving", "wanting",
            "aversion", "frustrated", "doubt", "piti", "sukha", "bliss", "nimitta",
            "warmth", "blank", "dullness", "check dullness", "settled",
            "how much time", "pause sit", "resume sit", "finish sit", "help", "need to stop"
        ]

        recognitionRequest = request
        cycleStartedAt = Date()
        gateReleasedAtAudioTime = 0
        processedSegmentEndTimestamp = 0

        let gateRef = gateAtomic
        _ = audioGraph.installMicTap { buffer, _ in
            guard !gateRef.value.load(ordering: .relaxed) else { return }
            request.append(buffer)
        }

        recognitionTask = Self.startRecognitionTaskNonIsolated(recognizer: recognizer, request: request) { [weak self] segments, isFinal, hasError in
            Task { @MainActor [weak self] in
                guard let self, self.isListening else { return }
                if !segments.isEmpty {
                    self.handleSFSpeechSegments(segments)
                }
                if hasError || isFinal {
                    if self.isListening, let graph = self.audioGraph {
                        self.scheduleRequestRecycle(using: graph)
                    }
                }
            }
        }

        // Proactively recycle ONLY the recognition request every 48s without stopping the AudioGraph engine!
        recycleTask?.cancel()
        recycleTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(48))
            guard let self, !Task.isCancelled, self.isListening, let graph = self.audioGraph else { return }
            self.scheduleRequestRecycle(using: graph)
        }
    }

    private func scheduleRequestRecycle(using audioGraph: SoundscapeEngine) {
        teardownSFSpeechRequestOnly()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard let self, self.isListening else { return }
            self.beginOnDeviceSFSpeechCycle(using: audioGraph)
        }
    }

    private func teardownSFSpeechRequestOnly() {
        recycleTask?.cancel()
        recycleTask = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    // MARK: - Timestamp-Filtered Transcript Evaluation (Fixes B15)

    private func handleSFSpeechSegments(_ segments: [SpeechSegmentSnapshot]) {
        guard !gateAtomic.value.load(ordering: .relaxed) else { return }

        // Keep only segments spoken AFTER the last processed timestamp AND AFTER mic gate release
        let freshSegments = segments.filter { seg in
            let segEnd = seg.timestamp + seg.duration
            return seg.timestamp >= gateReleasedAtAudioTime && segEnd > processedSegmentEndTimestamp
        }
        guard !freshSegments.isEmpty else { return }

        let recentWindow = freshSegments.suffix(HindranceLexicon.maxUtteranceWordCount)
        let snippet = recentWindow.map(\.substring).joined(separator: " ")
        let latestEnd = recentWindow.last.map { $0.timestamp + $0.duration }

        handleRecognizedSnippet(snippet, segmentEndTimestamp: latestEnd)
    }

    private func handleRecognizedSnippet(_ snippet: String, segmentEndTimestamp: TimeInterval?) {
        guard !gateAtomic.value.load(ordering: .relaxed) else { return }

        if !awaitingConfirmation && Date().timeIntervalSince(lastTriggerDate) < cooldownSeconds {
            if let end = segmentEndTimestamp {
                processedSegmentEndTimestamp = max(processedSegmentEndTimestamp, end)
            }
            return
        }

        if let event = HindranceLexicon.match(in: snippet, awaitingConfirmation: awaitingConfirmation) {
            if let end = segmentEndTimestamp {
                processedSegmentEndTimestamp = max(processedSegmentEndTimestamp, end)
            }
            dispatchDetectedEvent(event)
        }
    }

    private func dispatchDetectedEvent(_ event: VoiceDetectedEvent) {
        lastTriggerDate = Date()
        switch event {
        case .groundingHelp:
            lastDetectedSummary = "Grounding support requested"
        case .confirmAction:
            lastDetectedSummary = "Confirmed"
        case .cancelAction:
            lastDetectedSummary = "Continuing sit"
        case .hindrance(let h, _):
            lastDetectedSummary = "Heard \(h.displayName) (\(h.paliName))"
        case .stateWhisper(let s, _):
            switch s {
            case .pitiOrWarmth: lastDetectedSummary = "Heard pīti / warmth pointer"
            case .sukhaOrBliss: lastDetectedSummary = "Heard sukha / contentment pointer"
            case .nimittaArising: lastDetectedSummary = "Heard nimitta pointer"
            case .dullnessCheck: lastDetectedSummary = "Heard clarity check"
            }
        case .markSettled:
            lastDetectedSummary = "Marked settled (Samāpajjana)"
        case .timeRemainingQuery:
            lastDetectedSummary = "Heard time check"
        case .pauseSit:
            lastDetectedSummary = "Pause requested — awaiting confirmation"
        case .resumeSit:
            lastDetectedSummary = "Resuming sit"
        case .finishSit:
            lastDetectedSummary = "Finish requested — awaiting confirmation"
        }
        onEventDetected?(event)
    }

    // MARK: - 15 Hz RMS Polling & VoiceOver Auto-Mute (§3.2 & §6.3)

    private func startRMSPolling() {
        rmsPollTask?.cancel()
        rmsPollTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.isListening {
                self.inputAudioLevel = self.audioGraph?.currentMicRMSLevel ?? 0
                try? await Task.sleep(for: .milliseconds(66)) // ~15 Hz
            }
            self?.inputAudioLevel = 0
        }
    }

    private func installVoiceOverObserver() {
        let token = NotificationCenter.default.addObserver(
            forName: UIAccessibility.announcementDidFinishNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.releaseGateNow()
            }
        }
        voiceOverObserverHolder.store(token)
    }

    /// Mutes the microphone briefly whenever VoiceOver announces text so VoiceOver never self-triggers commands.
    func announceForVoiceOver(_ message: String) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        suppressListening(forSeconds: max(2.0, Double(message.split(separator: " ").count) * 0.45))
        AccessibilityNotification.Announcement(message).post()
    }
}
