import Foundation

// Weekly goals: a plan for the week made of two or three measurable targets taken from NOOP's own data, with a
// progress figure for each. The week runs Monday to Sunday. Foundation only and pure (no store, no clock), so
// the counting rules below are unit-tested; the loader that gathers a week's figures and the card that shows
// them are in WeeklyGoalsCard.swift. Everything is kept on this device.

// MARK: - Metrics

/// What a weekly target counts. Each is a number of nights, days or minutes in the Monday-to-Sunday week.
enum WeeklyGoalMetric: String, CaseIterable, Codable, Identifiable {
    /// Nights with at least `sleepHoursMinutes` of sleep.
    case sleepHours
    /// Nights whose bedtime is within `consistencyWindowMinutes` of your usual bedtime.
    case sleepConsistency
    /// Minutes in heart-rate zones 4 and 5, over the week.
    case zone45Minutes
    /// Days with a workout of at least `activeDayMinutes` minutes. (The case keeps its old name: saved plans store it.)
    case steps
    /// Nights you were asleep by your planned bedtime (plus `windDownGraceMinutes`).
    case windDown

    var id: String { rawValue }

    static let sleepHoursMinutes = 7 * 60
    static let consistencyWindowMinutes = 45
    static let activeDayMinutes = 20
    static let windDownGraceMinutes = 30

    var title: String {
        switch self {
        case .sleepHours: return "Sleep \(Self.sleepHoursMinutes / 60) hours or more"
        case .sleepConsistency: return "Regular bedtime"
        case .zone45Minutes: return "Hard effort"
        case .steps: return "Active days"
        case .windDown: return "Wind down on time"
        }
    }

    /// Whose figures the target counts: sleep is the WHOOP strap's, workouts come from every source.
    var sourceLabel: String {
        switch self {
        case .sleepHours, .sleepConsistency, .windDown: return "WHOOP"
        case .zone45Minutes, .steps: return "All sources"
        }
    }

    /// One line on what is counted.
    var detail: String {
        switch self {
        case .sleepHours:
            return "Nights with at least \(Self.sleepHoursMinutes / 60) hours of sleep."
        case .sleepConsistency:
            return "Nights you went to bed within \(Self.consistencyWindowMinutes) minutes of your usual bedtime."
        case .zone45Minutes:
            return "Minutes this week with your heart rate in zones 4 and 5."
        case .steps:
            return "Days with a workout of at least \(Self.activeDayMinutes) minutes."
        case .windDown:
            return "Nights you were asleep by your planned bedtime. Needs the wind-down reminder to be on."
        }
    }

    /// The word after the number: "4 of 5 nights".
    var unit: String {
        switch self {
        case .sleepHours, .sleepConsistency, .windDown: return "nights"
        case .zone45Minutes: return "min"
        case .steps: return "days"
        }
    }

    var defaultTarget: Int {
        switch self {
        case .sleepHours: return 5
        case .sleepConsistency: return 5
        case .zone45Minutes: return 60
        case .steps: return 5
        case .windDown: return 4
        }
    }

    var targetRange: ClosedRange<Int> {
        switch self {
        case .sleepHours, .sleepConsistency, .windDown, .steps: return 1...7
        case .zone45Minutes: return 10...300
        }
    }

    var targetStep: Int { self == .zone45Minutes ? 10 : 1 }

    func clamped(_ target: Int) -> Int { min(max(target, targetRange.lowerBound), targetRange.upperBound) }
}

// MARK: - Plans

struct WeeklyGoalTarget: Codable, Equatable, Identifiable {
    var metric: WeeklyGoalMetric
    var target: Int
    var id: String { metric.rawValue }
}

