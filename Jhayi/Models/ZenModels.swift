import Foundation
import SwiftData

// MARK: - 4 Buddhist Jhāna Lineages (Stable Storage Codes)

enum JhanaLineage: String, Codable, CaseIterable, Identifiable, Sendable {
    case suttaBrasington = "sutta_brasington"
    case forestBrahm = "forest_brahm"
    case wholeBodyThanissaro = "whole_body_thanissaro"
    case twimMetta = "twim_metta"

    var id: String { rawValue }

    /// Supports decoding legacy display-string values if encountered.
    init(storageCode: String) {
        if let exact = JhanaLineage(rawValue: storageCode) {
            self = exact
            return
        }
        switch storageCode {
        case "Sutta / Brasington": self = .suttaBrasington
        case "Forest / Ajahn Brahm": self = .forestBrahm
        case "Whole-Body / Ṭhānissaro": self = .wholeBodyThanissaro
        case "TWIM Mettā (6Rs)": self = .twimMetta
        default: self = .suttaBrasington
        }
    }

    var displayName: String {
        switch self {
        case .suttaBrasington: return "Sutta / Brasington"
        case .forestBrahm: return "Forest / Ajahn Brahm"
        case .wholeBodyThanissaro: return "Whole-Body / Ṭhānissaro"
        case .twimMetta: return "TWIM Mettā (6Rs)"
        }
    }

    var shortBadge: String {
        switch self {
        case .suttaBrasington: return "Sutta Jhāna"
        case .forestBrahm: return "Ajahn Brahm"
        case .wholeBodyThanissaro: return "Ṭhānissaro"
        case .twimMetta: return "TWIM 6Rs"
        }
    }

    var teachers: String {
        switch self {
        case .suttaBrasington: return "Leigh Brasington & Ven. Ayya Khema"
        case .forestBrahm: return "Ajahn Brahm (Thai Forest)"
        case .wholeBodyThanissaro: return "Ṭhānissaro Bhikkhu (Thai Forest)"
        case .twimMetta: return "Bhante Vimalaramsi (TWIM)"
        }
    }

    var doorwaySummary: String {
        switch self {
        case .suttaBrasington:
            return "Breath → Access Concentration → gently shift attention to a pleasant bodily sensation → pīti arises → First Jhāna. Teachers recognize a spectrum from lighter sutta-style to deeper absorption."
        case .forestBrahm:
            return "Radical letting go through Ajahn Brahm’s 7 stages: (1) Present-moment awareness → (2) Silent present-moment awareness → (3) Silent awareness of the breath → (4) Full sustained attention on the breath → (5) Full sustained attention on the beautiful breath → (6) Experiencing the beautiful nimitta → (7) First Jhāna."
        case .wholeBodyThanissaro:
            return "Sense breath as whole-body energy (kāya-saṅkhāra), exploring and tuning breath comfort until alert, nourishing stillness pervades the entire body."
        case .twimMetta:
            return "Radiate warm Loving-Kindness (Mettā) and apply the 6Rs (Recognize, Release, Relax, Re-smile, Return, Repeat) to every distraction for Tranquil Aware Jhānas. Works with Mettā rather than the breath or a nimitta."
        }
    }

    var usesNimitta: Bool {
        self == .forestBrahm
    }

    var usesBreathAsPrimaryObject: Bool {
        self != .twimMetta
    }

    var typicalDurationLabel: String {
        switch self {
        case .suttaBrasington: return "30 – 60 min"
        case .forestBrahm: return "45 – 90 min"
        case .wholeBodyThanissaro: return "30 – 60 min"
        case .twimMetta: return "30 – 60 min"
        }
    }

    var introVoiceCueID: String {
        switch self {
        case .suttaBrasington: return "lineage_brasington_intro"
        case .forestBrahm: return "lineage_brahm_intro"
        case .wholeBodyThanissaro: return "lineage_thanissaro_intro"
        case .twimMetta: return "lineage_twim_intro"
        }
    }

    var returnToObjectCueID: String {
        switch self {
        case .twimMetta: return "twim_6rs_antidote"
        case .forestBrahm: return "u2_clouds"
        case .wholeBodyThanissaro: return "u1_wholebody"
        case .suttaBrasington: return "u2_clouds"
        }
    }

    var icon: String {
        switch self {
        case .suttaBrasington: return "sun.max.fill"
        case .forestBrahm: return "sparkles"
        case .wholeBodyThanissaro: return "wind"
        case .twimMetta: return "heart.fill"
        }
    }

    var accentColorName: String {
        switch self {
        case .suttaBrasington: return "LineageAmber"
        case .forestBrahm: return "LineageViolet"
        case .wholeBodyThanissaro: return "LineageBlue"
        case .twimMetta: return "LineageGreen"
        }
    }
}

