import Foundation

// The daily timing plan's arithmetic. Pure: times are minutes after midnight and days are "yyyy-MM-dd"; nothing here reads a
// clock or a store. Also compiled into the UI test bundle, so DailyTimingLogicTests can call it.

enum DailyTiming {
    /// A night under this much WHOOP time asleep (6 h 30) brings the nap advice.
    static let shortNightMin = 390.0
    static let hardTrainingLeadMin = 4 * 60
    static let dimLightsLeadMin = 3 * 60
    /// An early start moves the wake time this much a day; the last step is the remainder.
    static let wakeStepMin = 60
    static let napStartMin = 13 * 60
    static let napEndMin = 16 * 60
    /// The sleep planner's own floor for a main sleep: anything shorter is a nap.
    static let mainSleepFloorSec = 3 * 3_600
    static let patternNights = 14

    static func wrap(_ minutes: Int) -> Int { ((minutes % 1440) + 1440) % 1440 }

    static func clock(_ minutes: Int) -> String {
        let m = wrap(minutes)
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    /// "5 h 41", "45 min", "8 h".
    static func duration(_ minutes: Int) -> String {
        let m = abs(minutes)
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60)"
    }

    /// Minutes from a time of day to tonight's bedtime, on the day that runs from the wake to the bedtime; negative for a start after
    /// bedtime. In the night between bed and wake, a start before the midpoint is after bed and one from the midpoint on is this
    /// morning, whichever side of midnight bedtime falls.
    static func minutesBeforeBed(_ minutes: Int, bed: Int, wake: Int) -> Int {
        let afterBedSpan = max(1, (wrap(wake - bed) + 1) / 2)
        return wrap(bed - minutes + afterBedSpan - 1) - (afterBedSpan - 1)
    }

    static func needsNap(asleepMin: Double?) -> Bool {
        guard let asleepMin else { return false }
        return asleepMin < shortNightMin
    }

    // MARK: - Cues

    enum Kind: String, CaseIterable {
        case daylight, nap, coffee, session, hardTraining, dimLights, bed
    }

    struct Cue: Equatable, Identifiable {
        var id: String
        var kind: Kind
        /// nil for a cue with no clock time (daylight).
        var minutes: Int?
        /// The session this cue belongs to, if kind == .session.
        var sessionId: String?

        /// Named by session and position, not by time: a changed time keeps its row, and two equal slots stay two rows.
        static func session(_ sessionId: String, index: Int, minutes: Int) -> Cue {
            Cue(id: "session-\(sessionId)-\(index)", kind: .session, minutes: minutes, sessionId: sessionId)
        }

        static func other(_ kind: Kind, minutes: Int?) -> Cue {
            Cue(id: "other-\(kind.rawValue)", kind: kind, minutes: minutes, sessionId: nil)
        }
    }

    /// The day's cues: daylight first (no time), then the timed ones in the order they come from the wake to bed, and anything that
    /// starts after bedtime behind the bed line.
    static func cues(bed: Int, wake: Int, coffeeCutoff: Int, asleepMin: Double?, sessionStarts: [(String, Int)]) -> [Cue] {
        var timed = [
            Cue.other(.coffee, minutes: wrap(coffeeCutoff)),
            Cue.other(.hardTraining, minutes: wrap(bed - hardTrainingLeadMin)),
            Cue.other(.dimLights, minutes: wrap(bed - dimLightsLeadMin)),
        ]
        if needsNap(asleepMin: asleepMin) { timed.append(Cue.other(.nap, minutes: napStartMin)) }
        var positions: [String: Int] = [:]
        for (sessionId, start) in sessionStarts {
            let index = positions[sessionId, default: 0]
            positions[sessionId] = index + 1
            timed.append(Cue.session(sessionId, index: index, minutes: wrap(start)))
        }
        func before(_ cue: Cue) -> Int { minutesBeforeBed(cue.minutes ?? bed, bed: bed, wake: wake) }
        timed.sort { before($0) > before($1) }
        return [Cue.other(.daylight, minutes: nil)] + timed.filter { before($0) >= 0 }
            + [Cue.other(.bed, minutes: wrap(bed))] + timed.filter { before($0) < 0 }
    }

    /// The first timed cue still ahead of `now`, bed left out (the Today card states bedtime on its own line).
    static func nextCue(_ cues: [Cue], bed: Int, wake: Int, bedDate: Date, now: Date) -> Cue? {
        cues.first { cue in
            guard cue.kind != .bed, let minutes = cue.minutes else { return false }
            return bedDate.addingTimeInterval(-Double(minutesBeforeBed(minutes, bed: bed, wake: wake)) * 60) > now
        }
    }

