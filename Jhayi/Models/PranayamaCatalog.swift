import SwiftUI

enum NostrilCue: String, Hashable, Sendable {
    case both = "Both Nostrils"
    case left = "Left Nostril"
    case right = "Right Nostril"
    case mouthOrNose = "Soft Exhale"
}

struct PranayamaStep: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let spokenCue: String
    /// The recorded clip for this step, where it has one. Other steps are marked by a tone.
    let voiceCueID: String?
    let instruction: String
    let durationSeconds: Int
    let targetScale: CGFloat
    let nostril: NostrilCue
    let isInhale: Bool
    let isHold: Bool
    let isHumming: Bool
    let isRapidPump: Bool

    init(
        id: String,
        label: String,
        spokenCue: String? = nil,
        voiceCueID: String? = nil,
        instruction: String,
        durationSeconds: Int,
        targetScale: CGFloat,
        nostril: NostrilCue = .both,
        isInhale: Bool = false,
        isHold: Bool = false,
        isHumming: Bool = false,
        isRapidPump: Bool = false
    ) {
        self.id = id
        self.label = label
        self.spokenCue = spokenCue ?? label
        self.voiceCueID = voiceCueID
        self.instruction = instruction
        self.durationSeconds = durationSeconds
        self.targetScale = targetScale
        self.nostril = nostril
        self.isInhale = isInhale
        self.isHold = isHold
        self.isHumming = isHumming
        self.isRapidPump = isRapidPump
    }
}

struct PranayamaPractice: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let ratioBadge: String
    let roleTag: String
    let symbolName: String
    let accentColorName: String
    let defaultRounds: Int
    let minRounds: Int
    let maxRounds: Int
    let introVoiceCueID: String
    let benefitSummary: String
    let evidenceCitation: String?
    let preSitGuidance: String
    let completionMessage: String
    let safetyNotice: String?
    let hasBreathHold: Bool
    let isHighEnergy: Bool
    let stepsPerRound: [PranayamaStep]

    func totalDurationSeconds(rounds: Int? = nil) -> Int {
        let count = rounds ?? defaultRounds
        let roundSecs = stepsPerRound.reduce(0) { $0 + $1.durationSeconds }
        return roundSecs * count
    }

    var estimatedSeconds: Int {
        totalDurationSeconds(rounds: defaultRounds)
    }

    var estimatedMinutes: Int {
        max(1, Int(round(Double(estimatedSeconds) / 60.0)))
    }

    func formattedDuration(rounds: Int? = nil) -> String {
        DurationFormatter.honestShort(seconds: totalDurationSeconds(rounds: rounds))
    }
}

