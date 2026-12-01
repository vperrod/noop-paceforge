import Foundation

// Streak moments: which of the Highlights streaks has newly reached a milestone. Foundation only and pure; the levels
// come from the caller (the awards' streak steps), and the streaks are the server's, counted by its rules.

/// A streak as Highlights serves it, reduced to what a milestone needs.
struct MilestoneStreak: Equatable {
    var id: String
    var label: String
    /// "days" or "weeks".
    var unit: String
    var current: Int
    var best: Int
    /// The first day (or Monday) of the run, yyyy-MM-dd.
    var since: String?
    var alive: Bool
}

/// A milestone reached and not yet closed.
struct StreakMoment: Codable, Equatable, Identifiable {
    var streakID: String
    var label: String
    var step: Int
    var unit: String
    var current: Int
    var best: Int
    var since: String?
    var id: String { "\(streakID)-\(since ?? "")-\(step)" }

    var isBestSoFar: Bool { current >= best }

    /// "nights in a row" for the Rest streak, else "days" or "weeks in a row".
    var countNoun: String {
        let noun = unit == "weeks" ? "week" : (streakID == "rest_70" ? "night" : "day")
        return "\(noun)\(current == 1 ? "" : "s") in a row"
    }
}

struct StreakMilestoneLedger: Codable, Equatable {
    /// The run last seen of one streak and the highest milestone dealt with in it.
    struct Run: Codable, Equatable {
        var since: String?
        var current: Int
        var highest: Int
    }

    var runs: [String: Run] = [:]
    /// Cards earned and not yet closed, oldest first, at most one per streak.
    var pending: [StreakMoment] = []

    /// Takes in one reading of the streaks. As with the awards, the first reading of a streak is silent. After that a run
    /// earns one card each time it reaches a higher level; when it has passed several at once, the card is for the highest.
    mutating func record(_ streaks: [MilestoneStreak], levels: [Int]) {
        for streak in streaks where streak.alive && streak.current > 0 {
            let level = levels.last { $0 <= streak.current } ?? 0
            guard let old = runs[streak.id] else {
                runs[streak.id] = Run(since: streak.since, current: streak.current, highest: level)
                continue
            }
            let highest = Self.isNewRun(streak, after: old) ? 0 : old.highest
            let waiting = pending.firstIndex { $0.streakID == streak.id }
            if level > highest {
                let moment = StreakMoment(streakID: streak.id, label: streak.label, step: level, unit: streak.unit, current: streak.current,
                                          best: streak.best, since: streak.since)
                if let waiting { pending[waiting] = moment } else { pending.append(moment) }
            } else if let waiting, pending[waiting].since == streak.since {
                // The card still waiting shows the streak as it is now.
                pending[waiting].current = streak.current
                pending[waiting].best = streak.best
            }
            runs[streak.id] = Run(since: streak.since, current: streak.current, highest: max(highest, level))
        }
        // A streak seen only while broken is known from now on, so its next run can earn a card.
        for streak in streaks where !(streak.alive && streak.current > 0) && runs[streak.id] == nil {
            runs[streak.id] = Run(since: nil, current: 0, highest: 0)
        }
    }

    mutating func closeFirst() {
        if !pending.isEmpty { pending.removeFirst() }
    }

    /// A run is new when it starts after the last day the old one was seen to cover. Dates that moved back (a rescored
    /// history) are the same run, so a level is not celebrated twice.
    private static func isNewRun(_ streak: MilestoneStreak, after old: Run) -> Bool {
        guard old.current > 0 else { return true }
        guard let since = streak.since, let oldSince = old.since, let start = date(since), let oldStart = date(oldSince) else {
            return streak.current < old.current
        }
        let length = Double((old.current - 1) * (streak.unit == "weeks" ? 7 : 1))
        return start > oldStart.addingTimeInterval(length * 86_400)
    }

    private static func date(_ day: String) -> Date? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

/// "What counts?": how each streak is counted. The text states the rules of the server that counts them (PaceForge's
/// highlights document); it changes when those rules change.
enum StreakRules {
    static func counting(unit: String) -> String {
        unit == "weeks"
            ? "Weeks in a row. A finished week below the line, or with no planned sessions, ends the streak."
            : "Days in a row. A whole day below the line, or with no reading, ends the streak."
    }

    /// What happens to the day or week still in progress; nil for a streak this build does not know.
    static func inProgress(id: String) -> String? {
        switch id {
        case "rest_70", "charge_green":
            return "Today counts when its morning score arrives. A score below the line ends the streak. Until it arrives the streak stays as it is."
        case "effort_10":
            return "Today counts once it reaches the line. Effort can still grow until midnight, so a lower figure today does not end the streak."
        case "plan_weeks":
            return "This week counts once every planned session in it is done. Until then it leaves the streak as it is."
        default:
            return nil
        }
    }
}
