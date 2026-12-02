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
        XCTAssertTrue(text(app, containing: "Synthetic My Day verdict").isHittable, "The detail should open at the top, the coach verdict on screen.")
        XCTAssertTrue(element(app, "workout-full-analysis").waitForExistence(timeout: 10),
                      "A workout PaceForge has a recording of should offer \"Full workout analysis\".")
        XCTAssertFalse(element(app, "pf-story").exists, "The story itself lives in the results sheet, not on the detail.")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "60 My Day workout coach review"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// A workout with no PaceForge recording at all -- the fixture omits `-PaceForgeMyDayRun`, so PaceForge's own activity list
    /// has nothing near this row's start time. `matchedID` resolves nil both before AND after the snapshot loads, the same
    /// value both times, so a `.task(id: matchedID)` keyed on it alone never reruns once the snapshot arrives; the card must
    /// still leave "Loading the coach review." once the snapshot has settled, and offer no analysis to open.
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
        // know the snapshot has settled, rather than a story card (which correctly draws nothing here).
        XCTAssertTrue(text(app, containing: "PaceForge has no recording of this workout").waitForExistence(timeout: 20),
                      "The coach card should say there is no matching recording once the snapshot has loaded.")
        XCTAssertFalse(element(app, "workout-full-analysis").exists, "There is no recording, so there is nothing to open.")
    }
}
