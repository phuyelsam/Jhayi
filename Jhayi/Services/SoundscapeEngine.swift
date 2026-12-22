import Accelerate
import AVFoundation
import Foundation
import MediaPlayer
import Observation
import Synchronization

enum AudioSystemEvent: Equatable, Sendable {
    case interruptionBegan
    case interruptionEnded(shouldResume: Bool)
    case headphonesDisconnected
    case engineConfigurationChanged
    case mediaServicesReset
}

enum RemoteHeadphoneCommand: Equatable, Sendable {
    case singlePress  // "I'm drifting" / return cue or resume
    case doublePress  // Time remaining
    case triplePress  // Pause / resume
}

/// Lock-free atomic bridge between the main actor and the real-time audio render/input threads.
/// Zero `@unchecked Sendable` and zero locks on real-time audio callbacks!
private final class RealtimeAudioControl: Sendable {
    // 0 = silence, 1 = singingBowl, 2 = forestRain, 3 = oceanBreeze
    let soundscapeCode = Atomic<Int>(0)
    let generation = Atomic<Int>(0)
    // Stores Float bitPattern for lock-free mic RMS reporting (polled by UI at ~15 Hz)
    let micRMSBits = Atomic<UInt32>(0)
    let micGateClosed = Atomic<Bool>(false)

    static func code(for scape: AmbientSoundscape) -> Int {
        switch scape {
        case .silence: return 0
        case .singingBowl: return 1
        case .forestRain: return 2
        case .oceanBreeze: return 3
        }
    }
}

/// Isolated stereo DSP state touched exclusively inside the AVAudioSourceNode render callback.
private final class StereoAmbientDSP {
    var activeCode: Int = 0
    var previousCode: Int = 0
    var seenGeneration: Int = 0
    var crossfadeRemaining: Int = 0
    var crossfadeTotal: Int = 1

    // Oscillator phases (L/R stereo width)
    var phase1L: Double = 0
    var phase2L: Double = 0
    var phase3L: Double = 0
    var phase1R: Double = 0.4
    var lfoPhase: Double = 0

    // Independent stereo pink noise Paul Kellet filter banks (L & R)
    var bL0 = 0.0, bL1 = 0.0, bL2 = 0.0, bL3 = 0.0, bL4 = 0.0, bL5 = 0.0, bL6 = 0.0
    var bR0 = 0.0, bR1 = 0.0, bR2 = 0.0, bR3 = 0.0, bR4 = 0.0, bR5 = 0.0, bR6 = 0.0

    // Organic rain droplet resonator state
    var dropEnvL = 0.0, dropPhaseL = 0.0, dropFreqL = 1400.0
    var dropEnvR = 0.0, dropPhaseR = 0.0, dropFreqR = 1750.0

    var rngL: UInt64 = 0x5EED_CAFE_1234_5678
    var rngR: UInt64 = 0x9E37_79B9_7F4A_7C15

    @inline(__always)
    func nextWhite(rng: inout UInt64) -> Double {
        var x = rng
        x ^= x >> 12
        x ^= x << 25
        x ^= x >> 27
        rng = x
        let value = x &* 2685821657736338717
        let normalized = Double(value & 0xFFFF_FFFF) / Double(UInt32.max)
        return normalized * 2.0 - 1.0
    }

    @inline(__always)
    func nextPinkLeft() -> Double {
        let w = nextWhite(rng: &rngL)
        bL0 = 0.99886 * bL0 + w * 0.0555179
        bL1 = 0.99332 * bL1 + w * 0.0750759
        bL2 = 0.96900 * bL2 + w * 0.1538520
        bL3 = 0.86650 * bL3 + w * 0.3104856
        bL4 = 0.55000 * bL4 + w * 0.5329522
        bL5 = -0.7616 * bL5 - w * 0.0168980
        let pink = bL0 + bL1 + bL2 + bL3 + bL4 + bL5 + bL6 + w * 0.5362
        bL6 = w * 0.115926
        return pink * 0.055
    }

    @inline(__always)
    func nextPinkRight() -> Double {
        let w = nextWhite(rng: &rngR)
        bR0 = 0.99886 * bR0 + w * 0.0555179
        bR1 = 0.99332 * bR1 + w * 0.0750759
        bR2 = 0.96900 * bR2 + w * 0.1538520
        bR3 = 0.86650 * bR3 + w * 0.3104856
        bR4 = 0.55000 * bR4 + w * 0.5329522
        bR5 = -0.7616 * bR5 - w * 0.0168980
        let pink = bR0 + bR1 + bR2 + bR3 + bR4 + bR5 + bR6 + w * 0.5362
        bR6 = w * 0.115926
        return pink * 0.055
    }

