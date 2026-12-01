import XCTest
@testable import Strand

/// Year in review: one score per day, the green and red bands, the longest green run and thin months. All values are made up.
final class YearReviewTests: XCTestCase {

    private func days(_ month: Int, _ range: ClosedRange<Int>, _ charge: Double?) -> [(day: String, charge: Double?)] {
        range.map { (day: String(format: "2030-%02d-%02d", month, $0), charge: charge) }
    }

    private func review(_ rows: [(day: String, charge: Double?)], today: String = "2030-03-13") -> YearReview {
        YearReview.make(year: 2030, days: rows, today: today)
    }

    func testSeveralRowsForOneDayCountOnce() {
        XCTAssertEqual(review(days(1, 1...3, 50) + days(1, 1...3, 90)).scoredDays, 3)
    }

    func testARowWithoutAScoreDoesNotHideTheDaysScore() {
        XCTAssertEqual(review(days(1, 1...1, nil) + days(1, 1...1, 80)).scoredDays, 1)
    }

    func testDaysOfAnotherYearAreLeftOut() {
        XCTAssertEqual(review([(day: "2029-12-31", charge: 80)]).scoredDays, 0)
    }

    func testDaysAfterTodayAreLeftOut() {
        XCTAssertEqual(review(days(3, 13...15, 60)).scoredDays, 1)
    }

    func testTheAverageIsOverScoredDays() {
        XCTAssertEqual(review(days(1, 1...2, 40) + days(1, 3...4, 60) + days(1, 5...5, nil)).average, 50)
    }

    func testGreenIsSixtySevenOrHigherOnTheRoundedScore() {
        XCTAssertEqual(review(days(1, 1...1, 66.5) + days(1, 2...2, 66.4)).greenDays, 1)
    }

    func testRedIsThirtyThreeOrLowerOnTheRoundedScore() {
        XCTAssertEqual(review(days(1, 1...1, 33.4) + days(1, 2...2, 33.5)).redDays, 1)
    }

    func testTheLongestGreenRunIsTheLongestOfThem() {
        XCTAssertEqual(review(days(1, 1...2, 80) + days(1, 3...3, 50) + days(1, 4...6, 80)).longestGreenRun, 3)
    }

    func testADayWithNoScoreEndsAGreenRun() {
        XCTAssertEqual(review(days(1, 1...2, 80) + days(1, 4...5, 80)).longestGreenRun, 2)
    }

    func testAGreenRunCrossesTheMonthEnd() {
        XCTAssertEqual(review(days(1, 30...31, 80) + days(2, 1...2, 80)).longestGreenRun, 4)
    }

    func testTheYearInProgressStopsAtThisMonth() {
        XCTAssertEqual(review([]).months.map(\.number), [1, 2, 3])
    }

    func testAMonthWithNineDaysIsThin() {
        XCTAssertTrue(review(days(1, 1...9, 60)).months[0].isThin)
    }

    func testAThinMonthHasNoAverage() {
        XCTAssertNil(review(days(1, 1...9, 60)).months[0].average)
    }

    func testAMonthWithTenDaysHasItsAverage() {
        XCTAssertEqual(review(days(1, 1...10, 60)).months[0].average, 60)
    }

    func testAMonthWithNoScoreIsEmpty() {
        XCTAssertTrue(review(days(1, 1...10, 60)).months[1].isEmpty)
    }

    func testTheLastScoredDayIsNamed() {
        XCTAssertEqual(review(days(2, 3...5, 60)).lastDay, "2030-02-05")
    }
}
