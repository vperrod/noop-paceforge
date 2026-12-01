import XCTest
@testable import Strand

/// Streak moments: when a streak earns a card. The levels here stand in for the awards' streak steps. All values are made up.
final class StreakMilestonesTests: XCTestCase {

    private let levels = [3, 7, 14, 30]

    private func streak(_ current: Int, since: String? = "2030-01-01", unit: String = "days", alive: Bool = true) -> MilestoneStreak {
        MilestoneStreak(id: "rest_70", label: "Synthetic streak", unit: unit, current: current, best: 40,
                        since: since, alive: alive)
    }

    private func readAll(_ readings: MilestoneStreak...) -> StreakMilestoneLedger {
        var ledger = StreakMilestoneLedger()
        for reading in readings { ledger.record([reading], levels: levels) }
        return ledger
    }

    func testTheFirstReadingIsSilent() {
        XCTAssertTrue(readAll(streak(29)).pending.isEmpty)
    }

    func testReachingALevelEarnsACard() {
        XCTAssertEqual(readAll(streak(29), streak(30)).pending.map(\.step), [30])
    }

    func testBetweenLevelsEarnsNothing() {
        XCTAssertTrue(readAll(streak(8), streak(9)).pending.isEmpty)
    }

    func testSeveralLevelsAtOnceEarnOneCardForTheHighest() {
        XCTAssertEqual(readAll(streak(2), streak(15)).pending.map(\.step), [14])
    }

    func testAClosedCardDoesNotComeBack() {
        var ledger = readAll(streak(6), streak(7))
        ledger.closeFirst()
        ledger.record([streak(8)], levels: levels)
        XCTAssertTrue(ledger.pending.isEmpty)
    }

    func testAWaitingCardShowsTheStreakAsItIsNow() {
        XCTAssertEqual(readAll(streak(6), streak(7), streak(9)).pending.map(\.current), [9])
    }

    func testANewRunEarnsItsLevelsAgain() {
        XCTAssertEqual(readAll(streak(8), streak(3, since: "2030-02-01")).pending.map(\.step), [3])
    }

    func testARunWhoseStartMovedBackIsTheSameRun() {
        XCTAssertTrue(readAll(streak(8, since: "2030-01-05"), streak(12, since: "2030-01-01")).pending.isEmpty)
    }

    func testAStreakFirstSeenBrokenCanEarnACardLater() {
        XCTAssertEqual(readAll(streak(0, since: nil, alive: false), streak(3, since: "2030-02-01")).pending.map(\.step), [3])
    }

    func testAWeeksStreakGrowingIsTheSameRun() {
        XCTAssertTrue(readAll(streak(8, unit: "weeks"), streak(9, unit: "weeks")).pending.isEmpty)
    }

    func testTheRestStreakCountsNights() {
        XCTAssertEqual(readAll(streak(6), streak(7)).pending.first?.countNoun, "nights in a row")
    }

    func testBelowTheRecordIsNotTheBestSoFar() {
        XCTAssertEqual(readAll(streak(6), streak(7)).pending.first?.isBestSoFar, false)
    }

    func testAWeeksStreakHasItsOwnRule() {
        XCTAssertNotEqual(StreakRules.counting(unit: "weeks"), StreakRules.counting(unit: "days"))
    }

    func testAnUnknownStreakHasNoRuleForToday() {
        XCTAssertNil(StreakRules.inProgress(id: "synthetic"))
    }
}
