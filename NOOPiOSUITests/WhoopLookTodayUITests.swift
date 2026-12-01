import XCTest

/// Build 554: Today's merged one-row top bar, the written overview card and Stress monitor tile moved to sit
/// directly under the six dials (ahead of the day graph), and the Charge/Effort/Rest detail screens' full
/// contributor-rows card. Screenshot names start "WL" so they sort together. Runs on `--demo-seed` and the
/// synthetic PaceForgeFixture.json, dark theme, like the other Look tests (made-up values only).
final class WhoopLookTodayUITests: XCTestCase {

    private func launch(screen: String? = nil) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-seed", "--demo-seed-days", "400", "-theme.appearance", "dark", "-PaceForgeFixture"]
        if let screen { app.launchArguments.append(contentsOf: ["--demo-screen", screen]) }
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic fixture should be bundled with the UI tests.")
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        dumpHierarchyOnFailure(app)
        return app
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        // Let a scroll come to rest first.
        Thread.sleep(forTimeInterval: 1.5)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func drag(_ app: XCUIApplication, from: CGFloat, to: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    @discardableResult
    private func reveal(_ id: String, in app: XCUIApplication, maxSwipes: Int = 20) -> Bool {
        let target = app.element(id)
        for _ in 0..<maxSwipes {
            if target.exists, target.isHittable { return true }
            drag(app, from: 0.65, to: 0.35)
        }
        return target.exists && target.isHittable
    }

    // MARK: Today

    func testTodayTopBarAndCardOrder() throws {
        let app = try launch()
        XCTAssertTrue(app.shellTab("Today").waitForExistence(timeout: 90), "The app should open on its tabs.")
        XCTAssertTrue(app.element("today-customize").waitForExistence(timeout: 20), "The merged top bar should show.")
        XCTAssertTrue(app.element("today-six-rings").waitForExistence(timeout: 20), "The six dials should show.")
        attach(app, "WL1 today top bar and dials")

        XCTAssertTrue(reveal("look-stress-tile", in: app), "The Stress monitor tile should sit under the dials.")
        attach(app, "WL2 today stress tile under the dials")

        let morning = app.element("today-overview-morning")
        let evening = app.element("today-overview-evening")
        if morning.exists || evening.exists {
            XCTAssertTrue(reveal(morning.exists ? "today-overview-morning" : "today-overview-evening", in: app),
                          "The written overview card should be on screen near the tiles.")
            attach(app, "WL3 today written overview card")
        }

        XCTAssertTrue(reveal("today-daygraph", in: app), "The day graph should still show, below the tiles and the card.")
        attach(app, "WL4 today day graph below the tiles")
    }

    // MARK: Score details — full contributor rows

    private func captureFullRows(_ screen: String, kind: String, name: String, step: Int) throws {
        let app = try launch(screen: screen)
        XCTAssertTrue(app.element("look-score-detail-\(kind)").waitForExistence(timeout: 30), "The \(name) detail should open.")
        XCTAssertTrue(app.element("look-score-ring").waitForExistence(timeout: 20), "The \(name) ring should show.")
        attach(app, "WL\(step)0 \(name) detail ring")
        XCTAssertTrue(reveal("look-score-rows", in: app), "The \(name) rows card should show.")
        attach(app, "WL\(step)1 \(name) contributor rows")
    }

    func testChargeFullRows() throws { try captureFullRows("lookcharge", kind: "charge", name: "Charge", step: 5) }

    func testEffortFullRows() throws { try captureFullRows("lookeffort", kind: "effort", name: "Effort", step: 6) }

    func testRestFullRows() throws { try captureFullRows("lookrest", kind: "rest", name: "Rest", step: 7) }
}