/// The three presets, and a custom plan the person puts together.
enum WeeklyGoalPreset: String, CaseIterable, Codable, Identifiable {
    case sleepDeeper
    case boostFitness
    case feelBetter
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sleepDeeper: return "Sleep deeper"
        case .boostFitness: return "Boost fitness"
        case .feelBetter: return "Feel better"
        case .custom: return "Custom"
        }
    }

    var summary: String {
        switch self {
        case .sleepDeeper: return "Enough sleep, at a steady time, with a wind-down."
        case .boostFitness: return "Hard minutes, active days and enough sleep to absorb them."
        case .feelBetter: return "Move most days, sleep enough, keep a steady bedtime."
        case .custom: return "Pick two or three targets and set your own numbers."
        }
    }

    /// The preset's targets. Custom has none until the person sets them.
    var targets: [WeeklyGoalTarget] {
        switch self {
        case .sleepDeeper:
            return [WeeklyGoalTarget(metric: .sleepHours, target: 5),
                    WeeklyGoalTarget(metric: .sleepConsistency, target: 5),
                    WeeklyGoalTarget(metric: .windDown, target: 4)]
        case .boostFitness:
            return [WeeklyGoalTarget(metric: .zone45Minutes, target: 60),
                    WeeklyGoalTarget(metric: .steps, target: 5),
                    WeeklyGoalTarget(metric: .sleepHours, target: 5)]
        case .feelBetter:
            return [WeeklyGoalTarget(metric: .steps, target: 5),
                    WeeklyGoalTarget(metric: .sleepHours, target: 5),
                    WeeklyGoalTarget(metric: .sleepConsistency, target: 4)]
        case .custom:
            return []
        }
    }
}

/// A target made from one journal question: do it on at least `days` days of the week, or avoid it (at most `days`).
struct WeeklyGoalHabit: Codable, Hashable, Identifiable {
    enum Mode: String, Codable, CaseIterable { case doIt, avoid }

    /// The journal's own key: the question exactly as the journal stores it.
    var question: String
    /// The short name on screen ("Screen in bed").
    var name: String
    var mode: Mode
    var days: Int

    var id: String { "habit-" + JournalCatalogStore.norm(question) }

    static func range(_ mode: Mode) -> ClosedRange<Int> { mode == .avoid ? 0...7 : 1...7 }

    static func clamped(_ days: Int, _ mode: Mode) -> Int { min(max(days, range(mode).lowerBound), range(mode).upperBound) }

    /// "Avoid: screen in bed", "Do: read before bed".
    var title: String { "\(mode == .avoid ? "Avoid" : "Do"): \(Self.lowercasedStart(name))" }

    /// The short name: the journal document's own label, else the name the person gave the question, else the question
    /// without "Did you" and the question mark.
    static func name(question: String, label: String?, rename: String?) -> String {
        for text in [label, rename] {
            if let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { return text }
        }
        var text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("did you ") { text = String(text.dropFirst("did you ".count)) }
        if text.hasSuffix("?") { text = String(text.dropLast()) }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// "Screen in bed" gives "screen in bed"; a word in capitals ("HRV") is left alone.
    static func lowercasedStart(_ text: String) -> String {
        if let second = text.dropFirst().first, second.isUppercase { return text }
        return text.prefix(1).lowercased() + text.dropFirst()
    }
}

struct WeeklyGoalPlan: Codable, Equatable {
    var preset: WeeklyGoalPreset
    var targets: [WeeklyGoalTarget]
    /// Journal habits. Optional so a plan saved by an earlier build still loads.
    var habits: [WeeklyGoalHabit]? = nil
    /// The sleep goal the person picked for this plan (`SleepPlanner.Preset`'s raw value); nil is not set.
    var sleepGoal: String? = nil

    /// The most targets a custom plan holds; a habit counts as one.
    static let maxCustomTargets = 3
    static let minCustomTargets = 2

    var habitList: [WeeklyGoalHabit] { habits ?? [] }

    static func preset(_ preset: WeeklyGoalPreset) -> WeeklyGoalPlan {
        WeeklyGoalPlan(preset: preset, targets: preset.targets)
    }

    /// A custom plan from the person's picks: at most three targets (habits included), each clamped to its range, one per
    /// metric and one per journal question.
    static func custom(_ picks: [WeeklyGoalTarget], habits: [WeeklyGoalHabit] = []) -> WeeklyGoalPlan {
        var seen = Set<WeeklyGoalMetric>()
        let kept = picks.filter { seen.insert($0.metric).inserted }.prefix(maxCustomTargets)
            .map { WeeklyGoalTarget(metric: $0.metric, target: $0.metric.clamped($0.target)) }
        var questions = Set<String>()
        let keptHabits = habits.filter { questions.insert($0.id).inserted }.prefix(maxCustomTargets - kept.count)
            .map { habit -> WeeklyGoalHabit in
                var out = habit
                out.days = WeeklyGoalHabit.clamped(habit.days, habit.mode)
                return out
            }
        return WeeklyGoalPlan(preset: .custom, targets: Array(kept), habits: keptHabits.isEmpty ? nil : Array(keptHabits))
    }

