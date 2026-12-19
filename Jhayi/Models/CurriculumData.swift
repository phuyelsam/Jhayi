import Foundation

struct GuidebookSection: Identifiable, Hashable, Sendable {
    let id: String
    let heading: String
    let body: String
    let noteTitle: String
    let noteText: String
    let citation: String?
    let zennyTip: String
}

struct ScheduledCuePoint: Hashable, Sendable {
    let fraction: Double
    let cueID: String
}

struct StageProtocolPlan: Hashable, Sendable {
    let protocolTitle: String
    let stepInstructions: [String]
    let openingCueID: String
    let sparseSchedule: [ScheduledCuePoint]
    let closingCueID: String

    var allCueIDs: [String] {
        [openingCueID] + sparseSchedule.map(\.cueID) + [closingCueID]
    }
}

/// Complete specification of one of the 6 Contemplative Jhāna Stages.
struct JhanaStageCurriculum: Identifiable, Hashable, Sendable {
    let stage: JhanaStage
    let title: String
    let paliTitle: String
    let simileTitle: String
    let biomeAssetName: String
    let bannerTopColorName: String
    let bannerBottomColorName: String
    let accentColorName: String
    let recommendedDurationRange: String
    let activeFactors: [String]
    let readinessToAdvance: [String]
    let commonPitfalls: [String]
    let whenItGetsIntense: String
    let furtherReadingSuttas: [String]
    let guidebookSummary: String
    let guidebookSections: [GuidebookSection]

    var id: Int { stage.rawValue }