    /// Tonight's bedtime moment. Up before the planner's wake time, the planner still counts to this morning, and tonight's bedtime
    /// is the one after this morning's wake. The wake is placed on `wakeDay`, the day last night belongs to, not on the clock's
    /// date: before 04:00 that day is still yesterday. `calendar` must be Gregorian, like the day keys.
    static func bedDate(planned: Date, wakeDay: String, wakeMinutes: Int, calendar: Calendar) -> Date {
        let parts = wakeDay.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let woke = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2],
                                                            hour: wakeMinutes / 60, minute: wakeMinutes % 60)),
              planned < woke else { return planned }
        return calendar.date(byAdding: .day, value: 1, to: planned) ?? planned
    }

    /// Minutes from the end of a session to bedtime; negative when it ends after bedtime.
    static func gapToBed(start: Int, durationMin: Int, bed: Int, wake: Int) -> Int {
        minutesBeforeBed(start, bed: bed, wake: wake) - durationMin
    }

    /// A session that starts before bed and ends less than 4 h before it, or after it. One that starts after bedtime is not
    /// "before bed" at all.
    static func endsInsideHardWindow(start: Int, durationMin: Int, bed: Int, wake: Int) -> Bool {
        minutesBeforeBed(start, bed: bed, wake: wake) >= 0
            && gapToBed(start: start, durationMin: durationMin, bed: bed, wake: wake) < hardTrainingLeadMin
    }

    // MARK: - Class slots

    /// The nth class gets the nth usual slot; a class with no slot left gets none, and spare slots are ignored. The one
    /// exception: a single class and several slots gets them all, because which one it is cannot be known.
    static func matchClassSlots<Slot>(_ classIds: [String], _ slots: [Slot]) -> [String: [Slot]] {
        if classIds.count == 1, slots.count >= 2 { return [classIds[0]: slots] }
        return Dictionary(zip(classIds, slots).map { ($0, [$1]) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - Days

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    static func date(_ day: String) -> Date? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    static func day(_ date: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func addDays(_ iso: String, _ count: Int) -> String {
        guard let start = date(iso), let moved = utc.date(byAdding: .day, value: count, to: start) else { return iso }
        return day(moved)
    }

    /// 1 = Sunday ... 7 = Saturday.
    static func weekday(_ iso: String) -> Int? { date(iso).map { utc.component(.weekday, from: $0) } }

    static func isWeekend(_ iso: String) -> Bool {
        let day = weekday(iso)
        return day == 1 || day == 7
    }

    // MARK: - Weekend pattern

    /// One sleep block as local wake day, wake minutes and length in seconds.
    struct Block: Equatable {
        var wakeDay: String
        var wakeMinutes: Int
        var lengthSec: Int
    }

    /// The main sleep of each wake day: its longest block, naps left out.
    static func mainNights(_ blocks: [Block]) -> [String: Block] {
        var out: [String: Block] = [:]
        for block in blocks where block.lengthSec >= mainSleepFloorSec {
            if let kept = out[block.wakeDay], kept.lengthSec >= block.lengthSec { continue }
            out[block.wakeDay] = block
        }
        return out
    }

    struct Pattern: Equatable {
        var weekdayWake: Int?
        var weekendWake: Int?
        var weekdayNights: Int
        var weekendNights: Int
    }

    /// Median wake time on weekdays and on weekend days over the 14 wake days ending today. A weekend night is one that ends on a
    /// Saturday or a Sunday.
    static func pattern(_ nights: [String: Block], today: String) -> Pattern {
        let first = addDays(today, -(patternNights - 1))
        let recent = nights.values.filter { $0.wakeDay >= first && $0.wakeDay <= today }
        let weekend = recent.filter { isWeekend($0.wakeDay) }.map(\.wakeMinutes)
        let weekdays = recent.filter { !isWeekend($0.wakeDay) }.map(\.wakeMinutes)
        return Pattern(weekdayWake: median(weekdays), weekendWake: median(weekend),
                       weekdayNights: weekdays.count, weekendNights: weekend.count)
    }

    static func median(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[mid] : Int((Double(sorted[mid - 1] + sorted[mid]) / 2).rounded())
    }

    // MARK: - Early start

    /// How far the wake time has to move earlier; nil when the new time is not earlier (up to half a day round the clock).
    static func earlierBy(current: Int, target: Int) -> Int? {
        let shift = wrap(current - target)
        return shift == 0 || shift > 720 ? nil : shift
    }

    /// The total shift reached on each shifting day: 60, 120, ... and the remainder last.
    static func cumulativeShifts(total: Int) -> [Int] {
        guard total > 0 else { return [] }
        return stride(from: wakeStepMin, to: total, by: wakeStepMin).map { $0 } + [total]
    }

    struct ShiftDay: Equatable {
        var day: String
        var wake: Int
        var bed: Int
    }

    struct EarlyPlan: Equatable {
        var days: [ShiftDay]
        /// False when the shifting days run past the day itself.
        var reachesTargetInTime: Bool
    }

    /// Bedtime moves with the wake time, so the time in bed stays the planner's.
    static func earlyPlan(currentWake: Int, bed: Int, targetWake: Int, startDay: String, eventDay: String) -> EarlyPlan? {
        guard let total = earlierBy(current: currentWake, target: targetWake) else { return nil }
        let all = cumulativeShifts(total: total).enumerated().map { index, shift in
            ShiftDay(day: addDays(startDay, index), wake: wrap(currentWake - shift), bed: wrap(bed - shift))
        }
        let inTime = all.filter { $0.day <= eventDay }
        return EarlyPlan(days: inTime, reachesTargetInTime: inTime.count == all.count)
    }
}
