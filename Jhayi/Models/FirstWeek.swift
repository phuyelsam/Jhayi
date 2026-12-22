import Foundation

/// One of the seven guided ten-minute sits for someone new to this. The words and their recordings live in
/// `content_manifest.json` under `cueID(forLine:)`; replacing a line means replacing its clip there and nothing here.
struct FirstWeekDay: Identifiable, Hashable, Sendable {
    static let minutes = 10

    let number: Int
    let title: String
    let summary: String
    /// Seconds into the sit at which each spoken line begins.
    let lineStarts: [TimeInterval]

    var id: Int { number }

    /// The name a sit is saved under. It is also how a finished day is recognized later, so changing it
    /// makes days already sat look unfinished.
    var sitTitle: String { "First week, day \(number)" }

    func cueID(forLine index: Int) -> String {
        String(format: "week1_day%d_%02d", number, index + 1)
    }

    var events: [ScheduledSessionEvent] {
        lineStarts.enumerated().map { index, start in
            let cueID = cueID(forLine: index)
            return ScheduledSessionEvent(id: cueID, fireAtSeconds: start, kind: .voiceCue(cueID: cueID))
        }
    }

    static func finishedNumbers(in sessions: [SessionRecord]) -> Set<Int> {
        let titles = Set(sessions.filter { !$0.isShortSit }.map(\.title))
        return Set(all.filter { titles.contains($0.sitTitle) }.map(\.number))
    }

    static let all: [FirstWeekDay] = [
        FirstWeekDay(
            number: 1, title: "Arriving", summary: "Ten minutes with very little to do.",
            lineStarts: [6, 45, 85, 130, 180, 250, 340, 425, 515, 560]
        ),
        FirstWeekDay(
            number: 2, title: "A place to rest", summary: "Find where the breath is easy to feel.",
            lineStarts: [6, 30, 65, 90, 130, 165, 205, 265, 355, 440, 525, 555]
        ),
        FirstWeekDay(
            number: 3, title: "Coming back", summary: "Your mind will wander. Practice the return.",
            lineStarts: [6, 30, 80, 135, 210, 300, 380, 465, 525, 555]
        ),
        FirstWeekDay(
            number: 4, title: "The whole body", summary: "Let the breath have the whole house.",
            lineStarts: [6, 35, 95, 145, 195, 245, 330, 415, 485, 555]
        ),
        FirstWeekDay(
            number: 5, title: "Weather", summary: "Meet the five things that blow in.",
            lineStarts: [6, 30, 90, 120, 155, 190, 225, 265, 350, 430, 510, 555]
        ),
        FirstWeekDay(
            number: 6, title: "Warmth", summary: "Wish someone well, and yourself too.",
            lineStarts: [6, 30, 80, 135, 195, 265, 320, 380, 455, 525, 555]
        ),
        FirstWeekDay(
            number: 7, title: "Your own sit", summary: "Mostly quiet. You choose how to sit.",
            lineStarts: [6, 75, 200, 320, 460, 515, 545]
        )
    ]
}
