import XCTest

/// Unit checks for award counting, celebrations and challenges (AwardsLogic.swift, compiled into this bundle). Made-up days.
final class AwardsLogicTests: XCTestCase {
    private func day(_ number: Int, charge: Double? = nil, asleep: Double? = nil, strain: Double? = nil) -> AwardDay {
        AwardDay(day: String(format: "2030-03-%02d", number), charge: charge, asleepMin: asleep, strain21: strain)
    }

    private var days: [AwardDay] {
        [day(1, charge: 66.4, asleep: 419.9, strain: 14.64), day(2, charge: 66.5, asleep: 420, strain: 14.66),
         day(3, charge: 80, asleep: 500, strain: 18), day(5, charge: 50), day(6, asleep: 430)]
    }

    private var counts: AwardCounts { Awards.counts(days: days, activities: 12, today: "2030-03-06") }

    func testTheStreakAwardCountsTheLongestRunOfDaysWithACharge() {
        XCTAssertEqual(counts.totals[.chargeStreak], 3)
    }

    func testTheCurrentStreakAllowsTodayToBeUnscored() {
        XCTAssertEqual(counts.currentStreak, 1)
    }

    func testAGreenDayIsBandedOnTheRoundedCharge() {
        XCTAssertEqual(counts.totals[.greenDays], 2)
    }

    func testASevenHourNightStartsAtFourHundredAndTwentyMinutes() {
        XCTAssertEqual(counts.totals[.sevenHourNights], 3)
    }

    func testAHardDayStartsAtTheStrainPrintedAsFourteenPointSeven() {
        XCTAssertEqual(counts.totals[.hardDays], 2)
    }

    func testAnActivityListThatCannotBeReadIsNotCounted() {
        XCTAssertNil(Awards.counts(days: days, activities: nil, today: "2030-03-06").totals[.activities])
    }

    func testTheLevelIsTheHighestStepReached() {
        XCTAssertEqual(Awards.level(49, .greenDays), 25)
    }

    func testTheNextStepIsTheFirstAboveTheCount() {
        XCTAssertEqual(Awards.next(50, .chargeStreak), 60)
    }

    func testPastTheLastStepThereIsNoNextOne() {
        XCTAssertNil(Awards.next(365, .chargeStreak))
    }

    func testWithNoStrapDaysTheWhoopAwardsAreNotCounted() {
        XCTAssertEqual(Awards.counts(days: [], activities: 4, today: "2030-03-06").totals, [.activities: 4])
    }

    func testWithNoStrapDaysThereIsNoStreakToShow() {
        XCTAssertNil(Awards.counts(days: [], activities: 4, today: "2030-03-06").currentStreak)
    }

    func testTheShownLevelNeverDropsBelowTheHighestSaved() {
        XCTAssertEqual(Awards.shownLevel(count: 21, .greenDays, highest: 25), 25)
    }

    func testAMissingCountStillShowsTheHighestSaved() {
        XCTAssertEqual(Awards.shownLevel(count: nil, .greenDays, highest: 10), 10)
    }

    func testTheNextStepIsAboveTheHighestSaved() {
        XCTAssertEqual(Awards.nextStep(count: 21, .greenDays, highest: 25), 50)
    }

    // MARK: The ledger

    /// `count` green days numbered from `first` in March 2030.
    private func greenDays(_ count: Int, from first: Int = 1) -> [AwardDay] {
        (first..<(first + count)).map { day($0, charge: 80) }
    }

    /// Installed on the 10th, with nine green days already behind it.
    private func installed() -> AwardLedger {
        var ledger = AwardLedger(installDay: "2030-03-10")
        _ = ledger.record(days: greenDays(9), activityDays: [], today: "2030-03-10")
        return ledger
    }

    func testStepsAlreadyReachedAtFirstRunAreNotCelebrated() {
        var ledger = AwardLedger(installDay: "2030-03-28")
        _ = ledger.record(days: greenDays(26), activityDays: [], today: "2030-03-28")
        XCTAssertEqual(ledger.pending, [])
    }

    func testTheFirstRunRemembersTheStepsAlreadyReached() {
        var ledger = AwardLedger(installDay: "2030-03-28")
        _ = ledger.record(days: greenDays(26), activityDays: [], today: "2030-03-28")
        XCTAssertEqual(ledger.highest["greenDays"], 25)
    }

