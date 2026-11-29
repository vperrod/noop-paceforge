import Foundation
import StrandAnalytics
import WhoopStore

// What the daily timing screens show: the sleep planner's bedtime (with PaceForge's need when it has it), last night from the
// WHOOP strap only, the planned sessions and the usual class slot from the PaceForge settings. A missing value stays missing.

struct TimingSession: Equatable, Identifiable {
    var id: String
    var name: String
    var durationMin: Int?
    /// A booked class: the only kind the usual class slot speaks for.
    var isClass: Bool
    /// Whether the session is marked optional by the plan.
    var isOptional: Bool = false

    var label: String { isOptional ? "\(name), optional" : name }

    /// The server's own definition of a booked class (season_doc `_classes`).
    static let classKinds: Set<String> = ["class_session", "hyrox_mixed"]
}

struct TimingJournalLine: Equatable {
    var day: String
    var yes: Bool
}

struct DailyTimingData {
    var today: String
    /// Tonight's bedtime in minutes after midnight, and the moment it falls on.
    var bed: Int
    var bedDate: Date
    var bedSource: String
    /// The planner's wake time the bedtime counts back from.
    var plannerWake: Int
    /// This morning's wake and time asleep, from the WHOOP strap.
    var wokeAt: Int?
    var asleepMin: Double?
    var pattern: DailyTiming.Pattern
    /// All answers to "Did you eat close to bedtime?" from the last 14 days (today-13 to today), newest first.
    var ateClose: [TimingJournalLine] = []
    var todaySessions: [TimingSession] = []
    var tomorrowSessions: [TimingSession] = []
    /// The usual class slots of each weekday ("mon" ... "sun") from the PaceForge settings.
    var classSlots: [String: [PFClassSlot]] = [:]
    var race: PFNextRace?

    /// The bed line when PaceForge's need sets it. No-break spaces keep the duration on one line.
    static func paceForgeBedSource(need: String) -> String {
        "PaceForge: you need about \(need.replacingOccurrences(of: " ", with: "\u{00A0}"))"
    }

    var hasLastNight: Bool { asleepMin != nil }
    /// Where today starts: this morning's wake, or the planner's wake until last night is in.
    var dayWake: Int { wokeAt ?? plannerWake }
    var tomorrow: String { DailyTiming.addDays(today, 1) }
    var isShortNight: Bool { DailyTiming.needsNap(asleepMin: asleepMin) }

    static func weekdayKey(_ day: String) -> String? {
        DailyTiming.weekday(day).map { ["sun", "mon", "tue", "wed", "thu", "fri", "sat"][$0 - 1] }
    }

    /// Maps class sessions to the day's usual slots.
    /// - Only sessions with `isClass`, in the given order.
    /// - The nth class session gets the nth slot of that weekday.
    /// - A class session with no slot left gets no entry.
    /// - With two or more class sessions, unused slots are ignored.
    /// - EXCEPTION: exactly one class session and two or more slots -> that session gets ALL the slots.
    func usualSlots(for sessions: [TimingSession], on day: String) -> [String: [PFClassSlot]] {
        let key = Self.weekdayKey(day)
        guard let key, let daySlots = classSlots[key], !daySlots.isEmpty else { return [:] }
        let classSessions = sessions.filter(\.isClass)
        var result: [String: [PFClassSlot]] = [:]
        if classSessions.count == 1, daySlots.count >= 2, let session = classSessions.first {
            result[session.id] = daySlots
        } else {
            for (idx, session) in classSessions.enumerated() {
                guard idx < daySlots.count else { break }
                result[session.id] = [daySlots[idx]]
            }
        }
        return result
    }

    /// Returns the (sessionId, startMinutes) pairs for class sessions in today's plan order,
    /// then by slot order. Override replaces all usual times; no override -> all usual times for that session.
    func classCueStarts(overrides: [String: Int]) -> [(String, Int)] {
        let usual = usualSlots(for: todaySessions, on: today)
        var result: [(String, Int)] = []
        for session in todaySessions.filter(\.isClass) {
            if let override = overrides[session.id] {
                result.append((session.id, override))
            } else if let slots = usual[session.id] {
                for slot in slots {
                    result.append((session.id, slot.startMinutes))
                }
            }
        }
        return result
    }

