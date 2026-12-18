# ZenPath: Full Audit & Recommendations

| | |
|---|---|
| **Date** | 18 December 2026 |
| **Scope** | The whole `ZenPath` Xcode project: 25 app Swift files (≈7,440 lines), the unit and UI tests, the ElevenLabs voice script, Info.plist, entitlements, build settings and assets. Also covers how accurate the meditation content is, App Store readiness, and product strategy. |
| **Toolchain** | Xcode 27.1 (27A9275), simulator runtimes iOS 26.5 / 27.0 / 27.1 |
| **Project changes made** | None. This file is the only output. |

### How this audit was done
- **Read** every app source file in full, plus both test targets, `scripts/generate_elevenlabs_voices.py`, `Info.plist`, the entitlements and `project.pbxproj`.
- **Built** Debug for the simulator: it succeeds with **0 warnings**. **Rebuilt** in Swift 6 language mode with `SWIFT_STRICT_CONCURRENCY=complete`: also **0 warnings**. The clean result is misleading. Two `@unchecked Sendable` types silence real data races (§3.2).
- **Measured**:
  - asset sizes and pixel dimensions
  - audio formats and durations
  - orphaned and unreachable resources
  - WCAG contrast for every theme color pair, with passing replacements worked out (§6.1)
- **Ran** a faithful copy of the voice-command matcher against everyday phrases (§2.2).
- **Researched**:
  - Apple platform APIs: SpeechAnalyzer, AlarmKit, HKStateOfMind, Bluetooth high-quality recording, iPadOS 26 changes
  - App Review Guidelines (quoted word for word where cited)
  - ElevenLabs licensing
  - primary meditation sources: Ajahn Brahm, the Visuddhimagga, translations of the Sāmaññaphala Sutta (DN 2), SuttaCentral licensing
  - breathing research
  - research on meditation's adverse effects

  All of it is listed in §16.

**Priority:** **P0** = blocks shipping or breaks user trust · **P1** = high · **P2** = medium · **P3** = polish.
**Effort:** **S** ≤ 1 day · **M** 2–5 days · **L** 1–3 weeks · **XL** > 3 weeks.

### Contents
0. Executive summary
1. P0: Integrity, trust & reliability
2. Defects catalogue
3. Architecture
4. Product vision: what "100× better" means
5. Practice design & content accuracy
6. Accessibility
7. Performance & footprint
8. Speech & eyes-closed interaction
9. Safety & wellbeing
10. Gamification → calm technology
11. Feature roadmap
12. App Store, legal & licensing checklist
13. Testing strategy
14. Business model
15. Phased roadmap, quick wins & success metrics
16. Sources

Appendix A: Asset inventory · Appendix B: Findings by file

---

## 0. Executive summary

**What's already special**
- ZenPath trains jhāna (meditative absorption) and is aware of lineage:
  - four teaching lineages and a six-stage path
  - progress gated on the five masteries (vasī) rather than finished units
  - eyes-closed voice interaction: whisper "sleepy" and hear an antidote
  - studio-voiced offline guidance, a procedural soundscape and a breath lab
