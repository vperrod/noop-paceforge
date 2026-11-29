import XCTest

/// The heart rate alert card on Settings > Automations: off until its three numbers are filled in, then on; permission to notify is
/// asked when editing ends. The numbers are made up. Needs a fresh app container, because the numbers are kept between launches and
/// the permission is asked once. Nothing here is real data.
final class HeartRateAlertUITests: XCTestCase {

    private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// Brings the element's middle into `band` (shares of the screen height). Each look at these long screens is slow, so it moves
    /// far while the element is not mounted or is far below, and only the last move is measured.
    private func scroll(_ element: XCUIElement, into band: ClosedRange<CGFloat>, in app: XCUIApplication,
                        far: () -> Void, maxMoves: Int = 30) {
        for _ in 0..<maxMoves {
            guard element.exists, !element.frame.isEmpty else { far(); continue }
            let y = element.frame.midY / app.frame.height
            if band.contains(y) { return }
            if y > 1.6 { far(); continue }
            let move = min(max(y - (band.lowerBound + band.upperBound) / 2, -0.4), 0.4)
            drag(app, from: 0.5 + move / 2, to: 0.5 - move / 2)
        }
    }

    /// A drag that holds before it lets go, so the screen does not coast past the target.
    private func drag(_ app: XCUIApplication, from: CGFloat, to: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.1)
    }

    func testTheCardIsOffUntilAllThreeNumbersAreFilledIn() {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-theme.appearance", "dark"]
        app.launch()
        dumpHierarchyOnFailure(app)

        let settings = app.element("today-settings")
        XCTAssertTrue(settings.waitForExistence(timeout: 60), "Today should offer Settings.")
        settings.tap()
        let row = app.element("settings-tool-automations")
        scroll(row, into: 0.2...0.8, in: app, far: { app.swipeUp(velocity: .fast) })
        XCTAssertTrue(row.exists, "Settings should list Automations under Tools.")
        row.tap()

        // The fields end up in the upper part, clear of the number pad. The card is only mounted once scrolled near, so the long
        // move here is less than the card's height and cannot jump over it.
        let above = app.element("heart-alert-above")
        scroll(above, into: 0.14...0.34, in: app, far: { self.drag(app, from: 0.75, to: 0.3) })
        XCTAssertTrue(above.exists, "Automations should carry the heart rate alert card.")

        let status = app.element("heart-alert-status")
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "Off until all three are filled in.")
        attach(app, "Heart alert 01 off")

        type("133", into: "heart-alert-above", in: app)
        type("41", into: "heart-alert-below", in: app)
        XCTAssertEqual(status.label, "Off until all three are filled in.", "Two of the three numbers leave it off.")
        type("7", into: "heart-alert-minutes", in: app)
        XCTAssertEqual(status.label, "On")

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow'")).firstMatch
        XCTAssertFalse(allow.waitForExistence(timeout: 3), "Permission is not asked while a number is being typed.")
        let askAgain = app.element("heart-alert-allow")
        XCTAssertTrue(askAgain.waitForExistence(timeout: 10), "Until permission is given the card says so and can ask.")
        attach(app, "Heart alert 02 typing, not yet allowed")

        let done = app.element("heart-alert-done")
        XCTAssertTrue(done.waitForExistence(timeout: 10), "The number pad should have a Done button.")
        done.tap()
        XCTAssertTrue(allow.waitForExistence(timeout: 20), "Ending the edit asks for permission to notify.")
        allow.tap()
        XCTAssertTrue(askAgain.waitForNonExistence(timeout: 20), "Once allowed, the warning goes.")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10), "Done puts the number pad away.")
        XCTAssertEqual(status.label, "On")
        attach(app, "Heart alert 03 on")
    }

    private func type(_ value: String, into id: String, in app: XCUIApplication) {
        let field = app.element(id)
        XCTAssertTrue(field.waitForExistence(timeout: 10), "\(id) should be on the card.")
        field.tap()
        field.typeText(value)
    }
}
