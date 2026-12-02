import XCTest

/// A finished session in the Plan week opens its results (every metric and the workout story with the asked pieces), not the pre-workout session screen;
/// a planned session still opens the session screen. Synthetic fixture only (`Fixtures529/zzzz-558-workout-story.json`).
final class DoneOpensResultsUITests: XCTestCase {
    private func launch() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--demo-seed", "-PaceForgeFixture"])
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic fixture should be bundled with the UI tests.")
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        dumpHierarchyOnFailure(app)
        return app
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// Scrolls down until the element can be tapped.
    @discardableResult
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 20) -> Bool {
        for _ in 0..<(maxSwipes * 3) where !(element.exists && element.isHittable) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        return element.exists && element.isHittable
    }

    func testTappingADoneSessionOpensItsResultsWithTheStoryRows() throws {
        let app = try launch()
        app.openChip("Plan", "week")
        let row = app.element("pf-workout-s-mon")
        XCTAssertTrue(reveal(row, in: app), "The finished easy run should be a row on the Week page.")
        attach(app, "A Week page with the done session")
        row.tap()
        XCTAssertTrue(app.element("pf-results-sheet").waitForExistence(timeout: 30), "A done session should open its results.")
        XCTAssertFalse(app.element("plan529-session-title").exists, "A done session should not open the pre-workout session screen.")
        // The asked pieces are rows of the workout story card; the separate asked-against-did table is gone.
        XCTAssertTrue(app.element("pf-story-row-0").waitForExistence(timeout: 30), "The results should list the asked pieces.")
        XCTAssertTrue(app.element("pf-story-row-1").exists, "The story should have a row per piece.")
        XCTAssertFalse(app.element("plan529-did-row-0").exists, "The separate asked-against-did table is folded into the story.")
        attach(app, "B Done session results")
        app.swipeUp()
        attach(app, "C Done session results scrolled")
    }

    func testTappingAPlannedSessionStillOpensTheSessionScreen() throws {
        let app = try launch()
        app.openChip("Plan", "week")
        let row = app.element("pf-workout-s-wed")
        XCTAssertTrue(reveal(row, in: app), "The planned 4 x 800 m should be a row on the Week page.")
        row.tap()
        XCTAssertTrue(app.element("plan529-session-title").waitForExistence(timeout: 30), "A planned session should open its session screen.")
        XCTAssertFalse(app.element("pf-results-sheet").exists, "A planned session should not open results.")
        attach(app, "D Planned session screen")
    }
}
