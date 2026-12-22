import AVFoundation
import HealthKit
import SwiftData
import UIKit
import XCTest
@testable import Jhayi

@MainActor
private final class MockHealthStore: HealthStoreProtocol {
    var isAvailable: Bool = true
    var isAuthorized: Bool = true
    var lastStatusMessage: String = "Mock Authorized"

    var savedIntervalsLog: [[DateInterval]] = []
    var deletedIDsLog: [[String]] = []
    var savedStateOfMindCount: Int = 0

    func refreshAuthorizationStatus() {}
    func requestAuthorization() async -> Bool { isAuthorized }

    func saveMindfulIntervals(_ intervals: [DateInterval]) async -> [String] {
        savedIntervalsLog.append(intervals)
        return intervals.map { _ in UUID().uuidString }
    }

    func deleteMindfulSamples(ids: [String]) async {
        deletedIDsLog.append(ids)
    }

    func saveStateOfMind(valence: Double, labels: [HKStateOfMind.Label], date: Date) async -> Bool {
        savedStateOfMindCount += 1
        return true
    }
}

@MainActor
private final class MockBellScheduler: BellSchedulerProtocol {
    var scheduledDelays: [TimeInterval] = []
    var cancelCount: Int = 0

    func requestAuthorization() async -> Bool { true }
    func scheduleEndBell(after seconds: TimeInterval, stageTitle: String) async {
        scheduledDelays.append(seconds)
    }
    func cancelEndBell() async {
        cancelCount += 1
    }
}

private final class InMemoryDraftStore: SessionDraftStoreProtocol, Sendable {
    func save(_ draft: SessionDraft) {}
    func load() -> SessionDraft? { nil }
    func clear() {}
}

@MainActor
final class JhayiFunctionalTests: XCTestCase {

    private func makeInMemoryContext() throws -> ModelContext {
        let schema = Schema(versionedSchema: ZenSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, migrationPlan: ZenMigrationPlan.self, configurations: [config])
        return ModelContext(container)
    }

    // MARK: - 1. Manifest, Bundled Audio Integrity (AVAudioFile, Silent/Fast) & Zero Orphans

