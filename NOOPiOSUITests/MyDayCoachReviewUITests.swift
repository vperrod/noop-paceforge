import XCTest

/// Simulator check for the coach review on a workout opened from My Day. My Day is the made-up day (`-MyDayFixture full`) and
/// PaceForge is the synthetic fixture with one extra Garmin run at 07:10 on that day and its coach analysis (`-PaceForgeMyDayRun`).
/// Nothing here is real data.
final class MyDayCoachReviewUITests: XCTestCase {

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func text(_ app: XCUIApplication, containing fragment: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", fragment)).firstMatch
    }

    private func waitForAbsence(_ element: XCUIElement, timeout: TimeInterval = 15) -> Bool {
        let predicate = NSPredicate(format: "exists == false")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    func testAWorkoutOpenedFromMyDayShowsTheCoachReview() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-MyDayFixture", "full", "-PaceForgeFixture", "-PaceForgeMyDayRun"]
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic PaceForge fixture should be bundled with the UI tests.")
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        dumpHierarchyOnFailure(app)

        app.openChip("Health", "day")
        XCTAssertTrue(element(app, "myday-strip").waitForExistence(timeout: 20), "My Day should draw its 24 h strip.")
        let row = element(app, "myday-row-workout-garmin")
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.exists && row.isHittable, "The run should be listed on My Day.")
        row.tap()

        let review = element(app, "workout-coach-review")
        XCTAssertTrue(review.waitForExistence(timeout: 20), "The workout opened from My Day should carry the coach review.")
        XCTAssertTrue(text(app, containing: "Synthetic My Day verdict").waitForExistence(timeout: 20),
                      "The coach's verdict on the run should be visible.")
        XCTAssertTrue(text(app, containing: "Keep the first kilometre easier").waitForExistence(timeout: 10),
                      "The coach's written analysis should be visible under the verdict.")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "60 My Day workout coach review"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// The real per-block assessment (asked vs did, with verdicts) was previously only reachable from the Plan session sheet; this
    /// checks it now also shows on the same workout opened from My Day, reusing the `workout-detail-execution` fixture document.
    func testAWorkoutOpenedFromMyDayShowsThePerBlockAssessment() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-MyDayFixture", "full", "-PaceForgeFixture", "-PaceForgeMyDayRun"]
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic PaceForge fixture should be bundled with the UI tests.")
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        dumpHierarchyOnFailure(app)

        app.openChip("Health", "day")
        XCTAssertTrue(element(app, "myday-strip").waitForExistence(timeout: 20), "My Day should draw its 24 h strip.")
        let row = element(app, "myday-row-workout-garmin")
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.exists && row.isHittable, "The run should be listed on My Day.")
        row.tap()

        let executionCard = element(app, "workout-detail-execution")
        XCTAssertTrue(executionCard.waitForExistence(timeout: 20), "The workout detail screen should carry the execution card at all.")
        let firstRow = element(app, "plan529-did-row-0")
        XCTAssertTrue(firstRow.waitForExistence(timeout: 30),
                      "The workout detail screen should show the real per-block assessment, not just the coach's prose review.")
        XCTAssertTrue(text(app, containing: "Warm-up 2 km").waitForExistence(timeout: 10), "The first asked piece should be visible.")
        XCTAssertTrue(text(app, containing: "On target").waitForExistence(timeout: 10), "Its verdict should be visible.")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "61 My Day workout per-block assessment"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// The server can answer `available: true` with no blocks at all -- a described session with nothing left to judge, a real
    /// and common shape, not a "no match" or an error (`-PaceForgeExecutionEmpty` swaps in that document). The card must show
    /// nothing, and must not stay stuck on "Loading the assessment." once that answer has arrived.
    func testAWorkoutWithNoBlocksToJudgeShowsNoAssessmentNotLoading() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-MyDayFixture", "full", "-PaceForgeFixture", "-PaceForgeMyDayRun", "-PaceForgeExecutionEmpty"]
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic PaceForge fixture should be bundled with the UI tests.")
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        dumpHierarchyOnFailure(app)

        app.openChip("Health", "day")
        XCTAssertTrue(element(app, "myday-strip").waitForExistence(timeout: 20), "My Day should draw its 24 h strip.")
        let row = element(app, "myday-row-workout-garmin")
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.exists && row.isHittable, "The run should be listed on My Day.")
        row.tap()

        // Anchor on the coach-review card, not the execution card's own container: an empty-blocks answer correctly draws
        // nothing (SwiftUI's EmptyView carries no accessibility node at all), so "workout-detail-execution" may never appear --
        // that would be the terminal state working as intended, not a reason to fail this test.
        XCTAssertTrue(element(app, "workout-coach-review").waitForExistence(timeout: 20),
                      "The workout opened from My Day should carry the coach review.")
        let loading = text(app, containing: "Loading the assessment")
        XCTAssertTrue(waitForAbsence(loading, timeout: 20),
                      "An empty-blocks answer is a real answer; the card must stop saying \"Loading the assessment.\" once the fetch has returned.")
        XCTAssertFalse(element(app, "plan529-did-row-0").exists, "There are no blocks, so no row should be fabricated.")
    }

    /// A workout with no PaceForge recording at all -- the fixture omits `-PaceForgeMyDayRun`, so PaceForge's own activity list
    /// has nothing near this row's start time. `matchedID` resolves nil both before AND after the snapshot loads, the same
    /// value both times, so a `.task(id: matchedID)` keyed on it alone never reruns once the snapshot arrives; the card must
    /// still leave "Loading the assessment." once the snapshot has settled, not get stuck on it forever.
    func testAWorkoutWithNoPaceForgeRecordingShowsNoAssessmentNotLoading() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-MyDayFixture", "full", "-PaceForgeFixture"]
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic PaceForge fixture should be bundled with the UI tests.")
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        dumpHierarchyOnFailure(app)

        app.openChip("Health", "day")
        XCTAssertTrue(element(app, "myday-strip").waitForExistence(timeout: 20), "My Day should draw its 24 h strip.")
        let row = element(app, "myday-row-workout-garmin")
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.exists && row.isHittable, "The run should be listed on My Day.")
        row.tap()

        // Anchor on the coach card's own terminal "no recording" line (always real content once the snapshot has loaded) to
        // know the snapshot has settled, rather than the execution card's own container (which correctly draws nothing here).
        XCTAssertTrue(text(app, containing: "PaceForge has no recording of this workout").waitForExistence(timeout: 20),
                      "The coach card should say there is no matching recording once the snapshot has loaded.")
        let loading = text(app, containing: "Loading the assessment")
        XCTAssertTrue(waitForAbsence(loading, timeout: 20),
                      "A workout with no PaceForge recording at all is a real answer; the card must stop saying \"Loading the assessment.\" once the snapshot has loaded.")
        XCTAssertFalse(element(app, "plan529-did-row-0").exists, "There is no recording, so no row should be fabricated.")
    }
}