    func cues(sessionStarts: [(String, Int)]) -> [DailyTiming.Cue] {
        DailyTiming.cues(bed: bed, wake: dayWake, coffeeCutoff: CaffeineDecay.cutoffMinutesSinceMidnight(bedtimeMinutes: bed),
                         asleepMin: asleepMin, sessionStarts: sessionStarts)
    }
}

/// The class time changed on the session page, kept for that day only.
enum TimingClassTimeStore {
    static func key(_ day: String, _ sessionId: String) -> String { "noop.timing.classStart.\(day).\(sessionId)" }

    static func minutes(_ day: String, _ sessionId: String) -> Int? { UserDefaults.standard.object(forKey: key(day, sessionId)) as? Int }

    static func set(_ minutes: Int?, day: String, sessionId: String) {
        if let minutes { UserDefaults.standard.set(minutes, forKey: key(day, sessionId)) }
        else { UserDefaults.standard.removeObject(forKey: key(day, sessionId)) }
    }

    static func allOverrides(_ day: String) -> [String: Int] {
        let prefix = "noop.timing.classStart.\(day)."
        return UserDefaults.standard.dictionaryRepresentation()
            .compactMap { key, value in
                guard key.hasPrefix(prefix), let minutes = value as? Int else { return nil }
                let sessionId = String(key.dropFirst(prefix.count))
                return (sessionId, minutes)
            }
            .reduce(into: [String: Int]()) { $0[$1.0] = $1.1 }
    }
}

@MainActor
enum DailyTimingLoader {
    static let mealQuestion = "Did you eat close to bedtime?"

    /// The stored settings the plan is made from. A change to any of them reloads the screens.
    static var settingsSignature: String {
        "\(SleepPlannerStore.preset.rawValue)|\(SleepPlannerStore.wakeMinutes ?? -1)|\(WindDownNudge.isEnabled)|"
            + "\(WindDownNudge.wakeMinutes)|\(WindDownNudge.perDayWakeOverrides.sorted { $0.key < $1.key })"
    }