// MARK: - 6 Contemplative Jhāna Stages (Mastery-Based Progression)

enum JhanaStage: Int, Codable, CaseIterable, Identifiable, Comparable, Sendable {
    case foundation = 1
    case accessConcentration = 2
    case firstJhana = 3
    case secondJhana = 4
    case thirdJhana = 5
    case fourthJhana = 6

    var id: Int { rawValue }

    static func < (lhs: JhanaStage, rhs: JhanaStage) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var shortTitle: String {
        switch self {
        case .foundation: return "Foundation & Hindrances"
        case .accessConcentration: return "Access Concentration"
        case .firstJhana: return "First Jhāna"
        case .secondJhana: return "Second Jhāna"
        case .thirdJhana: return "Third Jhāna"
        case .fourthJhana: return "Fourth Jhāna & Insight"
        }
    }

    var paliName: String {
        switch self {
        case .foundation: return "Ānāpānasati & Pañca Nīvaraṇāni"
        case .accessConcentration: return "Upacāra Samādhi"
        case .firstJhana: return "Paṭhama Jhāna"
        case .secondJhana: return "Dutiya Jhāna"
        case .thirdJhana: return "Tatiya Jhāna"
        case .fourthJhana: return "Catuttha Jhāna & Vipassanā"
        }
    }

    var defaultSitMinutes: Int {
        switch self {
        case .foundation: return 20
        case .accessConcentration: return 30
        case .firstJhana: return 40
        case .secondJhana: return 45
        case .thirdJhana: return 50
        case .fourthJhana: return 60
        }
    }

    /// Minimum sit duration (seconds) required for a sit to count toward Stage Readiness.
    var minimumReadinessDurationSeconds: Int {
        switch self {
        case .foundation: return 10 * 60
        case .accessConcentration: return 15 * 60
        case .firstJhana: return 20 * 60
        case .secondJhana: return 30 * 60
        case .thirdJhana: return 30 * 60
        case .fourthJhana: return 45 * 60
        }
    }

    var minimumReadinessMinutes: Int {
        minimumReadinessDurationSeconds / 60
    }

    var visualStage: JhanaStageVisual {
        switch self {
        case .foundation: return .foundation
        case .accessConcentration: return .access
        case .firstJhana: return .firstJhana
        case .secondJhana: return .secondJhana
        case .thirdJhana: return .thirdJhana
        case .fourthJhana: return .fourthJhana
        }
    }

    var recommendedConsistentSits: Int {
        switch self {
        case .foundation: return 4
        case .accessConcentration: return 5
        case .firstJhana: return 5
        case .secondJhana: return 5
        case .thirdJhana: return 5
        case .fourthJhana: return 5
        }
    }

    /// True from First Jhāna onward, where the five canonical Vasī apply.
    var usesCanonicalVasi: Bool {
        self >= .firstJhana
    }
}

enum JhanaStageVisual: String, Codable, CaseIterable, Sendable {
    case foundation
    case access
    case firstJhana
    case secondJhana
    case thirdJhana
    case fourthJhana

    var displayLabel: String {
        switch self {
        case .foundation: return "Stage 1 • Settling & Hindrances"
        case .access: return "Stage 2 • Access Concentration"
        case .firstJhana: return "Stage 3 • 1st Jhāna (Pīti & Sukha)"
        case .secondJhana: return "Stage 4 • 2nd Jhāna (Inner Spring)"
        case .thirdJhana: return "Stage 5 • 3rd Jhāna (Submerged Lotus)"
        case .fourthJhana: return "Stage 6 • 4th Jhāna (Equanimity)"
        }
    }
}

// MARK: - Classical Five Hindrances (Pañca Nīvaraṇāni)

enum HindranceCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case craving = "craving"
    case aversion = "aversion"
    case drowsiness = "drowsiness"
    case restlessness = "restlessness"
    case doubt = "doubt"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .craving: return "Craving"
        case .aversion: return "Aversion"
        case .drowsiness: return "Drowsiness"
        case .restlessness: return "Restlessness"
        case .doubt: return "Doubt"
        }
    }

    var paliName: String {
        switch self {
        case .craving: return "Kāmacchanda"
        case .aversion: return "Vyāpāda"
        case .drowsiness: return "Thīna-middha"
        case .restlessness: return "Uddhacca-kukkucca"
        case .doubt: return "Vicikicchā"
        }
    }

    var icon: String {
        switch self {
        case .craving: return "sparkles"
        case .aversion: return "flame"
        case .drowsiness: return "moon.zzz.fill"
        case .restlessness: return "wind"
        case .doubt: return "questionmark.circle"
        }
    }

    var accentColorName: String {
        switch self {
        case .craving: return "LineageAmber"
        case .aversion: return "ZenAlert"
        case .drowsiness: return "LineageViolet"
        case .restlessness: return "LineageBlue"
        case .doubt: return "LineageGreen"
        }
    }

    var spokenExamples: String {
        switch self {
        case .craving: return "“craving”, “wanting”, “chasing”"
        case .aversion: return "“frustrated”, “tight”, “pain”"
        case .drowsiness: return "“sleepy”, “drowsy”, “nodding”"
        case .restlessness: return "“restless”, “racing”, “planning”"
        case .doubt: return "“doubt”, “not working”, “stuck”"
        }
    }

    func antidoteCueID(for lineage: JhanaLineage) -> String {
        if lineage == .twimMetta {
            return "twim_6rs_antidote"
        }
        switch self {
        case .craving: return "hindrance_craving"
        case .aversion: return "hindrance_aversion"
        case .drowsiness: return "hindrance_drowsiness"
        case .restlessness: return "hindrance_restlessness"
        case .doubt: return "hindrance_doubt"
        }
    }

    func antidoteCue(for lineage: JhanaLineage) -> GuidedVoiceCue {
        let cueID = antidoteCueID(for: lineage)
        return ContentManifest.shared.cue(for: cueID)
    }
}

