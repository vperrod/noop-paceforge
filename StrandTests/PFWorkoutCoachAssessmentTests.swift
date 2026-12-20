import XCTest

final class PFWorkoutCoachAssessmentTests: XCTestCase {
    private var names: [String: String] { ["0": "Trap bar deadlift", "1": "Push-ups"] }

    private func review() -> [String: Any] {
        ["summary": "More sustained loading; endurance broadly maintained.",
         "wentWell": ["Previous top loads were reported across more sets."], "workOn": [],
         "nextTime": ["Keep the prescribed failure sets under matched rest and range of motion."],
         "improve": "Compare repeatable work rather than judging only the opener.",
         "reasoning": "Falling reps are expected in failure sets.", "comparison": "Compared with the dated matching session.",
         "exercise_assessments": [
            ["id": "0", "assessment": "More reported sets at the established load.", "verdict": "improved"],
            ["id": "1", "assessment": "Reported endurance output broadly maintained.", "verdict": "maintained"]]]
    }

    func testCompleteCoachingPreservesAllUnitsAndEmptyWorkOn() throws {
        let parsed = try XCTUnwrap(PFWorkoutCoachAssessment(PFJ(review()), names: names))
        XCTAssertEqual(parsed.units.map(\.name), ["Trap bar deadlift", "Push-ups"])
        XCTAssertEqual(parsed.units.map(\.id), ["0", "1"])
        XCTAssertTrue(parsed.workOn.isEmpty)
        XCTAssertEqual(parsed.nextTime.count, 1)
    }

    func testPartialOrDuplicateUnitCoverageIsNotRenderedAsACompleteReview() {
        var value = review()
        let units = value["exercise_assessments"] as! [[String: String]]
        value["exercise_assessments"] = [units[0]]
        XCTAssertNil(PFWorkoutCoachAssessment(PFJ(value), names: names))
        value["exercise_assessments"] = [units[0], units[0]]
        XCTAssertNil(PFWorkoutCoachAssessment(PFJ(value), names: names))
    }

    func testWrongAdviceShapeOrUnknownVerdictDoesNotCrashOrDropAnExercise() {
        var value = review()
        value["nextTime"] = "not an array"
        XCTAssertNil(PFWorkoutCoachAssessment(PFJ(value), names: names))
        value["nextTime"] = ["   "]
        XCTAssertNil(PFWorkoutCoachAssessment(PFJ(value), names: names))
        value = review()
        var units = value["exercise_assessments"] as! [[String: String]]
        units[1]["verdict"] = "invented"
        value["exercise_assessments"] = units
        XCTAssertNil(PFWorkoutCoachAssessment(PFJ(value), names: names))
    }

    func testPublishedReviewRevisionIsRetainedEvenWhenItsHeadlineDoesNotChange() throws {
        let first = try XCTUnwrap(PFBuilder.analysisRow(PFJ(["id": "7", "headline": "Same verdict", "mtime": 100.0])))
        let updated = try XCTUnwrap(PFBuilder.analysisRow(PFJ(["id": "7", "headline": "Same verdict", "mtime": 200.0])))
        XCTAssertEqual(first.headline, updated.headline)
        XCTAssertNotEqual(first.modifiedAt, updated.modifiedAt)
    }

    func testOlderServerWithoutUnitNamesStillPreservesEveryUnit() throws {
        let parsed = try XCTUnwrap(PFWorkoutCoachAssessment(PFJ(review()), names: [:]))
        XCTAssertEqual(parsed.units.count, 2)
        XCTAssertTrue(parsed.units.allSatisfy { $0.name == "Workout section" })
    }

    func testComparisonsKeepTheirSelectedPairWhenAnotherIsIncomplete() throws {
        let first: [String: Any] = ["title": "Effort", "left": "Early", "right": "Late",
                                    "rows": [["Heart rate", "132", "139"]]]
        let second: [String: Any] = ["title": "Stride", "left": "Early", "right": "Late",
                                     "rows": [["Step length", "1.03", "1.02"], ["Incomplete"]]]
        let summary: [String: Any] = ["sport": "run", "comparison_index": 2,
                                      "comparisons": [first, ["title": "Empty"], second]]
        let study = PFWorkoutStudy(PFJ(summary))
        XCTAssertEqual(study.comparisons.count, 2)
        XCTAssertEqual(study.selected, 1)
        XCTAssertEqual(study.comparisons.last?.rows.count, 1)
        XCTAssertEqual(study.comparisons.last?.rows.first?.last, "1.02")
    }

    func testStrengthComparesOpeningAndClosingPairsAndMatchedWeights() {
        let dates = ["2025-01-02", "2025-01-09", "2025-01-16"]
        let reps: [String: Any] = ["name": "Press", "unit": "reps", "dates": dates,
                                   "sets": [[8, 7, 6, 5], [9, 8, 6, 5], [10, 9, 6, 4]]]
        let load: [String: Any] = ["name": "Lift", "unit": "kg", "dates": dates,
                                   "sets": [[20, 20], [20, 25], [25, 25]]]
        let invalid: [String: Any] = ["name": "Partial", "unit": "reps", "dates": dates,
                                      "sets": [[10, 9], [9], [11, 8]]]
        let summary: [String: Any] = ["sport": "strength", "set_history": [reps, load, invalid]]
        let study = PFWorkoutStudy(PFJ(summary))
        XCTAssertEqual(study.trends.map(\.values), [[15, 17, 19], [11, 11, 10], [0, 1, 2]])
    }

    func testRaceForecastUsesIndependentGapsAndLeavesFinishAlone() throws {
        let scenario: [String: Any] = [
            "finish": 3760, "goal": 3600, "plan": 3640, "reference_date": "2025-01-02",
            "deltas": [["Stations", 110], ["Running", 10]],
            "gaps": [["Running", 10], ["Carry", 50], ["Carry", 50], ["Push", -5]]
        ]
        let race = try XCTUnwrap(PFWorkoutStudy.Race(PFJ(scenario)))
        XCTAssertEqual(race.reference, "2025-01-02")
        XCTAssertEqual(race.gaps.count, 2)
        XCTAssertEqual(race.forecast(["Running": 20, "Carry": 30, "Stations": 110]), 3720)
        XCTAssertEqual(race.forecast([:]), 3760)
        XCTAssertEqual(PFWorkoutStudy.Race.clock(3760), "1:02:40")
        XCTAssertNil(PFWorkoutStudy.Race(PFJ(["goal": 3600])))
    }
}