    var needsWindDown: Bool { targets.contains { $0.metric == .windDown } }
}

// MARK: - A week's figures

/// One day of the week, as the loader gathers it. Bedtimes are minutes after midnight on the clock (23:30 is
/// 1410), the bedtime of the night that ended with this day's morning.
struct WeeklyGoalDay: Equatable {
    var day: String
    var sleepMinutes: Double?
    var bedtimeMinute: Int?
    var plannedBedtimeMinute: Int?
    /// The longest workout of the day, in minutes (0 when there was none).
    var activeMinutes: Double?
    var zone45Minutes: Double?
    /// The day's journal answers (normalised question to yes or no). A question not answered has no entry.
    var journal: [String: Bool]

    init(day: String, sleepMinutes: Double? = nil, bedtimeMinute: Int? = nil, plannedBedtimeMinute: Int? = nil,
         activeMinutes: Double? = nil, zone45Minutes: Double? = nil, journal: [String: Bool] = [:]) {
        self.day = day
        self.sleepMinutes = sleepMinutes
        self.bedtimeMinute = bedtimeMinute
        self.plannedBedtimeMinute = plannedBedtimeMinute
        self.activeMinutes = activeMinutes
        self.zone45Minutes = zone45Minutes
        self.journal = journal
    }
}

/// One Monday-to-Sunday week as gathered: its seven days and the usual bedtime regularity is measured against.
struct WeeklyGoalWeek: Equatable {
    var start: String
    var days: [WeeklyGoalDay]
    var usualBedtime: Int?
}

/// One goal of the plan over the last weeks, oldest first; the last point is this week. What the plan page, the habit
/// rings and the end-of-plan summary all read, so they cannot disagree.
struct WeeklyGoalTrend: Equatable, Identifiable {
    struct Point: Equatable, Identifiable {
        var start: String
        /// nil when nothing was recorded that week (for a habit: the question was not answered on any day).
        var value: Int?
        var id: String { start }
    }

    var id: String
    var title: String
    /// The name in the one-line summary of an ended plan.
    var shortName: String
    var source: String
    var target: Int
    var unit: String
    /// True for "avoid": the target is the most days allowed.
    var isLimit: Bool
    var isHabit: Bool
    /// A wind-down goal while the reminder is off counts nothing.
    var needsReminder = false
    var points: [Point]
    /// For a habit, today's answer.
    var todayAnswer: Bool? = nil

    var current: Int? { points.last?.value }

    var isMet: Bool { !isLimit && !needsReminder && target > 0 && (current ?? 0) >= target }
    var isOverLimit: Bool { isLimit && (current ?? 0) > target }

    /// The ring's share: towards the target, or how much of the allowed days are used up.
    var fraction: Double {
        guard let current else { return 0 }
        guard target > 0 else { return current > 0 ? 1 : 0 }
        return min(max(Double(current) / Double(target), 0), 1)
    }

    /// The words after this week's number: "of 5 nights", "of max 2".
    var targetText: String { isLimit ? "of max \(target)" : "of \(target) \(unit)" }

    /// "1 of 5 nights", "2 of max 2", "Not answered".
    var valueText: String {
        if needsReminder { return "Reminder is off" }
        guard let current else { return isHabit ? "Not answered" : "No data" }
        return "\(current) \(targetText)"
    }

    /// Where this week stands, for the goals whose number alone does not say it.
    var statusText: String? {
        if needsReminder { return "The wind-down reminder is off" }
        guard let current else { return isHabit ? "Not answered this week" : nil }
        if isLimit {
            if current > target { return "Over your limit this week" }
            return current == target ? "At your limit this week" : "Under your limit this week"
        }
        return isMet ? "Target reached this week" : nil
    }