// MARK: - Clarity vs. Subtle Dullness Diagnostic (Stable Codes + Not Sure)

enum ClarityQuality: String, Codable, CaseIterable, Identifiable, Sendable {
    case vividAndBright = "vivid_bright"
    case calmAndClear = "calm_clear"
    case slightlyFoggy = "slightly_foggy"
    case heavyDullness = "heavy_dullness"
    case notSure = "not_sure"

    var id: String { rawValue }

    init(storageCode: String) {
        if let exact = ClarityQuality(rawValue: storageCode) {
            self = exact
            return
        }
        switch storageCode {
        case "Vivid & Bright": self = .vividAndBright
        case "Calm & Clear": self = .calmAndClear
        case "Slightly Foggy / Spacey": self = .slightlyFoggy
        case "Heavy Drowsiness / Blanked Out": self = .heavyDullness
        default: self = .notSure
        }
    }

    var displayName: String {
        switch self {
        case .vividAndBright: return "Vivid & Bright"
        case .calmAndClear: return "Calm & Clear"
        case .slightlyFoggy: return "Slightly Foggy / Spacey"
        case .heavyDullness: return "Heavy Drowsiness / Blanked Out"
        case .notSure: return "Not Sure / Mixed"
        }
    }

    var symbolName: String {
        switch self {
        case .vividAndBright: return "sparkle"
        case .calmAndClear: return "leaf.fill"
        case .slightlyFoggy: return "cloud.fog.fill"
        case .heavyDullness: return "moon.zzz.fill"
        case .notSure: return "questionmark.circle"
        }
    }

    var subtitle: String {
        switch self {
        case .vividAndBright: return "High clarity, crisp detail, keenly awake"
        case .calmAndClear: return "Steady, relaxed, and clearly aware"
        case .slightlyFoggy: return "Quiet yet dim or hazy — subtle dullness check"
        case .heavyDullness: return "Nodding, heavy energy, or time passed blankly"
        case .notSure: return "Uncertain or shifting clarity across the sit"
        }
    }

    var suggestsSubtleDullness: Bool {
        self == .slightlyFoggy || self == .heavyDullness
    }

    var countsAsClear: Bool {
        self == .vividAndBright || self == .calmAndClear
    }
}

// MARK: - General Stage Readiness Signs (Stages 1–2, Stable Codes)

enum ReadinessSign: String, Codable, CaseIterable, Identifiable, Sendable {
    case steadyPosture = "steady_posture"
    case hindrancesSubsided = "hindrances_subsided"
    case effortlessAnchor = "effortless_anchor"
    case coarserFactorReady = "coarser_factor_ready"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .steadyPosture:
            return "Body settled comfortably without fidgeting"
        case .hindrancesSubsided:
            return "Five Hindrances stayed quiet for 10+ minutes"
        case .effortlessAnchor:
            return "Meditation object felt natural and unforced"
        case .coarserFactorReady:
            return "Coarser factor felt ready to soften naturally"
        }
    }

    var shortLabel: String {
        switch self {
        case .steadyPosture: return "Settled Body"
        case .hindrancesSubsided: return "Hindrances Quiet"
        case .effortlessAnchor: return "Unforced Anchor"
        case .coarserFactorReady: return "Ready to Soften"
        }
    }

    static func signsRelevant(for stage: JhanaStage) -> [ReadinessSign] {
        switch stage {
        case .foundation:
            return [.steadyPosture, .hindrancesSubsided, .effortlessAnchor]
        case .accessConcentration:
            return [.hindrancesSubsided, .effortlessAnchor]
        case .firstJhana, .secondJhana, .thirdJhana:
            return [.coarserFactorReady]
        case .fourthJhana:
            return []
        }
    }
}

