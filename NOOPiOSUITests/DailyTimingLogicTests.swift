import XCTest

/// Unit checks for the daily timing plan's arithmetic (DailyTimingLogic.swift and the app's own caffeine rule, both compiled into
/// this bundle). All times are made up.
final class DailyTimingLogicTests: XCTestCase {
    private func at(_ hour: Int, _ minute: Int = 0) -> Int { hour * 60 + minute }

    private var wake: Int { at(6, 30) }

    private func cues(bed: Int, asleep: Double? = 450, sessionStarts: [(String, Int)] = []) -> [DailyTiming.Cue] {
        DailyTiming.cues(bed: bed, wake: wake, coffeeCutoff: CaffeineDecay.cutoffMinutesSinceMidnight(bedtimeMinutes: bed),
                         asleepMin: asleep, sessionStarts: sessionStarts)
    }

    // MARK: usualSlots

    private func slot(_ h: Int, _ m: Int = 0, _ dur: Int? = nil) -> PFClassSlot {
        PFClassSlot(startMinutes: at(h, m), minutes: dur)
    }

    private func classSession(id: String, name: String = "Class") -> TimingSession {
        TimingSession(id: id, name: name, durationMin: nil, isClass: true)
    }

    private func nonClassSession(id: String, name: String = "Run") -> TimingSession {
        TimingSession(id: id, name: name, durationMin: nil, isClass: false)
    }

    func testUsualSlotsTwoSessionsTwoSlots() {
        let data = DailyTimingData(today: "2030-03-13", bed: at(22), bedDate: Date(), bedSource: "", plannerWake: wake,
                                   wokeAt: wake, asleepMin: 450, pattern: .init(weekdayWake: wake, weekendWake: wake, weekdayNights: 0, weekendNights: 0),
                                   todaySessions: [], tomorrowSessions: [],
                                   classSlots: ["wed": [slot(7), slot(18)]], race: nil)
        let sessions = [classSession(id: "s1"), classSession(id: "s2")]
        let result = data.usualSlots(for: sessions, on: "2030-03-13")
        XCTAssertEqual(result["s1"], [slot(7)])
        XCTAssertEqual(result["s2"], [slot(18)])
    }

    func testUsualSlotsOneSessionTwoSlots() {
        let data = DailyTimingData(today: "2030-03-13", bed: at(22), bedDate: Date(), bedSource: "", plannerWake: wake,
                                   wokeAt: wake, asleepMin: 450, pattern: .init(weekdayWake: wake, weekendWake: wake, weekdayNights: 0, weekendNights: 0),
                                   todaySessions: [], tomorrowSessions: [],
                                   classSlots: ["wed": [slot(7), slot(18)]], race: nil)
        let sessions = [classSession(id: "s1")]
        let result = data.usualSlots(for: sessions, on: "2030-03-13")
        XCTAssertEqual(result["s1"], [slot(7), slot(18)])
    }

    func testUsualSlotsTwoSessionsOneSlot() {
        let data = DailyTimingData(today: "2030-03-13", bed: at(22), bedDate: Date(), bedSource: "", plannerWake: wake,
                                   wokeAt: wake, asleepMin: 450, pattern: .init(weekdayWake: wake, weekendWake: wake, weekdayNights: 0, weekendNights: 0),
                                   todaySessions: [], tomorrowSessions: [],
                                   classSlots: ["wed": [slot(7)]], race: nil)
        let sessions = [classSession(id: "s1"), classSession(id: "s2")]
        let result = data.usualSlots(for: sessions, on: "2030-03-13")
        XCTAssertEqual(result["s1"], [slot(7)])
        XCTAssertNil(result["s2"])
    }

    func testUsualSlotsOneSessionOneSlot() {
        let data = DailyTimingData(today: "2030-03-13", bed: at(22), bedDate: Date(), bedSource: "", plannerWake: wake,
                                   wokeAt: wake, asleepMin: 450, pattern: .init(weekdayWake: wake, weekendWake: wake, weekdayNights: 0, weekendNights: 0),
                                   todaySessions: [], tomorrowSessions: [],
                                   classSlots: ["wed": [slot(7)]], race: nil)
        let sessions = [classSession(id: "s1")]
        let result = data.usualSlots(for: sessions, on: "2030-03-13")
        XCTAssertEqual(result["s1"], [slot(7)])
    }