    /// "sleep 1 of 5", "screen in bed 2 of max 2".
    var summaryText: String {
        if needsReminder { return "\(shortName) reminder off" }
        guard let current else { return "\(shortName) \(isHabit ? "not answered" : "no data")" }
        let of = isLimit ? "of max \(target)" : "of \(target)" + (unit == "min" ? " min" : "")
        return "\(shortName) \(current) \(of)"
    }
}

/// A plan that was ended: the day and its one-line week summary, shown until a new plan is picked.
struct WeeklyGoalEnded: Codable, Equatable {
    var day: String
    var line: String
}

struct WeeklyGoalProgress: Equatable, Identifiable {
    var metric: WeeklyGoalMetric
    var value: Double
    var target: Int
    /// One line on where the week stands right now ("Last night 6 h 42 m"), so a ring at 0 still says something.
    var soFar: String? = nil
    var id: String { metric.rawValue }

    /// 0...1, capped at 1 once the target is reached.
    var fraction: Double { target > 0 ? min(max(value / Double(target), 0), 1) : 0 }
    var isMet: Bool { target > 0 && value >= Double(target) }

    /// "4 of 5 nights", "35 of 60 min".
    var valueText: String { "\(Int(value.rounded())) of \(target) \(metric.unit)" }

    var accessibilityText: String {
        "\(metric.title): \(valueText)" + (isMet ? ", done" : "") + (soFar.map { ". \($0)" } ?? "")
    }
}

// MARK: - Engine

enum WeeklyGoalEngine {

    // MARK: Week

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private static func date(_ day: String) -> Date? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The Monday (yyyy-MM-dd) of the week holding `day`. A Sunday belongs to the week that began the Monday
    /// before it. An unreadable day is returned unchanged.
    static func weekStart(containing day: String) -> String {
        guard let date = date(day) else { return day }
        let weekday = calendar.component(.weekday, from: date)   // 1 = Sunday
        let back = (weekday + 5) % 7
        return key(calendar.date(byAdding: .day, value: -back, to: date) ?? date)
    }

    /// The seven days (Monday first) of the week that starts on `start`.
    static func weekDays(startingAt start: String) -> [String] {
        guard let first = date(start) else { return [start] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: first).map(key) }
    }

    /// Calendar weekday (1 = Sunday ... 7 = Saturday) of a yyyy-MM-dd day, or nil when unreadable.
    static func weekday(of day: String) -> Int? {
        date(day).map { calendar.component(.weekday, from: $0) }
    }

    // MARK: Clock arithmetic

    /// The shorter way round the 24-hour clock between two minutes-after-midnight, 0...720.
    static func circularDistance(_ a: Int, _ b: Int) -> Int {
        let diff = abs(a - b) % 1_440
        return min(diff, 1_440 - diff)
    }

    /// How far `a` is after `b` on the clock, in minutes, -720...720 (negative = earlier).
    static func signedDifference(_ a: Int, from b: Int) -> Int {
        var diff = (a - b) % 1_440
        if diff > 720 { diff -= 1_440 }
        if diff <= -720 { diff += 1_440 }
        return diff
    }

    /// The usual bedtime: the circular mean of the bedtimes, so 23:30 and 00:30 average to midnight and not
    /// to noon. nil with no bedtimes.
    static func usualBedtime(_ minutes: [Int]) -> Int? {
        guard !minutes.isEmpty else { return nil }
        var x = 0.0, y = 0.0
        for minute in minutes {
            let angle = Double(minute) / 1_440 * 2 * Double.pi
            x += cos(angle)
            y += sin(angle)
        }
        guard abs(x) > 1e-9 || abs(y) > 1e-9 else { return nil }
        var angle = atan2(y, x)
        if angle < 0 { angle += 2 * Double.pi }
        return Int((angle / (2 * Double.pi) * 1_440).rounded()) % 1_440
    }

    // MARK: Weeks

    /// The Mondays of the last `count` weeks ending with the week that holds `today`, oldest first.
    static func weekStarts(count: Int, endingWith today: String) -> [String] {
        guard let thisWeek = date(weekStart(containing: today)) else { return [today] }
        return (0..<max(count, 1)).reversed().compactMap { calendar.date(byAdding: .day, value: -7 * $0, to: thisWeek).map(key) }
    }

    /// "2 Nov".
    static func shortDate(_ day: String) -> String {
        guard let date = date(day) else { return day }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }

