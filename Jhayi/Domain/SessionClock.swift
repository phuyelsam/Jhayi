import Foundation

/// Wall-clock session timer tracking exact active intervals (excluding pauses).
/// Never drifts when backgrounded, suspended, or interrupted by a phone call.
struct SessionClock: Codable, Equatable, Sendable {
    struct ActiveSegment: Codable, Equatable, Sendable {
        let start: Date
        var end: Date?
    }

    let startedAt: Date
    let plannedDuration: TimeInterval
    private(set) var segments: [ActiveSegment]
    private(set) var pausedAt: Date?

    init(startedAt: Date, plannedDuration: TimeInterval) {
        self.startedAt = startedAt
        self.plannedDuration = max(60, plannedDuration)
        self.segments = [ActiveSegment(start: startedAt, end: nil)]
        self.pausedAt = nil
    }

    var isPaused: Bool { pausedAt != nil }

    func elapsed(at now: Date) -> TimeInterval {
        var total: TimeInterval = 0
        for segment in segments {
            let end = segment.end ?? (pausedAt ?? now)
            if end > segment.start {
                total += end.timeIntervalSince(segment.start)
            }
        }
        return max(0, total)
    }

    func remaining(at now: Date) -> TimeInterval {
        max(0, plannedDuration - elapsed(at: now))
    }

    func totalPaused(at now: Date) -> TimeInterval {
        let wallSpan = max(0, now.timeIntervalSince(startedAt))
        return max(0, wallSpan - elapsed(at: now))
    }

    func expectedEndDate(at now: Date) -> Date? {
        guard !isPaused else { return nil }
        return now.addingTimeInterval(remaining(at: now))
    }

    /// Returns closed active `DateInterval`s up to `now` for truthful HealthKit logging.
    func activeDateIntervals(endingAt now: Date) -> [DateInterval] {
        segments.compactMap { seg in
            let end = seg.end ?? (pausedAt ?? now)
            guard end > seg.start else { return nil }
            return DateInterval(start: seg.start, end: end)
        }
    }

    mutating func pause(at now: Date) {
        guard pausedAt == nil else { return }
        pausedAt = now
        if !segments.isEmpty {
            let idx = segments.count - 1
            if segments[idx].end == nil {
                segments[idx].end = max(segments[idx].start, now)
            }
        }
    }

    mutating func resume(at now: Date) {
        guard pausedAt != nil else { return }
        pausedAt = nil
        segments.append(ActiveSegment(start: now, end: nil))
    }
}

// MARK: - Data-Driven Cue & Interval Bell Scheduler (Fixes B1, B2, B3, B4)

enum ScheduledSessionEventKind: Equatable, Sendable {
    case voiceCue(cueID: String)
    case intervalBell
}

struct ScheduledSessionEvent: Identifiable, Equatable, Sendable {
    let id: String
    let fireAtSeconds: TimeInterval
    let kind: ScheduledSessionEventKind
}

struct CueScheduler: Sendable {
    let events: [ScheduledSessionEvent]
    private(set) var firedIDs: Set<String> = []

    /// A guided sit has its own fixed lines, so the lineage's cues and interval bells stay out of it.
    init(guidedDay: FirstWeekDay) {
        self.events = guidedDay.events
    }

