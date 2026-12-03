import XCTest

/// Simulator check for what a workout opened from My Day shows: the results of the matching PaceForge recording, else the strap detail. My Day is the made-up day (`-MyDayFixture full`) and
/// PaceForge is the synthetic fixture with one extra Garmin run at 07:10 on that day and its coach analysis (`-PaceForgeMyDayRun`).
/// Nothing here is real data.
final class MyDayCoachReviewUITests: XCTestCase {

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openTheRunFromMyDay(_ flags: [String]) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-MyDayFixture", "full", "-PaceForgeFixture"] + flags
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
        return app
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func assertTheDetailIsAtItsTop(_ app: XCUIApplication) {
        let header = element(app, "workout-detail-header")
        XCTAssertTrue(header.waitForExistence(timeout: 20), "The strap detail should open.")
        XCTAssertTrue(header.isHittable, "The detail should open at the top, its title card on screen.")
        XCTAssertGreaterThan(header.frame.minY, 0, "The title card should not be scrolled off the top.")
    }

    func testAMatchedWorkoutOpensOnItsFullResultsFromMyDay() throws {
        let app = try openTheRunFromMyDay(["-PaceForgeMyDayRun"])
        XCTAssertTrue(element(app, "pf-results-sheet").waitForExistence(timeout: 30), "A matched workout should open its results at once.")
        let verdict = element(app, "pf-story-verdict")
        XCTAssertTrue(verdict.waitForExistence(timeout: 30), "The coach's verdict should show.")
        XCTAssertTrue(verdict.label.contains("Synthetic My Day verdict"), "The verdict should be this run's.")
        XCTAssertTrue(verdict.isHittable, "The results should open at the top, the verdict card on screen.")
        XCTAssertTrue(element(app, "pf-story").waitForExistence(timeout: 30), "The story should be on the results.")
        XCTAssertFalse(element(app, "pf-story-reading").exists, "A story without a reading has no reading card.")
        XCTAssertFalse(element(app, "pf-story-row-1").label.contains("\u{2248}"), "A piece not marked approximate carries no mark.")
        attach(app, "60 My Day workout full view, top")
    }

    func testAWorkoutWithNoPaceForgeRecordingOpensTheStrapDetailAtItsTop() throws {
        let app = try openTheRunFromMyDay([])
        assertTheDetailIsAtItsTop(app)
        XCTAssertFalse(element(app, "pf-results-sheet").exists, "There is no recording, so there are no results.")
        attach(app, "61 Unmatched workout, detail top")
    }

    func testWhenPaceForgeCannotBeReachedTheStrapDetailOpens() throws {
        let app = try openTheRunFromMyDay(["-PaceForgeMyDayRun", "-PaceForgeFetchFails"])
        assertTheDetailIsAtItsTop(app)
        attach(app, "62 PaceForge unreachable, detail top")
    }
}