    /// How many days of the week have begun, 1...7.
    static func daysIn(weekStarting start: String, today: String) -> Int {
        max(1, min(7, weekDays(startingAt: start).filter { $0 <= today }.count))
    }

    /// How many days of the week the question was answered yes, and how many it was answered at all.
    static func habitCount(_ habit: WeeklyGoalHabit, days: [WeeklyGoalDay]) -> (yes: Int, answered: Int) {
        let question = JournalCatalogStore.norm(habit.question)
        let answers = days.compactMap { $0.journal[question] }
        return (answers.filter { $0 }.count, answers.count)
    }

    /// Whether a past week holds anything a metric can be counted from. A week with nothing is not a week at zero.
    private static func hasReading(_ metric: WeeklyGoalMetric, week: WeeklyGoalWeek) -> Bool {
        switch metric {
        case .sleepHours: return week.days.contains { $0.sleepMinutes != nil }
        case .sleepConsistency: return week.usualBedtime != nil && week.days.contains { $0.bedtimeMinute != nil }
        case .windDown: return week.days.contains { $0.bedtimeMinute != nil && $0.plannedBedtimeMinute != nil }
        case .zone45Minutes, .steps:
            return week.days.contains { $0.sleepMinutes != nil || ($0.activeMinutes ?? 0) > 0 }
        }
    }

    private static func shortName(_ metric: WeeklyGoalMetric) -> String {
        switch metric {
        case .sleepHours: return "sleep"
        case .sleepConsistency: return "regular bedtime"
        case .zone45Minutes: return "hard effort"
        case .steps: return "active days"
        case .windDown: return "wind down"
        }
    }

    /// Every goal of the plan over `weeks` (oldest first, the last being this week). This week always reads the same figure
    /// as the Today rings; an earlier week with nothing recorded has no value.
    static func trends(plan: WeeklyGoalPlan, weeks: [WeeklyGoalWeek], today: String, isWindDownOn: Bool = true) -> [WeeklyGoalTrend] {
        let lastStart = weeks.last?.start
        let metrics = plan.targets.map { target -> WeeklyGoalTrend in
            let metric = target.metric
            let points = weeks.map { week -> WeeklyGoalTrend.Point in
                let isCurrent = week.start == lastStart
                let counted = isCurrent || hasReading(metric, week: week)
                    ? Int(value(for: metric, days: week.days, usualBedtime: week.usualBedtime).rounded()) : nil
                return WeeklyGoalTrend.Point(start: week.start, value: counted)
            }
            return WeeklyGoalTrend(id: metric.rawValue, title: metric.title, shortName: shortName(metric), source: metric.sourceLabel,
                                   target: target.target, unit: metric.unit, isLimit: false, isHabit: false,
                                   needsReminder: metric == .windDown && !isWindDownOn, points: points)
        }
        let habits = plan.habitList.map { habit -> WeeklyGoalTrend in
            let points = weeks.map { week -> WeeklyGoalTrend.Point in
                let count = habitCount(habit, days: week.days)
                return WeeklyGoalTrend.Point(start: week.start, value: count.answered == 0 ? nil : count.yes)
            }
            let todayAnswer = weeks.last?.days.first { $0.day == today }?.journal[JournalCatalogStore.norm(habit.question)]
            return WeeklyGoalTrend(id: habit.id, title: habit.title, shortName: WeeklyGoalHabit.lowercasedStart(habit.name),
                                   source: "Journal", target: habit.days, unit: "days", isLimit: habit.mode == .avoid, isHabit: true,
                                   points: points, todayAnswer: todayAnswer)
        }
        return metrics + habits
    }

    /// "Plan ended 25 Nov: sleep 1 of 5, active days 3 of 5."
    static func endedLine(day: String, trends: [WeeklyGoalTrend]) -> String {
        "Plan ended \(shortDate(day)): \(trends.map(\.summaryText).joined(separator: ", "))."
    }

    // MARK: Counting