// MARK: - Canonical Five Masteries (Pañca Vasī — Visuddhimagga XXIII.27)

enum VasiMastery: String, Codable, CaseIterable, Identifiable, Sendable {
    case avajjana = "avajjana"
    case samapajjana = "samapajjana"
    case adhitthana = "adhitthana"
    case vutthana = "vutthana"
    case paccavekkhana = "paccavekkhana"

    var id: String { rawValue }

    var paliTitle: String {
        switch self {
        case .avajjana: return "Āvajjana-vasī"
        case .samapajjana: return "Samāpajjana-vasī"
        case .adhitthana: return "Adhiṭṭhāna-vasī"
        case .vutthana: return "Vuṭṭhāna-vasī"
        case .paccavekkhana: return "Paccavekkhaṇa-vasī"
        }
    }

    var shortLabel: String {
        switch self {
        case .avajjana: return "Adverting"
        case .samapajjana: return "Entering"
        case .adhitthana: return "Resolving"
        case .vutthana: return "Emerging"
        case .paccavekkhana: return "Reviewing"
        }
    }

    var fullDescription: String {
        switch self {
        case .avajjana:
            return "Āvajjana-vasī (Adverting): Turned attention smoothly to the jhāna factors at will"
        case .samapajjana:
            return "Samāpajjana-vasī (Attaining): Entered the state cleanly without forcing"
        case .adhitthana:
            return "Adhiṭṭhāna-vasī (Resolving): Remained steady for the decided duration"
        case .vutthana:
            return "Vuṭṭhāna-vasī (Emerging): Emerged calmly at the decided time"
        case .paccavekkhana:
            return "Paccavekkhaṇa-vasī (Reviewing): Reviewed which factors were present after emerging"
        }
    }
}

// MARK: - Jhāna Factors Observed (Stable Codes + Stage-Relevant Filtering)

enum JhanaFactorTag: String, Codable, CaseIterable, Identifiable, Sendable {
    case wholeBodyEase = "whole_body_ease"
    case vitakkaVicara = "vitakka_vicara"
    case piti = "piti"
    case sukha = "sukha"
    case ekaggata = "ekaggata"
    case upekkha = "upekkha"
    case nimitta = "nimitta"
    case other = "other"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .wholeBodyEase: return "Whole-Body Ease"
        case .vitakkaVicara: return "Vitakka / Vicāra"
        case .piti: return "Pīti (Rapture / Joy)"
        case .sukha: return "Sukha (Contentment / Bliss)"
        case .ekaggata: return "Ekaggatā (Unification)"
        case .upekkha: return "Upekkhā (Equanimity)"
        case .nimitta: return "Inner Light (Nimitta)"
        case .other: return "Something Else"
        }
    }

    var symbolName: String {
        switch self {
        case .wholeBodyEase: return "leaf.fill"
        case .vitakkaVicara: return "safari"
        case .piti: return "sparkles"
        case .sukha: return "drop.fill"
        case .ekaggata: return "scope"
        case .upekkha: return "circle.circle"
        case .nimitta: return "sun.max.fill"
        case .other: return "ellipsis.circle"
        }
    }

    var paliDetail: String {
        switch self {
        case .wholeBodyEase: return "Kāya-passaddhi — bodily tranquility and relaxation"
        case .vitakkaVicara: return "Directed and sustained attention (or subtle movement of mind)"
        case .piti: return "Rapture, tingling energy, warmth, or buoyant joy"
        case .sukha: return "Cool, steady bodily happiness and deep contentment"
        case .ekaggata: return "Unified, gathered stillness of mind"
        case .upekkha: return "Clear, balanced neutrality beyond pleasure and pain"
        case .nimitta: return "Spontaneous inner light or counterpart sign"
        case .other: return "Describe in your sit notes below"
        }
    }

    static func factorsRelevant(for stage: JhanaStage, lineage: JhanaLineage) -> [JhanaFactorTag] {
        switch stage {
        case .foundation:
            return [.wholeBodyEase, .vitakkaVicara, .other]
        case .accessConcentration:
            var list: [JhanaFactorTag] = [.wholeBodyEase, .vitakkaVicara, .piti, .sukha]
            if lineage.usesNimitta { list.append(.nimitta) }
            list.append(.other)
            return list
        case .firstJhana:
            var list: [JhanaFactorTag] = [.vitakkaVicara, .piti, .sukha, .ekaggata, .wholeBodyEase]
            if lineage.usesNimitta { list.append(.nimitta) }
            list.append(.other)
            return list
        case .secondJhana:
            return [.piti, .sukha, .ekaggata, .wholeBodyEase, .other]
        case .thirdJhana:
            return [.sukha, .upekkha, .ekaggata, .wholeBodyEase, .other]
        case .fourthJhana:
            return [.upekkha, .ekaggata, .other]
        }
    }
}