    func testManifestAudioFilesDecodeCleanlyWithZeroOrphans() throws {
        let manifest = ContentManifest.shared
        XCTAssertEqual(manifest.bundledCues.count, manifest.allCues.count, "Every line should have a recording")

        let narration = StudioNarrationService(manifest: manifest)
        for guide in MeditationVoiceGuide.allCases {
            XCTAssertEqual(narration.studioClipCount(for: guide), manifest.allCues.count)
        }
        XCTAssertEqual(narration.bundledClipCount, manifest.allCues.count * 2, "Voices/ must hold only prefixed clips")

        // Fast, silent validation via AVAudioFile (does not play speaker audio in CI!)
        var expectedFiles = Set<String>()
        for cue in manifest.bundledCues {
            XCTAssertFalse(cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            for guide in MeditationVoiceGuide.allCases {
                let filename = try XCTUnwrap(cue.filename(for: guide))
                expectedFiles.insert(filename)
                let url = try XCTUnwrap(
                    narration.clipURL(for: cue.id, guide: guide),
                    "Missing studio audio clip for \(guide.shortName) / \(cue.id)"
                )
                let file = try AVAudioFile(forReading: url)
                let duration = Double(file.length) / file.processingFormat.sampleRate
                XCTAssertGreaterThan(duration, 1.0, "Clip \(filename) unexpectedly short (\(duration)s)")
                if let manifestDur = cue.duration(for: guide) {
                    XCTAssertEqual(duration, manifestDur, accuracy: 0.35, "Manifest duration drifted for \(filename)")
                }
            }
        }

        // Verify ZERO orphaned .m4a files exist in Voices/
        let actualURLs = Bundle.main.urls(forResourcesWithExtension: "m4a", subdirectory: "Voices") ?? []
        let actualNames = Set(actualURLs.map(\.lastPathComponent))
        XCTAssertEqual(actualNames, expectedFiles, "Found orphaned or missing voice clips in Voices/")

        // Verify every protocol cue across 6 stages x 4 lineages exists in manifest & every bundled cue is used
        var referencedCueIDs = Set<String>()
        for stage in CurriculumCatalog.stages {
            for lineage in JhanaLineage.allCases {
                referencedCueIDs.insert(lineage.introVoiceCueID)
                referencedCueIDs.insert(lineage.returnToObjectCueID)
                let proto = stage.protocolFor(lineage: lineage)
                XCTAssertFalse(proto.stepInstructions.isEmpty)
                for cueID in proto.allCueIDs {
                    XCTAssertNotNil(manifest.record(for: cueID), "Protocol references unknown cueID: \(cueID)")
                    referencedCueIDs.insert(cueID)
                }
            }
        }
        for h in HindranceCategory.allCases {
            for l in JhanaLineage.allCases {
                referencedCueIDs.insert(h.antidoteCueID(for: l))
            }
        }
        for w in [ContemplativeStateWhisper.pitiOrWarmth, .sukhaOrBliss, .nimittaArising, .dullnessCheck] {
            referencedCueIDs.insert(w.voiceCueID)
        }
        for p in PranayamaCatalog.practices {
            referencedCueIDs.insert(p.introVoiceCueID)
            referencedCueIDs.formUnion(p.stepsPerRound.compactMap(\.voiceCueID))
        }
        for minutes in 1...90 {
            referencedCueIDs.insert(SessionController.timeLeftCue(minutes: minutes).id)
        }
        for day in FirstWeekDay.all {
            referencedCueIDs.formUnion(day.lineStarts.indices.map(day.cueID(forLine:)))
        }
        referencedCueIDs.formUnion(["ask_finish", "ask_pause", "safety_grounding_followup"])
        referencedCueIDs.insert("prep_to_sit_bridge")
        referencedCueIDs.insert("session_return")
        referencedCueIDs.insert("safety_grounding")

        let bundledIDs = Set(manifest.bundledCues.map(\.id))
        let unreferencedBundled = bundledIDs.subtracting(referencedCueIDs)
        XCTAssertTrue(unreferencedBundled.isEmpty, "Bundled studio clips never referenced: \(unreferencedBundled)")
        XCTAssertEqual(referencedCueIDs.subtracting(bundledIDs), [], "The app asks for lines that were never recorded")

        // Verify system notification bell CAF exists and is <= 30s
        let bellURL = try XCTUnwrap(Bundle.main.url(forResource: "singing_bowl_bell", withExtension: "caf"))
        let bellFile = try AVAudioFile(forReading: bellURL)
        let bellDuration = Double(bellFile.length) / bellFile.processingFormat.sampleRate
        XCTAssertGreaterThan(bellDuration, 1.0)
        XCTAssertLessThanOrEqual(bellDuration, 30.0)
    }

    func testAllRequiredArtworkAssetsLoadCleanly() {
        let requiredImages = [
            "ZennyCelebrating", "ZennyIdle", "ZennySleepy",
            "ZennyMedCloud", "ZennyMedBody", "ZennyMedSprout",
            "BiomeMeadow", "BiomeBamboo", "BiomeTwilight",
            "BiomeSpringLake", "BiomeLotusPond", "BiomeRadiantSky"
        ]
        for name in requiredImages {
            let img = UIImage(named: name)
            XCTAssertNotNil(img, "Asset '\(name)' failed to load")
            if let img {
                XCTAssertGreaterThan(img.size.width, 100)
            }
        }
    }

    // MARK: - 2. Content Accuracy, Lineage Fidelity & Zero Developer Jargon (§5 & §13 #5)

    func testLineageFidelityTWIMHasNoBreathCuesAndBrahmHas7Stages() {
        let manifest = ContentManifest.shared

        // TWIM cues must NEVER instruct returning to the breath (fixes B5!)
        for stage in CurriculumCatalog.stages {
            let twimProto = stage.protocolFor(lineage: .twimMetta)
            for cueID in twimProto.allCueIDs {
                let text = manifest.cue(for: cueID).text.lowercased()
                XCTAssertFalse(
                    text.contains("return to the breath") || text.contains("return gently to the breath"),
                    "TWIM cue '\(cueID)' must never tell practitioners to return to the breath"
                )
            }
        }
        for hindrance in HindranceCategory.allCases {
            let text = hindrance.antidoteCue(for: .twimMetta).text.lowercased()
            XCTAssertFalse(text.contains("breath"), "TWIM antidote must center on Mettā & 6Rs, not breath")
        }

        // Ajahn Brahm's 7-stage ladder must actually contain all 7 stages (fixes B6!)
        let brahmSummary = JhanaLineage.forestBrahm.doorwaySummary
        for n in 1...7 {
            XCTAssertTrue(brahmSummary.contains("(\(n))"), "Ajahn Brahm doorwaySummary missing stage (\(n))")
        }

        // All 5 canonical Vasī must exist with accurate spelling (fixes B7!)
        XCTAssertEqual(VasiMastery.allCases.count, 5)
        XCTAssertEqual(VasiMastery.samapajjana.paliTitle, "Samāpajjana-vasī")
        XCTAssertTrue(VasiMastery.allCases.contains(.avajjana))
        XCTAssertTrue(VasiMastery.allCases.contains(.vutthana))

        // Zero developer jargon in user-facing text (§5.7)
        let forbidden = ["kokoro", "elevenlabs", "sfspeech", "nano banana", "duolingo"]
        let narration = StudioNarrationService()
        var userFacingTexts: [String] = [
            narration.engineDisplayName,
            MeditationVoiceGuide.mayaWarmFemale.displayName,
            MeditationVoiceGuide.mayaWarmFemale.subtitle,
            MeditationVoiceGuide.bodhiCalmMale.displayName,
            MeditationVoiceGuide.bodhiCalmMale.subtitle
        ]
        userFacingTexts += MeditationVoiceGuide.allCases.map { narration.statusDescription(for: $0) }
        userFacingTexts += JhanaLineage.allCases.map(\.doorwaySummary)
        userFacingTexts += CurriculumCatalog.stages.map(\.guidebookSummary)
        userFacingTexts += PranayamaCatalog.practices.map(\.benefitSummary)

        for sample in userFacingTexts {
            let lower = sample.lowercased()
            for term in forbidden {
                XCTAssertFalse(lower.contains(term), "Developer jargon '\(term)' leaked into UI text: \(sample)")
            }
        }
    }

    // MARK: - 3. Voice Lexicon Regression Suite (All 16 Phrases from Audit §2.2 + Negation + Confirmation)

    func testVoiceLexiconAudit22RegressionFalsePositivesAndIntentRouting() {
        // 14 everyday phrases that MUST NOT trigger any hindrance or sit control!
        let mustNotTrigger = [
            "the weekend sitting group",
            "I'll attend sitting tomorrow",
            "whatever",
            "my teacher said",
            "I reached a calm place",
            "feeling attached",
            "embracing this moment",
            "this is intense",
            "a painting on the wall",
            "undoubtedly peaceful",
            "heavy rain outside",
            "Zenny the sloth",
            "it's stuffy in here",
            "that's a blessing"
        ]
        for phrase in mustNotTrigger {
            XCTAssertNil(
                HindranceLexicon.match(in: phrase),
                "False positive! '\(phrase)' should NOT trigger any voice action"
            )
        }

        // Misrouted intents from §2.2 now go to the exact right contemplative intent!
        XCTAssertEqual(
            HindranceLexicon.match(in: "dullness"),
            .stateWhisper(.dullnessCheck, matchedPhrase: "dullness")
        )
        XCTAssertEqual(
            HindranceLexicon.match(in: "pure bliss"),
            .stateWhisper(.sukhaOrBliss, matchedPhrase: "bliss")
        )

        // Negation handling (§8.2 #2)
        XCTAssertNil(HindranceLexicon.match(in: "I am not sleepy anymore"))
        XCTAssertNil(HindranceLexicon.match(in: "no longer restless"))
        XCTAssertNil(HindranceLexicon.match(in: "never frustrated here"))

        // Long background conversation (> 8 words) ignored (§8.2 #4)
        XCTAssertNil(HindranceLexicon.match(in: "I told my friend yesterday that I was very sleepy after dinner"))

        // True positives for all 5 hindrances
        for hindrance in HindranceCategory.allCases {
            let res = HindranceLexicon.match(in: hindrance.displayName.lowercased())
            if case .hindrance(let matched, _) = res {
                XCTAssertEqual(matched, hindrance)
            } else {
                XCTFail("Expected '\(hindrance.displayName)' to match \(hindrance)")
            }
        }

        // Grounding safety & confirmation flow
        XCTAssertEqual(HindranceLexicon.match(in: "help"), .groundingHelp)
        XCTAssertEqual(HindranceLexicon.match(in: "I need to stop"), .groundingHelp)
        XCTAssertEqual(HindranceLexicon.match(in: "yes", awaitingConfirmation: true), .confirmAction)
        XCTAssertEqual(HindranceLexicon.match(in: "no", awaitingConfirmation: true), .cancelAction)
        XCTAssertEqual(HindranceLexicon.match(in: "finish sit"), .finishSit)
        XCTAssertEqual(HindranceLexicon.match(in: "pause sit"), .pauseSit)
        XCTAssertEqual(HindranceLexicon.match(in: "resume sit"), .resumeSit)
        XCTAssertEqual(HindranceLexicon.match(in: "settled"), .markSettled)
    }

    // MARK: - 4. Time, Calendar & Locale Tests (Thai Buddhist, Arabic, DST, Midnight Rollover)

    func testDayKeyIsImmuneToThaiBuddhistCalendarAndArabicNumerals() {
        var greg = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        greg.timeZone = utc
        let date = greg.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 10))!

