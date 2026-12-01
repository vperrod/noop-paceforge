import XCTest
@testable import Strand

/// The weekly plan page: journal habits as targets, five weeks of history, a plan's sleep goal and its end. All values are
/// made up.
final class WeeklyPlanTests: XCTestCase {

    private let today = "2030-03-13"
    private let question = "Did you read before bed?"

    private func habit(_ mode: WeeklyGoalHabit.Mode, days: Int) -> WeeklyGoalHabit {
        WeeklyGoalHabit(question: question, name: "Read before bed", mode: mode, days: days)
    }

    /// A week starting on `start` whose first days carry these answers.
    private func week(_ start: String, answers: [Bool] = [], sleep: [Double] = []) -> WeeklyGoalWeek {
        let key = JournalCatalogStore.norm(question)
        let days = WeeklyGoalEngine.weekDays(startingAt: start).enumerated().map { index, day in
            WeeklyGoalDay(day: day, sleepMinutes: index < sleep.count ? sleep[index] : nil,
                          journal: index < answers.count ? [key: answers[index]] : [:])
        }
        return WeeklyGoalWeek(start: start, days: days, usualBedtime: nil)
    }

    private func makePlan(_ habits: [WeeklyGoalHabit], targets: [WeeklyGoalTarget] = []) -> WeeklyGoalPlan {
        WeeklyGoalPlan(preset: .custom, targets: targets, habits: habits)
    }

    private func trend(_ mode: WeeklyGoalHabit.Mode, days: Int, answers: [Bool]) -> WeeklyGoalTrend {
        WeeklyGoalEngine.trends(plan: makePlan([habit(mode, days: days)]), weeks: [week("2030-03-11", answers: answers)], today: today)[0]
    }

    // MARK: Weeks

    func testTheLastFiveWeeksEndWithThisOne() {
        XCTAssertEqual(WeeklyGoalEngine.weekStarts(count: 5, endingWith: today),
                       ["2030-02-11", "2030-02-18", "2030-02-25", "2030-03-04", "2030-03-11"])
    }

    func testWednesdayIsThreeDaysIn() {
        XCTAssertEqual(WeeklyGoalEngine.daysIn(weekStarting: "2030-03-11", today: today), 3)
    }

    func testTheShortDateIsDayAndMonth() {
        XCTAssertEqual(WeeklyGoalEngine.shortDate("2030-03-04"), "4 Mar")
    }

    // MARK: Habits

    func testAHabitCountsTheDaysAnsweredYes() {
        XCTAssertEqual(trend(.doIt, days: 3, answers: [true, false, true]).current, 2)
    }

    func testAWeekWithNoAnswerHasNoValue() {
        XCTAssertNil(trend(.avoid, days: 2, answers: []).current)
    }

    func testAWeekAnsweredAllNoCountsZero() {
        XCTAssertEqual(trend(.avoid, days: 2, answers: [false, false]).current, 0)
    }

    func testAnUnansweredWeekSaysSo() {
        XCTAssertEqual(trend(.avoid, days: 2, answers: []).valueText, "Not answered")
    }

    func testAvoidingAtItsLimitSaysSo() {
        XCTAssertEqual(trend(.avoid, days: 2, answers: [true, true]).statusText, "At your limit this week")
    }

    func testAvoidingPastItsLimitIsOver() {
        XCTAssertTrue(trend(.avoid, days: 2, answers: [true, true, true]).isOverLimit)
    }

    func testAvoidingIsNeverTicked() {
        XCTAssertFalse(trend(.avoid, days: 2, answers: [false]).isMet)
    }

    func testDoingItOnTheTargetDaysMeetsIt() {
        XCTAssertTrue(trend(.doIt, days: 2, answers: [true, true]).isMet)
    }

    func testTheAvoidFigureReadsAsOfMax() {
        XCTAssertEqual(trend(.avoid, days: 2, answers: [true]).valueText, "1 of max 2")
    }

    func testAvoidingAllWeekIsAllowed() {
        XCTAssertEqual(WeeklyGoalHabit.clamped(0, .avoid), 0)
    }

    func testDoingItNeedsAtLeastOneDay() {
        XCTAssertEqual(WeeklyGoalHabit.clamped(0, .doIt), 1)
    }

    func testTheJournalsLabelNamesAHabit() {
        XCTAssertEqual(WeeklyGoalHabit.name(question: question, label: "Reading", rename: "Books"), "Reading")
    }

    func testWithoutALabelTheQuestionIsShortened() {
        XCTAssertEqual(WeeklyGoalHabit.name(question: question, label: nil, rename: nil), "Read before bed")
    }

    func testTheTitleSaysDoOrAvoid() {
        XCTAssertEqual(habit(.avoid, days: 2).title, "Avoid: read before bed")
    }

    // MARK: Plans

    func testAHabitCountsAsOneOfTheThreeTargets() {
        let picks = [WeeklyGoalTarget(metric: .sleepHours, target: 5), WeeklyGoalTarget(metric: .steps, target: 5)]
        let second = WeeklyGoalHabit(question: "Did you use a sauna?", name: "Sauna", mode: .doIt, days: 1)
        XCTAssertEqual(WeeklyGoalPlan.custom(picks, habits: [habit(.avoid, days: 2), second]).habitList.map(\.name), ["Read before bed"])
    }