    func testAStepThatNewDaysReachIsCelebrated() {
        var ledger = installed()
        _ = ledger.record(days: greenDays(9) + greenDays(1, from: 11), activityDays: [], today: "2030-03-11")
        XCTAssertEqual(ledger.pending.filter { $0.kind == .greenDays }, [AwardCelebration(kind: .greenDays, step: 10)])
    }

    func testAnInstallDayAchievementAfterTheFirstLookIsCelebrated() {
        var ledger = installed()
        _ = ledger.record(days: greenDays(10), activityDays: [], today: "2030-03-10")
        XCTAssertEqual(ledger.pending.filter { $0.kind == .greenDays }, [AwardCelebration(kind: .greenDays, step: 10)])
    }

    func testAnAwardsFirstCountIsSilentEvenWhenAnotherWasCountedBefore() {
        var ledger = AwardLedger(installDay: "2030-03-10")
        _ = ledger.record(days: greenDays(9), activityDays: nil, today: "2030-03-10")
        _ = ledger.record(days: greenDays(9), activityDays: ["2030-03-10"], today: "2030-03-10")
        XCTAssertEqual(ledger.pending.filter { $0.kind == .activities }, [])
    }

    func testAHistoryThatArrivesLateIsNotCelebrated() {
        var ledger = AwardLedger(installDay: "2030-03-28")
        _ = ledger.record(days: [], activityDays: [], today: "2030-03-28")
        _ = ledger.record(days: greenDays(26), activityDays: [], today: "2030-03-29")
        XCTAssertEqual(ledger.pending, [])
        XCTAssertEqual(ledger.highest["greenDays"], 25)
    }

    func testAnOldDayScoredAgainIsNotCelebrated() {
        var ledger = installed()
        _ = ledger.record(days: [AwardDay(day: "2030-02-28", charge: 80)] + greenDays(9), activityDays: [], today: "2030-03-11")
        XCTAssertEqual(ledger.pending.filter { $0.kind == .greenDays }, [])
    }

    func testActivitiesImportedFromBeforeTheInstallAreNotCelebrated() {
        var ledger = installed()
        _ = ledger.record(days: greenDays(9), activityDays: Array(repeating: "2030-03-02", count: 30), today: "2030-03-11")
        XCTAssertEqual(ledger.pending.filter { $0.kind == .activities }, [])
    }

    func testSeveralStepsAtOnceQueueAllLowestFirst() {
        var ledger = installed()
        _ = ledger.record(days: greenDays(9), activityDays: Array(repeating: "2030-03-11", count: 30), today: "2030-03-11")
        let activitiesPending = ledger.pending.filter { $0.kind == .activities }
        XCTAssertEqual(activitiesPending.map(\.step), [1, 10, 25])
        XCTAssertEqual(ledger.highest["activities"], 25)
    }

    func testMultipleNewStepsAtOnceQueueAllLowestFirst() {
        var ledger = installed()
        _ = ledger.record(days: greenDays(51), activityDays: [], today: "2030-03-11")
        let greenPending = ledger.pending.filter { $0.kind == .greenDays }
        XCTAssertEqual(greenPending.map(\.step), [10, 25, 50])
        XCTAssertEqual(ledger.highest["greenDays"], 50)
    }

    func testStepAlreadyReachedByPreInstallDaysIsNotQueued() {
        var ledger = AwardLedger(installDay: "2030-03-10")
        _ = ledger.record(days: greenDays(26), activityDays: [], today: "2030-03-10")
        XCTAssertEqual(ledger.pending.filter { $0.kind == .greenDays }, [])
        XCTAssertEqual(ledger.highest["greenDays"], 25)
    }

    func testClosingOneCelebrationShowsTheNext() {
        var ledger = installed()
        _ = ledger.record(days: greenDays(51), activityDays: [], today: "2030-03-11")
        var pending = ledger.pending.filter { $0.kind == .greenDays }
        XCTAssertEqual(pending.map(\.step), [10, 25, 50])
        ledger.closeFirst()
        pending = ledger.pending.filter { $0.kind == .greenDays }
        XCTAssertEqual(pending.map(\.step), [25, 50])
        ledger.closeFirst()
        pending = ledger.pending.filter { $0.kind == .greenDays }
        XCTAssertEqual(pending.map(\.step), [50])
        ledger.closeFirst()
        pending = ledger.pending.filter { $0.kind == .greenDays }
        XCTAssertEqual(pending.count, 0)
    }