    @inline(__always)
    func sample(for code: Int, dt: Double) -> (Double, Double) {
        switch code {
        case 0: // Silence
            return (0.0, 0.0)

        case 1: // Stereo Singing Bowl harmonic drone
            phase1L += 2.0 * .pi * 216.0 * dt
            phase1R += 2.0 * .pi * 216.4 * dt // subtle warm stereo beating
            phase2L += 2.0 * .pi * 324.0 * dt
            phase3L += 2.0 * .pi * 432.5 * dt
            lfoPhase += 2.0 * .pi * 0.15 * dt
            let shimmer = 0.65 + 0.35 * sin(lfoPhase)
            let common = sin(phase2L) * 0.042 + sin(phase3L) * 0.026
            let l = (sin(phase1L) * 0.105 + common) * shimmer
            let r = (sin(phase1R) * 0.105 + common) * shimmer
            return (l, r)

        case 2: // Layered Stereo Forest Rain + gentle random droplets
            let pL = nextPinkLeft()
            let pR = nextPinkRight()
            lfoPhase += 2.0 * .pi * 0.11 * dt
            let breezeL = 0.78 + 0.22 * sin(lfoPhase)
            let breezeR = 0.78 + 0.22 * sin(lfoPhase + 0.7)

            // Occasional subtle soft droplets on foliage
            if dropEnvL < 0.001 && nextWhite(rng: &rngL) > 0.9994 {
                dropEnvL = 0.10
                dropFreqL = 1100.0 + abs(nextWhite(rng: &rngL)) * 1200.0
                dropPhaseL = 0
            }
            if dropEnvR < 0.001 && nextWhite(rng: &rngR) > 0.9994 {
                dropEnvR = 0.10
                dropFreqR = 1100.0 + abs(nextWhite(rng: &rngR)) * 1200.0
                dropPhaseR = 0
            }
            let dropL = sin(dropPhaseL) * dropEnvL
            let dropR = sin(dropPhaseR) * dropEnvR
            dropPhaseL += 2.0 * .pi * dropFreqL * dt
            dropPhaseR += 2.0 * .pi * dropFreqR * dt
            dropEnvL *= 0.9965
            dropEnvR *= 0.9965

            return (pL * breezeL * 0.44 + dropL, pR * breezeR * 0.44 + dropR)

        case 3: // Stereo Ocean Breeze
            let pL = nextPinkLeft()
            let pR = nextPinkRight()
            lfoPhase += 2.0 * .pi * 0.095 * dt
            let swellL = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(lfoPhase), 2.0)
            let swellR = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(lfoPhase + 0.35), 2.0)
            phase1L += 2.0 * .pi * 108.0 * dt
            let warmBed = sin(phase1L) * 0.020
            return (pL * swellL * 0.52 + warmBed, pR * swellR * 0.52 + warmBed)

        default:
            return (0.0, 0.0)
        }
    }

    @inline(__always)
    func wrapPhases() {
        let limit = 2.0 * .pi * 1000.0
        let tau = 2.0 * .pi
        if phase1L > limit { phase1L.formTruncatingRemainder(dividingBy: tau) }
        if phase1R > limit { phase1R.formTruncatingRemainder(dividingBy: tau) }
        if phase2L > limit { phase2L.formTruncatingRemainder(dividingBy: tau) }
        if phase3L > limit { phase3L.formTruncatingRemainder(dividingBy: tau) }
        if lfoPhase > limit { lfoPhase.formTruncatingRemainder(dividingBy: tau) }
        if dropPhaseL > limit { dropPhaseL.formTruncatingRemainder(dividingBy: tau) }
        if dropPhaseR > limit { dropPhaseR.formTruncatingRemainder(dividingBy: tau) }
    }
}

/// Pure Swift Sendable stereo PCM sample buffers synthesized off the main thread.
private struct StereoWaveData: Sendable {
    let left: [Float]
    let right: [Float]
}

private struct RawBellBank: Sendable {
    let sampleRate: Double
    let openingBowl: StereoWaveData
    let intervalBowl: StereoWaveData
    let closingBowl: StereoWaveData
    let notingPop: StereoWaveData
    let inhaleChime: StereoWaveData
    let holdChime: StereoWaveData
    let exhaleChime: StereoWaveData
    let bhramariHum: StereoWaveData
}

@MainActor
private struct PreRenderedBells {
    let sampleRate: Double
    let openingBowl: AVAudioPCMBuffer
    let intervalBowl: AVAudioPCMBuffer
    let closingBowl: AVAudioPCMBuffer
    let notingPop: AVAudioPCMBuffer
    let inhaleChime: AVAudioPCMBuffer
    let holdChime: AVAudioPCMBuffer
    let exhaleChime: AVAudioPCMBuffer
    let bhramariHum: AVAudioPCMBuffer

    init?(from raw: RawBellBank) {
        guard let opening = Self.toBuffer(raw.openingBowl, sampleRate: raw.sampleRate),
              let interval = Self.toBuffer(raw.intervalBowl, sampleRate: raw.sampleRate),
              let closing = Self.toBuffer(raw.closingBowl, sampleRate: raw.sampleRate),
              let pop = Self.toBuffer(raw.notingPop, sampleRate: raw.sampleRate),
              let inhale = Self.toBuffer(raw.inhaleChime, sampleRate: raw.sampleRate),
              let hold = Self.toBuffer(raw.holdChime, sampleRate: raw.sampleRate),
              let exhale = Self.toBuffer(raw.exhaleChime, sampleRate: raw.sampleRate),
              let hum = Self.toBuffer(raw.bhramariHum, sampleRate: raw.sampleRate) else {
            return nil
        }
        self.sampleRate = raw.sampleRate
        self.openingBowl = opening
        self.intervalBowl = interval
        self.closingBowl = closing
        self.notingPop = pop
        self.inhaleChime = inhale
        self.holdChime = hold
        self.exhaleChime = exhale
        self.bhramariHum = hum
    }

    private static func toBuffer(_ wave: StereoWaveData, sampleRate: Double) -> AVAudioPCMBuffer? {
        let count = AVAudioFrameCount(wave.left.count)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { return nil }
        buffer.frameLength = count
        if let l = buffer.floatChannelData?[0], let r = buffer.floatChannelData?[1] {
            wave.left.withUnsafeBufferPointer { src in
                if let base = src.baseAddress { l.update(from: base, count: wave.left.count) }
            }
            wave.right.withUnsafeBufferPointer { src in
                if let base = src.baseAddress { r.update(from: base, count: wave.right.count) }
            }
        }
        return buffer
    }
}