    /// The week's value for one metric. `usualBedtime` is what regularity is measured against.
    static func value(for metric: WeeklyGoalMetric, days: [WeeklyGoalDay], usualBedtime: Int?) -> Double {
        switch metric {
        case .sleepHours:
            return Double(days.filter { ($0.sleepMinutes ?? 0) >= Double(WeeklyGoalMetric.sleepHoursMinutes) }.count)
        case .sleepConsistency:
            guard let usualBedtime else { return 0 }
            return Double(days.filter { day in
                guard let bedtime = day.bedtimeMinute else { return false }
                return circularDistance(bedtime, usualBedtime) <= WeeklyGoalMetric.consistencyWindowMinutes
            }.count)
        case .zone45Minutes:
            return days.compactMap(\.zone45Minutes).reduce(0, +)
        case .steps:
            return Double(days.filter { ($0.activeMinutes ?? 0) >= Double(WeeklyGoalMetric.activeDayMinutes) }.count)
        case .windDown:
            return Double(days.filter { day in
                guard let bedtime = day.bedtimeMinute, let planned = day.plannedBedtimeMinute else { return false }
                return signedDifference(bedtime, from: planned) <= WeeklyGoalMetric.windDownGraceMinutes
            }.count)
        }
    }

    static func progress(plan: WeeklyGoalPlan, days: [WeeklyGoalDay], usualBedtime: Int?, today: String? = nil) -> [WeeklyGoalProgress] {
        plan.targets.map { target in
            WeeklyGoalProgress(metric: target.metric,
                               value: value(for: target.metric, days: days, usualBedtime: usualBedtime),
                               target: target.target,
                               soFar: today.flatMap { soFar(for: target.metric, days: days, usualBedtime: usualBedtime, today: $0) })
        }
    }

    // MARK: So far

    /// "6 h 42 m" from minutes.
    static func durationText(minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return total >= 60 ? "\(total / 60) h \(total % 60) m" : "\(total) m"
    }

    /// Where the week stands today for one metric: last night's sleep or bedtime, today's workout, the best day's hard
    /// minutes. nil when there is nothing to say yet. Nights are keyed by the morning they ended, so "last night" is today's row.
    static func soFar(for metric: WeeklyGoalMetric, days: [WeeklyGoalDay], usualBedtime: Int?, today: String) -> String? {
        let day = days.first { $0.day == today }
        switch metric {
        case .sleepHours:
            return day?.sleepMinutes.map { "Last night \(durationText(minutes: $0))" }
        case .steps:
            return day?.activeMinutes.map { $0 >= 1 ? "Today \(Int($0.rounded())) min" : "No workout yet today" }
        case .zone45Minutes:
            let best = days.compactMap(\.zone45Minutes).max() ?? 0
            return best >= 1 ? "Best day \(Int(best.rounded())) min" : nil
        case .sleepConsistency:
            guard let bedtime = day?.bedtimeMinute, let usualBedtime else { return nil }
            return bedtimeText(signedDifference(bedtime, from: usualBedtime))
        case .windDown:
            guard let bedtime = day?.bedtimeMinute, let planned = day?.plannedBedtimeMinute else { return nil }
            return bedtimeText(signedDifference(bedtime, from: planned))
        }
    }

    private static func bedtimeText(_ minutes: Int) -> String {
        minutes == 0 ? "Bed on time" : "Bed \(abs(minutes)) min \(minutes > 0 ? "later" : "earlier")"
    }
}

// MARK: - Storage

enum WeeklyGoalStore {
    static let key = "noop.weeklyGoals.plan"
    static let endedKey = "noop.weeklyGoals.ended"

    static func load(_ defaults: UserDefaults = .standard) -> WeeklyGoalPlan? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WeeklyGoalPlan.self, from: data)
    }

    static func save(_ plan: WeeklyGoalPlan?, to defaults: UserDefaults = .standard) {
        guard let plan, let data = try? JSONEncoder().encode(plan) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
        // A new plan replaces the line about the one that ended.
        defaults.removeObject(forKey: endedKey)
    }

    static func loadEnded(_ defaults: UserDefaults = .standard) -> WeeklyGoalEnded? {
        guard let data = defaults.data(forKey: endedKey) else { return nil }
        return try? JSONDecoder().decode(WeeklyGoalEnded.self, from: data)
    }

    /// Ends the plan: it is removed and its summary is kept until a new plan is saved.
    static func end(_ ended: WeeklyGoalEnded, in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
        if let data = try? JSONEncoder().encode(ended) { defaults.set(data, forKey: endedKey) }
    }
}
