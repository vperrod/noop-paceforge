import XCTest

/// Diagnostic only: opens the My Day workout under each detail-content variant and records where the sheet sits at 0, 2 and 4 s. Asserts
/// nothing; read the `DIAG` lines in the log and the attached screenshots.
final class WorkoutDetailDriftDiagUITests: XCTestCase {
    private func record(_ variant: String, _ second: Int, _ app: XCUIApplication) {
        let bars = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Vertical scroll bar'"))
        let values = (0..<bars.count).map { "\(bars.element(boundBy: $0).frame.minY):\(bars.element(boundBy: $0).value ?? "?")" }
        let toggle = app.descendants(matching: .any).matching(identifier: "pf-story-review-toggle").firstMatch
        let done = app.buttons["Done"].firstMatch
        let title = app.staticTexts["Running"].firstMatch
        print("DIAG \(variant) t=\(second)s runningTitleY=\(title.exists ? "\(title.frame.minY)" : "-") scrollbars=\(values) toggleExists=\(toggle.exists) toggleFrame=\(toggle.exists ? "\(toggle.frame)" : "-") doneFrame=\(done.frame)")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "diag \(variant) t=\(second)s"
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func run(_ variant: String, _ flags: [String]) throws {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-MyDayFixture", "full", "-PaceForgeFixture", "-PaceForgeMyDayRun"] + flags
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"))
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        app.openChip("Health", "day")
        XCTAssertTrue(app.element("myday-strip").waitForExistence(timeout: 30))
        let row = app.element("myday-row-workout-garmin")
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 30), "The detail sheet should open.")
        record(variant, 0, app)
        Thread.sleep(forTimeInterval: 2)
        record(variant, 2, app)
        Thread.sleep(forTimeInterval: 2)
        record(variant, 4, app)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "diag \(variant) hierarchy at 4s"
        tree.lifetime = .keepAlways
        add(tree)
        app.terminate()
    }

    func testDriftFull() throws { try run("full", []) }

    func testDriftNoWell() throws { try run("nowell", ["-DiagNoWell"]) }

    func testDriftNoWorkoutCard() throws { try run("noworkoutcard", ["-DiagNoWorkoutCard"]) }

    func testDriftNoRows() throws { try run("norows", ["-DiagNoRows"]) }

    func testDriftNoReadouts() throws { try run("noreadouts", ["-DiagNoReadouts"]) }

    func testDriftStoryDelayed() throws { try run("delayed", ["-DiagStoryDelay"]) }
}