    /// Returns authentic lineage-specific sitting protocol instructions and manifest-backed cue schedules.
    /// Every cue ID resolves directly to `ContentManifest.shared` so spoken audio and banner text always match.
    func protocolFor(lineage: JhanaLineage) -> StageProtocolPlan {
        switch stage {
        case .foundation:
            switch lineage {
            case .twimMetta:
                return StageProtocolPlan(
                    protocolTitle: "6Rs & Settled Loving-Kindness (Mettā)",
                    stepInstructions: [
                        "Sit comfortably upright, close your eyes, and soften jaw and shoulders.",
                        "Invite a gentle, genuine smile and radiate quiet goodwill (Mettā) as your primary object.",
                        "Whenever any hindrance pulls attention away, apply the 6Rs: Recognize, Release, Relax tightness, Re-smile, Return to warmth, Repeat."
                    ],
                    openingCueID: "lineage_twim_intro",
                    sparseSchedule: [
                        ScheduledCuePoint(fraction: 0.25, cueID: "u1_smile"),
                        ScheduledCuePoint(fraction: 0.55, cueID: "twim_6rs_antidote")
                    ],
                    closingCueID: "session_return"
                )
            case .forestBrahm:
                return StageProtocolPlan(
                    protocolTitle: "Stages 1–4: Present Moment → Sustained Breath",
                    stepInstructions: [
                        "Stage 1–2: Put down past and future and allow inner commentary to quiet into silent present-moment awareness.",
                        "Stage 3: Rest silent awareness gently on the natural breath without controlling it.",
                        "Stage 4: Let attention become full and sustained on the breath, releasing tightness whenever hindrances appear."
                    ],
                    openingCueID: "lineage_brahm_intro",
                    sparseSchedule: [
                        ScheduledCuePoint(fraction: 0.25, cueID: "u2_clouds"),
                        ScheduledCuePoint(fraction: 0.55, cueID: "u2_ease")
                    ],
                    closingCueID: "session_return"
                )
            case .wholeBodyThanissaro:
                return StageProtocolPlan(
                    protocolTitle: "Whole-Body Breath Comfort (Kāya-saṅkhāra)",
                    stepInstructions: [
                        "Sit tall with eyes closed and sense breath energy flowing throughout the body.",
                        "Silently explore what length and texture of breathing feels most nourishing right now.",
                        "Soften tension around shoulders, chest, and belly on every exhale."
                    ],
                    openingCueID: "lineage_thanissaro_intro",
                    sparseSchedule: [
                        ScheduledCuePoint(fraction: 0.25, cueID: "u1_settle"),
                        ScheduledCuePoint(fraction: 0.55, cueID: "u1_wholebody")
                    ],
                    closingCueID: "session_return"
                )
            case .suttaBrasington:
                return StageProtocolPlan(
                    protocolTitle: "Settling the Body & Quieting the Five Hindrances",
                    stepInstructions: [
                        "Sit comfortably for 15–25 min with eyes closed; relax forehead, jaw, shoulders, and belly.",
                        "Rest steady attention on the breath at the nostrils or abdomen with a light half-smile.",
                        "When a hindrance arises, acknowledge it softly (or whisper its name) and return without strain."
                    ],
                    openingCueID: "lineage_brasington_intro",
                    sparseSchedule: [
                        ScheduledCuePoint(fraction: 0.25, cueID: "u1_wholebody"),
                        ScheduledCuePoint(fraction: 0.55, cueID: "u2_clear")
                    ],
                    closingCueID: "session_return"
                )
            }

        case .accessConcentration:
            switch lineage {
            case .forestBrahm:
                return StageProtocolPlan(
                    protocolTitle: "Stages 5–6: Beautiful Breath → Luminous Nimitta",
                    stepInstructions: [
                        "Spend the opening 15–20 min letting the breath become subtle and silk-smooth (Stage 5: Beautiful Breath).",
                        "Stop steering or counting — simply admire the peacefulness of each soft breath.",
                        "If the physical breath fades and a stable inner light (Stage 6: nimitta) appears, remain completely still without inspecting or chasing it."
                    ],
                    openingCueID: "u3_beautiful_breath",
                    sparseSchedule: [
                        ScheduledCuePoint(fraction: 0.30, cueID: "state_nimitta_stabilize"),
                        ScheduledCuePoint(fraction: 0.60, cueID: "u2_clear")
                    ],
                    closingCueID: "session_return"
                )
            case .twimMetta:
                return StageProtocolPlan(
                    protocolTitle: "Continuous Mettā & Tranquil Aware Entry",
                    stepInstructions: [
                        "Sustain a continuous, effortless glow of warm Loving-Kindness (Mettā) without switching to the breath.",
                        "Apply the 6Rs immediately at the earliest tremor of tension or distraction.",
                        "Allow joy and tranquility to gather naturally around the warm smile in the heart."
                    ],
                    openingCueID: "u3_metta",
                    sparseSchedule: [
                        ScheduledCuePoint(fraction: 0.30, cueID: "twim_6rs_antidote"),
                        ScheduledCuePoint(fraction: 0.60, cueID: "u1_smile")
                    ],
                    closingCueID: "session_return"
                )
            case .wholeBodyThanissaro:
                return StageProtocolPlan(
                    protocolTitle: "Pervasive Whole-Body Breath Stillness",
                    stepInstructions: [
                        "Let comfortable breath-energy link up smoothly across head, torso, arms, and legs.",
                        "Stop actively adjusting once the body feels quietly nourished and collected.",
                        "Maintain bright, crisp alertness so coziness does not slide into dullness."
                    ],
                    openingCueID: "lineage_thanissaro_intro",
                    sparseSchedule: [
                        ScheduledCuePoint(fraction: 0.30, cueID: "u3_beautiful_breath"),
                        ScheduledCuePoint(fraction: 0.60, cueID: "u3_pleasant_anchor")
                    ],
                    closingCueID: "session_return"
                )
            case .suttaBrasington:
                return StageProtocolPlan(
                    protocolTitle: "Access Concentration → Pleasant Sensation",
                    stepInstructions: [
                        "Stay steadily with the breath for 15–20 min until hindrances subside into access concentration.",
                        "Once stable, turn attention gently toward a pleasant bodily sensation (warmth in hands, soft smile, chest ease).",
                        "Let that pleasantness become the sole object without straining or expecting fireworks; pīti will arise in its own time."
                    ],
                    openingCueID: "u3_beautiful_breath",
                    sparseSchedule: [
                        ScheduledCuePoint(fraction: 0.30, cueID: "u3_pleasant_anchor"),
                        ScheduledCuePoint(fraction: 0.60, cueID: "u2_clear")
                    ],
                    closingCueID: "session_return"
                )
            }

        case .firstJhana:
            let steps: [String]
            switch lineage {
            case .forestBrahm:
                steps = [
                    "Allow 20+ min to pass steadily through the Beautiful Breath until the nimitta stabilizes completely.",
                    "Let go of the 'doer' completely so the mind settles into Stage 7: luminous First Jhāna.",
                    "Upon emerging calmly, review the five factors and reflect on the five masteries (vasī)."
                ]
            case .twimMetta:
                steps = [
                    "Stay immersed in warm, radiant Mettā using the 6Rs whenever any tension arises.",
                    "As hindrances fall away, rest in tranquil, aware joy and contentment without forcing absorption.",
                    "Upon emerging, gently review the factors present with light, open awareness."
                ]
            case .suttaBrasington, .wholeBodyThanissaro:
                steps = [
                    "Establish steady access concentration first — never rush straight to Jhāna.",
                    "Turn attention fully to the pleasant warmth and joy (pīti-sukha), letting it pervade the whole body.",
                    "Upon emerging unhurriedly, review the five factors (vitakka, vicāra, pīti, sukha, ekaggatā)."
                ]
            }
            return StageProtocolPlan(
                protocolTitle: lineage == .twimMetta
                    ? "First Tranquil Aware Jhāna (Mettā)"
                    : "First Jhāna • Bath Powder Simile (DN 2)",
                stepInstructions: steps,
                openingCueID: "u4_jhana1_open",
                sparseSchedule: [
                    ScheduledCuePoint(fraction: 0.28, cueID: "u4_jhana1_pervade"),
                    ScheduledCuePoint(fraction: 0.56, cueID: "u4_jhana1_rest")
                ],
                closingCueID: "session_return"
            )

        case .secondJhana:
            return StageProtocolPlan(
                protocolTitle: "Second Jhāna • Spring-Fed Lake Simile (DN 2)",
                stepInstructions: [
                    "Establish First Jhāna steadily first — shift only when deliberate steering (vitakka & vicāra) feels coarser than the stillness beneath.",
                    "Relax active directing and inner commentary completely.",
                    "Rest like a lake fed by a cool underground spring of joy, pleasure, and inner clarity (sampasādana)."
                ],
                openingCueID: "u5_jhana2_release",
                sparseSchedule: [
                    ScheduledCuePoint(fraction: 0.30, cueID: "u5_jhana2_spring")
                ],
                closingCueID: "session_return"
            )

        case .thirdJhana:
            return StageProtocolPlan(
                protocolTitle: "Third Jhāna • Submerged Lotuses Simile (DN 2)",
                stepInstructions: [
                    "Move unhurriedly through First and Second Jhāna until the energetic buzz of pīti begins to feel slightly busy.",
                    "Softly release energetic rapture and tune into cool, steady bodily contentment (sukha).",
                    "Remain mindful and clearly comprehending — steeped like lotuses thriving completely beneath cool water."
                ],
                openingCueID: "u6_jhana3_settle",
                sparseSchedule: [
                    ScheduledCuePoint(fraction: 0.30, cueID: "u6_jhana3_lotus")
                ],
                closingCueID: "session_return"
            )

        case .fourthJhana:
            return StageProtocolPlan(
                protocolTitle: "Fourth Jhāna & Vipassanā Bridge • White Cloth Simile (DN 2)",
                stepInstructions: [
                    "From serene Third Jhāna, let even subtle preference for pleasure soften into balanced neutrality.",
                    "Rest in clear, alert equanimity purified by mindfulness (upekkhā-satipārisuddhi), staying attentive to avoid dullness.",
                    "Upon emerging from quiet collectedness, turn this pliable mind toward gentle Vipassanā: watching sensations arise and pass away."
                ],
                openingCueID: "u7_jhana4_equanimity",
                sparseSchedule: [
                    ScheduledCuePoint(fraction: 0.30, cueID: "u7_jhana4_cloth")
                ],
                closingCueID: "u7_insight_emerge"
            )
        }
    }
}