        let key = DayKey(date: date, timeZone: utc)
        XCTAssertEqual(key.rawValue, "2026-12-18", "DayKey must always be Gregorian ASCII yyyy-MM-dd (not Thai 2569)")

        // DST spring-forward test (America/New_York March 8, 2026)
        let ny = TimeZone(identifier: "America/New_York")!
        let beforeDST = DayKey(year: 2026, month: 3, day: 7)
        let onDST = beforeDST.addingDays(1, timeZone: ny)
        let afterDST = onDST.addingDays(1, timeZone: ny)
        XCTAssertEqual(onDST.rawValue, "2026-03-08")
        XCTAssertEqual(afterDST.rawValue, "2026-03-09")

        // DST fall-back test (America/New_York November 1, 2026)
        let fallBack = DayKey(year: 2026, month: 11, day: 1)
        XCTAssertEqual(fallBack.addingDays(1, timeZone: ny).rawValue, "2026-11-02")
        XCTAssertEqual(fallBack.addingDays(-1, timeZone: ny).rawValue, "2026-10-31")
    }

    func testMidnightRolloverResetsDailyCapsAndRefreshesIntentions() async throws {
        let ctx = try makeInMemoryContext()
        let utc = TimeZone(secondsFromGMT: 0)!
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = utc
        let day1 = greg.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 23, minute: 50))!
        let clock = MutableTestClock(start: day1)

        ZenGameEngine.bootstrapIfNeeded(context: ctx, clock: clock, timeZone: utc)
        let profile = try XCTUnwrap(try ctx.fetch(FetchDescriptor<UserProfile>()).first)
        let mockHK = MockHealthStore()

        // Complete a sit on Day 1
        _ = await ZenGameEngine.recordCompletedSit(
            stage: .foundation,
            lineage: .suttaBrasington,
            actualActiveSeconds: 1200,
            plannedDurationSeconds: 1200,
            clarityQuality: .calmAndClear,
            factorTags: [.wholeBodyEase],
            readinessSigns: [.steadyPosture],
            vasiMasteries: [],
            hindranceCounts: [:],
            spokenVoiceTriggersCount: 0,
            preSitPranayamaName: nil,
            soundscape: .silence,
            profile: profile,
            context: ctx,
            healthKit: mockHK,
            clock: clock,
            timeZone: utc
        )
        XCTAssertEqual(profile.todayCalmXP, 30)
        XCTAssertEqual(profile.todaySeedsEarned, 30)

        // Advance past midnight to Day 2
        clock.advance(by: 20 * 60)
        ZenGameEngine.refreshForCurrentDay(profile: profile, context: ctx, clock: clock, timeZone: utc)

        XCTAssertEqual(profile.todayCalmXP, 0)
        XCTAssertEqual(profile.todaySeedsEarned, 0)
        XCTAssertEqual(profile.todayDayKey, "2026-06-11")
    }

    // MARK: - 5. Truthfulness Tests (Zero Fake Defaults, Exact HealthKit Intervals, Short Sits, Readiness)

    func testFreshBootstrapStartsWithZeroFabricatedData() throws {
        let ctx = try makeInMemoryContext()
        ZenGameEngine.bootstrapIfNeeded(context: ctx)

        let profiles = try ctx.fetch(FetchDescriptor<UserProfile>())
        let sessions = try ctx.fetch(FetchDescriptor<SessionRecord>())

        XCTAssertEqual(profiles.count, 1)
        XCTAssertEqual(sessions.count, 0, "Fresh install must have ZERO seeded fake sits!")

        let profile = try XCTUnwrap(profiles.first)
        XCTAssertEqual(profile.lotusSeeds, 0)
        XCTAssertEqual(profile.totalCalmXP, 0)
        XCTAssertEqual(profile.todayCalmXP, 0)

        let stats = PracticeStatsCalculator.compute(from: sessions)
        XCTAssertEqual(stats.totalSits, 0)
        XCTAssertEqual(stats.totalSeconds, 0)
        XCTAssertEqual(stats.daysPracticedLast7, 0)
    }

    func testShortSitEarnsZeroRewardsAndWritesExactHealthIntervalWithoutInflation() async throws {
        let ctx = try makeInMemoryContext()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = MutableTestClock(start: start)
        ZenGameEngine.bootstrapIfNeeded(context: ctx, clock: clock)
        let profile = try XCTUnwrap(try ctx.fetch(FetchDescriptor<UserProfile>()).first)
        profile.healthKitSyncEnabled = true
        let mockHK = MockHealthStore()

        // 25-second sit on a 20-minute plan: must be recorded as 25s (NOT 60s!), earn 0 XP, 0 seeds!
        let interval = DateInterval(start: start, duration: 25)
        clock.advance(by: 25)

        let outcome = await ZenGameEngine.recordCompletedSit(
            stage: .foundation,
            lineage: .suttaBrasington,
            actualActiveSeconds: 25,
            plannedDurationSeconds: 1200,
            activeIntervals: [interval],
            clarityQuality: .calmAndClear,
            factorTags: [],
            readinessSigns: [.steadyPosture],
            vasiMasteries: [],
            hindranceCounts: [:],
            spokenVoiceTriggersCount: 0,
            preSitPranayamaName: nil,
            soundscape: .silence,
            profile: profile,
            context: ctx,
            healthKit: mockHK,
            clock: clock
        )

        XCTAssertTrue(outcome.isShortSit)
        XCTAssertEqual(outcome.actualSeconds, 25)
        XCTAssertEqual(outcome.xpEarned, 0)
        XCTAssertEqual(outcome.seedsEarned, 0)

        // Verify HealthKit got the exact 25-second interval, NOT 60 seconds!
        XCTAssertEqual(mockHK.savedIntervalsLog.count, 1)
        XCTAssertEqual(mockHK.savedIntervalsLog[0][0].duration, 25, accuracy: 0.01)

        // Verify deleting the sit also deletes its saved Apple Health sample IDs!
        let savedRecord = try XCTUnwrap(try ctx.fetch(FetchDescriptor<SessionRecord>()).first)
        XCTAssertEqual(savedRecord.durationSeconds, 25)
        XCTAssertEqual(savedRecord.healthKitSampleIDs.count, 1)
        let expectedDeletedIDs = savedRecord.healthKitSampleIDs
        _ = await ZenGameEngine.deleteSession(savedRecord, context: ctx, healthKit: mockHK)
        XCTAssertEqual(mockHK.deletedIDsLog.last, expectedDeletedIDs)
    }

    func testStagePracticeSummaryReportsFactsForItsOwnStageOnly() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        func sit(_ stage: JhanaStage, day: Int, seconds: Int = 1500, clarity: ClarityQuality = .vividAndBright) -> SessionSnapshot {
            SessionSnapshot(
                stage: stage,
                date: base.addingTimeInterval(Double(day * 86_400)),
                durationSeconds: seconds,
                clarityQuality: clarity,
                vasiMasteries: [.samapajjana, .avajjana]
            )
        }

        let sits = [
            sit(.firstJhana, day: 0),
            sit(.firstJhana, day: 0, seconds: 300),
            sit(.firstJhana, day: 2),
            sit(.secondJhana, day: 3, clarity: .heavyDullness)
        ]
        let summary = StagePracticeEngine.summarize(stage: .firstJhana, sessions: sits)
        XCTAssertEqual(summary.sits, 3, "Every sit counts as practice, however short")
        XCTAssertEqual(summary.countText, "3 sits")
        XCTAssertFalse(summary.recentSitFeltDull, "A foggy sit in another stage says nothing about this one")
        XCTAssertEqual(summary.notedSigns, [VasiMastery.avajjana.fullDescription, VasiMastery.samapajjana.fullDescription])

        let untouched = StagePracticeEngine.summarize(stage: .fourthJhana, sessions: sits)
        XCTAssertEqual(untouched.sits, 0)
        XCTAssertTrue(untouched.notedSigns.isEmpty)
    }

    func testSittingNeverChangesTheChosenStage() async throws {
        let ctx = try makeInMemoryContext()
        let profile = UserProfile()
        profile.activeStage = .secondJhana
        ctx.insert(profile)
        for _ in 0..<8 {
            _ = await ZenGameEngine.recordCompletedSit(
                stage: .foundation,
                lineage: .suttaBrasington,
                actualActiveSeconds: 1500,
                plannedDurationSeconds: 1500,
                clarityQuality: .vividAndBright,
                factorTags: [],
                readinessSigns: ReadinessSign.allCases,
                vasiMasteries: [],
                hindranceCounts: [:],
                spokenVoiceTriggersCount: 0,
                preSitPranayamaName: nil,
                soundscape: .silence,
                profile: profile,
                context: ctx,
                healthKit: MockHealthStore()
            )
        }
        XCTAssertEqual(profile.activeStage, .secondJhana, "Only the meditator moves between stages")
    }

    func testDailyXPAndSeedsCapsAreStrictlyEnforced() async throws {
        let ctx = try makeInMemoryContext()
        ZenGameEngine.bootstrapIfNeeded(context: ctx)
        let profile = try XCTUnwrap(try ctx.fetch(FetchDescriptor<UserProfile>()).first)
        let mockHK = MockHealthStore()

        for _ in 0..<4 {
            _ = await ZenGameEngine.recordCompletedSit(
                stage: .foundation,
                lineage: .suttaBrasington,
                actualActiveSeconds: 1500,
                plannedDurationSeconds: 1500,
                clarityQuality: .calmAndClear,
                factorTags: [.wholeBodyEase],
                readinessSigns: [.steadyPosture],
                vasiMasteries: [],
                hindranceCounts: [:],
                spokenVoiceTriggersCount: 0,
                preSitPranayamaName: nil,
                soundscape: .silence,
                profile: profile,
                context: ctx,
                healthKit: mockHK
            )
        }

        XCTAssertEqual(profile.todayCalmXP, RewardPolicy.dailyCalmXPCap, "Daily XP must cap at 40")
        XCTAssertEqual(profile.todaySeedsEarned, RewardPolicy.dailySeedsCap, "Daily seeds must cap at 80")
    }

    // MARK: - 6. SessionClock, CueScheduler & SessionController State Machine Tests

    func testSessionClockExcludesPausedIntervalsAccurately() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var clock = SessionClock(startedAt: t0, plannedDuration: 600)

        // Sit 120s, pause 60s, sit 180s -> active elapsed = 300s, paused = 60s, 2 active DateIntervals
        clock.pause(at: t0.addingTimeInterval(120))
        clock.resume(at: t0.addingTimeInterval(180))
        let end = t0.addingTimeInterval(360)

        XCTAssertEqual(clock.elapsed(at: end), 300, accuracy: 0.01)
        XCTAssertEqual(clock.totalPaused(at: end), 60, accuracy: 0.01)
        XCTAssertEqual(clock.remaining(at: end), 300, accuracy: 0.01)

        let intervals = clock.activeDateIntervals(endingAt: end)
        XCTAssertEqual(intervals.count, 2)
        XCTAssertEqual(intervals[0].duration, 120, accuracy: 0.01)
        XCTAssertEqual(intervals[1].duration, 180, accuracy: 0.01)
    }

    func testCueSchedulerHonorsGuidanceDensityAndIntervalBells() {
        let stage1Plan = CurriculumCatalog.curriculum(for: .foundation).protocolFor(lineage: .suttaBrasington)
        let stage6Plan = CurriculumCatalog.curriculum(for: .fourthJhana).protocolFor(lineage: .suttaBrasington)

        // B1 fix: .openingOnly with closingCueEnabled=false speaks ONLY ONCE!
        let openingOnly = CueScheduler(
            protocolPlan: stage1Plan,
            plannedDuration: 1200,
            guidanceDensity: .openingOnly,
            closingCueEnabled: false,
            intervalBell: .none,
            startedFromPrepBridge: false
        )
        let voiceEvents = openingOnly.events.filter {
            if case .voiceCue = $0.kind { return true }
            return false
        }
        XCTAssertEqual(voiceEvents.count, 1, "Opening Pointer Only must speak exactly once")

        // B2 fix: intervalBell = .none schedules ZERO interval bells; .every10Minutes schedules bells at 600s & 1200s
        let bellNoneCount = openingOnly.events.filter { $0.kind == .intervalBell }.count
        XCTAssertEqual(bellNoneCount, 0)

        let periodicBells = CueScheduler(
            protocolPlan: stage1Plan,
            plannedDuration: 1800,
            guidanceDensity: .bellsOnly,
            closingCueEnabled: false,
            intervalBell: .every10Minutes,
            startedFromPrepBridge: false
        )
        XCTAssertEqual(periodicBells.events.filter { $0.kind == .intervalBell }.count, 2)
        XCTAssertEqual(periodicBells.events.filter { if case .voiceCue = $0.kind { return true }; return false }.count, 0)

        // B3 fix: .openingAndSparse schedules u2_clear (Stage 1 Brasington) and u7_insight_emerge (Stage 6)
        let sparseS1 = CueScheduler(
            protocolPlan: stage1Plan,
            plannedDuration: 1200,
            guidanceDensity: .openingAndSparse,
            closingCueEnabled: true,
            intervalBell: .none,
            startedFromPrepBridge: false
        )
        let s1IDs = sparseS1.events.compactMap { event -> String? in
            if case .voiceCue(let id) = event.kind { return id }
            return nil
        }
        XCTAssertTrue(s1IDs.contains("u2_clear"), "u2_clear must be scheduled in Stage 1 sparse mode")

        let sparseS6 = CueScheduler(
            protocolPlan: stage6Plan,
            plannedDuration: 1800,
            guidanceDensity: .openingAndSparse,
            closingCueEnabled: true,
            intervalBell: .none,
            startedFromPrepBridge: false
        )
        let s6IDs = sparseS6.events.compactMap { event -> String? in
            if case .voiceCue(let id) = event.kind { return id }
            return nil
        }
        XCTAssertTrue(s6IDs.contains("u7_insight_emerge"), "u7_insight_emerge must be scheduled in Stage 6")
    }

    func testSessionControllerVoiceConfirmationPauseResumeAndGrounding() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = MutableTestClock(start: start)
        let sound = SoundscapeEngine()
        let haptics = HapticBreathEngine()
        let bells = MockBellScheduler()
        let profile = UserProfile()

        let config = JhanaSitConfig(
            stage: .foundation,
            lineage: .suttaBrasington,
            durationMinutes: 20,
            guidanceDensity: .bellsOnly,
            soundscape: .silence,
            voiceListeningEnabled: false
        )
        let controller = SessionController(
            config: config,
            soundscapeEngine: sound,
            hapticEngine: haptics,
            bellScheduler: bells,
            draftStore: InMemoryDraftStore(),
            clockProvider: clock
        )
        controller.startIfSitting(profile: profile)

        // "finish sit" MUST require confirmation and NOT end the sit immediately!
        controller.handleVoiceEvent(.finishSit)
        XCTAssertEqual(controller.pendingConfirmation, .finish)
        XCTAssertEqual(controller.phase, .sitting)

        // Cancelling returns cleanly to sitting
        controller.handleVoiceEvent(.cancelAction)
        XCTAssertNil(controller.pendingConfirmation)
        XCTAssertEqual(controller.phase, .sitting)

        // Pausing + voice "resume sit" works while paused (fixes B11!)
        controller.pauseSit(reason: .userRequested)
        XCTAssertEqual(controller.phase, .paused(.userRequested))
        controller.handleVoiceEvent(.resumeSit)
        XCTAssertEqual(controller.phase, .sitting)

        // "help" enters grounding safety mode immediately
        controller.handleVoiceEvent(.groundingHelp)
        XCTAssertEqual(controller.phase, .grounding)
        controller.cleanupAndDiscard()
    }

    /// Regression: guidance used to be triggered by the on-screen timer view, so it stopped when the phone locked.
    func testScheduledGuidancePlaysWithoutAnyViewAndHoldsSilentEngineOnlyUntilLastCue() async throws {
        let clock = MutableTestClock(start: Date(timeIntervalSince1970: 1_800_000_000))
        let sound = SoundscapeEngine()
        let controller = SessionController(
            config: JhanaSitConfig(
                stage: .foundation,
                lineage: .suttaBrasington,
                durationMinutes: 20,
                guidanceDensity: .openingAndSparse,
                soundscape: .silence,
                voiceListeningEnabled: false
            ),
            soundscapeEngine: sound,
            hapticEngine: HapticBreathEngine(),
            bellScheduler: MockBellScheduler(),
            draftStore: InMemoryDraftStore(),
            clockProvider: clock
        )
        controller.startIfSitting(profile: UserProfile())
        XCTAssertTrue(sound.holdsEngineForScheduledGuidance)

        // No view and no explicit tick: the controller's own heartbeat must pick up the 25% cue.
        clock.advance(by: 301)
        try await Task.sleep(for: .seconds(2.5))
        XCTAssertEqual(controller.activeBannerMessage, ContentManifest.shared.cue(for: "u1_wholebody").text)
        XCTAssertTrue(sound.holdsEngineForScheduledGuidance)

        // After the closing cue (90s before the end) nothing audible is left, so the hold is released.
        clock.advance(by: 360)
        controller.evaluateTick()
        clock.advance(by: 450)
        controller.evaluateTick()
        XCTAssertFalse(sound.holdsEngineForScheduledGuidance)
        controller.cleanupAndDiscard()
    }

    // MARK: - Guided First Week

    func testFirstWeekLinesLeaveRoomForSilenceInBothVoices() throws {
        XCTAssertEqual(FirstWeekDay.all.map(\.number), Array(1...7))
        let end = TimeInterval(FirstWeekDay.minutes * 60)
        for day in FirstWeekDay.all {
            for (index, start) in day.lineStarts.enumerated() {
                let next = index + 1 < day.lineStarts.count ? day.lineStarts[index + 1] : end
                for guide in MeditationVoiceGuide.allCases {
                    let cueID = day.cueID(forLine: index)
                    let duration = try XCTUnwrap(ContentManifest.shared.duration(for: cueID, guide: guide))
                    XCTAssertGreaterThanOrEqual(next - start - duration, 4.5, "\(cueID) by \(guide.shortName) runs into what follows")
                }
            }
        }
    }

    func testGuidedDaySpeaksItsOwnLinesEvenWithVoiceGuidanceOffAndRepeatsAnInterruptedOne() {
        let clock = MutableTestClock(start: Date(timeIntervalSince1970: 1_800_000_000))
        let sound = SoundscapeEngine()
        let profile = UserProfile()
        profile.voiceGuidanceEnabled = false
        let controller = SessionController(
            config: JhanaSitConfig(guidedDay: FirstWeekDay.all[0], profile: profile),
            soundscapeEngine: sound,
            hapticEngine: HapticBreathEngine(),
            bellScheduler: MockBellScheduler(),
            draftStore: InMemoryDraftStore(),
            clockProvider: clock
        )
        controller.startIfSitting(profile: profile)
        clock.advance(by: 6)
        controller.evaluateTick()
        let firstLine = ContentManifest.shared.cue(for: "week1_day1_01").text
        XCTAssertEqual(controller.activeBannerMessage, firstLine)
        XCTAssertTrue(sound.narrationEngine.lastPlayedSource.contains("week1_day1_01"))

        // Paused in the middle of the line: it is said again on resuming.
        clock.advance(by: 3)
        controller.pauseSit()
        clock.advance(by: 60)
        controller.resumeSit()
        XCTAssertEqual(controller.activeBannerMessage, firstLine)

        // Paused in the silence after it: nothing is repeated.
        clock.advance(by: 29)
        controller.pauseSit()
        controller.resumeSit()
        XCTAssertEqual(controller.activeBannerMessage, "Returning gently to stillness.")
        controller.cleanupAndDiscard()
    }

    func testFirstWeekDayIsFinishedOnlyByAFullSitOfThatDay() {
        let day2 = SessionRecord(stage: .foundation, title: FirstWeekDay.all[1].sitTitle, durationSeconds: 600)
        let shortDay3 = SessionRecord(stage: .foundation, title: FirstWeekDay.all[2].sitTitle, durationSeconds: 60, isShortSit: true)
        let ordinary = SessionRecord(stage: .foundation, title: JhanaStage.foundation.shortTitle, durationSeconds: 600)
        XCTAssertEqual(FirstWeekDay.finishedNumbers(in: [day2, shortDay3, ordinary]), [2])
    }

    func testGroundingIsSpokenEvenWithVoiceGuidanceOff() {
        let sound = SoundscapeEngine()
        let profile = UserProfile()
        profile.voiceGuidanceEnabled = false
        let controller = SessionController(
            config: JhanaSitConfig(
                stage: .foundation,
                lineage: .suttaBrasington,
                durationMinutes: 20,
                guidanceDensity: .bellsOnly,
                soundscape: .silence,
                voiceListeningEnabled: false
            ),
            soundscapeEngine: sound,
            hapticEngine: HapticBreathEngine(),
            bellScheduler: MockBellScheduler(),
            draftStore: InMemoryDraftStore()
        )
        controller.startIfSitting(profile: profile)
        controller.triggerGroundingSupport()
        XCTAssertTrue(sound.narrationEngine.lastPlayedSource.contains("safety_grounding"))
        controller.cleanupAndDiscard()
    }

    func testTimeLeftIsRoundedToARecordedLine() {
        XCTAssertEqual(SessionController.timeLeftCue(minutes: 1).id, "time_left_01")
        XCTAssertEqual(SessionController.timeLeftCue(minutes: 12).id, "time_left_10")
        XCTAssertEqual(SessionController.timeLeftCue(minutes: 13).id, "time_left_15")
        XCTAssertEqual(SessionController.timeLeftCue(minutes: 90).id, "time_left_90")
    }

    func testReturningLongAfterTheEndBellCreditsOnlyThePlannedSit() {
        let clock = MutableTestClock(start: Date(timeIntervalSince1970: 1_800_000_000))
        let controller = SessionController(
            config: JhanaSitConfig(
                stage: .foundation,
                lineage: .suttaBrasington,
                durationMinutes: 20,
                guidanceDensity: .bellsOnly,
                soundscape: .silence,
                voiceListeningEnabled: false
            ),
            soundscapeEngine: SoundscapeEngine(),
            hapticEngine: HapticBreathEngine(),
            bellScheduler: MockBellScheduler(),
            draftStore: InMemoryDraftStore(),
            clockProvider: clock
        )
        controller.startIfSitting(profile: UserProfile())
        clock.advance(by: 45 * 60)
        controller.handleScenePhaseChange(.active)
        XCTAssertEqual(controller.phase, .emerging)
        XCTAssertEqual(controller.completedActiveSeconds, 1200)
        controller.cleanupAndDiscard()
    }

    // MARK: - Zenny's Behaviour

    /// Plays Zenny at 30 fps from a fixed seed and returns every pose.
    private func play(_ motion: ZennyMotion, from start: Double = 0, seconds: Double, input: ZennyInput) -> [ZennyPose] {
        stride(from: start, to: start + seconds, by: 1.0 / 30.0).map { motion.pose(at: $0, input: input) }
    }

    func testZennyFollowsAnOutsideBreathExactly() {
        let motion = ZennyMotion(seed: 7)
        let inhale = ZennyInput(mood: .meditating, breath: ZennyBreath(fullness: 1, duration: 4))
        let breathingIn = play(motion, seconds: 4.2, input: inhale)
        XCTAssertLessThan(breathingIn[15].lungs, 0.4)
        XCTAssertEqual(breathingIn.last?.lungs ?? 0, 1, accuracy: 0.01)

        let exhale = ZennyInput(mood: .meditating, breath: ZennyBreath(fullness: 0, duration: 8))
        let breathingOut = play(motion, from: 4.2, seconds: 8.2, input: exhale)
        XCTAssertGreaterThan(breathingOut[60].lungs, 0.6, "A long exhale must not collapse early")
        XCTAssertEqual(breathingOut.last?.lungs ?? 1, 0, accuracy: 0.01)
    }

    func testZennyBlinksLikeSomeoneAwakeAndKeepsEyesClosedWhileMeditating() {
        let awake = play(ZennyMotion(seed: 3), seconds: 60, input: ZennyInput(mood: .idle))
        XCTAssertEqual(awake.first?.eyeClosure ?? 1, 0, accuracy: 0.01)
        let blinks = zip(awake, awake.dropFirst()).filter { $0.blink == 0 && $1.blink > 0 }.count
        XCTAssertTrue((8...35).contains(blinks), "Blinked \(blinks) times in a minute")

        let sitting = play(ZennyMotion(seed: 3), seconds: 60, input: ZennyInput(mood: .meditating))
        XCTAssertTrue(sitting.allSatisfy { $0.eyeClosure > 0.95 })
    }

    func testZennyKeepsHimselfBusyWithoutLeavingHisArtwork() {
        let alone = play(ZennyMotion(seed: 11), seconds: 180, input: ZennyInput(mood: .idle))
        XCTAssertTrue(alone.contains { $0[.rightHeight] < 320 }, "He should raise a hand within three minutes")
        for channel in ZennyChannel.allCases {
            XCTAssertTrue(alone.allSatisfy { $0[channel].isFinite }, "\(channel) went wrong")
        }
        XCTAssertTrue(alone.allSatisfy { abs($0[.tilt]) < 26 && abs($0[.squash]) < 0.3 && $0[.leftOut] < 390 && $0[.rightOut] < 390 })
    }

    func testZennyWatchesAFingerAndGigglesWhenTapped() {
        var input = ZennyInput(mood: .idle)
        input.touch = ZennyPoint(x: 0.6, y: -0.3)
        let motion = ZennyMotion(seed: 11)
        let looking = play(motion, seconds: 1, input: input)
        XCTAssertGreaterThan(looking.last?[.gazeX] ?? 0, 0.7)
        XCTAssertLessThan(looking.last?[.gazeY] ?? 0, -0.3)

        motion.tap()
        let giggling = play(motion, from: 1, seconds: 1, input: ZennyInput(mood: .idle))
        XCTAssertTrue(giggling.contains { $0[.joy] > 0.8 && $0[.mouthOpen] > 0.4 })
    }

    func testZennyGesturesAreInOrderAndEndInTime() {
        for gesture in ZennyGesture.idle + [.cheer, .giggle, .bow, .startle] {
            let times = gesture.keys.map(\.time)
            XCTAssertEqual(times, times.sorted())
            XCTAssertLessThan(times.last ?? 0, gesture.length)
        }
    }

    // MARK: - 7. Pranayama Catalog Accuracy, Safety & Honest Credit

    func testPranayamaCatalogAccuracyAndRoundGatedRewards() throws {
        let ctx = try makeInMemoryContext()
        ZenGameEngine.bootstrapIfNeeded(context: ctx)
        let profile = try XCTUnwrap(try ctx.fetch(FetchDescriptor<UserProfile>()).first)

        XCTAssertEqual(PranayamaCatalog.practices.count, 7)
        XCTAssertNotNil(PranayamaCatalog.practice(withID: "cyclic-sighing"))
        XCTAssertNotNil(PranayamaCatalog.practice(withID: "resonance-breathing"))

        let b478 = try XCTUnwrap(PranayamaCatalog.practice(withID: "breath-478"))
        XCTAssertEqual(b478.defaultRounds, 4, "4-7-8 must default to 4 rounds per Weil's guideline")
        XCTAssertEqual(b478.maxRounds, 8)
        XCTAssertFalse(b478.benefitSummary.lowercased().contains("tranquilizer"))

        let nadi = try XCTUnwrap(PranayamaCatalog.practice(withID: "nadi-shodhana"))
        XCTAssertFalse(nadi.benefitSummary.lowercased().contains("hemisphere"))

        let sama = try XCTUnwrap(PranayamaCatalog.practice(withID: "sama-vritti"))
        XCTAssertEqual(sama.introVoiceCueID, "pranayama_sama_vritti_intro", "Sama Vritti must have its own intro cue (B29)")

        let kapal = try XCTUnwrap(PranayamaCatalog.practice(withID: "kapalabhati"))
        let kapalSafety = try XCTUnwrap(kapal.safetyNotice).lowercased()
        XCTAssertTrue(kapalSafety.contains("panic"))
        XCTAssertTrue(kapalSafety.contains("tingling"))
        XCTAssertFalse(kapal.completionMessage.lowercased().contains("nervous system is settled"))

        // 0 completed rounds -> 0 seeds, no intention credit!
        let zeroEval = ZenGameEngine.recordPranayamaSession(
            practice: nadi,
            actualElapsedSeconds: 5,
            roundsCompleted: 0,
            plannedRounds: 6,
            chainedIntoSit: false,
            profile: profile,
            context: ctx
        )
        XCTAssertEqual(zeroEval.seedsEarned, 0)
        XCTAssertFalse(zeroEval.qualifiesForIntention)
        XCTAssertEqual(profile.lotusSeeds, 0)

        // Completing 6/6 rounds earns proportional seeds & credits intention
        let fullEval = ZenGameEngine.recordPranayamaSession(
            practice: nadi,
            actualElapsedSeconds: 96,
            roundsCompleted: 6,
            plannedRounds: 6,
            chainedIntoSit: true,
            profile: profile,
            context: ctx
        )
        XCTAssertEqual(fullEval.seedsEarned, 10)
        XCTAssertTrue(fullEval.qualifiesForIntention)
        XCTAssertEqual(profile.lotusSeeds, 10)
    }

    // MARK: - 8. Export, Delete All & Subtle Dullness Stage Check

    func testSubtleDullnessFlagRespectsStageAndExportProducesValidJSONAndCSV() async throws {
        let stage1Fog = SessionRecord(stage: .foundation, title: "Foundation", durationSeconds: 600, clarityQuality: .slightlyFoggy)
        let stage5Fog = SessionRecord(stage: .thirdJhana, title: "Third Jhāna", durationSeconds: 1800, clarityQuality: .slightlyFoggy)

        XCTAssertFalse(stage1Fog.flaggedSubtleDullness, "B24: 3rd/4th jhāna fog flag must respect stage")
        XCTAssertTrue(stage5Fog.flaggedSubtleDullness)

        let json = PracticeDataExporter.jsonString(sessions: [stage1Fog, stage5Fog])
        let decoded = try JSONDecoder().decode(PracticeDataExporter.ExportPayload.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.sits.count, 2)

        let csv = PracticeDataExporter.csvString(sessions: [stage1Fog, stage5Fog])
        XCTAssertTrue(csv.contains("date,stage,lineage"))
        XCTAssertEqual(csv.split(separator: "\n").count, 3)
    }

    // MARK: - 9. Functional Audit Regression Tests (F1, F6, F10, V4)

    func testMidSitSoundscapeSwitchFromSilenceRestartsAudioEngine() {
        let engine = SoundscapeEngine()
        engine.configureSessionForSit(micEnabled: false, mixWithOthers: false)
        engine.start(soundscape: .silence)
        XCTAssertFalse(engine.isRunning, "Pure Silence with mic off should not spin engine unnecessarily")

        // Switching to Forest Rain mid-sit must wake the audio engine immediately (F1)
        engine.currentSoundscape = .forestRain
        XCTAssertTrue(engine.isRunning, "Switching from Pure Silence to Forest Rain mid-sit must start AVAudioEngine")
        engine.stop()
    }

    func testSitSetupStageSyncDeleteAllInPlaceAndGlossaryEntry() async throws {
        let ctx = try makeInMemoryContext()
        ZenGameEngine.bootstrapIfNeeded(context: ctx)
        let profile = try XCTUnwrap(try ctx.fetch(FetchDescriptor<UserProfile>()).first)
        profile.hasCompletedOnboarding = true
        profile.displayName = "Gautam"
        profile.activeStage = .foundation

        // F6: SitSetupModel initializes to Stage 1, then tracks external profile.activeStage updates
        let setup = SitSetupModel()
        setup.initializeIfNeeded(from: profile)
        XCTAssertEqual(setup.selectedStage, .foundation)

        profile.activeStage = .thirdJhana
        setup.initializeIfNeeded(from: profile)
        XCTAssertEqual(setup.selectedStage, .thirdJhana)
        XCTAssertEqual(setup.durationMinutes, Double(JhanaStage.thirdJhana.defaultSitMinutes))

        // F10: deleteAllUserData resets existing profile in place without un-completing onboarding
        let mockHK = MockHealthStore()
        _ = await ZenGameEngine.deleteAllUserData(context: ctx, healthKit: mockHK)
        let profilesAfter = try ctx.fetch(FetchDescriptor<UserProfile>())
        XCTAssertEqual(profilesAfter.count, 1)
        XCTAssertEqual(profile.displayName, "Practitioner")
        XCTAssertEqual(profile.activeStage, .foundation)
        XCTAssertTrue(profile.hasCompletedOnboarding, "Delete All should keep onboarding completed and avoid stale-profile replacement")

        // V4: Pāli Glossary includes Jhāyī
        XCTAssertTrue(PaliGlossary.entries.contains(where: { $0.id == "jhayi" && $0.term == "Jhāyī" }))
    }

    // MARK: - 10. Pre-TestFlight & iPhone Duo Compatibility Tests

    func testDuoPaneLayoutMetricsScalingAcrossFormFactors() {
        // Folded iPhone Duo outer display (466x678 minus top bar -> ~380x590 content)
        let duoFolded = DuoPaneLayoutMetrics(
            availableSize: CGSize(width: 380, height: 590),
            isLandscape: false,
            isCompactHeight: true,
            isHingeSplit: false
        )
        XCTAssertEqual(duoFolded.centerpieceScale, 0.74, accuracy: 0.001)

        // Folded iPhone Duo landscape (678x466 minus chrome -> ~590x380 content)
        let duoFoldedLandscape = DuoPaneLayoutMetrics(
            availableSize: CGSize(width: 590, height: 380),
            isLandscape: true,
            isCompactHeight: true,
            isHingeSplit: false
        )
        XCTAssertGreaterThanOrEqual(duoFoldedLandscape.centerpieceScale, 0.60)
        XCTAssertLessThanOrEqual(duoFoldedLandscape.centerpieceScale, 1.0)

        // Unfolded iPhone Duo inner display (669x951 minus chrome -> ~669x860 content)
        let duoUnfolded = DuoPaneLayoutMetrics(
            availableSize: CGSize(width: 669, height: 860),
            isLandscape: false,
            isCompactHeight: false,
            isHingeSplit: false
        )
        XCTAssertEqual(duoUnfolded.centerpieceScale, 1.0, accuracy: 0.001)
        XCTAssertFalse(AdaptiveLayoutMetrics.isWideGrid(width: 669, dynamicTypeSize: .large))

        // iPad Pro 13-inch Portrait (1032x1376) and Landscape (1376x1032)
        let ipad13Portrait = DuoPaneLayoutMetrics(
            availableSize: CGSize(width: 1032, height: 1280),
            isLandscape: false,
            isCompactHeight: false,
            isHingeSplit: false
        )
        XCTAssertTrue(ipad13Portrait.isLargeCanvas)
        XCTAssertEqual(ipad13Portrait.centerpieceScale, 1.42, accuracy: 0.001)
        XCTAssertTrue(AdaptiveLayoutMetrics.isWideGrid(width: 1032, dynamicTypeSize: .large))
        XCTAssertTrue(AdaptiveLayoutMetrics.isWideGrid(width: 1376, dynamicTypeSize: .large))
        XCTAssertFalse(AdaptiveLayoutMetrics.isWideGrid(width: 1032, dynamicTypeSize: .xxLarge))
    }

    func testCleanBootstrapReturnsContainerWithoutRecoveryNotice() {
        let bootstrap = PersistentStoreBootstrap.makeContainer(arguments: ["-ZPCleanState"])
        XCTAssertNotNil(bootstrap.container)
        XCTAssertNil(bootstrap.recoveryNotice)
    }
}
