import XCTest

/// The heart rate alert card on Settings > Automations: off until its three numbers are filled in, then on. The numbers are made up.
/// Needs a fresh app container, because the numbers are kept between launches. Nothing here is real data.
final class HeartRateAlertUITests: XCTestCase {

    private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// Short slow drags until the element's middle is above `limit` (a share of the screen height).
    private func scroll(_ element: XCUIElement, above limit: CGFloat, in app: XCUIApplication, maxSwipes: Int = 60) {
        for _ in 0..<maxSwipes {
            if element.exists && !element.frame.isEmpty && element.frame.midY < app.frame.height * limit { return }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.47))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
    }

    private func openAutomations(_ app: XCUIApplication) {
        let row = app.element("settings-tool-automations")
        // The Tools card is far down Settings and is only mounted once scrolled near.
        scroll(row, above: 0.75, in: app)
        XCTAssertTrue(row.exists, "Settings should list Automations under Tools.")
        row.tap()
    }

    /// The fields end up in the upper half, clear of the number pad.
    private func showCard(_ app: XCUIApplication) {
        let first = app.element("heart-alert-above")
        scroll(first, above: 0.34, in: app)
        XCTAssertTrue(first.exists, "Automations should carry the heart rate alert card.")
    }

    private func type(_ value: String, into id: String, in app: XCUIApplication) {
        let field = app.element(id)
        XCTAssertTrue(field.waitForExistence(timeout: 10), "\(id) should be on the card.")
        field.tap()
        field.typeText(value)
    }

    func testTheCardIsOffUntilAllThreeNumbersAreFilledIn() {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-theme.appearance", "dark"]
        app.launch()
        dumpHierarchyOnFailure(app)

        let settings = app.element("today-settings")
        XCTAssertTrue(settings.waitForExistence(timeout: 60), "Today should offer Settings.")
        settings.tap()
        openAutomations(app)
        showCard(app)

        let status = app.element("heart-alert-status")
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "Off until all three are filled in.")
        attach(app, "Heart alert 01 off")

        type("133", into: "heart-alert-above", in: app)
        type("41", into: "heart-alert-below", in: app)
        XCTAssertEqual(status.label, "Off until all three are filled in.", "Two of the three numbers leave it off.")
        type("7", into: "heart-alert-minutes", in: app)

        // The numbers becoming valid asks for permission to notify, if it was never asked.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow'")).firstMatch
        if allow.waitForExistence(timeout: 15) { allow.tap() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "On")

        // Leaving and coming back puts the number pad away and shows that the three numbers were kept.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        openAutomations(app)
        showCard(app)
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "On")
        attach(app, "Heart alert 02 on")
    }
}