// MARK: - Selectable Meditation Teacher Voices (Zero Vendor Jargon)

enum MeditationVoiceGuide: String, Codable, CaseIterable, Identifiable, Sendable {
    case mayaWarmFemale = "maya"
    case bodhiCalmMale = "bodhi"

    var id: String { rawValue }

    init(storageCode: String) {
        switch storageCode {
        case "maya", "Maya (Warm Female)": self = .mayaWarmFemale
        case "bodhi", "Bodhi (Calm Male)": self = .bodhiCalmMale
        default: self = .mayaWarmFemale
        }
    }

    var shortName: String {
        switch self {
        case .mayaWarmFemale: return "Maya"
        case .bodhiCalmMale: return "Bodhi"
        }
    }

    var displayName: String {
        switch self {
        case .mayaWarmFemale: return "Maya · Warm & Grounded"
        case .bodhiCalmMale: return "Bodhi · Calm & Unhurried"
        }
    }

    var subtitle: String {
        switch self {
        case .mayaWarmFemale: return "Warm & grounded"
        case .bodhiCalmMale: return "Calm & unhurried"
        }
    }

    var filePrefix: String {
        switch self {
        case .mayaWarmFemale: return "female_"
        case .bodhiCalmMale: return "male_"
        }
    }

    var manifestKey: String { rawValue }

    var icon: String {
        switch self {
        case .mayaWarmFemale: return "sun.haze.fill"
        case .bodhiCalmMale: return "mountain.2.fill"
        }
    }
}

// MARK: - Ambient, Guidance & Bell Schedules (Stable Codes)

enum GuidanceDensity: String, Codable, CaseIterable, Identifiable, Sendable {
    case openingAndSparse = "opening_and_sparse"
    case openingOnly = "opening_only"
    case bellsOnly = "bells_only"

    var id: String { rawValue }

    init(storageCode: String) {
        if let exact = GuidanceDensity(rawValue: storageCode) {
            self = exact
            return
        }
        switch storageCode {
        case "Opening + Sparse Pointers": self = .openingAndSparse
        case "Opening Pointer Only": self = .openingOnly
        case "Silent Cushion (Bells Only)": self = .bellsOnly
        default: self = .openingOnly
        }
    }

    var displayName: String {
        switch self {
        case .openingAndSparse: return "Opening + Sparse Pointers"
        case .openingOnly: return "Opening Pointer Only"
        case .bellsOnly: return "Silent Cushion (Bells Only)"
        }
    }

    var compactLabel: String {
        switch self {
        case .openingAndSparse: return "Sparse Pointers"
        case .openingOnly: return "Opening Only"
        case .bellsOnly: return "Bells Only"
        }
    }
}

enum AmbientSoundscape: String, Codable, CaseIterable, Identifiable, Sendable {
    case silence = "silence"
    case singingBowl = "singing_bowl"
    case forestRain = "forest_rain"
    case oceanBreeze = "ocean_breeze"

    var id: String { rawValue }

    init(storageCode: String) {
        if let exact = AmbientSoundscape(rawValue: storageCode) {
            self = exact
            return
        }
        switch storageCode {
        case "Pure Silence": self = .silence
        case "Singing Bowl": self = .singingBowl
        case "Forest Rain": self = .forestRain
        case "Ocean Breeze": self = .oceanBreeze
        default: self = .silence
        }
    }

    var displayName: String {
        switch self {
        case .silence: return "Pure Silence"
        case .singingBowl: return "Singing Bowl"
        case .forestRain: return "Forest Rain"
        case .oceanBreeze: return "Ocean Breeze"
        }
    }

    var systemImage: String {
        switch self {
        case .silence: return "speaker.slash.fill"
        case .singingBowl: return "bell.and.waves.left.and.right.fill"
        case .forestRain: return "cloud.rain.fill"
        case .oceanBreeze: return "water.waves"
        }
    }

    var description: String {
        switch self {
        case .silence: return "Quiet monastery silence with opening and closing bells"
        case .singingBowl: return "Subtle stereo harmonic singing bowl drone"
        case .forestRain: return "Layered stereo forest rain with gentle droplets"
        case .oceanBreeze: return "Slow rhythmic coastal surf"
        }
    }
}

enum IntervalBellSchedule: String, Codable, CaseIterable, Identifiable, Sendable {
    case none = "none"
    case halfway = "halfway"
    case every5Minutes = "every_5m"
    case every10Minutes = "every_10m"
    case every15Minutes = "every_15m"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "No Interval Bells"
        case .halfway: return "Halfway Bell"
        case .every5Minutes: return "Every 5 Minutes"
        case .every10Minutes: return "Every 10 Minutes"
        case .every15Minutes: return "Every 15 Minutes"
        }
    }

    var compactLabel: String {
        switch self {
        case .none: return "None"
        case .halfway: return "Halfway"
        case .every5Minutes: return "Every 5 min"
        case .every10Minutes: return "Every 10 min"
        case .every15Minutes: return "Every 15 min"
        }
    }
}