    func testAPlanKeepsOneHabitPerQuestion() {
        XCTAssertEqual(WeeklyGoalPlan.custom([], habits: [habit(.avoid, days: 2), habit(.doIt, days: 3)]).habitList.count, 1)
    }

    func testAPlanSavedByAnEarlierBuildStillLoads() {
        let saved = Data(#"{"preset":"custom","targets":[{"metric":"steps","target":4}]}"#.utf8)
        XCTAssertEqual(try? JSONDecoder().decode(WeeklyGoalPlan.self, from: saved),
                       WeeklyGoalPlan(preset: .custom, targets: [WeeklyGoalTarget(metric: .steps, target: 4)]))
    }

    func testAPresetHasNoSleepGoalOfItsOwn() {
        XCTAssertTrue(WeeklyGoalPreset.allCases.allSatisfy { WeeklyGoalPlan.preset($0).sleepGoal == nil })
    }

    func testAHabitAndASleepGoalSurviveARelaunch() {
        let defaults = UserDefaults(suiteName: "weekly-plan-save")!
        defaults.removePersistentDomain(forName: "weekly-plan-save")
        var saved = makePlan([habit(.avoid, days: 2)])
        saved.sleepGoal = "peak"
        WeeklyGoalStore.save(saved, to: defaults)
        XCTAssertEqual(WeeklyGoalStore.load(defaults), saved)
    }

    // MARK: History

    func testThisWeekReadsZeroWithNoNightYet() {
        let weeks = [week("2030-03-11")]
        let plan = makePlan([], targets: [WeeklyGoalTarget(metric: .sleepHours, target: 5)])
        XCTAssertEqual(WeeklyGoalEngine.trends(plan: plan, weeks: weeks, today: today)[0].current, 0)
    }

    func testAnEarlierWeekWithNothingRecordedHasNoValue() {
        let weeks = [week("2030-03-04"), week("2030-03-11", sleep: [480])]
        let plan = makePlan([], targets: [WeeklyGoalTarget(metric: .sleepHours, target: 5)])
        XCTAssertEqual(WeeklyGoalEngine.trends(plan: plan, weeks: weeks, today: today)[0].points.map(\.value), [nil, 1])
    }

    func testAWindDownGoalWithTheReminderOffSaysSo() {
        let plan = makePlan([], targets: [WeeklyGoalTarget(metric: .windDown, target: 4)])
        let trends = WeeklyGoalEngine.trends(plan: plan, weeks: [week("2030-03-11")], today: today, isWindDownOn: false)
        XCTAssertEqual(trends[0].valueText, "Reminder is off")
    }

    func testTodaysAnswerIsCarriedForTheRing() {
        let weeks = [week("2030-03-11", answers: [false, false, true])]
        XCTAssertEqual(WeeklyGoalEngine.trends(plan: makePlan([habit(.doIt, days: 2)]), weeks: weeks, today: today)[0].todayAnswer, true)
    }

    // MARK: End

    func testTheEndedLineSumsUpTheWeek() {
        let weeks = [week("2030-03-11", answers: [true, false], sleep: [480, 300])]
        let plan = makePlan([habit(.avoid, days: 2)], targets: [WeeklyGoalTarget(metric: .sleepHours, target: 5)])
        let line = WeeklyGoalEngine.endedLine(day: today, trends: WeeklyGoalEngine.trends(plan: plan, weeks: weeks, today: today))
        XCTAssertEqual(line, "Plan ended 13 Mar: sleep 1 of 5, read before bed 1 of max 2.")
    }

    func testEndingRemovesThePlan() {
        let defaults = UserDefaults(suiteName: "weekly-plan-end")!
        defaults.removePersistentDomain(forName: "weekly-plan-end")
        WeeklyGoalStore.save(.preset(.feelBetter), to: defaults)
        WeeklyGoalStore.end(WeeklyGoalEnded(day: today, line: "Synthetic."), in: defaults)
        XCTAssertNil(WeeklyGoalStore.load(defaults))
    }

    func testTheEndedLineStaysWhenNothingNewIsPicked() {
        let defaults = UserDefaults(suiteName: "weekly-plan-stays")!
        defaults.removePersistentDomain(forName: "weekly-plan-stays")
        WeeklyGoalStore.end(WeeklyGoalEnded(day: today, line: "Synthetic."), in: defaults)
        XCTAssertEqual(WeeklyGoalStore.loadEnded(defaults)?.line, "Synthetic.")
    }

    func testPickingANewPlanRemovesTheEndedLine() {
        let defaults = UserDefaults(suiteName: "weekly-plan-new")!
        defaults.removePersistentDomain(forName: "weekly-plan-new")
        WeeklyGoalStore.end(WeeklyGoalEnded(day: today, line: "Synthetic."), in: defaults)
        WeeklyGoalStore.save(.preset(.boostFitness), to: defaults)
        XCTAssertNil(WeeklyGoalStore.loadEnded(defaults))
    }
}
