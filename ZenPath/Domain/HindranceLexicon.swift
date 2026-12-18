import Foundation

enum ContemplativeStateWhisper: String, Hashable, Sendable {
    case pitiOrWarmth
    case sukhaOrBliss
    case nimittaArising
    case dullnessCheck

    var voiceCueID: String {
        switch self {
        case .pitiOrWarmth: return "state_piti_stabilize"
        case .sukhaOrBliss: return "state_sukha_stabilize"
        case .nimittaArising: return "state_nimitta_stabilize"
        case .dullnessCheck: return "state_dullness_clarity"
        }
    }

    var guidedCue: GuidedVoiceCue {
        ContentManifest.shared.cue(for: voiceCueID)
    }

    var displayText: String {
        guidedCue.text
    }
}

enum VoiceDetectedEvent: Equatable, Sendable {
    case groundingHelp
    case confirmAction
    case cancelAction
    case hindrance(HindranceCategory, matchedPhrase: String)
    case stateWhisper(ContemplativeStateWhisper, matchedPhrase: String)
    case markSettled
    case timeRemainingQuery
    case pauseSit
    case resumeSit
    case finishSit
}

/// Pure, whole-word, negation-aware, priority-ordered lexicon for eyes-closed spoken commands.
/// Solves all 14 false positives and misroutes documented in the audit (§2.2).
enum HindranceLexicon {
    /// Ignore transcripts longer than 8 words (likely ambient conversation or TV).
    static let maxUtteranceWordCount = 8

    private static let negationTokens: Set<String> = [
        "not", "no", "never", "isn't", "isnt", "wasn't", "wasnt",
        "don't", "dont", "aren't", "arent", "without", "hardly"
    ]

    /// Matches a phrase on whole-word boundaries, rejecting matches negated within 3 preceding words.
    static func containsUnnegated(_ phrase: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: phrase)
        let pattern = #"(?i)\b\#(escaped)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        guard !matches.isEmpty else { return false }