// MARK: - SwiftData VersionedSchema V1 & Migration Plan (CloudKit-ready: no .unique)

enum ZenSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            UserProfile.self,
            SessionRecord.self,
            PranayamaRecord.self,
            DailyIntentionState.self
        ]
    }
}

enum ZenMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [ZenSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}

// MARK: - SwiftData Models (Zero Fabricated Defaults)

@Model
final class UserProfile {
    var displayName: String = "Practitioner"
    var selectedLineageRaw: String = JhanaLineage.suttaBrasington.rawValue
    var activeStageNumber: Int = 1

    // Daily caps (honest tracking, starting at zero)
    var totalCalmXP: Int = 0
    var todayCalmXP: Int = 0
    var todaySeedsEarned: Int = 0
    var todayDayKey: String = ""
    var lotusSeeds: Int = 0

    // Preferences
    var preferredSoundscapeRaw: String = AmbientSoundscape.silence.rawValue
    var preferredGuidanceRaw: String = GuidanceDensity.openingOnly.rawValue
    var selectedVoiceGuideRaw: String = MeditationVoiceGuide.mayaWarmFemale.rawValue
    var intervalBellRaw: String = IntervalBellSchedule.none.rawValue
    var closingCueEnabled: Bool = false
    var ambientVolume: Double = 0.35
    var chimeAndVoiceVolume: Double = 0.85
    var hapticsEnabled: Bool = true
    var voiceGuidanceEnabled: Bool = true
    var voiceListeningEnabledByDefault: Bool = false
    var healthKitSyncEnabled: Bool = false
    var mixWithOtherAudio: Bool = false
    var nightBlackoutEnabled: Bool = true
    var quietModeEnabled: Bool = false
    var hasCompletedOnboarding: Bool = false

    // Private on-device safety flags (never leaves device)
    var avoidBreathHoldsAndHighEnergy: Bool = false
    var preferGentleGroundedSits: Bool = false

    init(
        displayName: String = "Practitioner",
        selectedLineage: JhanaLineage = .suttaBrasington,
        activeStageNumber: Int = 1,
        totalCalmXP: Int = 0,
        todayCalmXP: Int = 0,
        todaySeedsEarned: Int = 0,
        todayDayKey: String = "",
        lotusSeeds: Int = 0,
        preferredSoundscape: AmbientSoundscape = .silence,
        preferredGuidance: GuidanceDensity = .openingOnly,
        selectedVoiceGuide: MeditationVoiceGuide = .mayaWarmFemale,
        intervalBell: IntervalBellSchedule = .none,
        closingCueEnabled: Bool = false,
        ambientVolume: Double = 0.35,
        chimeAndVoiceVolume: Double = 0.85,
        hapticsEnabled: Bool = true,
        voiceGuidanceEnabled: Bool = true,
        voiceListeningEnabledByDefault: Bool = false,
        healthKitSyncEnabled: Bool = false,
        mixWithOtherAudio: Bool = false,
        nightBlackoutEnabled: Bool = true,
        quietModeEnabled: Bool = false,
        hasCompletedOnboarding: Bool = false,
        avoidBreathHoldsAndHighEnergy: Bool = false,
        preferGentleGroundedSits: Bool = false
    ) {
        self.displayName = displayName
        self.selectedLineageRaw = selectedLineage.rawValue
        self.activeStageNumber = activeStageNumber
        self.totalCalmXP = totalCalmXP
        self.todayCalmXP = todayCalmXP
        self.todaySeedsEarned = todaySeedsEarned
        self.todayDayKey = todayDayKey
        self.lotusSeeds = lotusSeeds
        self.preferredSoundscapeRaw = preferredSoundscape.rawValue
        self.preferredGuidanceRaw = preferredGuidance.rawValue
        self.selectedVoiceGuideRaw = selectedVoiceGuide.rawValue
        self.intervalBellRaw = intervalBell.rawValue
        self.closingCueEnabled = closingCueEnabled
        self.ambientVolume = ambientVolume
        self.chimeAndVoiceVolume = chimeAndVoiceVolume
        self.hapticsEnabled = hapticsEnabled
        self.voiceGuidanceEnabled = voiceGuidanceEnabled
        self.voiceListeningEnabledByDefault = voiceListeningEnabledByDefault
        self.healthKitSyncEnabled = healthKitSyncEnabled
        self.mixWithOtherAudio = mixWithOtherAudio
        self.nightBlackoutEnabled = nightBlackoutEnabled
        self.quietModeEnabled = quietModeEnabled
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.avoidBreathHoldsAndHighEnergy = avoidBreathHoldsAndHighEnergy
        self.preferGentleGroundedSits = preferGentleGroundedSits
    }

