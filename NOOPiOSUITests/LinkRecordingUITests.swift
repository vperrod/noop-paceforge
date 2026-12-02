import XCTest

/// "Link a recording" on a planned session: the week item carries `linkable_recordings`, the session screen lists them and links one with
/// the same job as the web. Synthetic fixture only (`Fixtures529/zz-plan-weeks.json`, session s-wed); the job reply is the fixture's.
final class LinkRecordingUITests: XCTestCase {
    private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// Scrolls down until the element can be tapped.
    @discardableResult
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 40) -> Bool {
        for _ in 0..<maxSwipes where !(element.exists && element.isHittable) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        return element.exists && element.isHittable
    }

    private func openPlannedSession() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--demo-seed", "-PaceForgeFixture"])
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"))
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        dumpHierarchyOnFailure(app)
        app.openChip("Plan", "week")
        let row = app.element("pf-workout-s-wed")
        XCTAssertTrue(reveal(row, in: app, maxSwipes: 60), "The planned 4 x 800 m should be a row on the Week page.")
        row.tap()
        XCTAssertTrue(app.element("plan529-session-title").waitForExistence(timeout: 30), "The session screen should open.")
        return app
    }

    func testAPlannedSessionOffersItsDaysRecordingsAndLinksOne() throws {
        let app = try openPlannedSession()
        XCTAssertTrue(app.element("plan529-link-recording").waitForExistence(timeout: 15), "The session should offer \"Link a recording\".")
        XCTAssertTrue(app.element("plan529-link-9000000031").exists, "The first recording should have its own link button.")
        XCTAssertTrue(app.element("plan529-link-9000000032").exists, "The second recording should have its own link button.")
        XCTAssertTrue(app.staticTexts["12:00 \u{00B7} Synthetic lunchtime run \u{00B7} 45 min"].exists, "A recording reads start, name and minutes.")
        attach(app, "A Planned session with Link a recording")
        let link = app.element("plan529-link-9000000031")
        XCTAssertTrue(reveal(link, in: app), "The link button should scroll into view.")
        link.tap()
        XCTAssertTrue(app.element("plan529-link-note").waitForExistence(timeout: 20), "The link should be confirmed.")
        attach(app, "B Linked")
    }
}
