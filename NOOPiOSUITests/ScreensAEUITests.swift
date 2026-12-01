import XCTest

/// Walks screens A to E (the weekly plan page, habit goals, the plan's sleep goal and its end, the year in review and
/// streak moments) and attaches a named screenshot of every screen and state. NOOP's own figures come from the demo seed
/// with the sample of `--demo-screens-sample`; PaceForge's documents from the synthetic fixture. Nothing here is real data.
/// Run it with the simulator-verify workflow: `only=NOOPiOSUITests/ScreensAEUITests`.
final class ScreensAEUITests: XCTestCase {

    private static let habitChoice = "habit-choice-Did you view a screen in bed?"

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    // MARK: Helpers

    private func launch(_ extra: [String] = [], restStreak: Int? = nil) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-seed", "--demo-seed-days", "400", "--demo-screens-sample",
                               "-theme.appearance", "dark", "-PaceForgeFixture"] + extra
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic fixture should be bundled with the UI tests.")
        var fixture = try Fixtures529.merged(Data(contentsOf: url))
        if let restStreak { fixture = try withRestStreak(fixture, current: restStreak) }
        app.launchEnvironment["PF_FIXTURE_JSON"] = fixture
        app.launch()
        dumpHierarchyOnFailure(app)
        XCTAssertTrue(app.shellTab("Today").waitForExistence(timeout: 90), "The app should open on its tabs.")
        return app
    }

    /// The fixture with a made-up Rest streak of `current` nights that began on 12 Feb 2030 and is the best so far.
    private func withRestStreak(_ fixture: String, current: Int) throws -> String {
        var files = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(fixture.utf8)) as? [String: Any])
        var document = try XCTUnwrap(files["data/highlights.json"] as? [String: Any])
        var items = try XCTUnwrap(document["items"] as? [String: Any])
        var item = try XCTUnwrap(items["highlights"] as? [String: Any])
        var metric = try XCTUnwrap(item["metric"] as? [String: Any])
        var streaks = try XCTUnwrap(metric["streaks"] as? [[String: Any]])
        let index = try XCTUnwrap(streaks.firstIndex { $0["id"] as? String == "rest_70" })
        streaks[index]["current"] = current
        streaks[index]["best"] = current
        streaks[index]["since"] = "2030-02-12"
        metric["streaks"] = streaks
        item["metric"] = metric
        items["highlights"] = item
        document["items"] = items
        files["data/highlights.json"] = document
        return String(decoding: try JSONSerialization.data(withJSONObject: files), as: UTF8.self)
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        // Let a push, a sheet or a scroll come to rest first.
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

    /// Scrolls until the element can be tapped and sits above `maxY` (a share of the screen), clear of the tab bar.
    private func reveal(_ id: String, in app: XCUIApplication, maxY: CGFloat = 0.82, maxSwipes: Int = 30,
                        file: StaticString = #filePath, line: UInt = #line) {
        let target = app.element(id)
        for _ in 0..<maxSwipes {
            if target.exists, target.isHittable, target.frame.maxY <= app.frame.height * maxY { return }
            if target.exists, target.frame.maxY < app.frame.height * 0.15 {
                drag(app, from: 0.4, to: 0.65)
            } else {
                drag(app, from: 0.65, to: 0.4)
            }
        }
        XCTAssertTrue(target.exists && target.isHittable, "\(id) should be on the screen.", file: file, line: line)
    }

    private func tap(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let target = app.element(id)
        XCTAssertTrue(target.waitForExistence(timeout: 20), "\(id) should be there.", file: file, line: line)
        target.tap()
    }

    private func waitFor(_ id: String, in app: XCUIApplication, timeout: TimeInterval = 30,
                         file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.element(id).waitForExistence(timeout: timeout), "\(id) should show.", file: file, line: line)
    }

    private func goBack(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func openPlanFromToday(_ app: XCUIApplication) {
        reveal("weekly-goals-open", in: app)
        tap("weekly-goals-open", in: app)
        waitFor("weekly-plan", in: app)
        waitFor("weekly-plan-tile-habit", in: app)
    }

    /// Health > Sleep > Tonight's sleep, the planner as the app reaches it.
    private func openPlanner(_ app: XCUIApplication) {
        app.openChip("Health", "sleep")
        reveal("sleep-planner-entry", in: app)
        tap("sleep-planner-entry", in: app)
        waitFor("sleep-planner-bedtime", in: app)
    }

    private func leavePlanner(_ app: XCUIApplication) {
        goBack(app)
        // Today may be scrolled down, so its rings are not on screen to wait for.
        let today = app.shellTab("Today")
        XCTAssertTrue(today.waitForExistence(timeout: 20))
        today.tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    // MARK: A, B and C

    func testWeeklyPlanScreens() throws {
        let app = try launch(["-WeeklyPlanReset"])

        // A1: the card before a plan; it opens the picker.
        reveal("weekly-goals-open", in: app, maxY: 0.7)
        attach(app, "a1-today-card-no-plan")
        tap("weekly-goals-open", in: app)
        waitFor("weekly-goals-sheet", in: app)
        attach(app, "a4-picker-no-plan")
        tap("weekly-goals-preset-custom", in: app)
        tap("weekly-goals-custom-sleepHours", in: app)
        tap("weekly-goals-custom-steps", in: app)

        // B1 to B3: add a habit from the journal.
        reveal("weekly-goals-add-habit", in: app, maxY: 0.86)
        attach(app, "b1-custom-editor")
        tap("weekly-goals-add-habit", in: app)
        waitFor(Self.habitChoice, in: app)
        attach(app, "b2-choose-habit")
        tap(Self.habitChoice, in: app)
        waitFor("habit-setup", in: app)
        attach(app, "b3-habit-do")
        tap("habit-mode-Avoid it", in: app)
        tap("habit-days-plus", in: app)
        attach(app, "b3-habit-avoid")
        tap("habit-save", in: app)
        reveal("weekly-goals-custom-save", in: app, maxY: 0.93)
        attach(app, "b1-custom-editor-with-habit")
        tap("weekly-goals-custom-save", in: app)

        // A2: the card with a plan; it opens the plan page.
        waitFor("weekly-goal-ring-habit", in: app)
        reveal("weekly-goal-ring-habit", in: app, maxY: 0.75)
        attach(app, "a2-today-card-with-plan")
        openPlanFromToday(app)
        attach(app, "a3-plan-page")
        reveal("weekly-plan-tile-habit", in: app, maxY: 0.8)
        attach(app, "b4-habit-on-plan")
        tap("weekly-plan-change", in: app)
        waitFor("weekly-goals-sheet", in: app)
        attach(app, "a4-plan-picker-from-change")
        tap("weekly-goals-done", in: app)
        goBack(app)

        // C1: the planner before the plan has a sleep goal.
        openPlanner(app)
        XCTAssertFalse(app.element("sleep-planner-plan-note").exists, "No plan note before a goal is set.")
        attach(app, "c1-planner-no-plan-goal")
        leavePlanner(app)

        // C2: set the goal on the plan page.
        if !app.element("weekly-plan").exists { openPlanFromToday(app) }
        reveal("weekly-plan-sleep-goal-Peak", in: app, maxY: 0.7)
        tap("weekly-plan-sleep-goal-Peak", in: app)
        reveal("weekly-plan-end", in: app, maxY: 0.9)
        attach(app, "c2-plan-sleep-goal-and-end")
        goBack(app)

        // C3: the planner starts on it and says so; another choice takes the line away.
        openPlanner(app)
        waitFor("sleep-planner-plan-note", in: app)
        XCTAssertTrue(app.element("sleep-planner-preset-peak").isSelected, "The planner should start on the plan's goal.")
        attach(app, "c3-planner-set-by-plan")
        tap("sleep-planner-preset-getBy", in: app)
        XCTAssertFalse(app.element("sleep-planner-plan-note").waitForExistence(timeout: 3))
        attach(app, "c3-planner-changed-by-hand")
        leavePlanner(app)

        // C4 and C5: end the plan.
        if !app.element("weekly-plan").exists { openPlanFromToday(app) }
        reveal("weekly-plan-end", in: app, maxY: 0.9)
        tap("weekly-plan-end", in: app)
        waitFor("weekly-plan-end-confirm", in: app)
        attach(app, "c4-end-plan")
        tap("weekly-plan-end-confirm", in: app)
        waitFor("weekly-goals-ended", in: app)
        reveal("weekly-goals-open", in: app, maxY: 0.75)
        XCTAssertTrue(app.element("weekly-goals-ended").label.hasPrefix("Plan ended "), "Today should sum up the ended plan.")
        attach(app, "c5-plan-ended")
    }

    // MARK: D

    func testYearInReviewScreens() throws {
        let app = try launch()
        app.openChip("Health", "trends")
        app.openSection("trends-charge")
        reveal("trends-year-review", in: app, maxY: 0.8, maxSwipes: 40)
        attach(app, "d1-trends-entry")
        tap("trends-year-review", in: app)
        waitFor("year-review-days", in: app, timeout: 60)
        attach(app, "d2-year-top")
        reveal("year-review-month-12", in: app, maxY: 0.84)
        XCTAssertTrue(app.element("year-review-month-3").label.contains("thin data"), "The sample's March is thin.")
        XCTAssertTrue(app.element("year-review-month-4").label.contains("no data"), "The sample's April has no data.")
        attach(app, "d3-year-months")
    }

    // MARK: E

    func testStreakMomentScreens() throws {
        // The first reading of the streaks is silent.
        var app = try launch(["-StreakMoments", "-StreakMomentsReset"], restStreak: 29)
        let chip = app.element("look-streak-chip")
        XCTAssertTrue(chip.waitForExistence(timeout: 60), "Today should show the streak chip.")
        chip.tap()
        waitFor("pf-highlights-body", in: app)
        XCTAssertFalse(app.element("streak-moment-title").exists, "The first reading shows no card.")
        reveal("pf-streaks-what-counts", in: app, maxY: 0.84)
        attach(app, "e1-highlights-streaks")
        tap("pf-streaks-what-counts", in: app)
        waitFor("streak-what-counts-rest_70", in: app)
        attach(app, "e3-what-counts")
        app.swipeUp()
        attach(app, "e3-what-counts-scrolled")
        tap("streak-what-counts-done", in: app)
        app.terminate()

        // The thirtieth night reaches a milestone.
        app = try launch(["-StreakMoments"], restStreak: 30)
        waitFor("streak-moment-title", in: app, timeout: 60)
        attach(app, "e2-milestone-card")
        tap("streak-moment-what-counts", in: app)
        waitFor("streak-what-counts-rest_70", in: app)
        attach(app, "e3-what-counts-from-card")
        tap("streak-what-counts-done", in: app)
        tap("streak-moment-done", in: app)
        XCTAssertFalse(app.element("streak-moment-title").waitForExistence(timeout: 5), "Done closes the card.")
        app.terminate()

        // Shown once.
        app = try launch(["-StreakMoments"], restStreak: 30)
        XCTAssertTrue(app.element("look-streak-chip").waitForExistence(timeout: 60))
        XCTAssertFalse(app.element("streak-moment-title").waitForExistence(timeout: 8), "A closed card does not come back.")
    }
}
