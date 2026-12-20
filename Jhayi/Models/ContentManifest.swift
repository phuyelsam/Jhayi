import Foundation

/// Single source of truth for spoken guidance cues loaded from `content_manifest.json`.
struct GuidedVoiceCue: Identifiable, Hashable, Sendable {
    let id: String
    let text: String
}

struct ManifestCueRecord: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let category: String
    let lineages: [String]
    let text: String
    let files: [String: String]
    let durationSec: [String: Double]?
    let textSHA256: String
    let audioBundled: Bool
    let reviewedBy: String?
    let reviewedOn: String?

    var guidedCue: GuidedVoiceCue {
        GuidedVoiceCue(id: id, text: text)
    }

    func duration(for guide: MeditationVoiceGuide) -> TimeInterval? {
        durationSec?[guide.manifestKey]
    }

    func filename(for guide: MeditationVoiceGuide) -> String? {
        files[guide.manifestKey]
    }
}

struct ContentManifestDocument: Codable, Sendable {
    let schemaVersion: Int
    let loudnessTargetLUFS: Double
    let licenseNote: String
    let cues: [ManifestCueRecord]
}

/// Thread-safe, load-once manifest store shared by curriculum, narration service, and tests.
final class ContentManifest: Sendable {
    static let shared = ContentManifest()

    let document: ContentManifestDocument
    private let cuesByID: [String: ManifestCueRecord]

    init(bundle: Bundle = .main) {
        if let url = bundle.url(forResource: "content_manifest", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(ContentManifestDocument.self, from: data) {
            self.document = decoded
            var map: [String: ManifestCueRecord] = [:]
            for cue in decoded.cues {
                map[cue.id] = cue
            }
            self.cuesByID = map
        } else {
            self.document = ContentManifestDocument(
                schemaVersion: 1,
                loudnessTargetLUFS: -18.0,
                licenseNote: "",
                cues: []
            )
            self.cuesByID = [:]
        }
    }

    var allCues: [ManifestCueRecord] {
        document.cues
    }

    var bundledCues: [ManifestCueRecord] {
        document.cues.filter(\.audioBundled)
    }

    func record(for id: String) -> ManifestCueRecord? {
        cuesByID[id]
    }

    func cue(for id: String, fallbackText: String = "") -> GuidedVoiceCue {
        if let record = cuesByID[id] {
            return record.guidedCue
        }
        return GuidedVoiceCue(id: id, text: fallbackText)
    }

    func duration(for id: String, guide: MeditationVoiceGuide) -> TimeInterval? {
        cuesByID[id]?.duration(for: guide)
    }
}

// MARK: - Pāli Glossary (with Clear Explanations & Lineage Notes)

struct PaliGlossaryEntry: Identifiable, Hashable, Sendable {
    let id: String
    let term: String
    let pronunciation: String
    let meaning: String
    let practiceNote: String
}

enum PaliGlossary {
    static let entries: [PaliGlossaryEntry] = [
        PaliGlossaryEntry(
            id: "jhayi",
            term: "Jhāyī",
            pronunciation: "JAH-yee",
            meaning: "One who practices jhāna and abides in stillness",
            practiceNote: "Canonical Pāli term used across the Dhammapada and Majjhima Nikāya for a practitioner cultivating steady meditative absorption."
        ),
        PaliGlossaryEntry(
            id: "jhana",
            term: "Jhāna",
            pronunciation: "JAH-nah",
            meaning: "Meditative absorption or steady, unified stillness",
            practiceNote: "Different lineages describe a spectrum from lighter sutta-style jhānas (e.g., Leigh Brasington) to deeper commentarial absorption (e.g., Ajahn Brahm, Pa-Auk)."
        ),
        PaliGlossaryEntry(
            id: "piti",
            term: "Pīti",
            pronunciation: "PEE-tee",
            meaning: "Rapture, buoyant joy, or pleasant energy",
            practiceNote: "Often felt as warmth, tingling, goosebumps, or lightness. Distinct from sukha (quieter happiness/contentment); pīti fades on entering the third jhāna."
        ),
        PaliGlossaryEntry(
            id: "sukha",
            term: "Sukha",
            pronunciation: "SOO-kah",
            meaning: "Happiness, pleasure, or cool bodily contentment",
            practiceNote: "Softer and steadier than pīti. Remains after rapture fades in the third jhāna, then yields to pure equanimity in the fourth."
        ),
        PaliGlossaryEntry(
            id: "vitakka_vicara",
            term: "Vitakka & Vicāra",
            pronunciation: "vee-TAH-kah / vee-CHAH-rah",
            meaning: "Initial and sustained application of attention",
            practiceNote: "Sutta-style teachers often render these as directed thought and evaluation; Ajahn Brahm describes them in jhāna as a subtle movement of attention. They quiet in the second jhāna."
        ),
        PaliGlossaryEntry(
            id: "ekaggata",
            term: "Ekaggatā",
            pronunciation: "eh-KAHG-gah-tah",
            meaning: "Unification or collectedness of mind",
            practiceNote: "Present across all four jhānas as steady, undivided presence with the meditation object."
        ),
        PaliGlossaryEntry(
            id: "upekkha",
            term: "Upekkhā",
            pronunciation: "oo-PEK-kah",
            meaning: "Equanimity, balanced luminous neutrality",
            practiceNote: "Not indifference or dullness; in the fourth jhāna it is paired with purified mindfulness (upekkhā-satipārisuddhi)."
        ),
        PaliGlossaryEntry(
            id: "nimitta",
            term: "Nimitta",
            pronunciation: "nee-MIT-tah",
            meaning: "Mental sign or inner light",
            practiceNote: "Central in Ajahn Brahm’s and Visuddhimagga approaches; not required in TWIM or sutta-style pleasant-sensation entry."
        ),
        PaliGlossaryEntry(
            id: "vasi",
            term: "Pañca Vasī",
            pronunciation: "PAHN-chah vah-SEE",
            meaning: "The five masteries of a jhāna",
            practiceNote: "Adverting (āvajjana), attaining (samāpajjana), resolving duration (adhiṭṭhāna), emerging on time (vuṭṭhāna), and reviewing factors afterward (paccavekkhaṇa)."
        ),
        PaliGlossaryEntry(
            id: "papanca",
            term: "Papañca",
            pronunciation: "pah-PAHN-chah",
            meaning: "Mental proliferation, spinning inner commentary",
            practiceNote: "Distinct from vitakka as a jhāna factor; gentle settling and soothing exhales help papañca quiet down."
        ),
        PaliGlossaryEntry(
            id: "pattidana",
            term: "Pattidāna",
            pronunciation: "paht-tee-DAH-nah",
            meaning: "Sharing merit / dedicating the fruit of practice",
            practiceNote: "A traditional quiet closing moment wishing that the calm of practice benefit all beings."
        )
    ]
}