    var selectedLineage: JhanaLineage {
        get { JhanaLineage(storageCode: selectedLineageRaw) }
        set { selectedLineageRaw = newValue.rawValue }
    }

    var activeStage: JhanaStage {
        get { JhanaStage(rawValue: activeStageNumber) ?? .foundation }
        set { activeStageNumber = newValue.rawValue }
    }

    var preferredSoundscape: AmbientSoundscape {
        get { AmbientSoundscape(storageCode: preferredSoundscapeRaw) }
        set { preferredSoundscapeRaw = newValue.rawValue }
    }

    var preferredGuidance: GuidanceDensity {
        get { GuidanceDensity(storageCode: preferredGuidanceRaw) }
        set { preferredGuidanceRaw = newValue.rawValue }
    }

    var selectedVoiceGuide: MeditationVoiceGuide {
        get { MeditationVoiceGuide(storageCode: selectedVoiceGuideRaw) }
        set { selectedVoiceGuideRaw = newValue.rawValue }
    }

    var intervalBell: IntervalBellSchedule {
        get { IntervalBellSchedule(rawValue: intervalBellRaw) ?? .none }
        set { intervalBellRaw = newValue.rawValue }
    }
}

@Model
final class SessionRecord {
    var id: UUID = UUID()
    var stageNumber: Int = 1
    var lineageRaw: String = JhanaLineage.suttaBrasington.rawValue
    var title: String = ""
    var date: Date = Date()
    var durationSeconds: Int = 0
    var plannedDurationSeconds: Int = 0
    var pausedSeconds: Int = 0
    var isShortSit: Bool = false
    var xpAwarded: Int = 0
    var lotusSeedsAwarded: Int = 0
    var clarityQualityRaw: String = ClarityQuality.notSure.rawValue
    var factorTagCodes: [String] = []
    var readinessSignCodes: [String] = []
    var vasiMasteryCodes: [String] = []
    var cravingNotedCount: Int = 0
    var aversionNotedCount: Int = 0
    var drowsinessNotedCount: Int = 0
    var restlessnessNotedCount: Int = 0
    var doubtNotedCount: Int = 0
    var spokenVoiceTriggersCount: Int = 0
    var preSitPranayamaName: String? = nil
    var soundscapeRaw: String = AmbientSoundscape.silence.rawValue
    var syncedToHealthKit: Bool = false
    var healthKitSampleIDs: [String] = []
    var notes: String = ""

    // Vasī Lab measurements (honest empirical tracking)
    var timeToSettleSeconds: Int? = nil
    var resolvedDurationCompleted: Bool = false
    var emergenceOffsetSeconds: Int? = nil

    init(
        id: UUID = UUID(),
        stage: JhanaStage = .foundation,
        lineage: JhanaLineage = .suttaBrasington,
        title: String,
        date: Date = Date(),
        durationSeconds: Int,
        plannedDurationSeconds: Int? = nil,
        pausedSeconds: Int = 0,
        isShortSit: Bool = false,
        xpAwarded: Int = 0,
        lotusSeedsAwarded: Int = 0,
        clarityQuality: ClarityQuality = .notSure,
        factorTags: [JhanaFactorTag] = [],
        readinessSigns: [ReadinessSign] = [],
        vasiMasteries: [VasiMastery] = [],
        hindranceCounts: [HindranceCategory: Int] = [:],
        spokenVoiceTriggersCount: Int = 0,
        preSitPranayamaName: String? = nil,
        soundscape: AmbientSoundscape = .silence,
        syncedToHealthKit: Bool = false,
        healthKitSampleIDs: [String] = [],
        notes: String = "",
        timeToSettleSeconds: Int? = nil,
        resolvedDurationCompleted: Bool = false,
        emergenceOffsetSeconds: Int? = nil
    ) {
        self.id = id
        self.stageNumber = stage.rawValue
        self.lineageRaw = lineage.rawValue
        self.title = title
        self.date = date
        self.durationSeconds = max(0, durationSeconds)
        self.plannedDurationSeconds = max(0, plannedDurationSeconds ?? durationSeconds)
        self.pausedSeconds = max(0, pausedSeconds)
        self.isShortSit = isShortSit
        self.xpAwarded = max(0, xpAwarded)
        self.lotusSeedsAwarded = max(0, lotusSeedsAwarded)
        self.clarityQualityRaw = clarityQuality.rawValue
        self.factorTagCodes = factorTags.map(\.rawValue)
        self.readinessSignCodes = readinessSigns.map(\.rawValue)
        self.vasiMasteryCodes = vasiMasteries.map(\.rawValue)
        self.cravingNotedCount = hindranceCounts[.craving] ?? 0
        self.aversionNotedCount = hindranceCounts[.aversion] ?? 0
        self.drowsinessNotedCount = hindranceCounts[.drowsiness] ?? 0
        self.restlessnessNotedCount = hindranceCounts[.restlessness] ?? 0
        self.doubtNotedCount = hindranceCounts[.doubt] ?? 0
        self.spokenVoiceTriggersCount = spokenVoiceTriggersCount
        self.preSitPranayamaName = preSitPranayamaName
        self.soundscapeRaw = soundscape.rawValue
        self.syncedToHealthKit = syncedToHealthKit
        self.healthKitSampleIDs = healthKitSampleIDs
        self.notes = notes
        self.timeToSettleSeconds = timeToSettleSeconds
        self.resolvedDurationCompleted = resolvedDurationCompleted
        self.emergenceOffsetSeconds = emergenceOffsetSeconds
    }