    init(
        protocolPlan: StageProtocolPlan,
        plannedDuration: TimeInterval,
        guidanceDensity: GuidanceDensity,
        closingCueEnabled: Bool,
        intervalBell: IntervalBellSchedule,
        startedFromPrepBridge: Bool
    ) {
        var list: [ScheduledSessionEvent] = []

        // 1. Voice cue schedule strictly honoring GuidanceDensity (fixes B1 & B3!)
        switch guidanceDensity {
        case .bellsOnly:
            break
        case .openingOnly:
            let openID = startedFromPrepBridge ? "prep_to_sit_bridge" : protocolPlan.openingCueID
            list.append(ScheduledSessionEvent(id: "open_\(openID)", fireAtSeconds: 1.8, kind: .voiceCue(cueID: openID)))
            if closingCueEnabled && plannedDuration >= 300 {
                let closeAt = max(60, plannedDuration - 90)
                list.append(ScheduledSessionEvent(id: "close_\(protocolPlan.closingCueID)", fireAtSeconds: closeAt, kind: .voiceCue(cueID: protocolPlan.closingCueID)))
            }
        case .openingAndSparse:
            let openID = startedFromPrepBridge ? "prep_to_sit_bridge" : protocolPlan.openingCueID
            list.append(ScheduledSessionEvent(id: "open_\(openID)", fireAtSeconds: 1.8, kind: .voiceCue(cueID: openID)))
            for (idx, point) in protocolPlan.sparseSchedule.enumerated() {
                let targetSec = plannedDuration * point.fraction
                // Keep at least 30s after start and 120s before end
                if targetSec >= 30 && targetSec <= plannedDuration - 120 {
                    list.append(ScheduledSessionEvent(id: "sparse_\(idx)_\(point.cueID)", fireAtSeconds: targetSec, kind: .voiceCue(cueID: point.cueID)))
                }
            }
            if plannedDuration >= 300 {
                let closeAt = max(60, plannedDuration - 90)
                list.append(ScheduledSessionEvent(id: "close_\(protocolPlan.closingCueID)", fireAtSeconds: closeAt, kind: .voiceCue(cueID: protocolPlan.closingCueID)))
            }
        }

        // 2. Interval bells strictly honoring user's IntervalBellSchedule (fixes B2!)
        switch intervalBell {
        case .none:
            break
        case .halfway:
            if plannedDuration >= 120 {
                list.append(ScheduledSessionEvent(id: "bell_halfway", fireAtSeconds: plannedDuration * 0.5, kind: .intervalBell))
            }
        case .every5Minutes:
            Self.appendPeriodicBells(step: 300, plannedDuration: plannedDuration, into: &list)
        case .every10Minutes:
            Self.appendPeriodicBells(step: 600, plannedDuration: plannedDuration, into: &list)
        case .every15Minutes:
            Self.appendPeriodicBells(step: 900, plannedDuration: plannedDuration, into: &list)
        }

        self.events = list.sorted { $0.fireAtSeconds < $1.fireAtSeconds }
    }

    private static func appendPeriodicBells(step: TimeInterval, plannedDuration: TimeInterval, into list: inout [ScheduledSessionEvent]) {
        var t = step
        var index = 1
        while t <= plannedDuration - 60 {
            list.append(ScheduledSessionEvent(id: "bell_periodic_\(index)", fireAtSeconds: t, kind: .intervalBell))
            t += step
            index += 1
        }
    }

    /// Whether anything the sitter would hear is still ahead of `elapsed`.
    func hasUpcomingAudibleEvent(after elapsed: TimeInterval, voiceAudible: Bool) -> Bool {
        events.contains { event in
            guard !firedIDs.contains(event.id), event.fireAtSeconds >= elapsed else { return false }
            switch event.kind {
            case .voiceCue: return voiceAudible
            case .intervalBell: return true
            }
        }
    }

    /// Returns any newly due events at `elapsed` seconds (marks them fired).
    /// When jumping forward after app suspension, skips stale voice cues older than 20s so they don't pile up.
    mutating func dueEvents(at elapsed: TimeInterval) -> [ScheduledSessionEvent] {
        var due: [ScheduledSessionEvent] = []
        for event in events where !firedIDs.contains(event.id) && elapsed >= event.fireAtSeconds {
            firedIDs.insert(event.id)
            let lag = elapsed - event.fireAtSeconds
            if lag <= 20.0 {
                due.append(event)
            }
        }
        return due
    }
}

// MARK: - Crash Recovery Draft Persistence

struct SessionDraft: Codable, Equatable, Sendable {
    let id: UUID
    let stage: JhanaStage
    let lineage: JhanaLineage
    let guidanceDensity: GuidanceDensity
    let soundscape: AmbientSoundscape
    let clock: SessionClock
    let hindranceCounts: [HindranceCategory: Int]
    let spokenTriggersCount: Int
    let preSitPranayamaName: String?
    let timeToSettleSeconds: Int?
    let emergencePracticeMode: Bool
    let savedAt: Date

    var elapsedAtSave: Int {
        Int(clock.elapsed(at: savedAt))
    }
}

protocol SessionDraftStoreProtocol: Sendable {
    func save(_ draft: SessionDraft)
    func load() -> SessionDraft?
    func clear()
}

final class FileSessionDraftStore: SessionDraftStoreProtocol {
    private let fileURL: URL

    init(directoryURL: URL? = nil) {
        let base = directoryURL ?? (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
        let dir = base.appendingPathComponent("Jhayi", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("active_session_draft.json")
    }

    func save(_ draft: SessionDraft) {
        guard let data = try? JSONEncoder().encode(draft) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    func load() -> SessionDraft? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(SessionDraft.self, from: data)
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
