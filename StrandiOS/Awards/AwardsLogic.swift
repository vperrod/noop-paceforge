import Foundation
import StrandAnalytics

// Awards and challenges: counting only. An award's level is the highest step reached; there are no points. Pure, and also
// compiled into the UI test bundle for AwardsLogicTests.

enum AwardKind: String, CaseIterable, Codable, Identifiable {
    case chargeStreak, greenDays, sevenHourNights, hardDays, activities

    var id: String { rawValue }

    var steps: [Int] {
        switch self {
        case .chargeStreak: return [3, 7, 14, 30, 60, 100, 180, 365]
        case .greenDays: return [1, 10, 25, 50, 100]
        case .sevenHourNights: return [5, 25, 50, 100]
        case .hardDays: return [1, 10, 25, 50, 100]
        case .activities: return [1, 10, 25, 50, 100]
        }
    }

    var title: String {
        switch self {
        case .chargeStreak: return "Charge streak"
        case .greenDays: return "Green days"
        case .sevenHourNights: return "7 h nights"
        case .hardDays: return "Hard days"
        case .activities: return "Activities"
        }
    }

    var definition: String {
        switch self {
        case .chargeStreak: return "Days in a row with a WHOOP Charge. The award counts your longest run."
        case .greenDays: return "A green day: WHOOP Charge 67 or higher."
        case .sevenHourNights: return "A night with 7 h or more of WHOOP sleep."
        case .hardDays: return "A hard day: WHOOP strain 14.7 or more on the 0 to 21 scale."
        case .activities: return "Every activity on your Workouts list, from all sources, with duplicates removed."
        }
    }

    /// "25 green days", "7 day Charge streak".
    func phrase(_ count: Int) -> String {
        let one = count == 1
        switch self {
        case .chargeStreak: return "\(count) day Charge streak"
        case .greenDays: return "\(count) green day\(one ? "" : "s")"
        case .sevenHourNights: return "\(count) night\(one ? "" : "s") of 7 h"
        case .hardDays: return "\(count) hard day\(one ? "" : "s")"
        case .activities: return "\(count) activit\(one ? "y" : "ies")"
        }
    }

    var isWhoopOnly: Bool { self != .activities }

    /// What a challenge can be about.
    static let challengeKinds: [AwardKind] = [.greenDays, .sevenHourNights, .activities]
}

/// One WHOOP strap day. `strain21` is the day's strain on the 0 to 21 scale.
struct AwardDay: Equatable {
    var day: String
    var charge: Double?
    var asleepMin: Double?
    var strain21: Double?

    /// Banded on the rounded score, like the Charge ring.
    var isGreen: Bool { charge.map { $0.rounded() >= 67 } ?? false }
    var isSevenHourNight: Bool { asleepMin.map { $0 >= 420 } ?? false }
    /// On the one decimal the app prints, so a day shown as 14.7 counts.
    var isHard: Bool { strain21.map { ($0 * 10).rounded() >= 147 } ?? false }
}

struct AwardCounts: Equatable {
    /// What each award counts. An award that cannot be counted is absent: no strap days, or an activity list that cannot be read.
    var totals: [AwardKind: Int]
    /// The Charge streak alive today (today not yet scored does not end it); nil with no strap days.
    var currentStreak: Int?
}

struct AwardCelebration: Codable, Equatable, Identifiable {
    var kind: AwardKind
    var step: Int
    var id: String { "\(kind.rawValue)-\(step)" }
}

enum Awards {
    static func level(_ count: Int, _ kind: AwardKind) -> Int? { kind.steps.last { $0 <= count } }

    static func next(_ count: Int, _ kind: AwardKind) -> Int? { kind.steps.first { $0 > count } }

    /// The level on show: the highest step the count reaches, never below the highest one already saved.
    static func shownLevel(count: Int?, _ kind: AwardKind, highest: Int?) -> Int? {
        let shown = max(count.flatMap { level($0, kind) } ?? 0, highest ?? 0)
        return shown > 0 ? shown : nil
    }