enum PranayamaCatalog {
    static let practices: [PranayamaPractice] = [
        // 1. Nāḍī Śodhana — Alternate Nostril Balancing
        PranayamaPractice(
            id: "nadi-shodhana",
            title: "Nāḍī Śodhana",
            subtitle: "Alternate Nostril Breathing",
            ratioBadge: "4 : 4 : 4 : 4",
            roleTag: "Pre-Sit Settling",
            symbolName: "arrow.left.arrow.right.circle.fill",
            accentColorName: "LineageGreen",
            defaultRounds: 6,
            minRounds: 3,
            maxRounds: 12,
            introVoiceCueID: "pranayama_nadi_intro",
            benefitSummary: "A steady alternating rhythm many practitioners find balancing and settling when shifting from a busy day onto the cushion.",
            evidenceCitation: nil,
            preSitGuidance: "Use your right thumb to gently close the right nostril, and your ring finger to close the left nostril. Keep every breath quiet and unforced.",
            completionMessage: "Your breath rhythm feels even and settled — ready to release control and sit naturally.",
            safetyNotice: "Keep breaths unstrained. This 1:1 ratio omits breath retention so it remains gentle.",
            hasBreathHold: false,
            isHighEnergy: false,
            stepsPerRound: [
                PranayamaStep(id: "nadi_in_l", label: "Inhale Left", spokenCue: "Inhale left", voiceCueID: "nadi_in_left", instruction: "Close right nostril softly — inhale smoothly through left", durationSeconds: 4, targetScale: 1.24, nostril: .left, isInhale: true),
                PranayamaStep(id: "nadi_ex_r", label: "Exhale Right", spokenCue: "Exhale right", voiceCueID: "nadi_out_right", instruction: "Close left nostril — exhale gently through right", durationSeconds: 4, targetScale: 0.90, nostril: .right),
                PranayamaStep(id: "nadi_in_r", label: "Inhale Right", spokenCue: "Inhale right", voiceCueID: "nadi_in_right", instruction: "Keep left closed — inhale smoothly through right", durationSeconds: 4, targetScale: 1.24, nostril: .right, isInhale: true),
                PranayamaStep(id: "nadi_ex_l", label: "Exhale Left", spokenCue: "Exhale left", voiceCueID: "nadi_out_left", instruction: "Close right nostril — exhale gently through left", durationSeconds: 4, targetScale: 0.90, nostril: .left)
            ]
        ),

        // 2. Cyclic Sighing — Evidence-Based Mood & Calm Reset (Balban et al., 2023)
        PranayamaPractice(
            id: "cyclic-sighing",
            title: "Cyclic Sighing",
            subtitle: "Double Inhale, Long Exhale",
            ratioBadge: "2 + 1 : 6",
            roleTag: "Evidence-Backed Calm",
            symbolName: "wind.circle.fill",
            accentColorName: "LineageBlue",
            defaultRounds: 20,
            minRounds: 6,
            maxRounds: 33,
            introVoiceCueID: "pranayama_cyclic_sighing_intro",
            benefitSummary: "Two nasal inhales followed by a slow, extended exhale. In a one-month randomized study, 5 minutes of daily cyclic sighing improved mood and lowered respiratory rate.",
            evidenceCitation: "Balban et al., Cell Reports Medicine (2023)",
            preSitGuidance: "Inhale smoothly through your nose until mostly full, add a brief second nasal sip to top off the lungs, then sigh out slowly and completely.",
            completionMessage: "Notice how naturally the exhale lengthened — let the breath return to its own rhythm now.",
            safetyNotice: "Keep the double inhale gentle and unforced. Stop or breathe normally if you feel lightheaded.",
            hasBreathHold: false,
            isHighEnergy: false,
            stepsPerRound: [
                PranayamaStep(id: "sigh_in1", label: "First Inhale", spokenCue: "Inhale", instruction: "Breathe in smoothly through the nose", durationSeconds: 2, targetScale: 1.18, nostril: .both, isInhale: true),
                PranayamaStep(id: "sigh_in2", label: "Top-Up Sip", spokenCue: "Top up", instruction: "Add a short, gentle second inhale through the nose", durationSeconds: 1, targetScale: 1.28, nostril: .both, isInhale: true),
                PranayamaStep(id: "sigh_ex", label: "Long Exhale", spokenCue: "Long exhale", instruction: "Let out a slow, soft, unhurried exhale", durationSeconds: 6, targetScale: 0.86, nostril: .mouthOrNose)
            ]
        ),

        // 3. Resonance Breathing (~6 breaths/min)
        PranayamaPractice(
            id: "resonance-breathing",
            title: "Resonance Breathing",
            subtitle: "Steady ~6 Breaths / Minute",
            ratioBadge: "5 : 5",
            roleTag: "Steady & Unforced",
            symbolName: "waveform.path.ecg",
            accentColorName: "ZenPrimaryAction",
            defaultRounds: 18,
            minRounds: 6,
            maxRounds: 30,
            introVoiceCueID: "pranayama_resonance_intro",
            benefitSummary: "Slow, symmetrical breathing at roughly six breaths per minute without breath-holding — gentle, steady, and accessible for most practitioners.",
            evidenceCitation: nil,
            preSitGuidance: "Breathe quietly through the nose with soft shoulders: five seconds in, five seconds out, with no pause or strain.",
            completionMessage: "Your breathing has settled into an easy, unhurried pace — ready to let go of counting altogether.",
            safetyNotice: "If five seconds feels too slow at first, keep breaths soft and shallow rather than straining.",
            hasBreathHold: false,
            isHighEnergy: false,
            stepsPerRound: [
                PranayamaStep(id: "res_in", label: "Smooth Inhale", spokenCue: "Inhale", instruction: "Breathe in softly through the nose for 5 seconds", durationSeconds: 5, targetScale: 1.25, nostril: .both, isInhale: true),
                PranayamaStep(id: "res_ex", label: "Smooth Exhale", spokenCue: "Exhale", instruction: "Release smoothly for 5 seconds without pushing", durationSeconds: 5, targetScale: 0.88, nostril: .both)
            ]
        ),

        // 4. 4-7-8 Breathing (Default 4 rounds per Weil's beginner guidance, up to 8)
        PranayamaPractice(
            id: "breath-478",
            title: "4-7-8 Breathing",
            subtitle: "Exhale-Weighted Settling",
            ratioBadge: "4 : 7 : 8",
            roleTag: "Evening Unwinding",
            symbolName: "moon.stars.fill",
            accentColorName: "LineageBlue",
            defaultRounds: 4,
            minRounds: 2,
            maxRounds: 8,
            introVoiceCueID: "pranayama_478_intro",
            benefitSummary: "Slow, exhale-weighted breathing that can help you feel calmer and unwind restlessness before meditation or sleep. Start with 4 rounds for the first month before building up to 8.",
            evidenceCitation: "Dr. Andrew Weil’s 4-7-8 guideline (4 rounds initially, max 8)",
            preSitGuidance: "Place your tongue tip softly behind your upper front teeth. Inhale quietly through the nose for 4, hold softly for 7, and exhale slowly for 8.",
            completionMessage: "Four unhurried cycles complete — let your breathing return completely to natural effortlessness.",
            safetyNotice: "Breath-hold caution: Keep to 4 rounds while learning (maximum 8). If pregnant, hypertensive, anxious with holds, or lightheaded, shorten the hold or choose Resonance Breathing instead.",
            hasBreathHold: true,
            isHighEnergy: false,
            stepsPerRound: [
                PranayamaStep(id: "b478_in", label: "Inhale", spokenCue: "Inhale", instruction: "Breathe in quietly through your nose", durationSeconds: 4, targetScale: 1.26, nostril: .both, isInhale: true),
                PranayamaStep(id: "b478_hold", label: "Gentle Hold", spokenCue: "Hold gently", instruction: "Rest softly without clamping the throat", durationSeconds: 7, targetScale: 1.26, nostril: .both, isHold: true),
                PranayamaStep(id: "b478_ex", label: "Long Exhale", spokenCue: "Long exhale", instruction: "Release a slow, steady exhale", durationSeconds: 8, targetScale: 0.86, nostril: .mouthOrNose)
            ]
        ),

        // 5. Bhramari — Humming Bee Breath (Accurate citation + papañca)
        PranayamaPractice(
            id: "bhramari",
            title: "Bhramari",
            subtitle: "Humming Bee Breath",
            ratioBadge: "4 : 8 Hum",
            roleTag: "Quiets Busy Mind",
            symbolName: "waveform.circle.fill",
            accentColorName: "LineageAmber",
            defaultRounds: 6,
            minRounds: 3,
            maxRounds: 10,
            introVoiceCueID: "pranayama_bhramari_intro",
            benefitSummary: "Gentle nasal humming increases nasal nitric oxide output (Weitzberg & Lundberg, 2002) and gives a soothing sensory anchor that many practitioners use to quiet mental proliferation (papañca).",
            evidenceCitation: "Weitzberg & Lundberg, Am J Respir Crit Care Med (2002)",
            preSitGuidance: "Close your eyes, keep your jaw loose with lips lightly touching, and let a low, unforced hum resonate softly through the face on each exhale.",
            completionMessage: "Let the resonance fade into quiet silence — notice the stillness left behind.",
            safetyNotice: "Keep the hum soft and unforced; avoid pressing on the ears if you have ear discomfort or an infection.",
            hasBreathHold: false,
            isHighEnergy: false,
            stepsPerRound: [
                PranayamaStep(id: "bhr_in", label: "Nasal Inhale", spokenCue: "Inhale", instruction: "Inhale smoothly through both nostrils", durationSeconds: 4, targetScale: 1.24, nostril: .both, isInhale: true),
                PranayamaStep(id: "bhr_hum", label: "Soft Hum Exhale", spokenCue: "Hum softly", instruction: "Hum gently on a comfortable low pitch — feel the vibration", durationSeconds: 8, targetScale: 0.90, nostril: .both, isHumming: true)
            ]
        ),

        // 6. Sama Vṛtti — Equal Box Breathing (Own intro cue ID — fixes B29)
        PranayamaPractice(
            id: "sama-vritti",
            title: "Sama Vṛtti",
            subtitle: "Equal Box Breathing",
            ratioBadge: "4 : 4 : 4 : 4",
            roleTag: "Steadies Restlessness",
            symbolName: "square.dashed",
            accentColorName: "LineageViolet",
            defaultRounds: 6,
            minRounds: 3,
            maxRounds: 12,
            introVoiceCueID: "pranayama_sama_vritti_intro",
            benefitSummary: "Symmetrical four-part breathing that helps steady restlessness (Uddhacca) before releasing into natural unforced awareness.",
            evidenceCitation: nil,
            preSitGuidance: "Trace four smooth, unstrained sides of a square with your breath, keeping shoulders dropped and jaw soft.",
            completionMessage: "Your rhythm feels grounded and symmetrical — release counting and let the breath move on its own.",
            safetyNotice: "Keep the top and bottom pauses soft — never hold to the point of air hunger. Skip pauses if pregnant or uncomfortable with breath-holding.",
            hasBreathHold: true,
            isHighEnergy: false,
            stepsPerRound: [
                PranayamaStep(id: "sv_in", label: "Inhale", spokenCue: "Inhale", instruction: "Draw a smooth, even breath upward", durationSeconds: 4, targetScale: 1.24, isInhale: true),
                PranayamaStep(id: "sv_top", label: "Top Pause", spokenCue: "Rest at top", instruction: "Rest lightly at fullness without strain", durationSeconds: 4, targetScale: 1.24, isHold: true),
                PranayamaStep(id: "sv_ex", label: "Exhale", spokenCue: "Exhale", instruction: "Release breath smoothly downward", durationSeconds: 4, targetScale: 0.88),
                PranayamaStep(id: "sv_bot", label: "Bottom Rest", spokenCue: "Rest softly", instruction: "Rest gently in quiet stillness", durationSeconds: 4, targetScale: 0.88, isHold: true)
            ]
        ),

        // 7. Kapālabhāti — Awakening Kriya (Complete safety list + stimulating completion message)
        PranayamaPractice(
            id: "kapalabhati",
            title: "Kapālabhāti",
            subtitle: "Awakening Abdominal Breath",
            ratioBadge: "20s Active + 25s Recovery",
            roleTag: "Clears Drowsiness",
            symbolName: "sun.max.fill",
            accentColorName: "ZenAlert",
            defaultRounds: 2,
            minRounds: 1,
            maxRounds: 3,
            introVoiceCueID: "pranayama_kapalabhati_intro",
            benefitSummary: "A traditional stimulating kriya using crisp abdominal exhalations and passive inhales to brighten heavy drowsiness (Thīna-middha) before morning practice.",
            evidenceCitation: nil,
            preSitGuidance: "Draw the lower belly inward gently on crisp nasal exhales; let each inhale rebound automatically. Always pause afterward to let breathing return to normal.",
            completionMessage: "Alertness is brightened. Rest quietly with several ordinary, unforced breaths so your body settles before beginning your sit.",
            safetyNotice: "IMPORTANT SAFETY: Practice only on an empty stomach. Do NOT practice if pregnant, or if you have uncontrolled high blood pressure, heart disease, panic or anxiety disorders, hernia, glaucoma, epilepsy/seizures, or recent abdominal or spinal surgery. Stop immediately if you feel dizzy, lightheaded, or notice tingling or numbness in your hands, lips, or face (signs of over-breathing).",
            hasBreathHold: false,
            isHighEnergy: true,
            stepsPerRound: [
                PranayamaStep(id: "kap_pump", label: "Crisp Exhales", spokenCue: "Begin gentle exhales", instruction: "Short nasal exhales (~1 per sec), passive automatic inhales", durationSeconds: 20, targetScale: 1.15, isRapidPump: true),
                PranayamaStep(id: "kap_rest", label: "Still Recovery", spokenCue: "Stop and rest naturally", instruction: "Stop pumping — rest completely still and let natural breath return", durationSeconds: 25, targetScale: 0.96, isHold: true)
            ]
        )
    ]

    static func practice(withID id: String) -> PranayamaPractice? {
        practices.first { $0.id == id }
    }

    static var preSitRecommendedPractices: [PranayamaPractice] {
        practices.filter { !$0.isHighEnergy }
    }
}