/// Owns NotificationCenter observer tokens and removes them automatically on deallocation.
private final class NotificationTokenHolder {
    private var tokens: [NSObjectProtocol] = []
    func store(_ token: NSObjectProtocol) { tokens.append(token) }
    deinit {
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
    }
}

/// Unified single-engine AudioGraph (sole owner of `AVAudioSession`, soundscape, bells, narration, mic tap,
/// voice-processing AEC, ambience ducking, system audio notifications, and AirPods remote commands).
@MainActor
@Observable
final class SoundscapeEngine {
    var currentSoundscape: AmbientSoundscape = .silence {
        didSet {
            guard currentSoundscape != oldValue else { return }
            control.soundscapeCode.store(RealtimeAudioControl.code(for: currentSoundscape), ordering: .relaxed)
            control.generation.wrappingAdd(1, ordering: .releasing)
            if currentSoundscape != .silence && isSessionConfiguredForSit {
                ensureEngineRunning()
            } else {
                evaluateEngineIdleState()
            }
        }
    }

    var ambientVolume: Double = 0.35 {
        didSet { applyAmbientGain() }
    }

    var chimeAndVoiceVolume: Double = 0.85 {
        didSet {
            let clamped = Float(max(0, min(1, chimeAndVoiceVolume)))
            chimeMixer.outputVolume = clamped
            voiceMixer.outputVolume = clamped
        }
    }

    var voiceGuidanceEnabled: Bool = true
    var activeVoiceGuide: MeditationVoiceGuide = .mayaWarmFemale
    var mixWithOtherAudio: Bool = false

    /// Set by the sit while spoken cues or interval bells are still to come, so a silent sit
    /// is not suspended by iOS before it can play them. Cleared after the last one.
    var holdsEngineForScheduledGuidance: Bool = false {
        didSet {
            guard oldValue, !holdsEngineForScheduledGuidance else { return }
            evaluateEngineIdleState()
        }
    }
    private(set) var isMicCaptureActive: Bool = false
    private(set) var isRunning: Bool = false

    let narrationEngine: StudioNarrationService

    var onSystemAudioEvent: ((AudioSystemEvent) -> Void)?
    var onRemoteHeadphoneCommand: ((RemoteHeadphoneCommand) -> Void)?
    var onOutputPlaybackStarted: ((TimeInterval) -> Void)?
    var onOutputPlaybackEnded: (() -> Void)?

    private var engine = AVAudioEngine()
    private var ambientMixer = AVAudioMixerNode()
    private var chimeMixer = AVAudioMixerNode()
    private var voiceMixer = AVAudioMixerNode()
    private var chimePlayer = AVAudioPlayerNode()
    private var narrationPlayer = AVAudioPlayerNode()
    private var ambientSourceNode: AVAudioSourceNode?
    private var isGraphConfigured = false
    private var isVoiceProcessingActive = false
    private var isSessionConfiguredForSit = false
    private var lastConfiguredMicEnabled: Bool?
    private var lastConfiguredMixWithOthers: Bool?
    private var isDuckedForVoice = false
    private var activeSampleRate: Double = 48_000.0
    private var graphSampleRate: Double = 48_000.0
    private var lastNarrationFormat: AVAudioFormat?
    private var bells: PreRenderedBells?
    private var bellPrepTask: Task<Void, Never>?
    private var silenceAutoStopTask: Task<Void, Never>?
    private let observerHolder = NotificationTokenHolder()
    private var remoteCommandsInstalled = false
    private var narrationPlaybackToken: UInt64 = 0

    private let control = RealtimeAudioControl()

    /// Live mic RMS level read lock-free by the UI at ~15 Hz (zero per-buffer MainActor Tasks!).
    var currentMicRMSLevel: Float {
        let bits = control.micRMSBits.load(ordering: .relaxed)
        return Float(bitPattern: bits)
    }

    init(narrationEngine: StudioNarrationService = StudioNarrationService()) {
        self.narrationEngine = narrationEngine
        setupNarrationBridge()
        installSystemAudioObservers()
        preRenderBellsInBackground(sampleRate: 48_000.0)
    }

    // MARK: - Unified Narration Bridge (True AEC + Ducking + Exact Completion)

    private func setupNarrationBridge() {
        narrationEngine.filePlaybackHandler = { [weak self] url, volume, completion in
            guard let self else { return nil }
            return self.playNarrationFile(url: url, volume: volume, onFinished: completion)
        }

        narrationEngine.onSpeechStateChanged = { [weak self] speaking in
            guard let self else { return }
            self.setAmbienceDucked(speaking)
            if !speaking {
                self.onOutputPlaybackEnded?()
                self.evaluateEngineIdleState()
            }
        }
    }

    // MARK: - Single Owner Audio Session Management