    func testUsualSlotsNoSlots() {
        let data = DailyTimingData(today: "2030-03-13", bed: at(22), bedDate: Date(), bedSource: "", plannerWake: wake,
                                   wokeAt: wake, asleepMin: 450, pattern: .init(weekdayWake: wake, weekendWake: wake, weekdayNights: 0, weekendNights: 0),
                                   todaySessions: [], tomorrowSessions: [],
                                   classSlots: [:], race: nil)
        let sessions = [classSession(id: "s1"), classSession(id: "s2")]
        let result = data.usualSlots(for: sessions, on: "2030-03-13")
        XCTAssertTrue(result.isEmpty)
    }

    func testUsualSlotsIgnoresNonClassSessions() {
        let data = DailyTimingData(today: "2030-03-13", bed: at(22), bedDate: Date(), bedSource: "", plannerWake: wake,
                                   wokeAt: wake, asleepMin: 450, pattern: .init(weekdayWake: wake, weekendWake: wake, weekdayNights: 0, weekendNights: 0),
                                   todaySessions: [], tomorrowSessions: [],
                                   classSlots: ["wed": [slot(7), slot(18)]], race: nil)
        let sessions = [nonClassSession(id: "r1"), classSession(id: "s1"), nonClassSession(id: "r2")]
        let result = data.usualSlots(for: sessions, on: "2030-03-13")
        XCTAssertEqual(result["s1"], [slot(7)])
        XCTAssertNil(result["r1"])
        XCTAssertNil(result["r2"])
    }

    func testUsualSlotsWrongDayReturnsEmpty() {
        let data = DailyTimingData(today: "2030-03-13", bed: at(22), bedDate: Date(), bedSource: "", plannerWake: wake,
                                   wokeAt: wake, asleepMin: 450, pattern: .init(weekdayWake: wake, weekendWake: wake, weekdayNights: 0, weekendNights: 0),
                                   todaySessions: [], tomorrowSessions: [],
                                   classSlots: ["wed": [slot(7)]], race: nil)
        let sessions = [classSession(id: "s1")]
        let result = data.usualSlots(for: sessions, on: "2030-03-14") // Thursday, not Wednesday
        XCTAssertTrue(result.isEmpty)
    }

    func testCuesCountBackFromBedtimeWithDaylightFirst() {
        XCTAssertEqual(cues(bed: at(22, 30)).map { "\($0.kind.rawValue) \($0.minutes.map(DailyTiming.clock) ?? "-")" },
                       ["daylight -", "coffee 11:30", "hardTraining 18:30", "dimLights 19:30", "bed 22:30"])
    }

    func testABedtimeAfterMidnightWrapsEveryCueAndKeepsTheOrder() {
        XCTAssertEqual(cues(bed: at(0, 30)).map { "\($0.kind.rawValue) \($0.minutes.map(DailyTiming.clock) ?? "-")" },
                       ["daylight -", "coffee 13:30", "hardTraining 20:30", "dimLights 21:30", "bed 00:30"])
    }

    func testAShortNightOfThreeHundredAndEightyNineMinutesAddsTheNap() {
        XCTAssertEqual(cues(bed: at(22, 30), asleep: 389).map(\.kind),
                       [.daylight, .coffee, .nap, .hardTraining, .dimLights, .bed])
    }

    func testANightOfThreeHundredAndNinetyMinutesHasNoNap() {
        XCTAssertFalse(cues(bed: at(22, 30), asleep: 390).contains { $0.kind == .nap })
    }

    func testAMissingNightHasNoNap() {
        XCTAssertFalse(DailyTiming.needsNap(asleepMin: nil))
    }