- I found no app on the App Store that does this. Interest in jhāna is rising (Jhourney's retreats have had mainstream press), but that company runs retreats, not an app.
- The craft shows:
  - careful, respectful Pāli
  - the DN 2 similes
  - a daily XP cap
  - a safety gate for Kapalabhati (rapid "skull-shining" breathing)
  - a clean build and an existing test suite

**What blocks it today.** As it stands the app would **not pass App Review** and would **lose a serious meditator's trust**:

1. **Fabricated data.** Every new user starts with:
   - a 14-day streak, 320 seeds, 640 XP and 185 "mindful minutes"
   - three past sits they never did
   - a "sangha" of 15 hard-coded bots described as "peers"

   Their first real sit shows a **15-day streak**.
2. **False numbers and unearned rewards.** A sit can be finished after 10 seconds. It is then:
   - recorded as 60 s
   - given full rewards
   - counted toward stage readiness
   - written to Apple Health as a 1-minute Mindful Session, which Guideline 5.1.3(ii) forbids
3. **An unkept privacy promise.** "100% on-device speech recognition" quietly falls back to Apple's servers on devices that can't recognize speech locally.
4. **Unreliable sits.** The timer is a counter that ticks once a second. Nothing handles interruptions or audio route changes, and there's no system-level end bell. A phone call can quietly kill both the session and the bell.
5. **Locks many people out.**
   - 1 accessibility label in the whole app, and 207 fixed font sizes
   - the main button fails contrast at 2.57:1
   - nothing respects Reduce Motion
   - no dark mode, for a practice often done in the dark

All of this can be fixed in **about 4–6 weeks** of focused work (Phases 0–1, §15). The "100×" opportunity builds on that base: make ZenPath the most **trustworthy, eyes-closed-native** companion for concentration practice. That means:
- bells guaranteed by the system
- Apple Watch haptics and AirPods presses as input
- a **Vasī Lab** that measures the masteries honestly
- content reviewed by teachers and cited
- calm, not casino-style, gamification
- a real (small, opt-in) sangha

### Scorecard
| Area | Grade | Summary |
|---|---|---|
| Concept & differentiation | **A** | Lineage-aware path, vasī readiness and eyes-closed voice: unique |
| Meditation content | **B** | Rich and respectful; several factual errors and departures from the lineages (§5) |
| Data integrity & honesty | **F** | Fake defaults, seeded sits, bot peers, inflated durations (§1.1–1.4) |
| Session reliability | **D** | Counter timers, no interruption handling, no system bell (§1.5) |
| Audio quality & architecture | **C−** | `.voiceChat` and HFP degrade audio; two audio engines, so no real echo cancellation (§1.6) |
| Privacy | **C+** | Offline, no accounts, no analytics (excellent); on-device claim not enforced (§1.3) |
| Accessibility | **D−** | 1 label, 207 fixed font sizes, 8 failing contrast pairs, no Reduce Motion, no dark mode (§6) |
| Performance & footprint | **C** | ≈15 MB of oversized PNGs, 60–120 fps animations, sound synthesized on the main thread (§7) |
| Architecture & maintainability | **C+** | Tidy folders, but fat views, no versioned schema, content kept in three places, no git (§3) |
| Testing | **C+** | A good start; nothing covers time, rewards, truthfulness or phrases that should *not* match (§13) |
| App Store readiness | **D** | Icon alpha, iPad orientations, privacy policy, voice licensing, name clash (§12) |
| Gamification ethics | **C−** | Leagues, bots and confetti right after deep sits work against the practice (§10) |

### Top 10 actions
| # | Action | Why | Effort |
|---|---|---|---|
| 1 | Remove all fabricated data (defaults, seeded sits, bot league); keep a demo mode only in debug builds | Trust; Guideline 1.1.6; corrupts readiness | S |
| 2 | Record true durations, write true HealthKit intervals, require minimum effort for rewards and readiness | Guideline 5.1.3(ii); honest progression | S–M |
| 3 | Enforce on-device speech: SpeechAnalyzer on iOS 26+, otherwise `requiresOnDeviceRecognition` or turn the feature off; fix the permission strings | Privacy promise, review risk | S–M |
| 4 | `SessionController` on a wall clock, with an AlarmKit or notification end bell, interruption handling and recovery after a crash | Ringing the bell reliably is the app's core job | M–L |
| 5 | One audio engine with voice processing; drop `.voiceChat`/HFP; observe session events | Audio quality, echo cancellation, robustness | M |
| 6 | Rewrite the voice matcher: whole words, negation, intent priority, confirmation before ending or pausing a sit | 12 of 14 everyday phrases misfired, and **2 ended the sit** (§2.2) | S |
| 7 | Accessibility pass: contrast tokens, Dynamic Type, VoiceOver, Reduce Motion, dark mode and a true-black night-sit screen | Inclusion, App Store accessibility labels, battery | M |
| 8 | Harden storage: `VersionedSchema`, stable enum codes, no silent in-memory fallback, surfaced errors, export and delete | Prevents silent data loss | M |
| 9 | Fix content: Brahm's 7 stages, the TWIM clip that says "return to the breath", all 5 vasī, exact cited sutta text, breathing claims, 4-7-8 limits, developer jargon | Credibility with practitioners and teachers | S–M |
| 10 | Clear ship-blockers: icon alpha, iPad orientations or device family, privacy policy, ElevenLabs commercial license, name and bundle ID | Upload, review, legal | S–M |

---

## 1. P0: Integrity, trust & reliability

### 1.1 New users start with a made-up practice history · P0 · S
**Evidence**
- `UserProfile.init` defaults (`Models/ZenModels.swift:463-489`):
  - `currentStreak: 14`, `longestStreak: 14`, `lastSessionDate:` *yesterday*
  - `lotusSeeds: 320`, `streakFreezesOwned: 2`, `streakFreezeActiveToday: true`
  - `totalCalmXP: 640`, `weeklyLeagueXP: 140`, `totalMindfulMinutes: 185`
  - `activeWeekDaysMask: 0b0111111`, `anonymousLeagueHandle: "Still Lotus #42"`
- `ZenGameEngine.bootstrapIfNeeded` (`Services/ZenGameEngine.swift:79-104`) inserts **three Stage-1 sits** dated 5, 3 and 1 days ago. The code comment calls them "authentic starter sits". The last one carries every sign that Foundation readiness requires (`ZenModels.swift:309-310`).

**Consequences**
- `lastSessionDate` defaults to yesterday, and two streak freezes are pre-granted. So the **first real sit almost always shows a 15-day streak** (`ZenGameEngine.swift:290-299`).
- Readiness starts at 3 of 4 sits with every sign present, so **one more sit of any length unlocks Stage 2**. The mastery model, the best idea in the app, means nothing from day one.
- The Journal lists sits the user never did. "Time on Cushion: 185 min" (`Views/Profile/ProfileView.swift:59,70`) is invented and never matches real data.

**Fix**
- Set every default to zero (`lastSessionDate = nil`, `activeWeekDaysMask = 0`, …) and delete the seeding code.
- Add an explicit **demo mode** for screenshots, previews and UI tests, switched on by a launch argument (`-ZPDemoData YES`) and compiled only in DEBUG.
- Design a real **empty state** ("Your first sit plants the first seed").
- **Compute** totals and streaks from `SessionRecord`s instead of keeping separate counters (§1.9).

### 1.2 The "Sangha" is 15 hard-coded bots called "peers" · P0 · S
**Evidence**
- `seedSanghaCircleIfNeeded` (`ZenGameEngine.swift:177`) creates 15 fixed members with set XP and streaks.
- The celebration screen says **"Sangha Practice Circle • Sitting with 15 peers (#N)"** (`Views/Session/SessionCelebrationView.swift:112`).
- The Journal ranks the user against them by XP (`Views/Journal/JournalAndSanghaView.swift:231`).

**Why it matters**
- Guideline **1.1.6** rejects "false information and features", adding: "Stating that the app is 'for entertainment purposes' won't overcome this guideline."
- Ranking meditators by XP also feeds the comparison and craving that the practice tries to quiet (§10).

**Fix, in order of preference**
1. Remove the league for v1.
2. If you keep it for now, label it plainly: "Practice companions (simulated)".
3. Later, build a real, **small, opt-in** sangha (§11.6):
   - private circles
   - SharePlay group sits
   - an honest "N people sitting now" count, only if the number is real

### 1.3 "100% on-device" speech recognition isn't enforced · P0 · S–M
**Evidence**
- `Services/VoiceHindranceListener.swift:180-182` sets `request.requiresOnDeviceRecognition = true` **only if** `recognizer.supportsOnDeviceRecognition` is true. When it isn't, recognition quietly runs on Apple's servers.
- Three places still promise on-device processing:
  - the file's own doc comment (`:40`)
  - `NSSpeechRecognitionUsageDescription` ("uses 100% on-device speech recognition")
  - `Views/Cushion/CushionSetupView.swift:112` ("100% on-device")
- The recognizer is hard-coded to `en-US` (`:63`). Whether on-device recognition is available depends on the locale and the device.
- `NSHealthShareUsageDescription` says ZenPath "reads your Mindful Minutes", but nothing ever reads Health data. The read permission requested at `Services/HealthKitManager.swift:27` is unused, which goes against Guideline **5.1.1(iii)** (data minimization).

**Fix**
- **iOS 26+:** use `SpeechAnalyzer` + `SpeechTranscriber`. They run on the device and are built for long, live audio (§8.1).
- **Earlier versions:** always require on-device recognition. Where it isn't supported, **turn the listener off** and say why.
- Make the permission strings literally true. Remove the HealthKit **read** request and its permission string.
- Make the result a selling point: the App Store privacy label **"Data Not Collected"**.

### 1.4 Rewards, readiness and HealthKit accept almost no effort, then inflate it · P0 · S–M
| Location | What happens |
|---|---|
| `Views/Session/ActiveSessionView.swift:159-160` | "Finish & Review Sit" appears after **10 s** |
| `ActiveSessionView.swift:99, 527` | Duration is passed on as `max(elapsedSeconds, 60)`, so 10 s is recorded as **60 s** |
| `ZenGameEngine.swift:274-283` | Any sit earns ≥ 20 XP and 20–35 seeds. XP is capped at 40/day; **seeds have no cap** |
| `ZenGameEngine.swift:285` | `minutesEarned = max(1, …)`: always at least one "mindful minute" |
| `ZenGameEngine.swift:316` | HealthKit `startDate = end − max(60, elapsed)`, so a **10 s sit becomes a 1-minute Mindful Session in Apple Health** |
| `Views/BreathLab/PranayamaSessionView.swift:385` | Breath-lab "Done" records `max(totalElapsed, 30)`, plus **+10 seeds** and quest credit at any length (`ZenGameEngine.swift:248-252`) |
| `ZenGameEngine.swift:120` | `readinessReport` has **no minimum duration** and no rule about sitting on different days |

**Why it matters**
- Guideline **5.1.3(ii)**: "Apps must not write false or inaccurate data into HealthKit."
- Readiness, the heart of the app, can be satisfied by tapping.

**Fix**
- Record and show **true** durations everywhere.
- Write HealthKit samples for the **actual active interval(s)**. Store the returned sample IDs on the `SessionRecord`, so deleting a sit also deletes its Health sample.
- Reward rule, for example: a sit earns XP, seeds and quest credit only at **≥ 5 min or ≥ 50% of the planned length, whichever is shorter**.
  - Shorter sits are saved as "short sit", with no rewards.
  - Cap seeds per day.
- Readiness counts only sits at or above the stage minimum (for example 10, 15, 20, 30, 30 and 45 minutes across the six stages), spread over **at least 3 different days**. Combine this with the Vasī Lab signals (§11.1).
- The breath lab gives credit only after **at least one complete round**, in proportion to the rounds completed.

### 1.5 The timer and end bell are unreliable · P0 · M–L
**Evidence**
- Both session screens tick with `Timer.publish(every: 1)` and `elapsedSeconds += 1` (`ActiveSessionView.swift:59,137`; `PranayamaSessionView.swift:30,64`). Time only moves while the app's main thread keeps running.
- Nothing handles app state changes (`scenePhase`), audio interruptions, route changes, media-services resets or engine configuration changes (0 matches in the code).
- Running in the background depends entirely on the audio engine staying alive (`UIBackgroundModes = audio`). In the "Silence" soundscape this means playing silence just to stay awake, which risks Guideline **2.5.4**.
- If a call, Siri, an alarm or unplugged headphones stop the engine, iOS suspends the app. The counter freezes and **the end bell never rings**. There's no notification, no Live Activity and no crash recovery.
- `UIApplication.shared.isIdleTimerDisabled = true` (`ActiveSessionView.swift:120`) keeps a bright, animated screen on for up to 90 minutes.

**Fix (design in §3.3)**
1. **Wall clock.** Save `startedAt`, `plannedDuration` and the pause intervals, and compute elapsed time from them. Draw the timer with `TimelineView(.periodic(from:by: 1))`. It's correct after any suspension.
2. **A bell the system guarantees.**
   - **iOS 26+:** schedule an **AlarmKit** countdown when the sit starts.
     - It fires even if the app is suspended or quit.
     - It shows a system countdown on the Lock Screen, in the Dynamic Island and in StandBy.
     - It needs the user's permission, an `NSAlarmKitUsageDescription` string, and a widget extension for the countdown display.
     - Cancel it if the sit ends early.
     - Test on real devices: one developer-forum thread reports alarms firing late.
   - **iOS 17–25:** schedule a local notification with a custom bell sound (30 s or shorter, `.caf`/`.aiff`/`.wav`). Mark it `.timeSensitive`; that needs the Time Sensitive Notifications capability.
3. **Interruption rules.**
   - When an interruption begins, pause the clock ("Paused by a call").
   - When it ends with `.shouldResume`, restart audio and offer **Resume**, or resume automatically if it lasted under 30 s.
   - If headphones are removed, pause narration and keep the bell.
4. **Crash recovery.** Save a `SessionDraft` every 15 s. On the next launch, ask: "You'd been sitting for 27 min when ZenPath closed. Save this sit?"
5. **Live Activity** countdown using `Text(timerInterval:countsDown:)`. It doesn't need updating every second.
6. **Night-sit screen.** Fade to true black (optionally with a dim clock) after 10 s. Once the bell is guaranteed by the system, just let the phone lock.

### 1.6 Audio session conflicts degrade sound and defeat echo cancellation · P0 · M
**Evidence**
- `SoundscapeEngine.configureAudioSession()` (`Services/SoundscapeEngine.swift:90-96`) runs on **every cue** and switches between two setups:
  - mic on: `.playAndRecord` / **`.voiceChat`** / `[.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers]`
  - mic off: `.playback` / `[.mixWithOthers]`
- The listener configures the session a second time (`VoiceHindranceListener.swift:159-168`). Its comment (`:162`) says `.voiceChat` "enables hardware Acoustic Echo Cancellation". In fact echo cancellation comes from the **voice-processing I/O unit**, which can only cancel sound that it plays itself.
- The soundscape, bells and narration play through a **separate** engine and an `AVAudioPlayer`. The listener's echo canceller therefore has no copy of what's being played to subtract.
- `.voiceChat` turns on HFP, which drops AirPods to **phone-call quality** for bells, voice and soundscape alike.
- How long narration keeps the mic muted is guessed from word count: words × 0.42 s (`Services/NarrationVoiceService.swift:95`). With no echo cancellation, guidance that contains trigger words (such as "tightness or resistance") can set off detection.
- `stopListening()` doesn't restore the previous audio category, and `toggleMic` (`ActiveSessionView.swift:455`) doesn't reconfigure the session.
- `.mixWithOthers` stops ZenPath from becoming the Now Playing app. That means no Lock Screen controls and no AirPods remote commands.

**Fix (design in §3.4)**
- **Use one `AVAudioEngine`** for soundscape, bells, narration and the microphone. Play narration through an `AVAudioPlayerNode` so the ambience can **duck** (drop in volume) under speech.
- When the mic is on, call `engine.inputNode.setVoiceProcessingEnabled(true)` before starting the engine. The echo canceller then has the app's own output to subtract. Voice processing slightly colors playback, so turn it on **only** while listening.
- Set up the session **once per sit**:
  - mic on: `.playAndRecord`, mode `.default`, `[.defaultToSpeaker, .allowBluetoothA2DP]`, plus `.bluetoothHighQualityRecording` on iOS 26+ for supported AirPods
  - mic off: `.playback`
- During sits, default to **not mixing** with other apps' audio. That gives you Now Playing info and lets AirPods presses work as input (§8.4). Offer "Mix with my music" as a setting.
- Observe these notifications:
  - `interruptionNotification`
  - `routeChangeNotification`
  - `mediaServicesWereResetNotification` (rebuild the audio graph)
  - `AVAudioEngineConfigurationChange` (restart the engine)

### 1.7 The reflection form answers itself · P0 · S
**Evidence:** `Views/Session/SessionReflectionView.swift:15-16` preselects `.calmAndClear` and `[.wholeBodyEase]`, and every factor is offered at every stage.

**Why it matters:** the user's own report is the main input to readiness and insights. Preselected answers tilt it toward "calm and clear" and quietly corrupt the mastery data.

**Fix**
- Start with nothing selected and require a clarity answer, including **"Not sure"**.
- Show only the factors that apply to the current stage, plus "Something else".
- Add notes and voice memos (§11.3).

### 1.8 Data can be lost silently, and there's no migration path · P0 · M
**Evidence**
- The store is named `"ZenPathJhanaV4"` (`ZenPathApp.swift:14`). The version number suggests the store has been renamed to avoid migrations, and each rename strands the earlier data.
- If the store fails to open, the app **silently** switches to an in-memory store (`:18-20`). Weeks of practice look fine until the next launch erases them. A second failure calls `fatalError` (`:22`).
- There is no `VersionedSchema` or `SchemaMigrationPlan`.
- **Display text doubles as the stored key.**
  - `VasiMasterySign` stores whole sentences as its raw values (`ZenModels.swift:285-291`).
  - Lists are saved as pipe-joined strings (`:593-594`) and read back with `compactMap` (`:611-615`).
  - Fixing a typo, rewording a sign or translating the UI therefore **silently drops stored data**.
- Every save is a silent `try?` (`ZenGameEngine.swift:109, 228, 254, 362`).
- `@Attribute(.unique)` (`ZenModels.swift:659, 700`) rules out CloudKit sync later.

**Fix (details in §3.5)**
- Freeze **`ZenSchemaV1`** before the first TestFlight build, and migrate through a migration plan from then on.
- If the store fails, move it aside, create a new one, **tell the user**, and offer to export whatever can be recovered.
- Use **short, stable codes** (`"samapajjana"`, `"calm_clear"`) with separate translated titles. Store lists as `[String]` or Codable values.
- Wrap saves in `do/catch` with `Logger`, and show the user any error that loses their data.
- Add **Export** (JSON/CSV) and **Delete all data** to Profile.

### 1.9 Day, week and streak logic is wrong in several ways · P0 · M
**Evidence**
- `todayDayKey` builds a new `DateFormatter` on every call, with **no `en_US_POSIX` locale and no fixed calendar** (`ZenGameEngine.swift:61-65`).
  - Thai-region users default to the **Thai Buddhist calendar**, and they're a core audience for a Theravāda app. For them `yyyy` gives **2569**, not 2026.
  - Some Arabic locales produce non-Latin digits in the key.
  - Changing region settings therefore splits the day keys, which breaks quests and the daily XP cap.
- `weeklyLeagueXP` is **never reset** (`:282`).
- `activeWeekDaysMask` is only ever OR-ed, with a hard-coded Monday-first week (`:311-313`). The week strip on the celebration screen (`SessionCelebrationView.swift:96`) fills up and stays lit forever.
- The streak shown on screen only changes when a sit completes. After a missed week the home screen still shows the old streak.
- A freeze only bridges a 2-day gap, no matter how many the user owns (`:295-296`). There's no limit on owning freezes (`:226`). `streakFreezeActiveToday` is written (`:227`) but never read.
- Setup runs only in `onAppear` (`Views/RootTabView.swift:155-156`), with no app-state handling. An app left open past midnight shows stale or empty quests, and **unclaimed quests vanish** when the day rolls over.

**Fix**
- Build `DayKey` from `Calendar(identifier: .gregorian)` with `timeZone = .autoupdatingCurrent` and integer date components. **Display** dates in the user's own calendar.
- Recompute "today" whenever:
  - the app becomes active (`scenePhase == .active`)
  - the day changes (`.NSCalendarDayChanged`)
  - the system time changes significantly (`UIApplication.significantTimeChangeNotification`)
- **Compute** streaks, the week strip and weekly totals from `SessionRecord`s, with the week strip respecting `Calendar.firstWeekday`. Stop storing masks and counters.
- Credit completed quests automatically.
- Test daylight-saving changes, time-zone travel and calendar changes (§13).

---

## 2. Defects catalogue

### 2.1 Bug table
Severity: **H** = wrong behavior or data that users see · **M** = worse experience · **L** = cleanup.

| # | Sev | Location | Defect | Fix |
|---|---|---|---|---|
| B1 | H | `ActiveSessionView.swift:493-503` | The near-end `session_return` cue plays in every mode except `.bellsOnly`, so the default **"Opening Pointer Only" speaks twice** | Play closing cues only in `.openingAndSparse`, or add a separate "closing cue" switch |
| B2 | H | `ActiveSessionView.swift:490-492` | The halfway bell always rings and can't be turned off | Interval-bell setting: none / halfway / every N min |
| B3 | H | `ActiveSessionView.swift:483-488` | Only `openingCues[0]` and `[1]` are ever used, so `u2_clear` (`CurriculumData.swift:94`) and `u7_insight_emerge` (`:218`) **never play** | Drive the cue schedule from data, per guidance density (§3.6) |
| B4 | H | `CurriculumData.swift:52-203`, `ActiveSessionView.swift:497` | 11 different `session_return` banner texts, **one** recording per voice, and a 12th hard-coded text. The banner rarely matches what's heard | One cue ID = one text = one recording (manifest, §3.6) |
| B5 | H | `CurriculumData.swift:51`, `scripts/generate_elevenlabs_voices.py:83-86` | The TWIM banner says "returning gently to warmth", but the **audio says "…and return to the breath"**. TWIM explicitly doesn't use the breath as its object | Record TWIM-specific clips: the 6Rs, returning to mettā (§5.1) |
| B6 | H | `ZenModels.swift:37` | The Brahm summary says "7-stage ladder" but lists **6** stages; "full sustained attention on the breath" is missing | Use Brahm's seven stages (§5.1) |
| B7 | H | `ZenModels.swift:284-291` | `VasiMasterySign` mixes 3 of the canonical vasī with 4 general signs. **Āvajjana and vuṭṭhāna are missing**, and "Samāpajjanā" should be *samāpajjana* | Separate "readiness signs" from the five vasī (§5.2) |
| B8 | H | `PathHomeView.swift:463-465` | Pre-sit labels say Nāḍī Śodhana "~3 min" (actually 96 s) and Bhramari "~2 min" (actually 72 s). The Breath Lab computes different labels (`BreathLabView.swift:109`). Sama Vritti, a good pre-sit choice, isn't offered at all | Use `practice.estimatedMinutes` everywhere (or show seconds); add Sama Vritti |
| B9 | H | `PathHomeView.swift:265` | Tapping a stage's sit button sets `profile.activeStage` straight away, skipping readiness | A "preview sit" that leaves the active stage alone; an explicit override that asks for confirmation |
| B10 | H | `VoiceHindranceListener.swift:312-…` | Matching on substrings gives false positives, misroutes, and **two phrases that end the sit** (§2.2) | Whole-word lexicon with negation, priority and confirmation (§8.2) |
| B11 | H | `ActiveSessionView` and listener | "Pause sit" turns off the mic, so **voice can't resume** the sit | Keep a low-power command listener running while paused, or resume with an AirPods press (§8.4) |
| B12 | M | `NarrationVoiceService.swift:88-95` | The text-to-speech fallback guesses speech length as words × 0.42 s, so the mic can unmute mid-sentence | Real clip durations from the manifest; speech-synthesizer delegate callbacks |
| B13 | M | `ActiveSessionView.swift:441-442` | "Time remaining" is spoken by the robotic system voice (`en-US`, rate 0.43) between studio clips | Pre-record "about N minutes remain" phrases in both voices |
| B14 | M | `VoiceHindranceListener.swift:236-240` | The whole engine and recognizer are torn down every 48 s and after each detection, leaving gaps and missed words | SpeechAnalyzer on iOS 26+; on SFSpeech, recycle only the request |
| B15 | M | `VoiceHindranceListener.swift:72` | After the 5.5 s cooldown, old words still in the running transcript can trigger late | Track segment timestamps; ignore segments that began during the cooldown |
| B16 | M | `VoiceHindranceListener.swift:88, 98` | Speech and mic permission prompts appear when listening starts, which is **mid-sit with eyes closed** | Ask during onboarding or setup, after a screen that explains why |
| B17 | M | `PranayamaSessionView.swift:281` | "Your nervous system is settled…" also appears after **Kapalabhati**, a stimulating practice | Completion text for each practice |
| B18 | M | `PranayamaSessionView` | The intro voice plays over the first breath step. No spoken phase cues (Nāḍī Śodhana keeps both hands busy). No VoiceOver announcements. The screen can auto-lock when opened from the Breath Lab | Start step 1 after the intro; spoken or tonal phase cues; `AccessibilityNotification.Announcement`; keep the screen awake for the practice |
| B19 | M | `ProfileView.swift:240`, `HealthKitManager.swift:12, 29` | The Health toggle stays **on** after access is denied; `isAuthorized` is never refreshed | Re-read authorization status when the screen appears, and show it |
| B20 | M | `CushionSetupView.swift:202` | `onAppear` resets the choices, so coming back from a sheet throws away edits | Set initial values once, or keep them in a setup model |
| B21 | M | `PathHomeView.swift:374` | `QuickStageLaunchSheet` duplicates `CushionSetupView` with **different defaults** | One `SitSetup` model and view, two entry points |
| B22 | M | `ZenGameEngine.swift:360` | If the user isn't found in the league, `?? 1) + 1` reports **2nd place** | Return `nil` and hide the standing |
| B23 | M | `ZenGameEngine.swift:223-228` | No limit on streak freezes; `streakFreezeActiveToday` is never read | Cap them, or remove the mechanic (§10) |
| B24 | M | `ZenModels.swift:623-624` | `flaggedSubtleDullness` is documented as a "fog check" for the 3rd and 4th jhāna, but ignores the stage | `stage >= .thirdJhana && clarity.suggestsSubtleDullness` |
| B25 | M | `NarrationVoiceService.swift:22` | `isSpeaking` is never read and isn't cleared when a clip finishes on its own | Remove it, or drive it from the player's completion |
| B26 | M | `VoiceHindranceListener.swift:139` | `stopListening()` leaves the session in `.playAndRecord`/`.voiceChat` | One owner for the audio session (§3.4) |
| B27 | M | `RootTabView.swift:127`, `PathHomeView.swift:71` | `asyncAfter(0.25)` delays used to chain sheets, which invite race conditions | Sheets driven by an enum (`.sheet(item:)`) or a navigation path |
| B28 | L | `JournalAndSanghaView.swift:169` | "Zero real-money microtransactions, ever." is a binding business promise tucked into a rest-day message | Remove it, or move it to an honest "Our promises" page |
| B29 | L | `PranayamaCatalog.swift:145` | Sama Vritti reuses the `u1_wholebody` intro clip, whose words don't fit the practice | Record its own intro |
| B30 | L | Resources and code | Orphaned clips (`u1_settle`, `u1_smile`, `u4_jhana1_rest`) and unused images (`ZenChest`, `ZennyMeditating`). Dead code: `playChestSparkle` (`SoundscapeEngine.swift:329`), `LotusShimmerModifier`, `liveOnDeviceProvider` (`NarrationVoiceService.swift:20`), `JhanaStageVisual.hindrances` | Use or delete them; add a CI check for orphans |

### 2.2 Voice matcher: measured false positives
I copied `matchVoiceCommand` into a script, keeping its keyword lists, order and `contains` logic exactly, and tested 16 phrases.
- **12 of 14 everyday phrases triggered an action**, and two of those **end the sit**.
- Two more phrases go to the wrong intent.

| Phrase the mic hears | Result | Why |
|---|---|---|
| "the weekend sitting group" | **finishSit** | "end sit" inside "week**end sit**ting" |
| "I'll attend sitting tomorrow" | **finishSit** | "att**end sit**ting" |
| "whatever" | aversion | "w**hate**ver" |
| "my teacher said" | aversion | "te**ache**r" |
| "I reached a calm place" | aversion | "re**ache**d" |
| "feeling attached" | aversion | "att**ache**d" |
| "embracing this moment" | restlessness | "emb**racing**" |
| "this is intense" | aversion | "in**tense**" |
| "a painting on the wall" | aversion | "**pain**ting" |
| "undoubtedly peaceful" | doubt | "un**doubt**edly" |
| "heavy rain outside" | drowsiness | "heavy" |
| "Zenny the sloth" | drowsiness | "sloth" (the mascot's own species) |
| "dullness" | drowsiness (**wrong intent**) | "dull" matches before the dullness-check intent, even though "dullness" is listed in `contextualStrings` |
| "pure bliss" | pīti (**wrong intent**) | "bliss" is closer to *sukha* than to *pīti* (§5.6) |
| "it's stuffy in here" | — | |
| "that's a blessing" | — | |

The fix is in §8.2. Keep this table as a regression test (§13).

---

## 3. Architecture

### 3.1 Target shape
```
App shell      ZenPathApp · AppEnvironment (dependency injection) · Router · scenePhase observer
Features       Path · Sit (Setup → Active → Reflect → Summary) · Breath Lab · Journal · Profile · Onboarding
               (thin SwiftUI views: render state, send intents)
Domain         SessionController (state machine on a wall clock) · CueScheduler · ReadinessEngine
(pure Swift)   RewardPolicy · StreakCalculator (derived) · HindranceLexicon · DayKey
Services       AudioGraph (one engine) · SpeechListener (SpeechAnalyzer | SFSpeech) · Narration
(protocols)    Haptics · HealthStore · BellScheduler (AlarmKit | notifications) · LiveActivities · Logger
Persistence    SwiftData VersionedSchema + MigrationPlan · Repository · Export/Import
Content        content/manifest.json: one source of truth for the app, the voice script and the tests
```
Principles:
1. **Views don't hold business logic.** Today `ActiveSessionView` (748 lines) handles timing, cue scheduling, audio sessions and saving.
2. **Compute, don't store.** Streaks, totals and week strips come from the session records.
3. **Inject the outside world.** Clock, calendar, locale, audio, speech and health sit behind protocols supplied through `@Environment`, so everything can be tested and previewed.

### 3.2 Concurrency & Swift 6
- `RenderState` (`SoundscapeEngine.swift:44`) and `MicGateBox` (`VoiceHindranceListener.swift:75`) are marked `@unchecked Sendable`. Both are written on the main thread and read on real-time audio threads. These are **real data races** that the compiler has been told to ignore.
- Switch to `SWIFT_VERSION = 6` (currently `5.0`, `project.pbxproj:461`).
- Replace those two types with atomics, or a lock-free one-writer/one-reader handoff.
  - **Never** take a blocking lock on the audio render thread.
  - `Synchronization.Atomic` and `Mutex` need iOS 18. `OSAllocatedUnfairLock` works on iOS 16+ for code that isn't real-time.
- Switch soundscapes using a generation counter and a 1–2 s crossfade.
- The mic tap starts a `@MainActor` `Task` for **every audio buffer**, about 45 a second (`VoiceHindranceListener.swift:196-208`). Instead, compute the level with `vDSP_rmsqv`, store it atomically, and let the UI read it about 15 times a second.
- **Minimum iOS version:** move to **iOS 18** now, and put iOS 26 features behind `#available` checks: SpeechAnalyzer, AlarmKit, `.bluetoothHighQualityRecording`, Foundation Models, Liquid Glass. Reconsider requiring iOS 26 at launch.

### 3.3 `SessionController`: one owner for the sit
```swift
enum SitPhase: Equatable {
    case setup, preparing(practiceID: String), settling, sitting,
         paused(PauseReason), emerging, reflecting, summary(SessionOutcome)
}

struct SessionClock: Codable {                 // persisted in SessionDraft for crash recovery
    let startedAt: Date
    let planned: TimeInterval
    var pausedTotal: TimeInterval = 0
    var pausedAt: Date?

    func elapsed(at now: Date = .now) -> TimeInterval {
        (pausedAt ?? now).timeIntervalSince(startedAt) - pausedTotal
    }
    func remaining(at now: Date = .now) -> TimeInterval { max(0, planned - elapsed(at: now)) }
    mutating func pause(at now: Date = .now)  { if pausedAt == nil { pausedAt = now } }
    mutating func resume(at now: Date = .now) {
        if let p = pausedAt { pausedTotal += now.timeIntervalSince(p); pausedAt = nil }
    }
}
```
- **It owns:**
  - `SessionClock`
  - `CueScheduler` (when each cue plays, per guidance density)
  - `BellScheduler` (AlarmKit or notification)
  - the Live Activity
  - saving drafts
  - handing results to the reward and readiness logic
- Views watch `phase` and the clock. Tests use a fake clock and run in milliseconds.
- This takes several hundred lines out of `ActiveSessionView.swift` and `PranayamaSessionView.swift`.

### 3.4 `AudioGraph`: one engine, one owner of the audio session
```
                      AVAudioEngine  (voice processing ON only while the mic is listening)
 soundscape  AVAudioSourceNode ─► ambienceMixer ──┐
 bells       AVAudioPlayerNode ───────────────────┼─► mainMixer ─► output     (ambience ducks ≈ −12 dB under voice)
 narration   AVAudioPlayerNode ─► voiceMixer ─────┘
 microphone  inputNode ─► tap ─► RMS (atomic) + speech buffers
```
- An `AudioGraph` actor, with a core that's safe on the real-time thread, is the **only** code that calls `setCategory`/`setActive`. It owns every audio notification observer.
- Render the bell and chime sounds **once**, off the main thread. Right now they're re-synthesized on the main thread for every chime.
- Run at the hardware sample rate (usually 48 kHz) rather than a fixed 44.1 kHz. Render the ambience in stereo; it's currently mono copied to both channels.
- Upgrade "forest rain" from plain pink noise to layered, filtered noise with random droplets, or to licensed field recordings.
- Playing narration through `AVAudioPlayerNode` completion handlers tells you exactly when speech is playing, for muting the mic and ducking the ambience.

### 3.5 Persistence
```swift
enum ZenSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [UserProfile.self, SessionRecord.self, PranayamaRecord.self, DailyQuestState.self]
    }
}
enum ZenMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [ZenSchemaV1.self] }
    static var stages: [MigrationStage] { [] }   // add .lightweight / .custom stages for V2+
}
// let container = try ModelContainer(for: Schema(versionedSchema: ZenSchemaV1.self),
//                                    migrationPlan: ZenMigrationPlan.self,
//                                    configurations: [ModelConfiguration("ZenPath")])
```
- **Stable codes:** `enum Vasi: String { case avajjana, samapajjana, adhitthana, vutthana, paccavekkhana }`, with a separate `var title: LocalizedStringResource` for display.
- **Session record:**
  - Use `[String]` or Codable values instead of pipe-joined strings.
  - Add `plannedDuration`, `pauses`, `notes`, `voiceMemoFile` and `healthKitSampleIDs`.
  - Add `resolvedDuration` (adhiṭṭhāna) and `emergenceOffset` (vuṭṭhāna), for the Vasī Lab (§11.1).
- **Shape the data so CloudKit sync can come later:** no `.unique`, every property optional or given a default, optional relationships.
  - Guideline **5.1.3(ii)** also says apps "may not store personal health information in iCloud". Sync only the app's own journal, never data read from HealthKit, and get clarity before syncing anything derived from health data.
- **Delete the `LeagueMember` model** once the bot league is gone (§1.2).

### 3.6 Content as data: one manifest
The cue text lives in three places, and they've already drifted apart (B4, B5):
- the banner text in Swift
- the text in the Python script
- the recorded audio

Merge them into one file:
```json
{
  "cues": [{
    "id": "twim_6r_return", "lineages": ["twimMetta"], "stage": "foundation",
    "text": "Recognize… release… relax… re-smile… and return to the warm wish for well-being.",
    "files": { "female": "female_twim_6r_return.m4a", "male": "male_twim_6r_return.m4a" },
    "durationSec": { "female": 9.4, "male": 9.9 },
    "textSHA256": "…", "reviewedBy": "…", "reviewedOn": "2027-01-15"
  }],
  "protocols": [{
    "lineage": "twimMetta", "stage": "foundation",
    "schedule": { "openingOnly": [[0, "twim_open"]],
                  "openingAndSparse": [[0, "twim_open"], [0.3, "twim_6r_return"], [0.6, "twim_relax_tension"]],
                  "closing": "twim_close" }
  }]
}
```
- **The script** reads the manifest. It:
  - regenerates only cues whose text has changed (by hash)
  - writes back the measured durations
  - retries failed requests with backoff
  - normalizes every clip to one loudness target, so voice and bells match (spoken-word apps commonly sit around −16 to −19 LUFS)
- **The app** reads the manifest, or uses Swift code generated from it. The mic is muted for each clip's real duration, not a word-count guess.
- **Tests** check the manifest (§13):
  - every cue has both voices
  - there are no orphaned files
  - banner text matches the recorded text
  - **lineage rules** pass

### 3.7 Navigation, state & UI structure
- Replace the custom tab bar with the native `TabView` (the iOS 18 `Tab` API). That brings state restoration, accessibility traits, an iPad sidebar and Liquid Glass on iOS 26.
- `RootTabView` holds five `@Query`s (`RootTabView.swift:27-31`). Move each query to the screen that needs it, and limit fetches with `FetchDescriptor`.
- `PathHomeView` recomputes readiness for every stage on every render (`PathHomeView.swift:46`). Cache it in an `@Observable` model and recompute only when sessions change.
- Theme:
  - `Color(hex:)` parses hex strings at runtime with `Scanner` (`Theme/ZenTheme.swift:52-55`), even inside animations running at 60 frames a second.
  - Move the palette into the **asset catalog**, with light, dark and high-contrast variants.
- Rename identifiers borrowed from another brand:
  - `DuolingoButton` and `Duolingo3DButtonStyle` (`Theme/ZenComponents.swift:3-67`)
  - `HybridKokoroVoiceEngine`
  - the "Duolingo-inspired" palette comment (`ZenTheme.swift:15`)

  Build a visual identity of your own. Guideline 4.1 asks developers to "come up with your own ideas".

### 3.8 Engineering hygiene
- **The project isn't under version control.**
  - Run `git init`, commit, and push to a private remote.
  - `.gitignore` already excludes `/.env` and `.venv/`. `.env` isn't referenced by the Xcode project; keep it that way.
  - Add `xcuserdata/`, `DerivedData/` and `.DS_Store` to `.gitignore`.
- Add `os.Logger` categories (`audio`, `speech`, `session`, `persistence`) and signposts.
- Use MetricKit to collect hangs, crashes and energy use. Add no third-party analytics; privacy is part of the brand.
- **CI** (Xcode Cloud or GitHub Actions):
  - build, and run tests on iOS 18, 26 and 27 simulators
  - SwiftLint/SwiftFormat
  - the manifest and orphan checks
- Update the project file format (`objectVersion = 56`, Xcode 14 compatibility). Synchronized folders (Xcode 16+) cut down `project.pbxproj` merge conflicts.
- Move `Gemini_Generated_Image_b5dcf04a.jpeg` (532 KB) out of the project root into a `design/` folder.
- Set `DEVELOPMENT_TEAM`, and use a bundle ID under a domain you control (§12).

---

## 4. Product vision: what "100× better" means

**North star:** *the most trustworthy companion for concentration practice. Honest, true to each lineage, built for eyes-closed use, private by design.*

| Pillar | In the product |
|---|---|
| **Eyes-closed first** | Start from Siri, the Action button, a Control or the Watch. Sit with the screen black or locked. Interact by pressing AirPods, tapping the wrist or whispering. The system guarantees the bell. Reflect by voice. |
| **True to each lineage** | Each track is reviewed by a practitioner of that lineage and cited to its sources. Disagreements (e.g., "light" vs. "deep" jhāna) are acknowledged, not smoothed over. |
| **Honest progress** | Readiness rests on the five vasī, with simple, real measurements (§11.1). No fake data, no bots, no streak anxiety. |
| **Private by design** | Everything stays on the device. "Data Not Collected". Export at any time. |
| **Safe** | Difficult experiences are acknowledged. A gentle screening, an "I need to stop" path during the sit, and resources (§9). |
| **Real sangha** | Small, opt-in circles and SharePlay group sits. No leaderboards. |

**Positioning:** the practice companion *between* retreats and teacher interviews. Jhāna-focused offerings such as Jhourney are retreats, so a serious daily-practice tool is an open niche.

---

## 5. Practice design & content accuracy

Serious practitioners will judge the app first on whether it represents their tradition faithfully. Below are the problems found, followed by a process to keep the content accurate.

### 5.1 Fidelity to each lineage
| Lineage | Finding | Recommendation |
|---|---|---|
| **Ajahn Brahm (Forest)** | `doorwaySummary` lists six stages under a "7-stage" label (`ZenModels.swift:37`) | Use the seven stages from *Mindfulness, Bliss and Beyond*: (1) present-moment awareness; (2) silent present-moment awareness; (3) silent present-moment awareness of the breath; (4) full sustained attention on the breath; (5) full sustained attention on the beautiful breath; (6) experiencing the beautiful nimitta; (7) first jhāna |
| **TWIM (Bhante Vimalaramsi)** | The `u2_clouds` **audio** tells TWIM users to "return to the breath" (B5). TWIM works with mettā and the 6Rs (Recognize, Release, Relax, Re-smile, Return, Repeat). It doesn't use the breath or a nimitta as the object | Record TWIM-specific clips. Check that TWIM stage text uses TWIM's own terms ("tranquil aware jhāna"), not the language of absorption and nimitta |
| **Leigh Brasington (sutta-style)** | The foundation cue `u2_clear` never plays (B3) | Spell out the method: access concentration → turn attention to a pleasant sensation → pīti arises → first jhāna. Say early on that lineages define jhāna differently, from lighter to deeper absorption |
| **Ṭhānissaro (whole-body breath)** | Sama Vritti reuses the `u1_wholebody` intro clip (B29) | Give it its own clips, and keep the whole-body breath-energy cues separate from paced-breathing drills. Ṭhānissaro's writings are licensed CC BY-NC, so paraphrase rather than quote them in a paid app (§5.8) |
| **All** | Statements like "Intensive retreat Visuddhimagga absorption typically requires 1.5–3+ hour unbroken sits…" (`PathHomeView.swift:345`) are presented as universal facts | Attribute such statements to specific traditions or teachers |

**Process**
- Record `reviewedBy`/`reviewedOn` for each cue in the manifest.
- Invite a qualified practitioner from each lineage to review their track.
- With their permission, show "Reviewed by …" in the app. It's a strong trust signal.

### 5.2 The five vasī (masteries)
The commentarial tradition lists **five** masteries:

| Vasī | Meaning |
|---|---|
| **āvajjana** | adverting: turning attention to the jhāna factors |
| **samāpajjana** | attaining: entering the jhāna |
| **adhiṭṭhāna** | resolving: staying for a decided duration |
| **vuṭṭhāna** | emerging at the decided time |
| **paccavekkhaṇa** | reviewing afterwards |

See the Visuddhimagga and Ven. Gunaratana's *The Jhānas*.

- **Now:** `VasiMasterySign` (`ZenModels.swift:284-291`) has three of them, mixed in with four general readiness signs (settled body, hindrances quiet, effortless anchor, ready to soften):
  - samāpajjana, misspelled "Samāpajjanā"
  - adhiṭṭhāna
  - paccavekkhaṇa
- **Recommendation:**
  - Split the type in two: `ReadinessSign` (the four general signs) and `Vasi` (the five canonical masteries, with stable codes).
  - Show the five vasī from Stage 3 (first jhāna) on.
  - Measure them honestly with the Vasī Lab (§11.1). Most of them can be **measured**, not just self-reported.

### 5.3 Sutta quotations
- **Paraphrases are shown as quotations.**
  - The DN 2 "quotes" (`CurriculumData.swift:324, 355, 386`) are paraphrases in quotation marks, attributed to "Sāmaññaphala Sutta (DN 2)".
  - Some of the wording isn't in the sutta at all:
    - a "**mountain** lake" (`:183, 187, 335, 354`)
    - "cool **emerald** pond water" (`:385`)
    - freedom from the hindrances as "stepping into **sunlit open air**" (`:259`). The sutta's similes for this are a repaid debt, recovery from illness, release from prison, freedom from slavery, and a safe desert crossing.
- **Translations differ.** In the second-jhāna lake simile, Ṭhānissaro has the sky "supplying abundant showers time & again", while other translators say no rain fills the lake. Choose one translation and cite it.
- **Recommendation:**
  - Quote **Bhikkhu Sujato's translation on SuttaCentral** (CC0) word for word, cited as "DN 2, tr. Sujato (SuttaCentral)".
  - Label paraphrases "In our words".
  - Add the parallel passages AN 5.28 and MN 119 as further reading.

### 5.4 Contested or overstated statements
- **"bhavaṅga stupor"** (`CurriculumData.swift:410`).
  - *Bhavaṅga* is a concept from the Abhidhamma and its commentaries, and using it for dull states is one teacher's interpretation.
  - Say instead: "dull, blank or sleepy-calm states, which some teachers warn are easily mistaken for the 4th jhāna". Or attribute the term.
- **"True 4th Jhāna is diamond-bright and vividly alert, never dim or heavy."** Keep the point (the 4th jhāna isn't dullness) and soften the absolutes.
- **Neuroscience.** If you mention jhāna research, describe it accurately. The MGH/Sacchet studies are exploratory and studied a single experienced meditator, so avoid "science proves" language.

### 5.5 Breathwork (prāṇāyāma): accuracy & safety
| Practice | Current | Issue | Recommendation |
|---|---|---|---|
| Nāḍī Śodhana | "Balances left and right brain hemispheres" (`PranayamaCatalog.swift:80`) | No good evidence; "balancing left and right brain" is a popular myth | "A steady alternating rhythm many practitioners find balancing and settling." |
| 4-7-8 | 6 rounds (`:101`); "fast-acting parasympathetic tranquilizer that drops heart rate" (`:103`) | Weil advises **no more than 4 breaths at a time for the first month**, then up to 8. "Tranquilizer" is a drug metaphor and claims too much | Default to 4 rounds, and offer 8 after a month of practice. "Slow, exhale-weighted breathing can help you feel calmer." |
| Bhramari | "Boosts nasal nitric oxide and stimulates vagal nerves… rapidly silencing inner chatter (vitakka)" (`:125`) | Research supports humming raising nasal nitric oxide (Weitzberg & Lundberg, 2002). The vagus-nerve and "rapidly silencing" claims aren't supported. *Vitakka* is a factor of the first jhāna, not chatter to silence (§5.6) | Keep the nitric-oxide claim with its citation and drop the rest. Use *papañca* (mental proliferation) for "inner chatter" |
| Kapalabhati | Good safety list (`:171`) | Missing panic and anxiety disorders, and "stop if you feel tingling or numbness" (signs of over-breathing). The completion text says "settled" (B17) | Add both. Completion text suited to a stimulating practice. A settling period before any sit |
| Sama Vritti | Reuses another practice's intro (B29) | Audio doesn't match | Its own intro |
| Labels | Pre-sit durations are wrong (B8) | — | One source for durations |

Add two evidence-based practices (§11.9):
- **cyclic sighing**: in a one-month randomized study, 5 minutes a day improved mood more than mindfulness meditation (Balban et al., 2023)
- **resonance breathing**: about 6 breaths a minute

### 5.6 Precise jhāna vocabulary
- **Pīti vs. sukha.**
  - *Pīti* is rapture or joy: tingling, energy, goosebumps. *Sukha* is happiness, pleasure or bliss.
  - Mapping "bliss" to pīti (§2.2) gives the wrong pointer. That matters most in 3rd-jhāna practice, which is sukha *without* pīti.
  - Map "bliss/happiness/contentment" to a sukha intent, and "rapture/tingling/energy" to pīti.
- **Vitakka and vicāra.** Lineages read these differently. Brahm describes them in jhāna as a subtle "wobble" of attention; sutta-style teachers lean toward "directed thought and evaluation". Don't call vitakka "chatter".
- **Pronunciation and diacritics.** Use an ElevenLabs pronunciation dictionary so that "jhāna", "pīti", "nimitta", "Ṭhānissaro" and "samāpajjana" sound the same in every clip. Add a glossary with audio (§11.4).

### 5.7 Developer jargon and outdated claims visible to users
| Location | Current text | Replace with |
|---|---|---|
| `ZenModels.swift:376-377` | "(ElevenLabs Sarah)", "(ElevenLabs George)" | "Maya: warm & grounded", "Bodhi: calm & unhurried" |
| `NarrationVoiceService.swift:29, 51, 53` | "ElevenLabs Studio Voices (Offline)"; "…offline Kokoro clips active • Run ElevenLabs script to upgrade…" | "Studio voices · available offline". Hide the voice-pack status in release builds |
| `PathHomeView.swift:447` | "Whisper a hindrance eyes-closed to hear Kokoro-82M antidote" | "Whisper a hindrance to hear a gentle spoken antidote" |
| `CushionSetupView.swift:112` | "100% on-device • …" | "Private: processed on this iPhone" (only once it's enforced, §1.3) |
| `HealthKitManager.swift:36` | "HealthKit requires a signed iOS build with HealthKit capability." | "Apple Health isn't available right now. You can turn this on later in Settings." |
| `Info.plist` | "reads your Mindful Minutes"; "100% on-device" | Accurate wording (§1.3) |
| Code comments | "Kokoro-82M" (`CurriculumData.swift:36`, `ProfileView.swift:6`, `ActiveSessionView.swift:29, 302`); "Nano Banana character plates" (`ZennyMascotView.swift:11`) | Update them; outdated comments mislead contributors |

### 5.8 Teachers, permissions & translation licenses
- The lineages carry the names of **living teachers**, which implies their endorsement. Guideline **5.2.1** warns against "misleading, false, or copycat representations".
  - Add: "Inspired by the publicly available teachings of …; not affiliated with or endorsed by them."
  - Better still, ask each community to review its track (§5.1), and consider giving a share of revenue to those organizations as *dāna* (a gift).
- **Translation licenses** (checked):
  - Bhikkhu **Sujato's** translations on SuttaCentral: **CC0** (public domain)
  - Bhikkhu **Bodhi's**: **CC BY-NC-ND**
  - **Ṭhānissaro's**: **CC BY-NC**

  In a paid app, quote Sujato word for word, and paraphrase the others with a clear label.

### 5.9 The sloth mascot
Zenny is a sloth. *Thīna-middha*, "sloth and torpor", is one of the five hindrances the app teaches people to overcome, and the matcher even maps "sloth" to drowsiness. Some practitioners will find that funny; others will find it off-putting. Two good options:
- **Lean in on purpose.** Zenny starts out drowsy and grows bright-eyed and energetic (*viriya*) as the user's practice matures, so the mascot itself tells a teaching story.
- **Change the animal.** For example, a tortoise (the Saṃyutta Nikāya's tortoise simile for guarding the senses) or a heron (patient stillness).

The mascot and the landscape ("biome") art are AI-generated (Gemini). In the US, purely AI-generated images get little copyright protection, because copyright requires a human author. Commission the final mascot, or make substantial human changes to it, so the brand asset can be protected (§12).

---

## 6. Accessibility

### 6.1 Contrast: measured, with passing replacements
WCAG 2.x level AA requires 4.5:1 for body text and 3:1 for large text.

| Use | Current | Ratio | Proposed | New ratio |
|---|---|---|---|---|
| Main button: white on sage green `#4EB65A` | ✗ | 2.57 | Fill `#2E7D32` with white text, **or** keep the fill and use dark text `#2B3A42` | 5.13 / 4.57 ✓ |
| White on tranquil blue | ✗ | 2.68 | Fill `#1F6FA3` | 5.44 ✓ |
| White on lotus gold `#F5C03E` | ✗ | 1.68 | Dark text `#2B3A42` on gold | 6.99 ✓ |
| Muted text on parchment | ✗ | 2.51 (2.63 on cards) | `#6A7470` | 4.52 ✓ |
| Secondary text on parchment | large text only | 4.34 | `#5E6967` | 5.32 ✓ |
| Green lineage accent `#4AA787` used as text | ✗ | 2.88 | `#2F7F3A` | 4.66 ✓ |
| Amber lineage accent `#E69D45` used as text | ✗ | 2.23 | `#9A5B12` (on card) | 5.32 ✓ |
| Hint text on the sit screen | large text only | 4.28 | `#8A9C92` on `#1B2522` | 5.43 ✓ |
| Bevel "shadow" colors used as text | large text only | 3.70–3.95 | Use them only for bevels, never for text | — |
| Disabled button text | ✗ | 2.35 | WCAG exempts disabled controls, but aim for at least 3:1 so it's readable | — |

Also add **Increase Contrast** variants in the asset catalog.

### 6.2 Dynamic Type
- There are **207** hard-coded `.font(.system(size:))` calls, and `UnitGuidebookView` uses fixed sizes.
- Switch to the built-in text styles (`.title2`, `.body`, …) with `.fontDesign(.rounded)`, and use `@ScaledMetric` for icons and numbers.
- Check every screen at the largest accessibility size (AX5), and let layouts reflow (`ViewThatFits`, scroll views).

### 6.3 VoiceOver
There is **one** `accessibilityLabel` in the whole app ("End Sit", `ActiveSessionView.swift:188`). It needs:
- the native `TabView` (traits come for free)
- `.accessibilityElement(children: .combine)` on cards
- labels on icon-only buttons
- values on progress rings ("3 of 4 steady sits")
- `.isHeader` traits on headings
- `.accessibilityHidden(true)` on decorative animations and confetti
- the sit timer exposed as a value with `.updatesFrequently`, not announced every second
- announcements when the breath phase changes

When VoiceOver is on, **mute the microphone while VoiceOver is speaking**, or prefer AirPods presses as input. Otherwise VoiceOver's own speech can set off the hindrance listener.

### 6.4 Motion
- The mascot animations run at 120 fps, `BreathAuroraView` animates at 60 fps, and the confetti loops forever.
- **Nothing respects Reduce Motion** (0 matches).
- Respect `accessibilityReduceMotion` (still poses, cross-fades) and Reduce Transparency.
- Cap background animation at 30 fps, and pause it when the app is inactive or the view is off screen.

### 6.5 Dark mode and night sit
There's no dark appearance: colors are fixed hex values, and nothing checks `colorScheme`. Yet people often meditate before dawn or at night.
- Ship a full dark theme.
- Add a **true-black night-sit screen**. On OLED screens black pixels are switched off, which saves battery and removes distraction from the practice.

### 6.6 Practice without looking
Every practice should work with eyes closed:
- spoken or tonal cues and haptics for breath phases (Nāḍī Śodhana keeps both hands busy)
- interval bells
- spoken confirmation of voice and AirPods commands
- Apple Watch haptics (§11.2)

### 6.7 Localization
- There's no String Catalog, and the only regions are `en` and `Base`. Adopt `Localizable.xcstrings` now: it's cheap today and expensive later.
- Language priorities for a jhāna app rooted in Theravāda:
  - Thai, Sinhala, Burmese, Vietnamese and Traditional Chinese
  - then Spanish, German, Portuguese, French, Japanese and Korean
- Keep Pāli terms in Pāli, with translated glosses.
- Use ElevenLabs multilingual models for the voices.
- Keep Gregorian day keys internally (§1.9), but show dates in local calendars such as the Thai Buddhist Era.

### 6.8 App Store accessibility labels
App Store product pages now show **Accessibility Nutrition Labels**. Aim to claim:
- VoiceOver
- Voice Control
- Larger Text
- Dark Interface
- Differentiate Without Color Alone
- Sufficient Contrast
- Reduced Motion

Verify with `performAccessibilityAudit()` in UI tests (§13) and manual VoiceOver passes.

---

## 7. Performance & footprint

| Item | Measured | Recommendation |
|---|---|---|
| Landscape ("biome") art | 6 PNGs at 900×1600 px, 2.1–2.6 MB each (**≈15 MB**), with alpha, shown as 138-pt banners. Each takes ≈5.8 MB of memory once decoded | Crop to the banner's shape at @3x (≈1290×414 px) and export without alpha as HEIC, JPEG or a compressed PNG. Saves most of the 15 MB download and most of the memory |
| `Assets.car` / app | 14 MB / 38 MB (debug build) | Aim for under 20 MB after the image fixes |
| App icon | One 1024 px PNG (1.3 MB) **with an alpha channel**; no dark or tinted versions | Remove the alpha channel. Build a layered icon in **Icon Composer** (Xcode 26) with light, dark, tinted and clear versions (§12) |
| Old voice clips | 38 files without a voice prefix (2.6 MB), used only as a fallback | Delete after moving to the manifest |
| Voice clips | 44.1 kHz mono AAC at 64 kbps (checked); 9.1 MB in total | Fine for speech. HE-AAC at 32–48 kbps would roughly halve the size |
| Animations | The aurora runs at 60 fps with `.drawingGroup`; the mascot runs at 120 fps | Cap at 30 fps. Pause when the app is inactive, the view is off screen, Reduce Motion is on, or during a night sit |
| `Color(hex:)` | Parses with `Scanner` on every call, even inside drawing loops | Fixed color constants or the asset catalog |
| Bells | Re-synthesized on the main thread for every chime | Render once, off the main thread |
| Mic level | ≈45 main-thread tasks per second | One atomic value, read about 15 times a second |
| Journal | A non-lazy `ForEach(sessions)` over every session (`JournalAndSanghaView.swift:97`) | `List`/`LazyVStack` with paged fetches |
| Readiness | Recomputed for every stage on every render (`PathHomeView.swift:46`) | Cache; recompute only when data changes |
| Date formatters | A new `DateFormatter()` on every call or render (`ZenGameEngine.swift:62`, `ProfileView.swift:23`) | Reuse formatters, or use `Date.FormatStyle` |
| Voice index | The app bundle is scanned again on every access (`NarrationVoiceService.swift:122-128`) | Build the index once at launch, or read it from the manifest |
| Haptics | A new `UIImpactFeedbackGenerator` for every tap (`HapticBreathEngine.swift:45, 104, 110, 116`) | Reuse generators with `prepare()`; Core Haptics patterns for breathing |
| Screen-on sits | A bright, animated screen for 45–90 min | Black night-sit screen, or let the phone lock (§1.5) |

**How to measure:** Instruments (Time Profiler, Allocations, Power Profiler), XCTest metrics in CI (launch time, memory, CPU), and MetricKit in production.

---

## 8. Speech & eyes-closed interaction

### 8.1 Recognition engine
- **iOS 26+: `SpeechAnalyzer` + `SpeechTranscriber`.**
  - It runs on the device, is built for long live audio, and the system manages its models.
  - Developers report some gaps to plan for:
    - Custom-vocabulary hints (like `contextualStrings`) don't work well, so rely on the app's own word matching afterwards.
    - It needs the Neural Engine.
    - It **doesn't run in the Simulator**, so test on real devices.
- **Earlier iOS versions: `SFSpeechRecognizer`, on-device only.**
  - Apple documents a limit of about 1 minute per recognition request. Evidence on whether that applies on-device is mixed. Restart just the **request**, not the whole audio engine.
  - Keep the existing `contextualStrings` list (`VoiceHindranceListener.swift:183-187`).
  - Consider a **custom language model** (`SFSpeechLanguageModel`, iOS 17+) trained on your commands and Pāli terms.
- **Locale.** Choose from `Locale.current` among the supported locales instead of hard-coding `en-US`. Many practitioners use en-GB, en-AU, en-IN or en-SG.

### 8.2 Word-matching and intent rules
```swift
import Foundation

enum Lexicon {
    /// Whole-word, case-insensitive phrase match ("end sit" won't match "weekend sitting").
    static func contains(_ phrase: String, in text: String) -> Bool {
        text.range(of: #"\b\#(NSRegularExpression.escapedPattern(for: phrase))\b"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }
}
```
1. **Whole words only.** This fixes "whatever", "teacher", "reached", "painting" and "weekend sitting".
2. **Negation.** Ignore a match within 3 words after *not, no, never, isn't, wasn't* or *no longer* ("I'm not sleepy anymore").
3. **Priority.** Check specific requests ("check dullness", "am I dull", "dullness") before general hindrance words. Send "bliss" to sukha, not pīti.
4. **Short utterances only.**
   - Ignore transcripts longer than about 8 words; they're probably conversation or a TV nearby.
   - Prefer words spoken after at least 1.5 s of silence. A meditator whispering a single word is the expected pattern.
5. **Confirm before ending or pausing.**
   - On "finish sit" or "pause sit", ask: "Finish the sit? Say 'yes', or stay silent to continue." Cancel automatically after 5 s.
   - Optionally require a wake word ("Zenny, finish").
   - Ending a 60-minute sit by accident is the worst thing this feature can do.
6. Keep the lineage-specific antidotes; they're a lovely touch.

### 8.3 Microphone hygiene
- Echo cancellation through the single voice-processing engine (§3.4), plus muting the mic for each clip's **real** length.
- Ask for permissions **before** the sit (B16).
- Show a visible listening indicator. Tell users "Transcripts are never stored", and make sure it's true.

### 8.4 Silent input (shared rooms, silent meditation halls, speech differences)
- **AirPods and headphone presses**, through `MPRemoteCommandCenter`. This needs a session that doesn't mix with other audio, plus Now Playing info.
  - **single press** (play/pause): "I'm drifting". Plays the lineage's cue for returning to the object.
  - **double press** (next track): time remaining, spoken in the studio voice.
  - **triple press** (previous track): pause or resume.
- **Apple Watch:** a tap, or Double Tap (`.handGestureShortcut(.primaryAction)`, watchOS 11+).
- **Back Tap and the Action button:** users can connect them to your App Intents through Shortcuts (§11.2).

---

## 9. Safety & wellbeing

Adverse effects from meditation are not rare:
- A qualitative study of Western Buddhist meditators documented a wide range of challenging experiences. Some lasted a long time and impaired functioning (Lindahl et al., 2017).
- A systematic review put their prevalence at about **8.3%** (Farias et al., 2020).
- A US population survey found them common, and a meaningful minority reported that the effects impaired daily functioning (Goldberg et al., 2021).

Concentration practice in particular can bring:
- intense pīti (surges of energy, involuntary movement)
- an altered sense of the body
- fear
- states resembling dissociation

Recommendations:

1. **A "Practice safely" onboarding step** that informs without gatekeeping.
   - Optional, private questions, answered and stored only on the device: history of psychosis or bipolar disorder, trauma/PTSD or dissociation, seizures, pregnancy (for breathwork).
   - The answers shape suggestions: shorter sits, eyes-open options, grounding first, no breath-holding, no Kapalabhati.
2. **An "I need to stop" path during the sit.**
   - Trigger it by saying "help", triple-pressing AirPods, or tapping a large button.
   - Guidance stops and a grounding track plays: open your eyes, feel your feet and the floor, name five things you can see.
   - The sit ends gently and resources are offered.
3. **"When it gets intense" guides** for each stage, covering surges of pīti, fear around the nimitta and losing the sense of the body. Write them to fit each lineage.
4. **Resources:** local crisis lines (988 in the US, plus international directories) and meditation-specific support such as Cheetah House.
5. **No pressure to sit when unwell.** That means no streak guilt (§10), and rest days that are welcomed rather than penalized.
6. **A disclaimer** in About and in the App Store description: this isn't therapy or medical advice, and health concerns belong with a clinician.

---

## 10. Gamification → calm technology

**Diagnosis**
- The game mechanics come from language-learning apps:
  - XP and leagues
  - streak freezes bought with currency
  - daily quests
  - confetti and celebration chords
- They're designed to maximize daily opens through fear of loss and comparison with others.
- In jhāna practice, striving and comparison are named obstacles. The app's own matcher treats "trying too hard" as craving.
- Confetti and a chord right after a 45-minute sit jolt a settled mind into excitement. That's the opposite of the slow emergence and review the tradition teaches, which the vasī themselves describe.

| Mechanic | Verdict | Replacement |
|---|---|---|
| Leagues and "Sangha" ranking | **Remove** | Real circles with no ranking (§11.6) |
| Streaks | **Change** | "Practice rhythm": days practiced in the last 7 or 30, with built-in rest days and no "you lost your streak" messages |
| Streak freezes (bought with seeds) | **Remove** | Automatic rest days |
| XP (40/day cap) | **Change** | Show honest minutes and sits. If XP stays, award it for learning (guidebook units), not for sitting |
| Lotus seeds | **Change** | Either a gentle, optional **merit-sharing** moment after the sit ("May the merit of this practice be shared with all beings", the traditional *pattidāna*), or decorative garden growth that can never be lost |
| Daily quests | **Change** | One daily **intention** ("Sit before checking your phone"), credited automatically and never expiring as a penalty |
| Confetti and chord after the sit | **Remove** | **Gentle emergence**: a soft bell, 60 s of silence, then a slow fade to the reflection screen. Mark milestones (first 30-minute sit) quietly, with an illustration later in the day |
| "#N standing" on the summary | **Remove** | "You sat 32 minutes. The mind was mostly calm." |

**Principles**
- Support autonomy, competence and connection.
- No notifications built on guilt.
- A **"Quiet mode"** that hides every number.
- Optional *uposatha* (observance day) reminders. Traditions calculate the dates differently, so let users pick theirs.

---

## 11. Feature roadmap

### 11.1 ★ Vasī Lab: honest measurement of mastery (signature feature)
| Vasī | Meaning | How ZenPath can measure it |
|---|---|---|
| **Āvajjana** | Turning attention to the factors at will | After the bell, eyes still closed, name what was present (by voice or tap). Track how easy and consistent this is |
| **Samāpajjana** | Entering quickly, at will | **Time to settle**: signal "settled" (AirPods press, wrist tap or whisper) when the stage's markers are present. Track the median over weeks |
| **Adhiṭṭhāna** | Staying for a decided length of time | Decide the length before sitting; success means staying without breaking off |
| **Vuṭṭhāna** | Emerging at the decided time | **Emergence accuracy**: sit with no end bell (a safety bell rings 10 minutes later), come out when you decided to, and press once. ZenPath shows how close you were (e.g., ±1 min) |
| **Paccavekkhaṇa** | Reviewing afterwards | A structured review: which factors were present, how they arose, what disturbed them |

**How readiness uses this**
- Readiness combines three things:
  - sits of the stage's length on different days
  - the user's own reports
  - vasī trends, for example "came out within ±3 min in 3 of your last 5 attempts"
- Present it as guidance, never as certification, and encourage a check-in with a teacher.
- No other app offers *real progress measures grounded in the tradition* like these.

### 11.2 ★ Eyes-closed mode, from start to finish
- **Starting a sit:**
  - App Intents (`StartSitIntent(lineage:stage:minutes:)`) for Siri, Shortcuts, Spotlight and the Action button
  - a **Control Center control** (iOS 18)
  - a **Focus filter**: a "Meditation" Focus hides all gamification and applies sit defaults
  - interactive widgets
- **During the sit:**
  - AlarmKit or notification bell
  - Live Activity countdown
  - black screen
  - AirPods and Watch input
- **Ending the sit:** the system bell, a gentle emergence, then reflection by voice.
- **Apple Watch app:**
  - start and stop sits
  - **haptic breath pacing** and interval taps (phone haptics stop when the app is in the background or locked; the Watch doesn't have that limit)
  - Double Tap input
  - heart rate during the sit through an `HKWorkoutSession` with `.mindAndBody`, shown as a description, with no health claims

### 11.3 Reflection & journal 2.0
- **Journal entries:**
  - notes and **voice memos**, transcribed on the device
  - factor lists specific to each stage, with "Not sure"
  - edit or delete a sit, and add notes later
- **Insights** (Swift Charts):
  - calendar heatmap
  - clarity by time of day
  - how often each hindrance appears, by time and weekday
  - the effect of breathwork before a sit
  - trend in sit length
  - Vasī Lab trends
- **On-device Apple Intelligence** (Foundation Models framework, iOS 26+, only where available):
  - weekly summaries of the notes ("Restlessness came up most in evening sits")
  - answers to questions, drawn from the app's own glossary and guidebook, with citations
  - Guardrail: it never judges attainments ("Did I reach jhāna?"). It answers with the kind of reflective questions a teacher would ask.
- **Teacher report:** a PDF of recent sits and notes to bring to a teacher interview.
- **HKStateOfMind** (iOS 18+): after a sit, an optional mood slider and labels, saved to Health.

### 11.4 Practice content
- **Full guided sessions** for every lineage, stage and length (10/20/30/45 min), in both voices. Generate them from the manifest, not just the opening cues.
- **Timer upgrades:**
  - open-ended sits that count up
  - a preparation countdown
  - interval bells
  - a choice of bell (bowl, gong, wood block)
  - a resolve step (adhiṭṭhāna)
  - an end bell struck three times, softly
  - a preview of each voice before choosing
- **Practice reminders** at a time the user picks, worded kindly, with no streak guilt.
- **Pāli glossary** with audio pronunciation, linked from all the text.
- **Mettā and brahmavihāra track**, essential for TWIM and used by other teachers too.
- **Walking meditation:** step rhythm from Core Motion, a haptic tap per step, and "lifting, moving, placing" cues.
- **Retreat mode:** a multi-day schedule (sitting, walking, meals, rest), daily dhamma reading, a Focus filter and an end-of-retreat review.
- **Reading shelf** (Sujato's CC0 translations):
  - DN 2 (the jhāna similes)
  - AN 5.28
  - MN 119
  - MN 111 (the jhāna factors one by one)
  - MN 118 (mindfulness of breathing)

### 11.5 Health integration
- Accurate mindful minutes (§1.4), with the sample IDs needed to delete them later.
- Heart-rate variability and resting heart rate shown only after explicit opt-in, as descriptive trends. Never synced to iCloud (Guideline 5.1.3(ii)).
- As far as I could find, iOS 27 added no new HealthKit APIs specific to mindfulness. HKStateOfMind (iOS 18) is still the relevant addition.

### 11.6 Real sangha (ethical community)
- **Circles:** private, invite-only groups through CloudKit sharing. Each member sees only what others choose to share (e.g., "sat today ✓").
- **SharePlay group sits** (GroupActivities): start and bells kept in sync over FaceTime or Messages, with friends or a teacher anywhere.
- **Teacher sharing:** share selected logs and notes with a teacher.
- Later, live community sits. Any content users post brings moderation duties under Guideline 1.2.

### 11.7 Onboarding
1. Intention.
2. Experience level.
3. **Lineage finder:** a short quiz, plus a 20-second audio sample of each approach.
4. Practice safely (§9).
5. Permission requests, each explained first and asked only if the user wants that feature:
   - notifications and alarms for the bell
   - microphone and speech recognition for voice
   - Health
6. A gentle first sit of 10 minutes.

### 11.8 Platforms
- **iPad:** proper layouts that work in every orientation and in resizable windows.
- **Mac:** Designed for iPad or Mac Catalyst, with a menu-bar timer.
- **Later:** a visionOS meditation space.
- The watchOS app is covered in §11.2.

### 11.9 Breath Lab additions
- **Cyclic sighing:** two inhales, then a long exhale, for 5 minutes (Balban et al., 2023).
- **Resonance breathing:** about 6 breaths a minute, optionally paced by Watch haptics.
- Spoken or tonal cues and haptics for every phase of every practice.
- Adjustable rounds, within safe limits.

---

## 12. App Store, legal & licensing checklist

| # | Item | Status | Action | Reference |
|---|---|---|---|---|
| 1 | Privacy policy, linked in the app and in App Store Connect | Missing | Write one covering: data stays on the device, HealthKit use, microphone and speech, no tracking, how long data is kept and how to delete it | 5.1.1(i), 5.1.3 |
| 2 | Privacy manifest (`PrivacyInfo.xcprivacy`) | Missing | Not strictly required yet: no APIs that need a declared reason were found (no `UserDefaults` or `@AppStorage`). Add it now with `NSPrivacyTracking = false`. It becomes mandatory the moment you add `@AppStorage` or a third-party SDK | Apple's privacy manifest rules |
| 3 | App Privacy label | — | "Data Not Collected" is achievable. Advertise it | — |
| 4 | HealthKit accuracy | Writes inflated data | §1.4 | 5.1.3(ii) |
| 5 | HealthKit read permission | Never used | Remove it and its permission string | 5.1.1(iii) |
| 6 | Fake peers and fake data | Present | §1.1–1.2 | 1.1.6 |
| 7 | "100% on-device" claims | Not enforced | §1.3. Never repeat the claim in store listings unless it's true | 2.3.1 |
| 8 | Background audio | Plays silence to stay alive | Play real audio, or rely on the AlarmKit/notification bell. Don't play silence just to keep running | 2.5.4 |
| 9 | App icon | Has an alpha channel | Remove it. App Store Connect has historically rejected icons with alpha (error ITMS-90717). Ship a layered icon made in Icon Composer | — |
| 10 | iPad | Built for iPhone and iPad (`TARGETED_DEVICE_FAMILY = "1,2"`), portrait only, no `UIRequiresFullScreen` | Either go iPhone-only (`1`) for v1, or support every iPad orientation and window resizing. Portrait-only iPad builds have historically failed upload checks (error ITMS-90474), and `UIRequiresFullScreen` is deprecated in iPadOS 26 (TN3192) | TN3192 |
| 11 | Name | "Zenpath App" by Zenpath Wellbeing Ltd is already on the App Store (Health & Fitness) | Choose a distinctive name. Search trademark registries (USPTO, EUIPO, UKIPO) before spending on branding | 4.1(c), 5.2.1 |
| 12 | Bundle ID and team | `com.zenpath.mindfulness`; no team set | Use your own reverse-domain name; set `DEVELOPMENT_TEAM` | — |
| 13 | ElevenLabs voices | The script says premade voices are "available on all ElevenLabs plans (including Free)" (`generate_elevenlabs_voices.py:39`). Being available isn't the same as being licensed | The Free plan has **no commercial license** and requires attribution. Regenerate every clip on a paid plan (the commercial license covers audio created while subscribed, even after you cancel) and keep the records | ElevenLabs help center |
| 14 | AI-generated art | Mascot and landscapes made with Gemini | Check Google's terms for commercial use of generated images. Keep a record of where each image came from. Commission the final mascot or make substantial changes to it yourself | — |
| 15 | Teacher names | Used as lineage labels | Add the "inspired by… not affiliated" disclaimer; ask for permission and review | 5.2.1 |
| 16 | Sutta translations | Paraphrases of sources licensed non-commercial | Quote Sujato (CC0) | — |
| 17 | Health and benefit claims | "Brain hemispheres", "tranquilizer", vagus-nerve claims | Soften or remove them (§5.5); add a "not medical advice" note | 2.3.1 (store listing) |
| 18 | Notes for Review | — | Explain the voice listener and how to test it (with sample phrases), the HealthKit flow, and the AlarmKit use | 2.3.1(a) |
| 19 | Export compliance | `ITSAppUsesNonExemptEncryption` missing | Add `NO` (the app has no custom encryption) to skip the question on every build | — |
| 20 | Visual identity | Duolingo-style names and chunky look | Develop your own design language (§3.7) | 4.1 (spirit) |
| 21 | About screen | Missing | Version, support contact, voice and art credits, licenses for CC content, thanks to teachers | — |

---

## 13. Testing strategy

**What exists today**
- An XCTest functional suite (368 lines) covering:
  - clip integrity (it actually plays the audio)
  - assets
  - phrases that should match
  - mic muting
  - readiness
  - the XP cap
  - streak freezes
  - the breathwork catalog
- One UI walkthrough (148 lines) that waits with `sleep(10)` and saves screenshots to `/tmp`.

**What to add**
1. **Swift Testing** (`@Test(arguments:)`) for table-driven tests of the core logic. Keep XCTest for UI and performance tests.
2. **Controlled time.** Inject the clock, calendar, time zone and locale. Test:
   - midnight rollover
   - daylight-saving changes in both directions
   - travel across time zones
   - the **Thai Buddhist calendar** (`th_TH`)
   - locales with non-Latin digits
3. **Truthfulness tests:**
   - the recorded duration equals the time actually sat
   - the HealthKit interval equals the active interval (using a mock Health store)
   - short sits earn nothing
   - readiness ignores sits below the minimum and requires different days
4. **Matcher tests:**
   - the §2.2 table as phrases that must *not* match
   - negation, priority and the confirmation flow
   - every supported locale
5. **Content checks on the manifest:**
   - every cue has both voice files
   - no orphaned files
   - banner text matches the recorded text
   - TWIM cues never tell the user to focus on the breath
   - Brahm's ladder has 7 stages
   - all 5 vasī are present
   - no developer jargon (`Kokoro`, `ElevenLabs`, `SFSpeech`) in anything users see
6. **Audio state machine.** With a fake audio session, simulate interruptions starting and ending, route changes and media-services resets, and check the engine and clock states.
7. **Persistence.** Migration tests (open a V1 test store with V2 code), and the recovery path for a damaged store.
8. **UI:**
   - launch arguments for a clean state and a demo state
   - `waitForExistence(timeout:)` instead of `sleep`
   - **`performAccessibilityAudit()`**
   - screenshot passes at the largest text size and in dark mode
   - screenshots saved as `XCTAttachment`s, not to `/tmp`
9. **Check clips** with `AVAudioFile` (duration, format, channels) instead of playing them. Faster, silent and safe for CI.
10. **Performance:** launch time, journal scrolling with 2,000 test sits, and memory use with the banner art.
11. **Real devices.** SpeechAnalyzer doesn't run in the Simulator. Test on devices with:
    - AirPods and Bluetooth speakers
    - real phone calls
    - Low Power Mode
    - Focus modes
12. **TestFlight** with 20–50 meditators from different lineages and 2–4 teachers, plus a structured feedback form.

---

## 14. Business model

The Dhamma is traditionally offered free, and generosity (*dāna*) is central to the culture this app serves. A model that fits:
- **Free forever:**
  - timer and bells
  - opening guidance in every lineage
  - the journal
  - the basic Breath Lab
  - the safety content
- **Supporter tier** (annual or lifetime, modestly priced, with "pay what you can" price levels):
  - full guided courses
  - Vasī Lab analytics
  - the Watch app
  - retreat mode
  - extra voices and languages
- **Scholarships:** free Supporter access through offer codes for anyone who asks (monastics, students, people in hardship).
- **Tips** as in-app purchases; Guideline 3.1.1 allows tipping the developer this way. Raising money for charity inside the app is limited to approved nonprofits (3.2.1(vi)). Otherwise the money must be collected outside the app, and the app must be free (3.2.2(iv)).
- **Never:** ads, selling data, fake urgency, or paying to protect a streak.
- Consider a public pledge to give a fixed share of revenue to the lineages' organizations.

---

## 15. Phased roadmap, quick wins & success metrics

### Week-1 quick wins (each one day or less)
- [ ] `git init`, first commit, private remote
- [ ] Set the `UserProfile` defaults to zero; delete the seeded sits; move demo data behind `#if DEBUG` and a launch argument
- [ ] Remove the bot league, or label it "simulated"; delete "Sitting with 15 peers"
- [ ] Remove the `max(…, 60)` and `max(…, 30)` inflation; write the true HealthKit interval
- [ ] Hide "Finish & Review" until the minimum is reached, or save short sits without rewards
- [ ] Always require on-device recognition; fix both permission strings; drop the HealthKit read request
- [ ] Whole-word matching, plus confirmation before finishing or pausing
- [ ] Remove the preselected reflection answers
- [ ] Brahm's seven stages; fix the vasī spelling; fix the pre-sit duration labels; default 4-7-8 to 4 rounds; soften the health claims
- [ ] Remove developer jargon from the UI
- [ ] Remove the app icon's alpha channel; decide the device family; add `ITSAppUsesNonExemptEncryption = NO`

### Phase 0: Integrity & ship-blockers (weeks 1–2)
The quick wins, plus:
- re-record the TWIM clips
- regenerate the voices on a paid ElevenLabs plan
- write a privacy policy
- decide the name and bundle ID
- the `DayKey` fix, plus refreshing "today" whenever the app becomes active

### Phase 1: Reliability & foundations (weeks 3–6)
- `SessionController`, wall clock and crash recovery
- `AudioGraph`: one engine, voice processing, session observers, no mixing by default
- AlarmKit or notification bell; Live Activity
- `ZenSchemaV1`, stable codes, computed stats, export and delete
- Accessibility pass: contrast tokens, Dynamic Type, VoiceOver, Reduce Motion, dark mode and night-sit screen
- Swift 6 mode with the `@unchecked Sendable` types removed
- Smaller images and assets
- Content manifest, voice-script pipeline and content checks
- Onboarding and safety flows

### Phase 2: Eyes-closed & insight (weeks 7–12)
- SpeechAnalyzer support, AirPods-press input, confirmation before ending or pausing
- Apple Watch app
- App Intents, widgets, Control Center control, Focus filter
- Vasī Lab, Reflection 2.0, insights, HKStateOfMind
- Full guided sessions, timer upgrades, glossary with audio
- Calm-technology redesign of the gamification
- TestFlight with meditators and teachers

### Phase 3: Community & reach (next quarter)
- SharePlay sits, circles, teacher sharing
- Foundation Models summaries and answers grounded in the app's content
- Localization (Thai, Sinhala, Burmese, Vietnamese, Traditional Chinese, Spanish, German, …)
- iPad and Mac, retreat mode, walking meditation, mettā track
- Teacher reviews and partnerships; the Supporter tier

### Success metrics
| Metric | Target |
|---|---|
| Sits whose end bell rang on time | ≥ 99.5% |
| Crash-free sessions | ≥ 99.8% |
| Voice false triggers (opt-in diagnostics kept on the device) | Fewer than 1 per 5 hours of sitting |
| Sits ended by accident | 0 |
| Sits with a completed reflection | ≥ 70% |
| Median sit length over 8 weeks | Rising |
| Users practicing at least 3 days a week at day 30 | Track and improve, without guilt mechanics |
| Accessibility audit | 0 issues; accessibility labels claimed |
| App Store rating | ≥ 4.7 |

---

## 16. Sources

**Apple: platform & review**
- App Review Guidelines (1.1.6, 2.3.1, 2.5.4, 3.1.1, 3.2.1(vi), 3.2.2(iv), 4.1, 5.1.1, 5.1.3, 5.2.1): https://developer.apple.com/app-store/review/guidelines/
- Apple Developer News, guideline updates: https://developer.apple.com/news/?id=xqk627qu
- SpeechAnalyzer:
  - WWDC25 session: https://developer.apple.com/videos/play/wwdc2025/277/
  - docs: https://developer.apple.com/documentation/speech/speechanalyzer
  - DictationTranscriber: https://developer.apple.com/documentation/speech/dictationtranscriber
  - field reports: https://developer.apple.com/forums/thread/806765 and https://dev.to/simple_memo/ios-26s-speechanalyzer-on-a-live-mic-the-5-things-the-docs-dont-tell-you-2ng5
- SFSpeechRecognizer:
  - docs: https://developer.apple.com/documentation/speech/sfspeechrecognizer
  - QA1951: https://developer.apple.com/library/archive/qa/qa1951/_index.html
  - WWDC19 session 256: https://developer.apple.com/wwdc19/256
- AlarmKit:
  - docs: https://developer.apple.com/documentation/alarmkit
  - WWDC25 session 230: https://developer.apple.com/videos/play/wwdc2025/230/
  - Scheduling an alarm: https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit
  - countdown example: https://nilcoalescing.com/blog/CountdownTimerWithAlarmKit/
  - report of late alarms: https://developer.apple.com/forums/thread/825427
  - coverage: https://www.macrumors.com/2025/06/11/ios-26-third-party-alarm-apps/
- `.bluetoothHighQualityRecording`:
  - docs: https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/bluetoothhighqualityrecording
  - WWDC25 session 251: https://developer.apple.com/videos/play/wwdc2025/251/
- HealthKit:
  - HKStateOfMind (WWDC24): https://developer.apple.com/videos/play/wwdc2024/10109/
  - HealthKit updates: https://developer.apple.com/documentation/updates/healthkit
- TN3192 (UIRequiresFullScreen deprecation): https://developer.apple.com/documentation/technotes/tn3192-migrating-your-app-from-the-deprecated-uirequiresfullscreen-key
  - forum threads: https://developer.apple.com/forums/thread/810952 and https://developer.apple.com/forums/thread/820475
- iOS 27 health context: https://sahha.ai/blog/ios-27-health-fitness-developers/ and https://macrumors.com/guide/ios-27-health-app/

**ElevenLabs licensing**
- https://elevenlabs.io/docs/help-center/legal/can-i-publish-the-content-i-generate-on-the-platform
- https://help.elevenlabs.io/hc/en-us/articles/13313564601361
- https://elevenlabs.io/docs/help-center/account/general/what-happens-to-my-content-after-my-subscription-ends

**Meditation sources & licensing**
- Ajahn Brahm, *Mindfulness, Bliss and Beyond*: https://wiswo.org/books/_resources/book-downloads/bmom/bmom.pdf
- Visuddhimagga XXIII.27 (the five masteries): https://thepathofpurification.blogspot.com/2020/12/visuddhimagga-xxiii-27.html
- Ven. H. Gunaratana, *The Jhānas in Theravada Buddhist Meditation* (Wheel 351): https://www.accesstoinsight.org/lib/authors/gunaratana/wheel351.html
- DN 2, translated by Ṭhānissaro: https://www.dhammatalks.org/suttas/DN/DN02.html and https://accesstoinsight.org/tipitaka/dn/dn.02.0.than.html
- SuttaCentral translation licenses: https://raw.githubusercontent.com/suttacentral/bilara-data/published/README.md and https://daily.readingfaithfully.org/copyright/

**Breathwork**
- Weil's 4-7-8 guidance: https://www.drweil.com/health-wellness/body-mind-spirit/stress-anxiety/three-breathing-exercises-and-techniques/ · https://awcim.arizona.edu/content/CLH00048.html · https://health.clevelandclinic.org/4-7-8-breathing
- Balban et al. 2023, cyclic sighing: https://pubmed.ncbi.nlm.nih.gov/36630953/ · https://pmc.ncbi.nlm.nih.gov/articles/PMC9873947 · https://med.stanford.edu/news/insights/2023/02/cyclic-sighing-can-help-breathe-away-anxiety.html
- Weitzberg E., Lundberg J.O.N. "Humming greatly increases nasal nitric oxide." *Am J Respir Crit Care Med* (2002).

**Meditation safety**
- Lindahl et al. 2017, *The Varieties of Contemplative Experience*: https://pmc.ncbi.nlm.nih.gov/articles/PMC5443484 · https://www.brown.edu/news/2017-05-24/experiences
- Goldberg et al. 2021: https://sites.brown.edu/britton/files/2023/10/Goldberg-et-al-2021-Prevalence-of-meditation-related-adverse-effects-in-a-population-based-sample-in-the-United-States.pdf
- Farias M. et al. "Adverse events in meditation practices and meditation-based therapies: a systematic review." *Acta Psychiatrica Scandinavica* (2020).

**Jhāna research**
- https://pmc.ncbi.nlm.nih.gov/articles/PMC10793575
- https://pmc.ncbi.nlm.nih.gov/articles/PMC11770875/
- https://www.massgeneral.org/news/press-release/mri-shows-advanced-meditation-impacts-the-brain

**Market**
- Jhourney: https://www.time.com/7007856/jhourney-meditation-jhanas-retreat-bliss/ · https://www.lesswrong.com/posts/Ffe8Cr988cojvgjgf/i-did-a-jhana-meditation-retreat-in-2024-with-jhourney-and
- The existing "Zenpath App": https://apps.apple.com/us/app/id6740322410 · developer: https://apps.apple.com/lb/developer/zenpath-wellbeing-ltd/id1789510453

---

## Appendix A: Asset inventory
| Asset | Detail | Action |
|---|---|---|
| Voice clips | 114 `.m4a` files: 38 `female_`, 38 `male_`, 38 old files without a prefix. 9.1 MB in total; 44.1 kHz mono AAC at 64 kbps | Keep the studio sets; delete the old set after the move to the manifest |
| Never referenced | `u1_settle` (used only in tests), `u1_smile`, `u4_jhana1_rest` | Use or delete |
| Referenced but never reached | `u2_clear`, `u7_insight_emerge` | Fixed by the cue scheduler (B3) |
| Landscape ("biome") images | `BiomeBamboo`, `BiomeLotusPond`, `BiomeMeadow`, `BiomeRadiantSky`, `BiomeSpringLake`, `BiomeTwilight`: 900×1600 PNGs with alpha, 2.1–2.6 MB each | Resize, crop, remove alpha (§7) |
| Mascot images | 768×768 PNGs, 32–472 KB | Fine; check where they came from (§5.9) |
| Unused images | `ZenChest` (512×512), `ZennyMeditating` (768×768) | Use or delete |
| App icon | One 1024 px PNG, 1.3 MB, with an alpha channel | Remove the alpha channel; use Icon Composer |
| Project root | `Gemini_Generated_Image_b5dcf04a.jpeg` (532 KB) | Move to `design/` |
| Build output | Debug `.app` 38 MB; `Assets.car` 14 MB | Aim for under 20 MB |

## Appendix B: Findings by file
| File | Key findings | See |
|---|---|---|
| `ZenPathApp.swift` | Renamed store, silent in-memory fallback, `fatalError` | §1.8 |
| `Models/ZenModels.swift` | Fake defaults; display text used as stored keys; 6 of Brahm's 7 stages; vasī mix-up and misspelling; vendor names in the UI; `.unique`; dullness flag ignores the stage | §1.1, §1.8, B6, B7, B24, §5.7 |
| `Models/CurriculumData.swift` | 11 `session_return` texts; cues that never play; TWIM "return to the breath" clip; embellished "quotes"; *bhavaṅga* | B3–B5, §5.3–5.4 |
| `Models/PranayamaCatalog.swift` | Health claims; 4-7-8 round count; gaps in the Kapalabhati safety text; reused intro | §5.5, B29 |
| `Services/ZenGameEngine.swift` | Seeded sits; bots; day keys; inflated minutes and HealthKit data; uncapped seeds; week data never reset; streak and freeze logic; silent saves | §1.1–1.4, §1.9, B22, B23 |
| `Services/SoundscapeEngine.swift` | Audio session reconfigured on every cue; `.voiceChat`/HFP; unprotected render state; synthesis on the main thread; dead code | §1.6, §3.2, §3.4 |
| `Services/VoiceHindranceListener.swift` | On-device not enforced; hard-coded `en-US`; substring matcher; full teardown every 48 s; a task per audio buffer; permission prompts mid-sit | §1.3, §2.2, §8, B10–B16 |
| `Services/NarrationVoiceService.swift` | Durations guessed from word count; robotic fallback voice; jargon; bundle rescanned on every access; `isSpeaking` | B12, B13, B25, §5.7, §7 |
| `Services/HealthKitManager.swift` | Unused read permission; `isAuthorized` never refreshed; developer-facing error text | §1.3, B19, §5.7 |
| `Services/HapticBreathEngine.swift` | New haptic generator for every tap; Watch opportunity | §7, §11.2 |
| `Theme/*` | Hex colors parsed at runtime; no dark mode; Duolingo naming; 60–120 fps animations; no Reduce Motion | §3.7, §6, §7 |
| `Views/RootTabView.swift` | Five queries at the root; custom tab bar; setup only in `onAppear`; `asyncAfter` delays | §1.9, §3.7, B27 |
| `Views/Path/PathHomeView.swift` | Readiness recomputed on every render; stage switch without gating; duplicate setup sheet; wrong labels; jargon | B8, B9, B21, §3.7 |
| `Views/Cushion/CushionSetupView.swift` | "100% on-device" claim; choices reset in `onAppear` | §1.3, B20 |
| `Views/BreathLab/PranayamaSessionView.swift` | Counter timer; `max(…, 30)`; "settled" text after Kapalabhati; intro overlaps the first breath; no phase cues; screen can lock | §1.4–1.5, B17, B18 |
| `Views/Session/ActiveSessionView.swift` | Counter timer; finish allowed at 10 s; `max(…, 60)`; screen kept awake; speaks twice in the default mode; halfway bell can't be turned off; time remaining in the system voice | §1.4–1.5, B1–B4, B13 |
| `Views/Session/SessionReflectionView.swift` | Preselected answers | §1.7 |
| `Views/Session/SessionCelebrationView.swift` | Confetti; "15 peers"; week strip that never clears | §1.2, §1.9, §10 |
| `Views/Journal/JournalAndSanghaView.swift` | List isn't lazy; XP ranking; microtransactions promise | §7, §1.2, B28 |
| `Views/Profile/ProfileView.swift` | New date formatter on every render; counter-based minutes; vendor text; Health toggle state. Missing: edit name, export, delete, privacy policy, About | §1.1, B19, §12 |
| `Info.plist` / `project.pbxproj` | Inaccurate permission strings; iPad with portrait only; Swift 5; iOS 17; no team; no export-compliance key | §1.3, §12 |
| `scripts/generate_elevenlabs_voices.py` | Text differs from the app's; TWIM breath clip; licensing comment; no retries or loudness normalization | §3.6, B5, §12 |
| Tests | Nothing covers time, rewards or phrases that should not match; `sleep(10)`; clip test plays audio; no accessibility audit | §13 |