    static func load(repo: Repository, alarmMinutes: Int?, now: Date = Date()) async -> DailyTimingData {
        #if DEBUG
        if let fixture = DailyTimingFixture.data { return fixture }
        #endif
        let calendar = Calendar.current
        func minutes(_ date: Date) -> Int {
            let c = calendar.dateComponents([.hour, .minute], from: date)
            return (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }

        // The same bedtime the sleep planner draws, PaceForge's need and bedtime included when it has them. Nothing here waits for
        // the network: the screen draws from what the phone holds and reloads when a refresh changes it.
        var planner = await SleepPlannerLoader.load(repo: repo, alarmMinutes: alarmMinutes, now: now)
        let preset = SleepPlannerStore.preset
        if let need = PFDailyIntelStore.shared.current?.sleepNeed {
            planner = planner.applying(need, preset: preset, userWake: SleepPlannerStore.wakeMinutes, now: now)
        }
        let plan = planner.plan(for: preset)
        let wake = minutes(plan.wake)
        let source: String
        if let need = planner.intelNeed {
            source = DailyTimingData.paceForgeBedSource(need: need.needText ?? DailyTiming.duration(need.needMin))
        } else {
            source = "Sleep planner: \(preset.title) goal, wake \(DailyTiming.clock(wake))"
        }

        // Last night and the 14-night pattern: the WHOOP strap only.
        let strapRow = Repository.resolveToday(days: repo.strapDays, logicalKey: Repository.logicalDayKey(now),
                                               localKey: Repository.localDayKey(now))
        let today = strapRow?.day ?? Repository.logicalDayKey(now)
        let blocks = await repo.allSleepSessions(days: DailyTiming.patternNights + 2).map { session -> DailyTiming.Block in
            let end = Date(timeIntervalSince1970: TimeInterval(session.endTs))
            return DailyTiming.Block(wakeDay: Repository.localDayKey(end), wakeMinutes: minutes(end),
                                     lengthSec: session.endTs - session.effectiveStartTs)
        }
        let nights = DailyTiming.mainNights(blocks)
        let asleep = strapRow.flatMap(\.totalSleepMin).flatMap { $0 > 0 ? $0 : nil }

        let meals = await repo.journalEntries(days: DailyTiming.patternNights)
            .filter { $0.question == mealQuestion }
            .filter { $0.day >= DailyTiming.addDays(today, -13) && $0.day <= today }
            .sorted { $0.day > $1.day }
            .map { TimingJournalLine(day: $0.day, yes: $0.answeredYes) }

        let snapshot = PFUnified.model.snapshot
        func sessions(_ day: String) -> [TimingSession] {
            (snapshot?.sessions ?? []).filter { $0.date == day }.map {
                TimingSession(id: $0.id, name: $0.name ?? "Session", durationMin: $0.durationMin.map { Int($0) },
                              isClass: TimingSession.classKinds.contains($0.kind ?? ""),
                              isOptional: ($0.status ?? "") == "optional")
            }
        }

        let wokeAt = asleep == nil ? nil : nights[today]?.wakeMinutes
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let bedDate = wokeAt.map {
            DailyTiming.bedDate(planned: plan.bedtime, wakeDay: today, wakeMinutes: $0, calendar: gregorian)
        } ?? plan.bedtime

        return DailyTimingData(
            today: today, bed: minutes(plan.bedtime), bedDate: bedDate, bedSource: source, plannerWake: wake,
            wokeAt: wokeAt, asleepMin: asleep,
            pattern: DailyTiming.pattern(nights, today: today), ateClose: Array(meals),
            todaySessions: sessions(today), tomorrowSessions: sessions(DailyTiming.addDays(today, 1)),
            classSlots: snapshot?.classSlots ?? [:],
            race: snapshot?.races.filter { $0.date >= today }.min { $0.date < $1.date })
    }
}

#if DEBUG
/// Made-up readings for simulator screenshots and UI tests: `-DailyTimingFixture normal | short | evening | weekend | nodata | early`.
/// 2030-03-13 is a Wednesday; nothing here is real data.
enum DailyTimingFixture {
    private static var variant: String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "-DailyTimingFixture"), args.index(after: i) < args.endIndex else { return nil }
        return args[args.index(after: i)]
    }

    static var earlyInputs: EarlyStartInputs {
        variant == "early" ? EarlyStartInputs(eventDay: "2030-04-02", wake: 4 * 60, startDay: "2030-03-30") : EarlyStartInputs()
    }

    static var data: DailyTimingData? {
        guard let variant else { return nil }
        let weekend = variant == "weekend"
        let today = weekend ? "2030-03-15" : "2030-03-13"
        let bed = 21 * 60 + 50
        // Bedtime is 13 h 50 from this moment, so the moment reads as 08:00.
        let bedDate = Date().addingTimeInterval(Double(bed - 8 * 60) * 60)
        let strength = TimingSession(id: "s1", name: "Synthetic strength", durationMin: 35, isClass: false)
        let hyrox = TimingSession(id: "s2", name: "Synthetic HYROX class", durationMin: 40, isClass: true)
        let saturday = TimingSession(id: "s3", name: "Synthetic Saturday class", durationMin: 55, isClass: true)
        var data = DailyTimingData(
            today: today, bed: bed, bedDate: bedDate, bedSource: DailyTimingData.paceForgeBedSource(need: "7 h 50"),
            plannerWake: 6 * 60 + 30, wokeAt: 5 * 60 + 20, asleepMin: variant == "short" ? 351 : 447,
            pattern: DailyTiming.Pattern(weekdayWake: 6 * 60 + 40, weekendWake: 8 * 60 + 25, weekdayNights: 9, weekendNights: 3),
            ateClose: [TimingJournalLine(day: "2030-03-12", yes: true), TimingJournalLine(day: "2030-03-11", yes: false)],
            todaySessions: [variant == "evening" ? hyrox : strength],
            tomorrowSessions: weekend ? [saturday] : [],
            classSlots: ["wed": [PFClassSlot(startMinutes: 18 * 60 + 20, minutes: 50)],
                         "sat": [PFClassSlot(startMinutes: 8 * 60 + 30, minutes: 50)]],
            race: PFNextRace(name: "Synthetic HYROX race", date: "2030-04-02", daysOut: 20, goalTime: nil))
        if variant == "nodata" {
            data.wokeAt = nil
            data.asleepMin = nil
            data.todaySessions = []
        }
        return data
    }
}
#endif