    func testAMorningSessionComesBeforeTheCoffeeCutOff() {
        XCTAssertEqual(cues(bed: at(22, 30), sessionStarts: [("s1", at(6))]).map(\.kind),
                       [.daylight, .session, .coffee, .hardTraining, .dimLights, .bed])
    }

    func testTheNextCueSkipsTheOnesAlreadyPassed() {
        let bed = at(0, 30)
        let bedDate = Date(timeIntervalSince1970: 1_900_000_000)
        // Five hours before a 00:30 bedtime it is 19:30: coffee (13:30) is gone, hard training (20:30) is next.
        let now = bedDate.addingTimeInterval(-5 * 3_600)
        XCTAssertEqual(DailyTiming.nextCue(cues(bed: bed), bed: bed, wake: wake, bedDate: bedDate, now: now)?.kind, .hardTraining)
    }

    func testAfterTheLastCueThereIsNoNextOne() {
        let bed = at(22, 30)
        let bedDate = Date(timeIntervalSince1970: 1_900_000_000)
        XCTAssertNil(DailyTiming.nextCue(cues(bed: bed), bed: bed, wake: wake, bedDate: bedDate,
                                         now: bedDate.addingTimeInterval(-3_600)))
    }

    func testAnEveningSessionStatesTheGapToBed() {
        XCTAssertEqual(DailyTiming.gapToBed(start: at(18), durationMin: 40, bed: at(21, 30), wake: wake), 170)
    }

    func testASessionAcrossMidnightEndsAfterBed() {
        XCTAssertEqual(DailyTiming.gapToBed(start: at(23, 30), durationMin: 90, bed: at(0, 30), wake: wake), -30)
    }

    func testASessionEndingExactlyFourHoursBeforeBedIsOutsideTheWindow() {
        XCTAssertFalse(DailyTiming.endsInsideHardWindow(start: at(18), durationMin: 30, bed: at(22, 30), wake: wake))
    }

    // MARK: A start after bedtime

    func testAClassStartingAfterBedtimeComesAfterTheBedLine() {
        XCTAssertEqual(cues(bed: at(22, 30), sessionStarts: [("s1", at(23, 30))]).map(\.kind),
                       [.daylight, .coffee, .hardTraining, .dimLights, .bed, .session])
    }

    func testAClassStartingAfterBedtimeEndsAfterBedNotADayEarlier() {
        XCTAssertEqual(DailyTiming.gapToBed(start: at(23, 30), durationMin: 45, bed: at(22, 30), wake: wake), -105)
    }

    func testAClassStartingAfterBedtimeIsNotCalledUnderFourHoursBeforeBed() {
        XCTAssertFalse(DailyTiming.endsInsideHardWindow(start: at(23, 30), durationMin: 45, bed: at(22, 30), wake: wake))
    }

    func testAClassStartingAfterBedtimeIsStillAheadAtBedtime() {
        let bed = at(22, 30)
        let bedDate = Date(timeIntervalSince1970: 1_900_000_000)
        XCTAssertEqual(DailyTiming.nextCue(cues(bed: bed, sessionStarts: [("s1", at(23, 30))]), bed: bed, wake: wake, bedDate: bedDate,
                                           now: bedDate)?.kind, .session)
    }

    func testAClassBeforeTheWakeIsThisMorning() {
        XCTAssertEqual(cues(bed: at(22, 30), sessionStarts: [("s1", at(6))]).first { $0.kind != .daylight }?.kind, .session)
    }

    func testBeforeAPastMidnightBedtimeTheLastHoursBelongToTheSameDay() {
        XCTAssertEqual(DailyTiming.minutesBeforeBed(at(0, 15), bed: at(0, 30), wake: wake), 15)
    }

    func testAClassJustAfterAPastMidnightBedtimeIsAfterBed() {
        XCTAssertEqual(DailyTiming.minutesBeforeBed(at(1), bed: at(0, 30), wake: wake), -30)
    }

    func testFromTheMiddleOfTheNightAStartIsThisMorning() {
        // 00:30 to 06:30: the midpoint is 03:30.
        XCTAssertEqual(DailyTiming.minutesBeforeBed(at(3, 30), bed: at(0, 30), wake: wake), 21 * 60)
    }

