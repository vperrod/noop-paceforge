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
        let toggle = element(app, "pf-story-review-toggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "The written review should sit behind a \"Full coach review\" toggle.")
        XCTAssertFalse(text(app, containing: "keep the first kilometre easier").exists, "The written review should start collapsed.")
        for _ in 0..<8 where !toggle.isHittable { app.swipeDown() }
        toggle.tap()
        XCTAssertTrue(text(app, containing: "keep the first kilometre easier").waitForExistence(timeout: 10),
                      "The coach's written analysis should show once the review is opened.")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "60 My Day workout coach review"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// A recording whose workout story is not available (`-PaceForgeStoryUnavailable` serves `available: false`): the story cards stay hidden, the
    /// review is still collapsed behind its toggle, and nothing stays stuck on "Loading the workout story."
    func testAWorkoutWithoutAStoryHidesTheStoryCardsButKeepsTheCollapsedReview() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-MyDayFixture", "full", "-PaceForgeFixture", "-PaceForgeMyDayRun", "-PaceForgeStoryUnavailable"]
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

        XCTAssertTrue(element(app, "workout-coach-review").waitForExistence(timeout: 20),
                      "The workout opened from My Day should carry the coach review.")
        XCTAssertTrue(element(app, "pf-story-review-toggle").waitForExistence(timeout: 20),
                      "Without a story the written review should still be collapsed behind its toggle.")
        let loading = text(app, containing: "Loading the workout story")
        XCTAssertTrue(waitForAbsence(loading, timeout: 20),
                      "An unavailable story is a real answer; the screen must stop saying \"Loading the workout story.\".")
        XCTAssertFalse(element(app, "pf-story").exists, "There is no story, so no story card should be drawn.")
        XCTAssertFalse(element(app, "pf-story-row-0").exists, "There is no story, so no row should be fabricated.")
    }

    /// A workout with no PaceForge recording at all -- the fixture omits `-PaceForgeMyDayRun`, so PaceForge's own activity list
    /// has nothing near this row's start time. `matchedID` resolves nil both before AND after the snapshot loads, the same
    /// value both times, so a `.task(id: matchedID)` keyed on it alone never reruns once the snapshot arrives; the card must
    /// still leave "Loading the workout story." once the snapshot has settled, not get stuck on it forever.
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
        let loading = text(app, containing: "Loading the workout story")
        XCTAssertTrue(waitForAbsence(loading, timeout: 20),
                      "A workout with no PaceForge recording at all is a real answer; the screen must stop saying \"Loading the workout story.\" once the snapshot has loaded.")
        XCTAssertFalse(element(app, "pf-story-row-0").exists, "There is no recording, so no row should be fabricated.")
    }
}
