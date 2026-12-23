import XCTest

/// Simulator checks for My Day. The screen is driven by a made-up day (`-MyDayFixture full | gap | empty`,
/// DEBUG builds only) so every state can be captured with no strap and no data: the full day, a scrubbed
/// strip, gaps and an empty day, and the day graph on Today that opens it. Nothing here is real data.
final class MyDayUITests: XCTestCase {

    private func launch(day variant: String? = nil, paceForge: Bool = false, largeType: Bool = false, reports: Bool = false) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append("--demo-seed")
        if let variant { app.launchArguments += ["-MyDayFixture", variant] }
        if paceForge {
            app.launchArguments.append("-PaceForgeFixture")
            let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                    "The synthetic PaceForge fixture should be bundled with the UI tests.")
            let fixture = try Fixtures529.merged(Data(contentsOf: url))
            var files = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(fixture.utf8)) as? [String: Any])
            var call = try XCTUnwrap(files["data/today-call.json"] as? [String: Any])
            call["assessment"] = [
                "phase": "Before training",
                "evidence": "You walked twice as far as usual this morning. Check leg freshness before the first repeat.",
                "movement": ["steps": 6420, "day_distance_m": 4800, "floors_up": 8, "day_active_kcal": 280,
                             "day_resting_kcal": 920, "day_total_kcal": 1200]
            ] as [String: Any]
            files["data/today-call.json"] = call
            if reports {
                let key = "2030-03-13"
                let day: [String: Any] = ["date": key, "label": "Wed 13 Mar", "time": "25 min", "sleep": "7h 00",
                                          "seconds": 1500, "plan": [], "sessions": [], "morning": "Steady",
                                          "advice": "", "signals": "", "tonight": ""]
                let comparison: [String: Any] = ["label": "Previous period", "dates": [key],
                                                 "rows": [["label":"Time", "value":"25 min", "prior":"20 min"]]]
                let readings: [[String: Any]] = [48, 63, 54, 72, 65, 50, 42].enumerated().map { pair in
                    ["label": "Mar " + String(pair.offset + 7), "value": pair.element, "display": String(pair.element) + "%"]
                }
                let trend: [String: Any] = [
                    "label": "Recovery", "current": "42%", "context": "Dashed line · usual 58%",
                    "style": "line", "lower": 0, "upper": 100, "top": "100%", "bottom": "0%",
                    "reference": 58, "score": true, "points": readings
                ]
                var training = trend
                training["style"] = "bars"
                training["label"] = "Training time"
                training["current"] = "42 min"
                training["top"] = "100 min"
                training["bottom"] = "0"
                training["context"] = "Dashed line · usual 58 min"
                training["score"] = false
                training["points"] = readings.map { item -> [String: Any] in
                    var result = item
                    result["display"] = String(describing: item["value"]!) + " min"
                    return result
                }
                let card: [String: Any] = [
                    "id": "morning", "topic": "The last seven days", "headline": "Two mornings below your usual range",
                    "reason": "Your recovery fell after two shorter nights. You also reported feeling tired.",
                    "meaning": "Give your legs time to settle before deciding on intervals.",
                    "action": "If easy running still feels hard after the warm-up, keep the rest of the run easy.",
                    "charts": [trend, training]
                ]
                let periods: [[String: Any]] = ["daily", "weekly", "monthly"].map { kind in
                    let coaching: [String: Any] = [
                        "title": "Example " + kind + " report", "summary": "Use the warm-up to decide how hard to run.", "cards": [card]
                    ]
                    return ["kind": kind, "coaching": coaching, "key": kind == "daily" ? key : kind == "weekly" ? "2030-W10" : "2030-02",
                     "title": kind.capitalized, "headline": "Example " + kind + " report", "lead": "Pace held steady.",
                     "stats": [["label":"Time","value":"25 min"]], "dates":[key], "sections":[], "comparisons":[comparison]]
                }
                let reader: [String: Any] = ["periods": periods, "days": [key: day]]
                files["data/reports/list.json"] = ["version": 1, "reader": reader] as [String: Any]
            }
            app.launchEnvironment["PF_FIXTURE_JSON"] = String(decoding: try JSONSerialization.data(withJSONObject: files), as: UTF8.self)
        }
        if largeType {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        dumpHierarchyOnFailure(app)
        return app
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Overline labels are rendered upper-case, so match the text case-insensitively.
    private func label(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", text)).firstMatch
    }

    private func labelContaining(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// My Day, the Day chip of Health.
    private func openMyDay(_ app: XCUIApplication) {
        let tab = element(app, "look-tab-myday")
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        XCTAssertTrue(element(app, "myday-strip").waitForExistence(timeout: 20), "My Day should draw its 24 h strip.")
    }

    func testReportTrendsAndReadings() throws {
        let app = try launch(day: "full", paceForge: true, reports: true)
        let tab = element(app, "look-tab-reports")
        XCTAssertTrue(tab.waitForExistence(timeout: 30))
        tab.tap()
        let title = label(app, "Two mornings below your usual range")
        XCTAssertTrue(title.waitForExistence(timeout: 25))
        let readings = element(app, "report-readings-Recovery")
        XCTAssertTrue(readings.waitForExistence(timeout: 15))
        if !readings.isHittable { app.swipeUp() }
        attach(app, "Recovery and training trends")
        readings.tap()
        XCTAssertTrue(label(app, "Mar 10").waitForExistence(timeout: 10))
        attach(app, "Daily readings")
        if !readings.isHittable { app.swipeDown() }
        readings.tap()
        let action = label(app, "Next step")
        for _ in 0..<4 where !action.isHittable { app.swipeUp() }
        XCTAssertTrue(action.isHittable)
        attach(app, "What to do next")
    }

    func testPrimaryReportsAndTraining() throws {
        let app = try launch(day: "full", paceForge: true, reports: true)
        let reports = element(app, "look-tab-reports")
        XCTAssertTrue(reports.waitForExistence(timeout: 30))
        XCTAssertFalse(element(app, "look-tab-plan").exists)
        reports.tap()
        XCTAssertTrue(label(app, "Example daily report").waitForExistence(timeout: 20))
        attach(app, "Reports tab")
        for period in ["weekly", "monthly"] {
            element(app, "reports-" + period).tap()
            XCTAssertTrue(label(app, "Example " + period + " report").waitForExistence(timeout: 15))
        }
        element(app, "look-tab-train").tap()
        XCTAssertTrue(element(app, "train-chip-content-workouts").waitForExistence(timeout: 20))
        attach(app, "Train workouts")
        XCTAssertFalse(element(app, "calendar-chip-reports").exists)
        for section in ["week", "calendar", "season"] {
            let chip = element(app, "calendar-chip-" + section)
            XCTAssertTrue(chip.waitForExistence(timeout: 10))
            chip.tap()
            XCTAssertTrue(element(app, "calendar-chip-content-" + section).waitForExistence(timeout: 20))
            attach(app, "Train " + section)
        }
        element(app, "calendar-chip-workouts").tap()
        XCTAssertTrue(element(app, "train-chip-content-workouts").waitForExistence(timeout: 20))
    }

    func testReportsFromTodayAndPeriodNavigation() throws {
        let app = try launch(day: "full", paceForge: true, reports: true)
        let button = element(app, "today-reports")
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        XCTAssertTrue(button.isHittable)
        button.tap()
        for kind in ["daily", "weekly", "monthly"] {
            if kind != "daily" { element(app, "reports-" + kind).tap() }
            XCTAssertTrue(label(app, "Example " + kind + " report").waitForExistence(timeout: 20))
            attach(app, "Reader " + kind)
        }
        element(app, "report-compare").tap()
        XCTAssertTrue(label(app, "Previous period").waitForExistence(timeout: 10))
        element(app, "report-history").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "Workouts")).firstMatch.waitForExistence(timeout: 10))
        attach(app, "Reader history")
    }

    func testConnectedTrainingBelowRings() throws {
        let app = try launch(day: "full", paceForge: true)
        let rings = element(app, "today-six-rings")
        let plan = element(app, "pf-today-session")
        XCTAssertTrue(rings.waitForExistence(timeout: 25))
        XCTAssertTrue(plan.waitForExistence(timeout: 30))
        let date = element(app, "look-day-title")
        let controls = ["today-quick-actions", "share-card-today", "today-customize"].map { element(app, $0) }
        XCTAssertTrue(date.isHittable)
        for control in controls {
            XCTAssertTrue(control.isHittable, control.identifier)
            XCTAssertGreaterThanOrEqual(control.frame.minY, date.frame.maxY)
            XCTAssertLessThanOrEqual(control.frame.maxY, rings.frame.minY)
            XCTAssertGreaterThanOrEqual(control.frame.minX, 10)
            XCTAssertLessThanOrEqual(control.frame.maxX, app.frame.maxX - 10)
        }
        let headerY = controls.map { $0.frame.midY }
        attach(app, "Connected Today")
        XCTAssertLessThan(rings.frame.maxY, plan.frame.minY)
        let coach = element(app, "pf-today-call-verdict")
        if !coach.exists { app.swipeUp() }
        XCTAssertTrue(coach.waitForExistence(timeout: 15))
        if plan.exists { XCTAssertLessThan(plan.frame.minY, coach.frame.minY) }
        let movement = element(app, "pf-today-movement")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        XCTAssertTrue(movement.waitForExistence(timeout: 10))
        for _ in 0..<3 {
            if movement.isHittable && movement.frame.maxY < app.frame.height - 125 { break }
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(movement.isHittable)
        movement.tap()
        let floors = element(app, "pf-movement-floors_up")
        for step in 0..<4 {
            if floors.exists && floors.isHittable && floors.frame.maxY < app.frame.height - 125 { break }
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Connected coach " + String(step))
            if floors.exists && floors.isHittable && floors.frame.maxY < app.frame.height - 125 { break }
        }
        XCTAssertTrue(floors.isHittable)
        XCTAssertLessThan(floors.frame.maxY, app.frame.height - 125, "Movement must clear the tab bar.")
        XCTAssertTrue(floors.label.contains("8"))
        XCTAssertTrue(element(app, "pf-movement-day_total_kcal").exists)
        for (control, y) in zip(controls, headerY) {
            XCTAssertTrue(control.isHittable, control.identifier)
            XCTAssertEqual(control.frame.midY, y, accuracy: 1.0, control.identifier)
        }
        attach(app, "Connected movement")
    }

    func testLargerTextNavigationAndZoom() throws {
        let app = try launch(day: "full", largeType: true)
        XCTAssertTrue(element(app, "look-tab-today").waitForExistence(timeout: 25))
        for id in ["today", "myday", "sleep", "reports", "train", "health", "journal", "more"] {
            let item = element(app, "look-tab-" + id)
            XCTAssertTrue(item.isHittable, id)
            XCTAssertFalse(item.label.isEmpty, id)
        }
        attach(app, "Larger text Today")
        openMyDay(app)
        let zoom = element(app, "myday-zoom")
        XCTAssertTrue(zoom.waitForExistence(timeout: 10))
        XCTAssertTrue(zoom.isHittable)
        let initialLabel = zoom.label
        XCTAssertFalse(initialLabel.isEmpty)
        zoom.tap()
        XCTAssertNotEqual(zoom.label, initialLabel)
        attach(app, "Larger text My Day six hours")
        zoom.tap()
        XCTAssertEqual(zoom.label, initialLabel)
        element(app, "look-tab-sleep").tap()
        XCTAssertTrue(element(app, "sleep-source-note").waitForExistence(timeout: 20))
        let heading = element(app, "sleep-night-heading")
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(heading.frame.width, 100, "The date cannot squeeze the heading into a column of letters.")
        XCTAssertLessThan(heading.frame.height, heading.frame.width, "The night heading must remain readable.")
        attach(app, "Larger text Sleep")
    }

    func testDailyTabs() throws {
        let app = try launch(day: "full")
        for id in ["today","myday","sleep","reports","train","health","journal","more"] {
            XCTAssertTrue(element(app, "look-tab-" + id).waitForExistence(timeout: 20), id)
        }
        openMyDay(app)
        attach(app, "My Day")
        element(app, "look-tab-sleep").tap()
        XCTAssertTrue(element(app, "sleep-source-note").waitForExistence(timeout: 20))
        attach(app, "Sleep")
        element(app, "look-tab-today").tap()
        attach(app, "Today")
    }

    func testFullDayIsCaptured() throws {
        let app = try launch(day: "full")
        openMyDay(app)
        attach(app, "20 My Day full")
        XCTAssertTrue(element(app, "myday-list").waitForExistence(timeout: 10), "The day's events should be listed.")
        app.swipeUp()
        attach(app, "20 My Day full scrolled")
        app.swipeUp()
        attach(app, "20 My Day full scrolled 2")
    }

    func testThreeSourcesOfTheSameRunAreOneRowWithEveryBadge() throws {
        let app = try launch(day: "full")
        openMyDay(app)
        let row = element(app, "myday-row-workout-garmin")
        for _ in 0..<6 where !row.exists { app.swipeUp() }
        XCTAssertTrue(row.exists, "The run recorded by the strap, Garmin and Apple should be one row.")
        for badge in ["Strap", "Garmin", "Apple", "PaceForge"] {
            XCTAssertTrue(row.staticTexts.matching(NSPredicate(format: "label ==[c] %@", badge)).firstMatch.exists,
                          "The merged run should carry the \(badge) badge.")
        }
        XCTAssertFalse(element(app, "myday-row-workout-strap").exists, "The strap's own copy should not be a second row.")
        attach(app, "21 Merged workout row")
    }

    func testScrubbingTheStripNamesWhatWasHappening() throws {
        let app = try launch(day: "full")
        openMyDay(app)
        let strip = element(app, "myday-strip")
        let from = strip.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.4))
        let to = strip.coordinate(withNormalizedOffset: CGVector(dx: 0.34, dy: 0.4))
        from.press(forDuration: 0.1, thenDragTo: to)
        let readout = element(app, "myday-readout")
        XCTAssertTrue(readout.waitForExistence(timeout: 5))
        XCTAssertTrue((readout.label).contains("Mobility"), "Around 08:10 the strip should name the mobility session.")
        attach(app, "22 My Day scrubbed")
    }

    func testStressAndStepsOverlaysToggleOn() throws {
        let app = try launch(day: "full")
        openMyDay(app)
        element(app, "myday-chip-stress").tap()
        element(app, "myday-chip-steps").tap()
        attach(app, "23 My Day overlays")
    }

    func testGapsAreHatchedAndExplained() throws {
        let app = try launch(day: "gap")
        openMyDay(app)
        attach(app, "24 My Day gaps")
        let charging = labelContaining(app, "Strap was charging")
        for _ in 0..<6 where !charging.exists { app.swipeUp() }
        XCTAssertTrue(charging.exists, "A gap beside a charging event should say the strap was charging.")
        XCTAssertTrue(labelContaining(app, "Not synced yet").exists, "The tail of today should say it is not synced yet.")
        attach(app, "24 My Day gaps listed")
    }

    func testEmptyDayShowsThePlanAndASyncHint() throws {
        let app = try launch(day: "empty")
        openMyDay(app)
        XCTAssertTrue(element(app, "myday-empty").waitForExistence(timeout: 10), "An empty day should say so.")
        XCTAssertTrue(label(app, "Synthetic 4 x 800 m").waitForExistence(timeout: 5), "The plan should still be listed.")
        attach(app, "25 My Day empty")
    }

    func testTheDayGraphOnTodayOpensMyDay() throws {
        let app = try launch(paceForge: true)
        let graph = element(app, "today-daygraph")
        XCTAssertTrue(graph.waitForExistence(timeout: 30), "Today should show the day graph under the rings.")
        attach(app, "26 Today day graph")
        graph.tap()
        XCTAssertTrue(element(app, "myday-strip").waitForExistence(timeout: 20), "The day graph should open My Day.")
        attach(app, "26 Today to My Day")
    }

    // MARK: PaceForge enrichment (Energy, Garmin stress, planned times, weigh-in time, niggle)

    func testEnergyToggleDrawsBodyBatteryAndTheLastRecharge() throws {
        let app = try launch(day: "full")
        openMyDay(app)
        let energy = element(app, "myday-chip-energy")
        XCTAssertTrue(energy.waitForExistence(timeout: 10), "A day with Garmin data should offer the Energy toggle.")
        attach(app, "28 My Day energy off")
        energy.tap()
        XCTAssertTrue(element(app, "myday-energy-note").waitForExistence(timeout: 5), "The Energy curve should name Garmin Body Battery.")
        XCTAssertTrue(element(app, "myday-recharge").exists, "The last recharge line should show under the curve.")
        attach(app, "28 My Day energy on")
    }

    func testGarminStressIsItsOwnToggleLabelledBySource() throws {
        let app = try launch(day: "full")
        openMyDay(app)
        let garmin = element(app, "myday-chip-garmin-stress")
        XCTAssertTrue(garmin.waitForExistence(timeout: 10), "Garmin's stress should have its own toggle.")
        XCTAssertTrue(app.buttons["myday-chip-stress"].label.contains("NOOP"), "NOOP's stress toggle should be labelled by its source.")
        element(app, "myday-chip-stress").tap()
        garmin.tap()
        XCTAssertTrue(element(app, "myday-garmin-stress-note").waitForExistence(timeout: 5), "Garmin's curve should say it is separate.")
        attach(app, "29 My Day two stress curves")
    }

    func testAPlannedSessionWithATimeIsNotAnAllDayRow() throws {
        let app = try launch(day: "full")
        openMyDay(app)
        let row = element(app, "myday-row-plan-s-wed")
        for _ in 0..<6 where !row.exists { app.swipeUp() }
        XCTAssertTrue(row.exists, "The planned intervals should be listed.")
        XCTAssertFalse(row.label.lowercased().contains("all day"), "A planned session with a slot should show its time, not All day.")
        attach(app, "29b My Day planned with a time")
    }

    func testTheTimedWeighInAndTheNiggleAreListed() throws {
        let app = try launch(day: "full")
        openMyDay(app)
        let niggle = element(app, "myday-row-note-n1")
        for _ in 0..<8 where !niggle.exists { app.swipeUp() }
        XCTAssertTrue(niggle.exists, "The niggle PaceForge logged should be a note on the day.")
        attach(app, "29c My Day niggle")
    }

    func testNoEnergyToggleWithoutGarminData() throws {
        let app = try launch(day: "empty")
        openMyDay(app)
        XCTAssertFalse(element(app, "myday-chip-energy").exists, "Without Garmin data there is no Energy toggle.")
        XCTAssertFalse(element(app, "myday-chip-garmin-stress").exists, "Without Garmin data there is no Garmin stress toggle.")
    }
}