    func configureSessionForSit(micEnabled: Bool, mixWithOthers: Bool) {
        let needsSessionUpdate = !isSessionConfiguredForSit
            || lastConfiguredMicEnabled != micEnabled
            || lastConfiguredMixWithOthers != mixWithOthers

        self.isMicCaptureActive = micEnabled
        self.mixWithOtherAudio = mixWithOthers

        guard needsSessionUpdate else { return }
        let session = AVAudioSession.sharedInstance()

        do {
            if micEnabled {
                var options: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .allowBluetoothA2DP]
                if #available(iOS 26.0, *) {
                    options.insert(.bluetoothHighQualityRecording)
                }
                if mixWithOthers {
                    options.insert(.mixWithOthers)
                }
                // Never use .voiceChat or .allowBluetoothHFP — preserves full audio fidelity!
                try session.setCategory(.playAndRecord, mode: .default, options: options)
            } else {
                let options: AVAudioSession.CategoryOptions = mixWithOthers ? [.mixWithOthers] : []
                try session.setCategory(.playback, mode: .default, options: options)
            }
            try session.setActive(true)
            isSessionConfiguredForSit = true
            lastConfiguredMicEnabled = micEnabled
            lastConfiguredMixWithOthers = mixWithOthers

            let hwRate = session.sampleRate > 0 ? session.sampleRate : 48_000.0
            if abs(hwRate - activeSampleRate) > 1.0 {
                rebuildEngineForSampleRate(hwRate)
            }

