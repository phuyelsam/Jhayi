import AVFoundation
import Foundation
import Observation

/// Pluggable voice narration service backed by `content_manifest.json`.
/// - Indexes bundled studio `.m4a` clips once at init (zero repeated bundle scans)
/// - Plays studio clips through the shared `SoundscapeEngine` (`AVAudioPlayerNode`) for true AEC & ambience ducking
/// - Uses `AVSpeechSynthesizerDelegate` completion callbacks for dynamic/pending phrases (no word-count guessing)
/// - Zero vendor jargon in user-facing strings
@MainActor
@Observable
final class StudioNarrationService: NSObject {
    private(set) var lastPlayedSource: String = "Studio Voices"
    private(set) var isSpeaking: Bool = false

    private let manifest: ContentManifest
    private let bundledClipURLsByName: [String: URL]
    private let speechSynthesizer = AVSpeechSynthesizer()
    private var speechCompletionHandler: (() -> Void)?

    /// Hook provided by `SoundscapeEngine` to play an audio file through its unified `AVAudioEngine`.
    var filePlaybackHandler: ((URL, Float, @escaping @MainActor () -> Void) -> TimeInterval?)?
    var onSpeechStateChanged: ((Bool) -> Void)?

    init(manifest: ContentManifest = .shared, bundle: Bundle = .main) {
        self.manifest = manifest
        var index: [String: URL] = [:]
        let voiceURLs = bundle.urls(forResourcesWithExtension: "m4a", subdirectory: "Voices")
            ?? bundle.urls(forResourcesWithExtension: "m4a", subdirectory: nil)
            ?? []
        for url in voiceURLs {
            let stem = url.deletingPathExtension().lastPathComponent
            index[stem] = url
        }
        self.bundledClipURLsByName = index
        super.init()
        speechSynthesizer.delegate = self
    }

    var engineDisplayName: String {
        "Studio voices · available offline"
    }

    var bundledClipCount: Int {
        bundledClipURLsByName.count
    }

    func studioClipCount(for guide: MeditationVoiceGuide) -> Int {
        bundledClipURLsByName.keys.filter { $0.hasPrefix(guide.filePrefix) }.count
    }

    func hasStudioPack(for guide: MeditationVoiceGuide) -> Bool {
        studioClipCount(for: guide) >= 10
    }

    func statusDescription(for guide: MeditationVoiceGuide) -> String {
        let count = studioClipCount(for: guide)
        if count > 0 {
            return "\(guide.shortName) · \(guide.subtitle) · available offline"
        }
        return "System voice available offline"
    }

    func clipURL(for cueID: String, guide: MeditationVoiceGuide) -> URL? {
        bundledClipURLsByName["\(guide.filePrefix)\(cueID)"]
    }

    func knownDuration(for cueID: String, guide: MeditationVoiceGuide) -> TimeInterval? {
        if let manifestDur = manifest.duration(for: cueID, guide: guide) {
            return manifestDur
        }
        if let url = clipURL(for: cueID, guide: guide),
           let audioFile = try? AVAudioFile(forReading: url) {
            return Double(audioFile.length) / max(1.0, audioFile.processingFormat.sampleRate)
        }
        return nil
    }

    @discardableResult
    func speak(
        cueID: String?,
        guide: MeditationVoiceGuide = .mayaWarmFemale,
        fallbackText: String,
        volume: Float,
        onFinished: (@MainActor () -> Void)? = nil
    ) -> TimeInterval {
        guard volume > 0.04 else {
            onFinished?()
            return 0
        }
        stop()

        // Tier 1: Bundled studio voice clip routed through unified AudioGraph
        if let cueID, let studioURL = clipURL(for: cueID, guide: guide) {
            let expectedDuration = knownDuration(for: cueID, guide: guide) ?? 4.0
            if let filePlaybackHandler {
                setSpeaking(true)
                lastPlayedSource = "Studio \(guide.shortName) (\(cueID))"
                if let actualDur = filePlaybackHandler(studioURL, volume, { [weak self] in
                    self?.setSpeaking(false)
                    onFinished?()
                }) {
                    return actualDur
                }
                setSpeaking(false)
            } else {
                // Standalone fallback when called without AudioGraph (e.g. isolated unit test)
                lastPlayedSource = "Studio \(guide.shortName) (\(cueID))"
                setSpeaking(false)
                onFinished?()
                return expectedDuration
            }
        }

        // Tier 2: Enhanced local AVSpeechSynthesizer with true delegate completion callbacks
        let manifestText = cueID.flatMap { manifest.record(for: $0)?.text }
        let rawText = (manifestText?.isEmpty == false ? manifestText : nil) ?? fallbackText
        let cleanText = rawText
            .replacingOccurrences(of: "...", with: ", ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanText.isEmpty else {
            onFinished?()
            return 0
        }

        let utterance = AVSpeechUtterance(string: cleanText)
        utterance.rate = 0.44
        utterance.pitchMultiplier = guide == .bodhiCalmMale ? 0.90 : 0.98
        utterance.volume = min(0.90, volume)
        utterance.voice = preferredSystemVoice(for: guide)

        speechCompletionHandler = onFinished
        setSpeaking(true)
        lastPlayedSource = "On-Device Spoken Cue"
        speechSynthesizer.speak(utterance)

        // Approximate estimate returned synchronously for callers; actual unmute uses didFinish delegate!
        let wordCount = max(1, cleanText.split(separator: " ").count)
        return max(1.5, Double(wordCount) * 0.45)
    }

    func stop() {
        speechCompletionHandler = nil
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        if isSpeaking {
            setSpeaking(false)
        }
    }

    private func setSpeaking(_ active: Bool) {
        isSpeaking = active
        onSpeechStateChanged?(active)
    }

    private func preferredSystemVoice(for guide: MeditationVoiceGuide) -> AVSpeechSynthesisVoice? {
        let currentLang = Locale.current.language.languageCode?.identifier ?? "en"
        let currentRegion = Locale.current.identifier
        let voices = AVSpeechSynthesisVoice.speechVoices()
        let desiredGender: AVSpeechSynthesisVoiceGender = guide == .bodhiCalmMale ? .male : .female

        // Prefer enhanced/premium voices matching current locale & gender
        let matchingLocale = voices.filter {
            $0.language.lowercased().hasPrefix(currentLang.lowercased())
        }

        let sorted = matchingLocale.sorted { lhs, rhs in
            let lRegion = lhs.language.caseInsensitiveCompare(currentRegion) == .orderedSame ? 1 : 0
            let rRegion = rhs.language.caseInsensitiveCompare(currentRegion) == .orderedSame ? 1 : 0
            let lGender = lhs.gender == desiredGender ? 1 : 0
            let rGender = rhs.gender == desiredGender ? 1 : 0
            if lGender != rGender { return lGender > rGender }
            if lhs.quality.rawValue != rhs.quality.rawValue {
                return lhs.quality.rawValue > rhs.quality.rawValue
            }
            return lRegion > rRegion
        }

        return sorted.first ?? AVSpeechSynthesisVoice(language: currentRegion) ?? AVSpeechSynthesisVoice(language: "en-US")
    }
}

extension StudioNarrationService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let completion = self.speechCompletionHandler
            self.speechCompletionHandler = nil
            self.setSpeaking(false)
            completion?()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.speechCompletionHandler = nil
            self.setSpeaking(false)
        }
    }
}