    var stage: JhanaStage { JhanaStage(rawValue: stageNumber) ?? .foundation }
    var lineage: JhanaLineage { JhanaLineage(storageCode: lineageRaw) }
    var clarityQuality: ClarityQuality { ClarityQuality(storageCode: clarityQualityRaw) }
    var soundscape: AmbientSoundscape { AmbientSoundscape(storageCode: soundscapeRaw) }

    var factorTags: [JhanaFactorTag] {
        factorTagCodes.compactMap { JhanaFactorTag(rawValue: $0) }
    }

    var readinessSigns: [ReadinessSign] {
        readinessSignCodes.compactMap { ReadinessSign(rawValue: $0) }
    }

    var vasiMasteries: [VasiMastery] {
        vasiMasteryCodes.compactMap { VasiMastery(rawValue: $0) }
    }

    var totalHindrancesNoted: Int {
        cravingNotedCount + aversionNotedCount + drowsinessNotedCount + restlessnessNotedCount + doubtNotedCount
    }

    /// True when the practitioner reported dullness or fog in the sit.
    var hasDullnessIndicator: Bool {
        clarityQuality.suggestsSubtleDullness
    }

    /// Key subtle-dullness diagnostic for 3rd and 4th Jhāna sits (B24).
    var flaggedSubtleDullness: Bool {
        stage >= .thirdJhana && clarityQuality.suggestsSubtleDullness
    }

    /// Honest human-readable duration (never inflates sub-minute sits to "1 min").
    var formattedDuration: String {
        DurationFormatter.honestShort(seconds: durationSeconds)
    }
}

@Model
final class PranayamaRecord {
    var id: UUID = UUID()
    var practiceID: String = ""
    var title: String = ""
    var date: Date = Date()
    var durationSeconds: Int = 0
    var roundsCompleted: Int = 0
    var chainedIntoJhanaSit: Bool = false

    init(
        id: UUID = UUID(),
        practiceID: String,
        title: String,
        date: Date = Date(),
        durationSeconds: Int,
        roundsCompleted: Int,
        chainedIntoJhanaSit: Bool = false
    ) {
        self.id = id
        self.practiceID = practiceID
        self.title = title
        self.date = date
        self.durationSeconds = max(0, durationSeconds)
        self.roundsCompleted = max(0, roundsCompleted)
        self.chainedIntoJhanaSit = chainedIntoJhanaSit
    }
}

@Model
final class DailyIntentionState {
    var intentionKey: String = ""
    var title: String = ""
    var subtitle: String = ""
    var iconName: String = "figure.mind.and.body"
    var targetCount: Int = 1
    var currentCount: Int = 0
    var isCompletedAutoCredited: Bool = false
    var dateDayKey: String = ""

    init(
        intentionKey: String,
        title: String,
        subtitle: String,
        iconName: String,
        targetCount: Int,
        currentCount: Int = 0,
        isCompletedAutoCredited: Bool = false,
        dateDayKey: String
    ) {
        self.intentionKey = intentionKey
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
        self.targetCount = max(1, targetCount)
        self.currentCount = max(0, currentCount)
        self.isCompletedAutoCredited = isCompletedAutoCredited
        self.dateDayKey = dateDayKey
    }

    var isCompleted: Bool { currentCount >= targetCount }

    var progressFraction: Double {
        guard targetCount > 0 else { return 0 }
        return min(1.0, Double(currentCount) / Double(targetCount))
    }
}

// MARK: - Honest Duration Formatting Helper

enum DurationFormatter {
    static func honestShort(seconds: Int) -> String {
        let clamped = max(0, seconds)
        if clamped < 60 {
            return "\(clamped)s"
        }
        let mins = clamped / 60
        let secs = clamped % 60
        if mins < 10 && secs > 0 {
            return "\(mins)m \(secs)s"
        }
        return "\(mins) min"
    }

    static func clockString(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hrs = clamped / 3600
        let mins = (clamped % 3600) / 60
        let secs = clamped % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }
}
