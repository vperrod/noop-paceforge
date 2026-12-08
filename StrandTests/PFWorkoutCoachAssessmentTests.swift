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
}