enum CurriculumCatalog {
    static let stages: [JhanaStageCurriculum] = [
        JhanaStageCurriculum(
            stage: .foundation,
            title: "STAGE 1: FOUNDATION & HINDRANCES",
            paliTitle: "Ānāpānasati & Pañca Nīvaraṇāni",
            simileTitle: "Clearing the Five Hindrances",
            biomeAssetName: "BiomeMeadow",
            bannerTopColorName: "Stage1Top",
            bannerBottomColorName: "Stage1Bottom",
            accentColorName: "ZenPrimaryAction",
            recommendedDurationRange: "15 – 25 min sits",
            activeFactors: ["Kāya-passaddhi (Ease)", "Vitakka & Vicāra", "Five Hindrance Antidotes"],
            readinessToAdvance: [
                "Can sit comfortably upright for 15–20+ minutes without persistent fidgeting.",
                "Recognizes Craving, Aversion, Drowsiness, Restlessness, and Doubt early — softening them without fighting.",
                "Attention returns smoothly to your lineage object (breath or Mettā) with warmth rather than strain."
            ],
            commonPitfalls: [
                "Over-efforting or clamping onto the breath — tight concentration works against stillness.",
                "Treating wandering thoughts as failure, which feeds Doubt and Aversion."
            ],
            whenItGetsIntense: "If sitting brings strong restlessness, emotional overwhelm, or bodily tension, you never have to push through. Open your eyes, feel your feet on the floor, or switch to a shorter, eyes-open grounding sit.",
            furtherReadingSuttas: ["DN 2 (Sāmaññaphala Sutta)", "MN 118 (Ānāpānasati Sutta)"],
            guidebookSummary: "Stillness cannot be forced; it grows out of bodily ease and gently releasing the Five Hindrances. Close your eyes and whisper any hindrance if you want a spoken pointer.",
            guidebookSections: [
                GuidebookSection(
                    id: "s1_duration",
                    heading: "Why Sits Start at 15–25 Minutes",
                    body: "In our words: across meditation traditions, the mind often takes 10–15 minutes just to unwind surface planning and muscular tension. Shorter 2–5 minute breathing exercises live in the Breath Lab as an optional warm-up before sitting.",
                    noteTitle: "SITTING PROTOCOL",
                    noteText: "Try a few minutes of Nāḍī Śodhana, Sama Vṛtti, or Cyclic Sighing before sitting if the mind feels restless.",
                    citation: nil,
                    zennyTip: "Close your eyes, set your phone beside your cushion, and let simple bells or a quiet whisper do the work."
                ),
                GuidebookSection(
                    id: "s1_hindrances",
                    heading: "The Five Hindrances (Pañca Nīvaraṇāni)",
                    body: "Sensual desire, ill will, dullness and drowsiness, restlessness and remorse, and doubt are normal weather patterns of the mind — never personal flaws. Recognizing them gently weakens their pull.",
                    noteTitle: "DN 2 SIMILES (TR. BHIKKHU SUJATO, CC0)",
                    noteText: "“When they see that these five hindrances have been given up in themselves, they regard it as like being free of debt, free of illness, released from prison, emancipated from slavery, and crossing a desert safely.”",
                    citation: "Sāmaññaphala Sutta (DN 2), tr. Bhikkhu Sujato (SuttaCentral, CC0)",
                    zennyTip: "A hindrance recognized with kindness loses much of its momentum right away."
                )
            ]
        ),

        JhanaStageCurriculum(
            stage: .accessConcentration,
            title: "STAGE 2: ACCESS CONCENTRATION",
            paliTitle: "Upacāra Samādhi",
            simileTitle: "Threshold of Quiet Collectedness",
            biomeAssetName: "BiomeTwilight",
            bannerTopColorName: "Stage2Top",
            bannerBottomColorName: "Stage2Bottom",
            accentColorName: "LineageAmber",
            recommendedDurationRange: "25 – 40 min sits",
            activeFactors: ["Hindrances Quiet", "Unforced Anchor", "Pleasant Sensation / Mettā / Nimitta"],
            readinessToAdvance: [
                "The Five Hindrances stay genuinely quiet for 10–15+ minutes.",
                "Attention rests effortlessly without active steering.",
                "A steady pleasant sensation (Brasington/Ṭhānissaro), warm Mettā glow (TWIM), or stable nimitta (Brahm) arises across multiple clear sits on separate days."
            ],
            commonPitfalls: [
                "Subtle dullness: mistaking dim, cozy blankness for access concentration. True access feels calm and clearly awake.",
                "Lunging at the first sign of warmth or light — excitement pulls attention right out."
            ],
            whenItGetsIntense: "Sudden waves of energy, bright light (nimitta), fear, or feeling your body boundaries blur can feel startling. Soften your jaw, widen awareness slightly to include the weight of your seat, or open your eyes if fear persists.",
            furtherReadingSuttas: ["DN 2 (Sāmaññaphala Sutta)", "AN 5.28 (Pañcaṅgikasamādhi Sutta)"],
            guidebookSummary: "Access concentration is the quiet threshold before First Jhāna. Traditions differ on how light or deep jhāna is, yet all agree: drop striving and let steadiness gather on its own.",
            guidebookSections: [
                GuidebookSection(
                    id: "s2_doorways",
                    heading: "Four Lineages, One Honest Craft",
                    body: "In our words: Brasington shifts to a pleasant bodily feeling; Ajahn Brahm waits in radical non-doing through his 7-stage ladder to the beautiful breath and nimitta; Ṭhānissaro harmonizes whole-body breath energy; TWIM stays exclusively with smiling Mettā and the 6Rs.",
                    noteTitle: "MULTI-LINEAGE PERSPECTIVE",
                    noteText: "Lineages genuinely define jhāna differently — from lighter sutta-style absorption to deep stillness where outer senses fade. Pick one method for 2–3 weeks and consider checking in with a qualified teacher.",
                    citation: nil,
                    zennyTip: "If warmth or an inner light arises, stay relaxed and unhurried — there is nothing to grab."
                )
            ]
        ),

        JhanaStageCurriculum(
            stage: .firstJhana,
            title: "STAGE 3: FIRST JHĀNA",
            paliTitle: "Paṭhama Jhāna",
            simileTitle: "DN 2 Simile: Bath Powder & Water",
            biomeAssetName: "BiomeBamboo",
            bannerTopColorName: "Stage3Top",
            bannerBottomColorName: "Stage3Bottom",
            accentColorName: "LineageAmber",
            recommendedDurationRange: "35 – 50 min sits",
            activeFactors: ["Vitakka", "Vicāra", "Pīti (Rapture)", "Sukha (Bliss)", "Ekaggatā"],
            readinessToAdvance: [
                "Cultivating the Five Masteries (Pañca Vasī): adverting (āvajjana), attaining (samāpajjana), resolving duration (adhiṭṭhāna), emerging on time (vuṭṭhāna), and reviewing factors (paccavekkhaṇa).",
                "Entering reliably across multiple clear sits on separate days without straining.",
                "Subtle mental steering (vitakka & vicāra) begins feeling busier than the stillness beneath."
            ],
            commonPitfalls: [
                "Repeatedly checking 'Am I in jhāna?' pulls attention back into conceptual doubt.",
                "Expecting dramatic fireworks: pīti can be quiet warmth or a buoyant smile, not only strong tingles."
            ],
            whenItGetsIntense: "Strong pīti can bring shaking, waves of heat, goosebumps, or involuntary swaying. Do not tighten against it: breathe out gently, soften the chest and belly, or widen attention to the whole body. If it feels overwhelming, open your eyes and ground yourself.",
            furtherReadingSuttas: ["DN 2 (Sāmaññaphala Sutta)", "AN 5.28", "MN 111 (Anupada Sutta)", "MN 119"],
            guidebookSummary: "Secluded from the hindrances, warm rapture (pīti) and happiness (sukha) pervade the body while attention remains unified.",
            guidebookSections: [
                GuidebookSection(
                    id: "s3_simile",
                    heading: "The Five Masteries (Pañca Vasī) & DN 2 Simile",
                    body: "In our words: rather than rushing onward after one joyful sit, traditional lineages stabilize the five masteries—āvajjana, samāpajjana, adhiṭṭhāna, vuṭṭhāna, and paccavekkhaṇa—before softening toward the second jhāna.",
                    noteTitle: "SĀMAÑÑAPHALA SUTTA (DN 2)",
                    noteText: "“It’s like a deft bathroom attendant or their apprentice who pours bath powder into a bronze dish, sprinkling it little by little with water. They knead it until the ball of bath powder is soaked and saturated with moisture, spread through inside and out; yet no moisture oozes out.”",
                    citation: "DN 2, tr. Bhikkhu Sujato (SuttaCentral, CC0)",
                    zennyTip: "Use the Vasī Lab tools gently — readiness is guidance for reflection, never a certificate."
                )
            ]
        ),

        JhanaStageCurriculum(
            stage: .secondJhana,
            title: "STAGE 4: SECOND JHĀNA",
            paliTitle: "Dutiya Jhāna",
            simileTitle: "DN 2 Simile: Spring-Fed Lake",
            biomeAssetName: "BiomeSpringLake",
            bannerTopColorName: "Stage4Top",
            bannerBottomColorName: "Stage4Bottom",
            accentColorName: "LineageBlue",
            recommendedDurationRange: "45 – 60 min sits",
            activeFactors: ["Pīti (Rapture)", "Sukha (Bliss)", "Ekaggatā", "Sampasādana (Clarity)"],
            readinessToAdvance: [
                "Deliberate mental directing and evaluation quiet naturally.",
                "Joy and happiness sustain themselves with calm internal clarity (sampasādana).",
                "Five Masteries (vasī) are steady across multiple sits on separate days, and energetic pīti starts feeling slightly loud."
            ],
            commonPitfalls: [
                "Trying to push thoughts away forcefully — effort itself keeps vitakka active. Let go softly instead."
            ],
            whenItGetsIntense: "If inner silence feels eerie, disorienting, or disconnected from the body, gently notice physical contact with the cushion or open your eyes and take a few natural breaths.",
            furtherReadingSuttas: ["DN 2", "AN 5.28", "MN 111"],
            guidebookSummary: "As initial and sustained application (vitakka & vicāra) still, internal clarity and unification arise naturally, with rapture and happiness born of immersion.",
            guidebookSections: [
                GuidebookSection(
                    id: "s4_simile",
                    heading: "The Spring-Fed Lake",
                    body: "In our words: once deliberate steering drops away, joy no longer needs pumping — it wells up effortlessly from stillness itself.",
                    noteTitle: "SĀMAÑÑAPHALA SUTTA (DN 2)",
                    noteText: "“It’s like a deep lake fed by spring water. There’s no inlet to the east, west, north, or south, and no rain to replenish it from time to time. But the stream of cool water welling up in the lake drenches, steeps, fills, and spreads throughout the lake, so that no part of the lake is left untouched.”",
                    citation: "DN 2, tr. Bhikkhu Sujato (SuttaCentral, CC0)",
                    zennyTip: "Consider Silent Cushion (Bells Only) mode here so voice cues do not re-engage thinking."
                )
            ]
        ),

        JhanaStageCurriculum(
            stage: .thirdJhana,
            title: "STAGE 5: THIRD JHĀNA",
            paliTitle: "Tatiya Jhāna",
            simileTitle: "DN 2 Simile: Submerged Lotuses",
            biomeAssetName: "BiomeLotusPond",
            bannerTopColorName: "Stage5Top",
            bannerBottomColorName: "Stage5Bottom",
            accentColorName: "LineageGreen",
            recommendedDurationRange: "45 – 60 min sits",
            activeFactors: ["Sukha (Cool Contentment)", "Upekkhā (Equanimity)", "Sati-sampajañña", "Ekaggatā"],
            readinessToAdvance: [
                "High-energy rapture (pīti) fades cleanly into cool, steady contentment (sukha).",
                "Mindfulness and situational awareness remain clear, without fogginess.",
                "Five Masteries (vasī) are maturing, and even pleasant sukha feels ready to settle into neutrality."
            ],
            commonPitfalls: [
                "Missing the excitement of pīti and unconsciously pulling back toward First or Second Jhāna.",
                "Letting cool quietness drift into subtle dullness — check clarity honestly on emerging."
            ],
            whenItGetsIntense: "Deep stillness can occasionally make physical sensation feel distant or unusually quiet. Emerging unhurriedly and feeling your hands and feet helps keep practice grounded.",
            furtherReadingSuttas: ["DN 2", "AN 5.28", "MN 111"],
            guidebookSummary: "With the fading away of rapture, one dwells equanimous, mindful, and clearly aware, experiencing quiet bodily contentment.",
            guidebookSections: [
                GuidebookSection(
                    id: "s5_simile",
                    heading: "Lotuses Steeped in Cool Water",
                    body: "In our words: if pīti is sparkling energy, sukha is cool, unhurried contentment permeating clear mindfulness.",
                    noteTitle: "SĀMAÑÑAPHALA SUTTA (DN 2)",
                    noteText: "“It’s like a pool with blue water lilies, or pink or white lotuses. Some of them sprout and grow in the water without rising above it, thriving underwater. From the tip to the root they’re drenched, steeped, filled, and soaked with cool water.”",
                    citation: "DN 2, tr. Bhikkhu Sujato (SuttaCentral, CC0)",
                    zennyTip: "Notice the difference between pīti (energy) and sukha (quiet contentment) when reviewing your sit."
                )
            ]
        ),

        JhanaStageCurriculum(
            stage: .fourthJhana,
            title: "STAGE 6: FOURTH JHĀNA & INSIGHT",
            paliTitle: "Catuttha Jhāna & Vipassanā",
            simileTitle: "DN 2 Simile: Clean White Cloth",
            biomeAssetName: "BiomeRadiantSky",
            bannerTopColorName: "Stage6Top",
            bannerBottomColorName: "Stage6Bottom",
            accentColorName: "LineageViolet",
            recommendedDurationRange: "45 – 90 min sits",
            activeFactors: ["Upekkhā-satipārisuddhi", "Ekaggatā", "Vipassanā Pliability"],
            readinessToAdvance: [
                "Clear, alert neutrality beyond pleasure and discomfort, paired with purified mindfulness.",
                "Passed the post-sit clarity check without fogginess or blanked-out memory.",
                "Using the calm, pliable post-jhāna mind to observe impermanence (anicca) and letting go."
            ],
            commonPitfalls: [
                "Mistaking dull, blank, or sleepy-calm states (which some teachers caution can mimic stillness, sometimes discussed in commentaries around bhavaṅga) for the fourth jhāna. Traditional descriptions emphasize clear, alert awareness rather than dimness or heaviness."
            ],
            whenItGetsIntense: "Prolonged neutral states or deep insight practice can occasionally feel unsettling or dissociative outside the cushion. Stay connected to everyday grounding routines, community, and an experienced teacher.",
            furtherReadingSuttas: ["DN 2", "AN 5.28", "MN 111", "MN 119"],
            guidebookSummary: "Giving up pleasure and pain alike, one enters pure equanimity and mindfulness — a classic foundation for liberating insight (Vipassanā).",
            guidebookSections: [
                GuidebookSection(
                    id: "s6_simile",
                    heading: "Clean White Cloth & Clarity Check",
                    body: "In our words: because both dullness and the fourth jhāna lack emotional highs, meditators can mistake foggy blankness for equanimity. In traditional descriptions, the fourth jhāna is clear, bright, and vividly awake rather than dim or heavy.",
                    noteTitle: "SĀMAÑÑAPHALA SUTTA (DN 2)",
                    noteText: "“It’s like a person sitting wrapped from head to foot with white cloth. No part of their whole body would be untouched by the white cloth. In the same way, they sit spreading their body through with pure bright mind.”",
                    citation: "DN 2, tr. Bhikkhu Sujato (SuttaCentral, CC0)",
                    zennyTip: "Upon emerging from bright stillness, gently notice sensations arising and passing away — Samatha supporting Vipassanā."
                )
            ]
        )
    ]

    static func curriculum(for stage: JhanaStage) -> JhanaStageCurriculum {
        stages.first { $0.stage == stage } ?? stages[0]
    }
}