        for match in matches {
            let prefix = nsText.substring(to: match.range.location)
            if !hasRecentNegation(in: prefix) {
                return true
            }
        }
        return false
    }

    private static func hasRecentNegation(in prefix: String) -> Bool {
        let lowered = prefix.lowercased()
        let rawTokens = lowered
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }
        let recent = Array(rawTokens.suffix(3))
        if recent.contains(where: { negationTokens.contains($0) }) {
            return true
        }
        // Handle multi-word negation like "no longer"
        let recentJoined = recent.joined(separator: " ")
        if recentJoined.contains("no longer") || recentJoined.contains("not anymore") {
            return true
        }
        return false
    }

    static func match(in rawPhrase: String, awaitingConfirmation: Bool = false) -> VoiceDetectedEvent? {
        let cleaned = rawPhrase
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        let words = cleaned.split(whereSeparator: { $0.isWhitespace })
        guard words.count <= maxUtteranceWordCount else { return nil }

        // 0. Pending Confirmation takes absolute precedence (safety for pause/finish)
        if awaitingConfirmation {
            let confirmKeys = ["yes", "confirm", "yeah", "yep", "do it", "end it", "pause it"]
            if confirmKeys.contains(where: { containsUnnegated($0, in: cleaned) }) {
                return .confirmAction
            }
            let cancelKeys = ["no", "cancel", "continue", "keep sitting", "never mind"]
            if cancelKeys.contains(where: { containsExactWholeWord($0, in: cleaned) }) {
                return .cancelAction
            }
        }

        // 1. Safety / Grounding Path ("I need to stop", "help")
        let groundingKeys = ["i need to stop", "need to stop", "need grounding", "grounding", "help me", "help"]
        if groundingKeys.contains(where: { containsUnnegated($0, in: cleaned) }) {
            return .groundingHelp
        }

        // 2. Sit Controls (whole-word only; pause & finish still require confirmation in SessionController!)
        let timeKeys = ["how much time", "time left", "minutes left", "time remaining"]
        if timeKeys.contains(where: { containsUnnegated($0, in: cleaned) }) {
            return .timeRemainingQuery
        }

        let resumeKeys = ["resume sit", "resume meditation", "continue sit", "unpause"]
        if resumeKeys.contains(where: { containsUnnegated($0, in: cleaned) }) {
            return .resumeSit
        }

        let finishKeys = ["finish sit", "end sit", "stop sit", "end meditation", "finish meditation"]
        if finishKeys.contains(where: { containsUnnegated($0, in: cleaned) }) {
            return .finishSit
        }

        let pauseKeys = ["pause sit", "pause meditation"]
        if pauseKeys.contains(where: { containsUnnegated($0, in: cleaned) }) {
            return .pauseSit
        }

        // Vasī Lab: Samāpajjana ("settled")
        let settledKeys = ["settled", "mind settled", "mark settled"]
        if settledKeys.contains(where: { containsUnnegated($0, in: cleaned) }) {
            return .markSettled
        }

        // 3. Specific Contemplative State Checks BEFORE General Hindrances!
        //    ("dullness" -> dullnessCheck, NOT drowsiness; "bliss" -> sukha, NOT pīti!)
        let dullCheckKeys = ["check dullness", "am i dull", "dullness", "blank", "spaced out", "subtle dullness"]
        if let hit = dullCheckKeys.first(where: { containsUnnegated($0, in: cleaned) }) {
            return .stateWhisper(.dullnessCheck, matchedPhrase: hit)
        }

        let nimittaKeys = ["nimitta", "bright light", "inner light", "white light"]
        if let hit = nimittaKeys.first(where: { containsUnnegated($0, in: cleaned) }) {
            return .stateWhisper(.nimittaArising, matchedPhrase: hit)
        }

        let sukhaKeys = ["sukha", "bliss", "contentment", "deep happiness"]
        if let hit = sukhaKeys.first(where: { containsUnnegated($0, in: cleaned) }) {
            return .stateWhisper(.sukhaOrBliss, matchedPhrase: hit)
        }

        let pitiKeys = ["piti", "rapture", "pleasant warmth", "warmth", "tingling", "goosebumps"]
        if let hit = pitiKeys.first(where: { containsUnnegated($0, in: cleaned) }) {
            return .stateWhisper(.pitiOrWarmth, matchedPhrase: hit)
        }

        // 4. Classical Five Hindrances (Pañca Nīvaraṇāni) — whole-word, disambiguated
        // Note: "heavy" alone triggers on "heavy rain", "sloth" alone triggers on "Zenny the sloth".
        let drowsinessKeys = [
            "drowsiness", "drowsy", "sleepiness", "sleepy", "nodding",
            "sloth and torpor", "torpor", "heavy eyes", "heavy head",
            "tired", "groggy", "foggy", "falling asleep"
        ]
        if let hit = drowsinessKeys.first(where: { containsUnnegated($0, in: cleaned) }) {
            return .hindrance(.drowsiness, matchedPhrase: hit)
        }

        let restlessnessKeys = [
            "restlessness", "restless", "racing thoughts", "racing mind", "racing",
            "planning", "anxious", "fidgeting", "fidget", "agitated",
            "wandering", "busy mind", "worrying", "worry", "overthinking", "distracted"
        ]
        if let hit = restlessnessKeys.first(where: { containsUnnegated($0, in: cleaned) }) {
            return .hindrance(.restlessness, matchedPhrase: hit)
        }

        let aversionKeys = [
            "aversion", "frustrated", "angry", "annoyed", "tight", "tightness",
            "pain", "ache", "aching", "irritated", "resistance", "hate",
            "discomfort", "stiff", "tense"
        ]
        if let hit = aversionKeys.first(where: { containsUnnegated($0, in: cleaned) }) {
            return .hindrance(.aversion, matchedPhrase: hit)
        }

        let cravingKeys = [
            "craving", "wanting", "chasing", "grasping", "daydreaming", "daydream",
            "hungry", "desire", "trying too hard", "bored"
        ]
        if let hit = cravingKeys.first(where: { containsUnnegated($0, in: cleaned) }) {
            return .hindrance(.craving, matchedPhrase: hit)
        }

        let doubtKeys = [
            "doubt", "doing this right", "doing it wrong", "not working",
            "nothing happening", "confused", "stuck", "pointless", "unsure", "uncertain"
        ]
        if let hit = doubtKeys.first(where: { containsUnnegated($0, in: cleaned) }) {
            return .hindrance(.doubt, matchedPhrase: hit)
        }

        return nil
    }

    private static func containsExactWholeWord(_ phrase: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: phrase)
        let pattern = #"(?i)\b\#(escaped)\b"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }
}