    func testACountThatDropsAndReturnsIsNotCelebratedAgain() {
        var ledger = installed()
        let reached = greenDays(9) + greenDays(1, from: 11)
        _ = ledger.record(days: reached, activityDays: [], today: "2030-03-11")
        ledger.closeFirst()
        _ = ledger.record(days: greenDays(5), activityDays: [], today: "2030-03-12")
        _ = ledger.record(days: reached, activityDays: [], today: "2030-03-13")
        XCTAssertEqual(ledger.pending.filter { $0.kind == .greenDays }, [])
    }

    func testAnAwardThatCannotBeCountedSetsNoBaseline() {
        var ledger = AwardLedger(installDay: "2030-03-10")
        _ = ledger.record(days: [], activityDays: nil, today: "2030-03-10")
        XCTAssertEqual(ledger.highest, [:])
    }

    /// An activity celebration earned and not yet closed.
    private func waiting() -> AwardLedger {
        var ledger = AwardLedger(installDay: "2030-03-10")
        _ = ledger.record(days: [], activityDays: [], today: "2030-03-10")
        _ = ledger.record(days: [], activityDays: ["2030-03-11"], today: "2030-03-11")
        return ledger
    }

    func testACelebrationNotYetClosedSurvivesARestart() throws {
        let restored = try JSONDecoder().decode(AwardLedger.self, from: JSONEncoder().encode(waiting()))
        XCTAssertEqual(restored.pending, [AwardCelebration(kind: .activities, step: 1)])
    }

    func testClosingACelebrationRemovesIt() {
        var ledger = waiting()
        ledger.closeFirst()
        XCTAssertEqual(ledger.pending, [])
    }

    /// A step reached only by days before the install day that arrive late is saved in highest but not queued.
    func testLatePreInstallDaysSaveHighestButDoNotQueue() {
        var ledger = AwardLedger(installDay: "2030-03-28")
        _ = ledger.record(days: [], activityDays: [], today: "2030-03-28")
        _ = ledger.record(days: greenDays(26), activityDays: [], today: "2030-03-29")
        XCTAssertEqual(ledger.pending, [])
        XCTAssertEqual(ledger.highest["greenDays"], 25)
    }

    private func challenge(_ kind: AwardKind, target: Int) -> AwardChallenge {
        AwardChallenge(id: "c", kind: kind, target: target, startDay: "2030-03-02", endDay: "2030-03-05")
    }

    func testAChallengeCountsFromItsStartDayToItsEndDay() {
        XCTAssertEqual(challenge(.sevenHourNights, target: 5).progress(days: days, activityDays: []), 2)
    }

    func testAnActivityChallengeCountsEveryActivityInside() {
        XCTAssertEqual(challenge(.activities, target: 5)
            .progress(days: days, activityDays: ["2030-03-01", "2030-03-02", "2030-03-02", "2030-03-05", "2030-03-06"]), 3)
    }

    func testAChallengeThatReachedItsTargetIsFinishedEvenAfterItsEnd() {
        XCTAssertEqual(challenge(.greenDays, target: 2).state(progress: 2, today: "2030-03-20"), .finished)
    }

    func testAChallengeShortOfItsTargetRunsOnItsLastDay() {
        XCTAssertEqual(challenge(.greenDays, target: 2).state(progress: 1, today: "2030-03-05"), .running)
    }

    func testAnUnreadableChallengePastItsLastDayIsNotCalledEnded() {
        XCTAssertNil(challenge(.greenDays, target: 2).state(progress: nil, today: "2030-03-06"))
    }

    func testAnUnreadableChallengeStillRunsOnItsLastDay() {
        XCTAssertEqual(challenge(.greenDays, target: 2).state(progress: nil, today: "2030-03-05"), .running)
    }

    func testAChallengeShortOfItsTargetHasEndedAfterItsLastDay() {
        XCTAssertEqual(challenge(.greenDays, target: 2).state(progress: 1, today: "2030-03-06"), .ended)
    }
}