            configureVoiceProcessing(enabled: micEnabled)
            if !mixWithOthers {
                installRemoteCommandsIfNeeded()
            } else {
                removeRemoteCommands()
            }
        } catch {
            ZenLogger.audio.error("Failed to configure audio session: \(error.localizedDescription, privacy: .public)")
        }
    }

    func restorePlaybackSessionAfterMicStops() {
        isMicCaptureActive = false
        removeMicTap()
        configureVoiceProcessing(enabled: false)
        configureSessionForSit(micEnabled: false, mixWithOthers: mixWithOtherAudio)
    }

    private func configureVoiceProcessing(enabled: Bool) {
        guard isVoiceProcessingActive != enabled else { return }
        let wasRunning = engine.isRunning
        if wasRunning { engine.stop() }

        #if !targetEnvironment(simulator)
        do {
            try engine.inputNode.setVoiceProcessingEnabled(enabled)
            isVoiceProcessingActive = enabled
            ZenLogger.audio.info("Voice processing AEC set to \(enabled, privacy: .public)")
        } catch {
            isVoiceProcessingActive = false
            ZenLogger.audio.warning("Could not set voice processing: \(error.localizedDescription, privacy: .public)")
        }
        #else
        isVoiceProcessingActive = false
        #endif

        if wasRunning {
            ensureEngineRunning()
        }
    }

    // MARK: - Single Engine Graph Setup (Hardware Sample Rate, Stereo, Lock-Free)

    /// Constructed in a `nonisolated` factory so Swift 6 NEVER inserts a `@MainActor` executor
    /// assertion on CoreAudio's real-time render thread!
    private nonisolated static func makeAmbientSourceNode(
        format: AVAudioFormat,
        sampleRate sr: Double,
        control ctl: RealtimeAudioControl
    ) -> AVAudioSourceNode {
        let dsp = StereoAmbientDSP()
        dsp.activeCode = ctl.soundscapeCode.load(ordering: .relaxed)
        dsp.seenGeneration = ctl.generation.load(ordering: .acquiring)
        let crossfadeSamples = max(1, Int(sr * 1.4))

        return AVAudioSourceNode(format: format) { isSilence, _, frameCount, audioBufferList -> OSStatus in
            let targetCode = ctl.soundscapeCode.load(ordering: .relaxed)
            let gen = ctl.generation.load(ordering: .acquiring)

            if gen != dsp.seenGeneration || targetCode != dsp.activeCode {
                dsp.previousCode = dsp.activeCode
                dsp.activeCode = targetCode
                dsp.seenGeneration = gen
                dsp.crossfadeTotal = crossfadeSamples
                dsp.crossfadeRemaining = crossfadeSamples
            }

            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            if dsp.activeCode == 0 && dsp.crossfadeRemaining == 0 {
                isSilence.pointee = true
                for buf in abl {
                    if let data = buf.mData {
                        memset(data, 0, Int(buf.mDataByteSize))
                    }
                }
                return noErr
            }

            isSilence.pointee = false
            let dt = 1.0 / sr
            let leftPtr = abl.count > 0 ? abl[0].mData?.assumingMemoryBound(to: Float.self) : nil
            let rightPtr = abl.count > 1 ? abl[1].mData?.assumingMemoryBound(to: Float.self) : nil

            for frame in 0..<Int(frameCount) {
                var (l, r) = dsp.sample(for: dsp.activeCode, dt: dt)

                if dsp.crossfadeRemaining > 0 {
                    let (oldL, oldR) = dsp.sample(for: dsp.previousCode, dt: dt)
                    let progress = 1.0 - (Double(dsp.crossfadeRemaining) / Double(dsp.crossfadeTotal))
                    l = oldL * (1.0 - progress) + l * progress
                    r = oldR * (1.0 - progress) + r * progress
                    dsp.crossfadeRemaining -= 1
                }

                dsp.wrapPhases()
                leftPtr?[frame] = Float(max(-0.85, min(0.85, l)))
                rightPtr?[frame] = Float(max(-0.85, min(0.85, r)))
            }
            return noErr
        }
    }

    private func setupGraphIfNeeded() {
        guard !isGraphConfigured else { return }
        let sr = activeSampleRate > 0 ? activeSampleRate : 48_000.0
        graphSampleRate = sr
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else { return }

        let source = Self.makeAmbientSourceNode(format: format, sampleRate: sr, control: control)

        ambientSourceNode = source
        engine.attach(source)
        engine.attach(ambientMixer)
        engine.attach(chimePlayer)
        engine.attach(chimeMixer)
        engine.attach(narrationPlayer)
        engine.attach(voiceMixer)

        engine.connect(source, to: ambientMixer, format: format)
        engine.connect(ambientMixer, to: engine.mainMixerNode, format: format)

        engine.connect(chimePlayer, to: chimeMixer, format: format)
        engine.connect(chimeMixer, to: engine.mainMixerNode, format: format)

        // narrationPlayer connects with nil format so AVAudioEngine automatically adapts file formats
        engine.connect(narrationPlayer, to: voiceMixer, format: nil)
        engine.connect(voiceMixer, to: engine.mainMixerNode, format: nil)

        applyAmbientGain()
        let voiceVol = Float(max(0, min(1, chimeAndVoiceVolume)))
        chimeMixer.outputVolume = voiceVol
        voiceMixer.outputVolume = voiceVol
        isGraphConfigured = true
    }

    private func rebuildEngineForSampleRate(_ newRate: Double) {
        activeSampleRate = newRate
        bells = nil
        if isGraphConfigured && abs(newRate - graphSampleRate) > 1.0 {
            if engine.isRunning { engine.stop() }
            removeMicTap()
            engine = AVAudioEngine()
            ambientMixer = AVAudioMixerNode()
            chimeMixer = AVAudioMixerNode()
            voiceMixer = AVAudioMixerNode()
            chimePlayer = AVAudioPlayerNode()
            narrationPlayer = AVAudioPlayerNode()
            ambientSourceNode = nil
            isGraphConfigured = false
            isVoiceProcessingActive = false
            lastNarrationFormat = nil
        }
        preRenderBellsInBackground(sampleRate: newRate)
    }

    private func rebuildGraphAfterMediaReset() {
        stop()
        engine = AVAudioEngine()
        ambientMixer = AVAudioMixerNode()
        chimeMixer = AVAudioMixerNode()
        voiceMixer = AVAudioMixerNode()
        chimePlayer = AVAudioPlayerNode()
        narrationPlayer = AVAudioPlayerNode()
        ambientSourceNode = nil
        isGraphConfigured = false
        isVoiceProcessingActive = false
        setupGraphIfNeeded()
        onSystemAudioEvent?(.mediaServicesReset)
    }

    // MARK: - Mic Tap on the Same Engine (vDSP RMS + Lock-Free Gate)

    func setMicGateClosed(_ closed: Bool) {
        control.micGateClosed.store(closed, ordering: .relaxed)
    }

    private nonisolated static func attachNonIsolatedMicTap(
        to inputNode: AVAudioInputNode,
        format: AVAudioFormat,
        control ctl: RealtimeAudioControl,
        bufferHandler: @escaping @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void
    ) {
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, time in
            guard !ctl.micGateClosed.load(ordering: .relaxed) else {
                ctl.micRMSBits.store(Float(0).bitPattern, ordering: .relaxed)
                return
            }

            if let channelData = buffer.floatChannelData?[0], buffer.frameLength > 0 {
                var rms: Float = 0
                vDSP_rmsqv(channelData, 1, &rms, vDSP_Length(buffer.frameLength))
                let normalized = min(1.0, rms * 14.0)
                ctl.micRMSBits.store(normalized.bitPattern, ordering: .relaxed)
            }

            bufferHandler(buffer, time)
        }
    }

    func installMicTap(bufferHandler: @escaping @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void) -> AVAudioFormat? {
        setupGraphIfNeeded()
        let inputNode = engine.inputNode
        inputNode.removeTap(onBus: 0)
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return nil }

        Self.attachNonIsolatedMicTap(to: inputNode, format: format, control: control, bufferHandler: bufferHandler)
        ensureEngineRunning()
        return format
    }

    func removeMicTap() {
        engine.inputNode.removeTap(onBus: 0)
        control.micRMSBits.store(Float(0).bitPattern, ordering: .relaxed)
    }

    // MARK: - Playback Lifecycle (Runs Silently Only Between Scheduled Cues — Guideline 2.5.4)

    func start(soundscape: AmbientSoundscape? = nil) {
        if let soundscape {
            currentSoundscape = soundscape
        }
        if !isSessionConfiguredForSit {
            configureSessionForSit(micEnabled: isMicCaptureActive, mixWithOthers: mixWithOtherAudio)
        }
        setupGraphIfNeeded()
        control.soundscapeCode.store(RealtimeAudioControl.code(for: currentSoundscape), ordering: .relaxed)

        if currentSoundscape != .silence || isMicCaptureActive || holdsEngineForScheduledGuidance {
            ensureEngineRunning()
        } else {
            isRunning = false
        }
    }

    func pause() {
        silenceAutoStopTask?.cancel()
        narrationEngine.stop()
        narrationPlayer.stop()
        chimePlayer.stop()
        if engine.isRunning && !isMicCaptureActive {
            engine.pause()
            isRunning = false
        }
    }

    func stop() {
        silenceAutoStopTask?.cancel()
        narrationPlaybackToken &+= 1
        narrationEngine.stop()
        narrationPlayer.stop()
        chimePlayer.stop()
        removeMicTap()
        if engine.isRunning {
            engine.stop()
        }
        isRunning = false
        isSessionConfiguredForSit = false
        lastConfiguredMicEnabled = nil
        lastConfiguredMixWithOthers = nil
        removeRemoteCommands()
        clearNowPlayingInfo()

        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // Best-effort deactivation
        }
    }

    private func ensureEngineRunning() {
        silenceAutoStopTask?.cancel()
        setupGraphIfNeeded()
        if !engine.isRunning {
            do {
                try engine.start()
                isRunning = true
            } catch {
                isRunning = false
                ZenLogger.audio.error("Engine failed to start: \(error.localizedDescription, privacy: .public)")
            }
        } else {
            isRunning = true
        }
    }

    /// In Pure Silence mode with mic off, stops the engine once no more bells or cues are due.
    private func evaluateEngineIdleState(graceDelay: TimeInterval = 3.2) {
        silenceAutoStopTask?.cancel()
        guard currentSoundscape == .silence, !isMicCaptureActive, !holdsEngineForScheduledGuidance, !narrationEngine.isSpeaking else { return }
        silenceAutoStopTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(graceDelay))
            guard let self, !Task.isCancelled else { return }
            if self.currentSoundscape == .silence && !self.isMicCaptureActive && !self.holdsEngineForScheduledGuidance && !self.narrationEngine.isSpeaking {
                if self.engine.isRunning {
                    self.engine.pause()
                    self.isRunning = false
                }
            }
        }
    }

    private func setAmbienceDucked(_ ducked: Bool) {
        isDuckedForVoice = ducked
        applyAmbientGain()
    }

    private func applyAmbientGain() {
        let base = Float(max(0, min(1, ambientVolume)))
        // Duck ambience by ≈ −12 dB (0.25x amplitude) while spoken guidance plays
        ambientMixer.outputVolume = isDuckedForVoice ? (base * 0.25) : base
    }

    // MARK: - Pre-Rendered Bell & Tone Synthesis (Off Main Thread)

    private func preRenderBellsInBackground(sampleRate: Double) {
        bellPrepTask?.cancel()
        bellPrepTask = Task.detached(priority: .utility) { [weak self] in
            let raw = Self.synthesizeRawBells(sampleRate: sampleRate)
            await MainActor.run {
                self?.bells = PreRenderedBells(from: raw)
            }
        }
    }

    private nonisolated static func synthesizeRawBells(sampleRate: Double) -> RawBellBank {
        RawBellBank(
            sampleRate: sampleRate,
            openingBowl: makeSingingBowlWave(sampleRate: sampleRate, pitchMultiplier: 0.96, duration: 2.8),
            intervalBowl: makeSingingBowlWave(sampleRate: sampleRate, pitchMultiplier: 1.06, duration: 2.4),
            closingBowl: makeSingingBowlWave(sampleRate: sampleRate, pitchMultiplier: 0.88, duration: 3.2),
            notingPop: makeNotingPopWave(sampleRate: sampleRate),
            inhaleChime: makeBreathCueWave(sampleRate: sampleRate, fStart: 288.0, fEnd: 360.0, duration: 0.35),
            holdChime: makeBreathCueWave(sampleRate: sampleRate, fStart: 360.0, fEnd: 360.0, duration: 0.25),
            exhaleChime: makeBreathCueWave(sampleRate: sampleRate, fStart: 360.0, fEnd: 264.0, duration: 0.42),
            bhramariHum: makeBhramariHumWave(sampleRate: sampleRate, duration: 7.5)
        )
    }

    private nonisolated static func makeSingingBowlWave(sampleRate: Double, pitchMultiplier: Double, duration: Double) -> StereoWaveData {
        let count = Int(sampleRate * duration)
        var left = [Float](repeating: 0, count: count)
        var right = [Float](repeating: 0, count: count)

        let f1 = 432.0 * pitchMultiplier
        let f2 = 648.0 * pitchMultiplier
        let f3 = 1192.0 * pitchMultiplier

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let attack = min(1.0, t / 0.025)
            let decay1 = exp(-t * 1.25)
            let decay2 = exp(-t * 2.0)
            let decay3 = exp(-t * 3.3)
            let beatL = 1.0 + 0.08 * sin(2.0 * .pi * 3.1 * t)
            let beatR = 1.0 + 0.08 * sin(2.0 * .pi * 3.3 * t)
            let overtones = sin(2.0 * .pi * f2 * t) * 0.14 * decay2 + sin(2.0 * .pi * f3 * t) * 0.07 * decay3
            let sigL = attack * (sin(2.0 * .pi * f1 * t) * 0.28 * decay1 * beatL + overtones)
            let sigR = attack * (sin(2.0 * .pi * f1 * t) * 0.28 * decay1 * beatR + overtones)
            left[i] = Float(max(-0.85, min(0.85, sigL)))
            right[i] = Float(max(-0.85, min(0.85, sigR)))
        }
        return StereoWaveData(left: left, right: right)
    }

    private nonisolated static func makeNotingPopWave(sampleRate: Double) -> StereoWaveData {
        let duration = 0.24
        let count = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / sampleRate
            let freq = 520.0 + 180.0 * exp(-t * 28.0)
            let env = min(1.0, t / 0.006) * exp(-t * 19.0)
            let sig = env * (sin(2.0 * .pi * freq * t) * 0.24 + sin(2.0 * .pi * freq * 1.5 * t) * 0.08)
            samples[i] = Float(max(-0.85, min(0.85, sig)))
        }
        return StereoWaveData(left: samples, right: samples)
    }

    private nonisolated static func makeBreathCueWave(sampleRate: Double, fStart: Double, fEnd: Double, duration: Double) -> StereoWaveData {
        let count = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: count)
        var phase = 0.0
        for i in 0..<count {
            let t = Double(i) / sampleRate
            let frac = t / duration
            let freq = fStart + (fEnd - fStart) * frac
            phase += 2.0 * .pi * freq / sampleRate
            let env = sin(frac * .pi) * 0.16
            samples[i] = Float(max(-0.8, min(0.8, sin(phase) * env)))
        }
        return StereoWaveData(left: samples, right: samples)
    }

    private nonisolated static func makeBhramariHumWave(sampleRate: Double, duration: Double) -> StereoWaveData {
        let count = Int(sampleRate * duration)
        var samples = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / sampleRate
            let fadeIn = min(1.0, t / 0.5)
            let fadeOut = min(1.0, max(0.0, (duration - t) / 0.8))
            let env = fadeIn * fadeOut
            let vib = 1.0 + 0.008 * sin(2.0 * .pi * 4.5 * t)
            let f = 136.1 * vib
            let sig = env * (
                sin(2.0 * .pi * f * t) * 0.16 +
                sin(2.0 * .pi * f * 2.0 * t) * 0.07 +
                sin(2.0 * .pi * f * 3.0 * t) * 0.03
            )
            samples[i] = Float(max(-0.85, min(0.85, sig)))
        }
        return StereoWaveData(left: samples, right: samples)
    }

    // MARK: - Triggering Bells, Tones & Spoken Guidance

    enum BellKind {
        case opening
        case interval
        case closing
        case noting
        case breathInhale
        case breathHold
        case breathExhale
        case bhramariHum
    }

    func playBell(_ kind: BellKind) {
        if !isSessionConfiguredForSit {
            configureSessionForSit(micEnabled: isMicCaptureActive, mixWithOthers: mixWithOtherAudio)
        }
        ensureEngineRunning()

        // Ensure buffers strictly match graphSampleRate (prevents AVAudioPlayerNode format mismatch exceptions!)
        let bank: PreRenderedBells?
        if let cached = bells, abs(cached.sampleRate - graphSampleRate) < 1.0 {
            bank = cached
        } else {
            bank = PreRenderedBells(from: Self.synthesizeRawBells(sampleRate: graphSampleRate))
            bells = bank
        }
        guard let bank else { return }

        let (buffer, gateDuration): (AVAudioPCMBuffer, TimeInterval) = {
            switch kind {
            case .opening: return (bank.openingBowl, 2.6)
            case .interval: return (bank.intervalBowl, 2.2)
            case .closing: return (bank.closingBowl, 3.0)
            case .noting: return (bank.notingPop, 0.5)
            case .breathInhale: return (bank.inhaleChime, 0.4)
            case .breathHold: return (bank.holdChime, 0.3)
            case .breathExhale: return (bank.exhaleChime, 0.45)
            case .bhramariHum: return (bank.bhramariHum, 7.6)
            }
        }()

        chimePlayer.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        if !chimePlayer.isPlaying {
            chimePlayer.play()
        }
        onOutputPlaybackStarted?(gateDuration)
        evaluateEngineIdleState(graceDelay: gateDuration + 0.8)
    }

    private func playNarrationFile(url: URL, volume: Float, onFinished: @escaping @MainActor () -> Void) -> TimeInterval? {
        if !isSessionConfiguredForSit {
            configureSessionForSit(micEnabled: isMicCaptureActive, mixWithOthers: mixWithOtherAudio)
        }
        setupGraphIfNeeded()

        do {
            let file = try AVAudioFile(forReading: url)
            let fileFormat = file.processingFormat
            let duration = Double(file.length) / max(1.0, fileFormat.sampleRate)
            narrationPlaybackToken &+= 1
            let token = narrationPlaybackToken

            narrationPlayer.stop()
            // Reconnect narrationPlayer to voiceMixer with exact file format (handles mono 44.1kHz .m4a cleanly!)
            if lastNarrationFormat == nil ||
               lastNarrationFormat?.channelCount != fileFormat.channelCount ||
               abs((lastNarrationFormat?.sampleRate ?? 0) - fileFormat.sampleRate) > 1.0 {
                engine.disconnectNodeOutput(narrationPlayer)
                engine.connect(narrationPlayer, to: voiceMixer, format: fileFormat)
                lastNarrationFormat = fileFormat
            }
            ensureEngineRunning()
            voiceMixer.outputVolume = min(1.0, max(0.0, volume))
            narrationPlayer.scheduleFile(
                file,
                at: nil,
                completionCallbackType: .dataPlayedBack,
                completionHandler: Self.makeNonIsolatedPlaybackHandler { [weak self] in
                    Task { @MainActor [weak self] in
                        guard let self, self.narrationPlaybackToken == token else { return }
                        onFinished()
                    }
                }
            )
            narrationPlayer.play()
            onOutputPlaybackStarted?(duration + 0.6)
            return duration
        } catch {
            ZenLogger.audio.error("Failed to play narration file \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    @discardableResult
    func speakGuidedCue(_ cue: GuidedVoiceCue, onFinished: (@MainActor () -> Void)? = nil) -> TimeInterval {
        guard voiceGuidanceEnabled, chimeAndVoiceVolume > 0.05 else {
            onFinished?()
            return 0
        }
        return narrationEngine.speak(
            cueID: cue.id,
            guide: activeVoiceGuide,
            fallbackText: cue.text,
            volume: Float(min(1.0, chimeAndVoiceVolume)),
            onFinished: onFinished
        )
    }

    /// Plays an explicit user-triggered sample preview (Onboarding, Lineage Picker, Profile)
    /// regardless of whether spoken guidance is muted for silent sits (fixes F8).
    @discardableResult
    func previewGuidedCue(_ cue: GuidedVoiceCue, guide: MeditationVoiceGuide, volume: Double) -> TimeInterval {
        activeVoiceGuide = guide
        let previewVol = Float(max(0.35, min(1.0, volume)))
        return narrationEngine.speak(
            cueID: cue.id,
            guide: guide,
            fallbackText: cue.text,
            volume: previewVol,
            onFinished: nil
        )
    }

    @discardableResult
    func speakHindranceAntidote(_ hindrance: HindranceCategory, lineage: JhanaLineage) -> TimeInterval {
        let cue = hindrance.antidoteCue(for: lineage)
        return speakGuidedCue(cue)
    }

    @discardableResult
    func speakDynamicPhrase(_ phrase: String, onFinished: (@MainActor () -> Void)? = nil) -> TimeInterval {
        guard voiceGuidanceEnabled, chimeAndVoiceVolume > 0.05 else {
            onFinished?()
            return 0
        }
        let est = narrationEngine.speak(
            cueID: nil,
            guide: activeVoiceGuide,
            fallbackText: phrase,
            volume: Float(min(1.0, chimeAndVoiceVolume)),
            onFinished: onFinished
        )
        onOutputPlaybackStarted?(est + 0.6)
        return est
    }

    // MARK: - Now Playing & AirPods Headphone Remote Controls (§8.4)

    func updateNowPlaying(stageTitle: String, lineageName: String, plannedDuration: TimeInterval, elapsed: TimeInterval, isPaused: Bool) {
        guard !mixWithOtherAudio else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: stageTitle,
            MPMediaItemPropertyArtist: "Jhayi · \(lineageName)",
            MPMediaItemPropertyPlaybackDuration: plannedDuration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: isPaused ? 0.0 : 1.0
        ]
        info[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func clearNowPlayingInfo() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private nonisolated static func makeNonIsolatedPlaybackHandler(
        _ action: @escaping @Sendable () -> Void
    ) -> @Sendable (AVAudioPlayerNodeCompletionCallbackType) -> Void {
        { _ in action() }
    }

    private nonisolated static func makeRemoteTarget(
        _ action: @escaping @Sendable () -> Void
    ) -> (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { _ in
            action()
            return .success
        }
    }

    private func installRemoteCommandsIfNeeded() {
        guard !remoteCommandsInstalled else { return }
        remoteCommandsInstalled = true
        let center = MPRemoteCommandCenter.shared()

        let single = Self.makeRemoteTarget { [weak self] in
            Task { @MainActor in self?.onRemoteHeadphoneCommand?(.singlePress) }
        }
        let double = Self.makeRemoteTarget { [weak self] in
            Task { @MainActor in self?.onRemoteHeadphoneCommand?(.doublePress) }
        }
        let triple = Self.makeRemoteTarget { [weak self] in
            Task { @MainActor in self?.onRemoteHeadphoneCommand?(.triplePress) }
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget(handler: single)

        center.playCommand.isEnabled = true
        center.playCommand.addTarget(handler: single)

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget(handler: single)

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget(handler: double)

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget(handler: triple)
    }

    private func removeRemoteCommands() {
        guard remoteCommandsInstalled else { return }
        remoteCommandsInstalled = false
        let center = MPRemoteCommandCenter.shared()
        center.togglePlayPauseCommand.removeTarget(nil)
        center.playCommand.removeTarget(nil)
        center.pauseCommand.removeTarget(nil)
        center.nextTrackCommand.removeTarget(nil)
        center.previousTrackCommand.removeTarget(nil)
    }

    // MARK: - System Audio Notification Observers (§1.6 & §3.4)

    private func installSystemAudioObservers() {
        let nc = NotificationCenter.default

        let interruption = nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor [weak self] in
                guard let self, let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
                switch type {
                case .began:
                    ZenLogger.audio.info("Audio interruption began")
                    self.pause()
                    self.onSystemAudioEvent?(.interruptionBegan)
                case .ended:
                    let shouldResume = optionsRaw.map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) } ?? false
                    ZenLogger.audio.info("Audio interruption ended (shouldResume: \(shouldResume, privacy: .public))")
                    self.onSystemAudioEvent?(.interruptionEnded(shouldResume: shouldResume))
                @unknown default:
                    break
                }
            }
        }

        let routeChange = nc.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let reasonRaw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor [weak self] in
                guard let self, let reasonRaw, let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }
                if reason == .oldDeviceUnavailable {
                    ZenLogger.audio.info("Headphones disconnected — pausing spoken narration")
                    self.narrationEngine.stop()
                    self.narrationPlayer.stop()
                    self.onSystemAudioEvent?(.headphonesDisconnected)
                }
            }
        }

        let mediaReset = nc.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                ZenLogger.audio.warning("Media services reset — rebuilding AudioGraph")
                self?.rebuildGraphAfterMediaReset()
            }
        }

        let configChange = nc.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                ZenLogger.audio.info("AVAudioEngine configuration changed")
                let hwRate = AVAudioSession.sharedInstance().sampleRate
                if hwRate > 0 && abs(hwRate - self.graphSampleRate) > 1.0 {
                    self.rebuildEngineForSampleRate(hwRate)
                }
                if self.isSessionConfiguredForSit && (self.currentSoundscape != .silence || self.isMicCaptureActive) {
                    self.ensureEngineRunning()
                }
                self.onSystemAudioEvent?(.engineConfigurationChanged)
            }
        }

        observerHolder.store(interruption)
        observerHolder.store(routeChange)
        observerHolder.store(mediaReset)
        observerHolder.store(configChange)
    }
}