    func testTheLastMinuteBeforeTheMiddleOfTheNightIsAfterBed() {
        XCTAssertEqual(DailyTiming.minutesBeforeBed(at(3, 29), bed: at(0, 30), wake: wake), -179)
    }

    func testAStartPastMidnightSoonAfterAnEveningBedtimeIsAfterBed() {
        XCTAssertEqual(DailyTiming.minutesBeforeBed(at(0, 30), bed: at(22, 30), wake: wake), -120)
    }

    // MARK: Tonight's bedtime moment

    private var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private func moment(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        gregorian.date(from: DateComponents(year: 2030, month: 3, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    func testAfterMidnightYesterdaysWakeDoesNotMoveBedtimeByADay() {
        // 02:00 on the 13th: last night still belongs to the 12th, and its bedtime stays on the 12th.
        XCTAssertEqual(DailyTiming.bedDate(planned: moment(12, 21, 50), wakeDay: "2030-03-12", wakeMinutes: at(5, 20),
                                           calendar: gregorian), moment(12, 21, 50))
    }

    func testUpBeforeThePlannersWakeTheBedtimeIsTonights() {
        // 05:30 on the 13th, awake since 05:20, with the planner still counting to this morning.
        XCTAssertEqual(DailyTiming.bedDate(planned: moment(12, 21, 50), wakeDay: "2030-03-13", wakeMinutes: at(5, 20),
                                           calendar: gregorian), moment(13, 21, 50))
    }

    func testAnEarlyStartMovesOneHourADayAndTheRemainderLast() {
        XCTAssertEqual(DailyTiming.cumulativeShifts(total: 150), [60, 120, 150])
    }

    func testAWholeNumberOfHoursHasNoRemainderStep() {
        XCTAssertEqual(DailyTiming.cumulativeShifts(total: 120), [60, 120])
    }

    func testTheEarlyPlanMovesBedWithWake() {
        let plan = DailyTiming.earlyPlan(currentWake: at(6), bed: at(22, 30), targetWake: at(3, 30),
                                         startDay: "2030-03-30", eventDay: "2030-04-02")
        XCTAssertEqual(plan?.days, [.init(day: "2030-03-30", wake: at(5), bed: at(21, 30)),
                                    .init(day: "2030-03-31", wake: at(4), bed: at(20, 30)),
                                    .init(day: "2030-04-01", wake: at(3, 30), bed: at(20))])
    }

    func testAStartTooLateSaysTheTargetIsNotReached() {
        let plan = DailyTiming.earlyPlan(currentWake: at(7), bed: at(23), targetWake: at(4),
                                         startDay: "2030-04-01", eventDay: "2030-04-02")
        XCTAssertEqual(plan?.reachesTargetInTime, false)
    }

    func testALaterWakeTimeIsNotAnEarlyStart() {
        XCTAssertNil(DailyTiming.earlierBy(current: at(6), target: at(7)))
    }

    func testTheWeekendPatternUsesTheLastFourteenWakeDaysAndSkipsNaps() {
        func block(_ day: String, _ wake: Int, hours: Int = 7) -> DailyTiming.Block {
            .init(wakeDay: day, wakeMinutes: wake, lengthSec: hours * 3_600)
        }
        // 2030-03-13 is a Wednesday; 02-28 is the first of the fourteen days and 02-27 is outside them.
        let nights = DailyTiming.mainNights([
            block("2030-02-27", at(11)), block("2030-02-28", at(6)), block("2030-03-01", at(6, 10)),
            block("2030-03-02", at(8)), block("2030-03-03", at(8, 20)),
            block("2030-03-13", at(6, 20)), block("2030-03-13", at(15), hours: 1),
        ])
        XCTAssertEqual(DailyTiming.pattern(nights, today: "2030-03-13"),
                       .init(weekdayWake: at(6, 10), weekendWake: at(8, 10), weekdayNights: 3, weekendNights: 2))
    }
}