    /// The first step above both the count and the highest step saved.
    static func nextStep(count: Int?, _ kind: AwardKind, highest: Int?) -> Int? {
        next(max(count ?? 0, highest ?? 0), kind)
    }

    /// `activities` is nil when the activity list could not be read.
    static func counts(days: [AwardDay], activities: Int?, today: String) -> AwardCounts {
        var totals: [AwardKind: Int] = [:]
        if let activities { totals[.activities] = activities }
        guard !days.isEmpty else { return AwardCounts(totals: totals, currentStreak: nil) }
        let streak = StreakCalculator.streaks(dayKeys: days.map(\.day), qualified: days.map { $0.charge != nil }, today: today)
        totals[.chargeStreak] = streak.longest
        totals[.greenDays] = days.filter(\.isGreen).count
        totals[.sevenHourNights] = days.filter(\.isSevenHourNight).count
        totals[.hardDays] = days.filter(\.isHard).count
        return AwardCounts(totals: totals, currentStreak: streak.current)
    }
}

// MARK: - What is kept between launches

struct AwardLedger: Codable, Equatable {
    /// The day the awards first ran. A step that the days before it already reach is never celebrated, however late they
    /// arrive or are scored again.
    var installDay: String
    /// The award ids that have been counted at least once. An award's first count is silent.
    var counted: Set<String> = []
    /// The highest step reached per award id. It never goes down, so a step is dealt with once.
    var highest: [String: Int] = [:]
    /// Celebrations earned and not yet closed, oldest first.
    var pending: [AwardCelebration] = []

    /// Takes in one reading of the whole history and returns its counts. The first count of each award only saves the step it
    /// reaches. After that, every newly reached step above the saved highest AND above what the days before the install day
    /// reach on their own is queued, lowest first. The install day itself can earn one. An award that cannot be counted is left alone.
    mutating func record(days: [AwardDay], activityDays: [String]?, today: String) -> AwardCounts {
        let counts = Awards.counts(days: days, activities: activityDays?.count, today: today)
        let installed = installDay
        let earlier = Awards.counts(days: days.filter { $0.day < installed },
                                    activities: activityDays?.filter { $0 < installed }.count, today: installed)
        for kind in AwardKind.allCases {
            guard let count = counts.totals[kind] else { continue }
            let isFirstCount = self.counted.insert(kind.rawValue).inserted
            let savedHighest = highest[kind.rawValue] ?? 0
            let earlierLevel = earlier.totals[kind] ?? 0
            if let newHighest = Awards.level(count, kind), newHighest > savedHighest {
                highest[kind.rawValue] = newHighest
                if !isFirstCount {
                    for step in kind.steps where step > savedHighest && step > earlierLevel && step <= newHighest {
                        pending.append(AwardCelebration(kind: kind, step: step))
                    }
                }
            }
        }
        return counts
    }

    /// The celebration on screen was closed.
    mutating func closeFirst() {
        if !pending.isEmpty { pending.removeFirst() }
    }
}

// MARK: - Challenges

/// A challenge the user set: what, how many, and by which day. The app creates none.
struct AwardChallenge: Codable, Equatable, Identifiable {
    var id: String
    var kind: AwardKind
    var target: Int
    var startDay: String
    var endDay: String

    enum State: Equatable { case running, finished, ended }

    /// Counted from the day it was started up to and including the end day. `activityDays` has one entry per activity.
    func progress(days: [AwardDay], activityDays: [String]) -> Int {
        func inside(_ day: String) -> Bool { day >= startDay && day <= endDay }
        switch kind {
        case .greenDays: return days.filter { inside($0.day) && $0.isGreen }.count
        case .sevenHourNights: return days.filter { inside($0.day) && $0.isSevenHourNight }.count
        case .activities: return activityDays.filter(inside).count
        case .chargeStreak, .hardDays: return 0
        }
    }

    /// nil when what it counts cannot be read and its end day has passed: whether it was reached is not known.
    func state(progress: Int?, today: String) -> State? {
        guard let progress else { return today > endDay ? nil : .running }
        if progress >= target { return .finished }
        return today > endDay ? .ended : .running
    }
}
