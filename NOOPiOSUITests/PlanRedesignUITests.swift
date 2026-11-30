import XCTest

/// The plan redesign (30 Nov): the week as one row per session, the calendar, the Changes screen, a planned workout in steps, Move and
/// Skip with Undo, a finished workout's report, the questions after a workout and a finished week. Every value comes from the made-up
/// fixture `Fixtures529/zzzz-plan-redesign.json`; each test attaches screenshots named RD.
final class PlanRedesignUITests: XCTestCase {
    private let ride = "bike:2031-02-27T18:00:00"

    /// The merged fixture with this file's week index and Needs you list in place, on Monday 3 March 2031.
    private func launch(open target: String? = nil, withRequiredQuestion: Bool = false) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--demo-seed", "-theme.appearance", "dark", "-PaceForgeFixture"])
        if let target { app.launchArguments.append(contentsOf: ["-Plan529Open", target]) }
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic fixture should be bundled with the UI tests.")
        let merged = try Fixtures529.merged(Data(contentsOf: url), today: "2031-03-03")
        var files = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(merged.utf8)) as? [String: Any])
        files["data/plan-week/index.json"] = files["redesign/plan-week-index.json"]
        files["data/needs-you.json"] = files["redesign/needs-you.json"]
        if withRequiredQuestion {
            var needs = try XCTUnwrap(files["redesign/needs-you.json"] as? [String: Any])
            let items = try XCTUnwrap(needs["items"] as? [Any])
            needs["items"] = items + [try XCTUnwrap(files["redesign/required-question.json"])]
            files["data/needs-you.json"] = needs
        }
        // A saved answer that sends no new list: the other questions keep waiting.
        files["api/app/answer"] = ["ok": true, "message": "Synthetic: saved."]
        app.launchEnvironment["PF_FIXTURE_JSON"] = String(decoding: try JSONSerialization.data(withJSONObject: files), as: UTF8.self)
        app.launch()
        dumpHierarchyOnFailure(app)
        return app
    }

    private func openWeek(_ week: String) throws -> XCUIApplication {
        let app = try launch(open: "week:\(week)")
        app.openTab("Plan")
        XCTAssertTrue(app.element("plan529-week-label").waitForExistence(timeout: 30), "The Week page should show its week.")
        return app
    }

    private func openSession(_ week: String, _ id: String) throws -> XCUIApplication {
        let app = try launch(open: "session:\(week):\(id)")
        app.openTab("Plan")
        XCTAssertTrue(app.element("plan529-session-title").waitForExistence(timeout: 30), "The session screen should open.")
        return app
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func drag(_ app: XCUIApplication, from: CGFloat, to: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Scrolls down until the element can be tapped and sits clear of the floating tab bar.
    @discardableResult
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 40) -> Bool {
        let height = app.windows.firstMatch.frame.height
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable && element.frame.maxY < height * 0.84 { return true }
            let before = element.exists ? element.frame : nil
            drag(app, from: 0.68, to: 0.42)
            // The last thing on a page cannot be dragged any higher.
            if let before, element.exists, element.isHittable, abs(element.frame.minY - before.minY) < 2 { return true }
        }
        return element.exists && element.isHittable
    }

    /// Screenshots of a long page, one screen at a time, until `last` is on screen.
    private func attachPages(_ app: XCUIApplication, _ name: String, until last: XCUIElement, maxPages: Int = 12) {
        let height = app.windows.firstMatch.frame.height
        for page in 1...maxPages {
            attach(app, "\(name) \(page)")
            if last.exists && last.frame.maxY < height * 0.86 { return }
            drag(app, from: 0.78, to: 0.24)
        }
    }

    func testTheWeekHasOneRowPerSessionADotPerSessionAndOneLineForTheWaitingChange() throws {
        let app = try openWeek("2031-W10")
        let notice = app.element("plan529-needs-strip")
        XCTAssertTrue(notice.waitForExistence(timeout: 20))
        XCTAssertEqual(notice.label, "1 change waiting for you")
        XCTAssertTrue(app.element("plan529-dots-2031-03-03").exists, "The seven days should carry their dots.")
        XCTAssertTrue(app.element("pf-workout-syn-ski").exists && app.element("pf-workout-syn-a").exists,
                      "Two sessions on a day are two rows.")
        XCTAssertFalse(app.element("plan529-overlap-syn-a").exists, "Two sessions on a day are not a warning.")
        attach(app, "RD01 week")
        let last = app.element("pf-workout-syn-c")
        XCTAssertTrue(reveal(last, in: app))
        attach(app, "RD01 week lower")
    }

    func testTheChangesScreenOffersTheServersTwoAnswers() throws {
        let app = try openWeek("2031-W10")
        let notice = app.element("plan529-needs-strip")
        XCTAssertTrue(notice.waitForExistence(timeout: 20))
        notice.tap()
        let add = app.element("plan529-change-accept-syn-add-1")
        XCTAssertTrue(add.waitForExistence(timeout: 15), "The proposal should be on the Changes screen.")
        XCTAssertEqual(add.label, "Add it")
        XCTAssertEqual(app.element("plan529-change-keep-syn-add-1").label, "Leave it out")
        attach(app, "RD02 changes")
    }

    func testTheCalendarShowsDotsAndTheDaysRows() throws {
        let app = try launch()
        app.openChip("Plan", "calendar")
        XCTAssertTrue(app.element("calendar-legend").waitForExistence(timeout: 30), "The grid should say what its dots mean.")
        XCTAssertTrue(app.element("calendar-item-syn-a").waitForExistence(timeout: 30), "Today's sessions should be rows.")
        attach(app, "RD03 calendar")
        XCTAssertTrue(reveal(app.element("calendar-item-syn-a"), in: app))
        attach(app, "RD03 calendar day")
    }

    func testAPlannedWorkoutShowsStepsWhatTheCoachSaysAndTheOriginalText() throws {
        let app = try openSession("2031-W10", "syn-a")
        XCTAssertEqual(app.element("plan529-session-date").label, "Mon 3 Mar \u{00B7} from your coach")
        XCTAssertTrue(app.element("plan529-repeat-1").label.hasPrefix("A \u{00B7} 5 times"), app.element("plan529-repeat-1").label)
        XCTAssertTrue(app.element("plan529-coach-says").exists)
        attach(app, "RD04 planned workout")
        let original = app.element("plan529-original")
        XCTAssertTrue(reveal(original, in: app))
        original.tap()
        XCTAssertTrue(app.element("plan529-original-text").waitForExistence(timeout: 10))
        XCTAssertTrue(reveal(app.element("plan529-sheet-move"), in: app), "Move should be its own button.")
        XCTAssertTrue(app.element("plan529-sheet-skip").exists, "Skip should be its own button.")
        attach(app, "RD04 planned workout lower")
        app.element("plan529-sheet-menu").tap()
        for title in ["Edit", "Note", "Delete"] {
            XCTAssertTrue(app.buttons[title].waitForExistence(timeout: 10), "The three dots should offer \(title).")
        }
        attach(app, "RD04 planned workout menu")
    }

    func testAStrengthWorkoutIsOneStepPerExercise() throws {
        let app = try openSession("2031-W10", "syn-str")
        XCTAssertTrue(app.element("plan529-step-0").waitForExistence(timeout: 15))
        attach(app, "RD04 strength")
        XCTAssertTrue(reveal(app.element("plan529-sheet-move"), in: app))
        attach(app, "RD04 strength lower")
    }

    func testMoveSaysWhatIsOnEachDayAndSkipSaysWhatItMeansAndOffersUndo() throws {
        let app = try openSession("2031-W10", "syn-run")
        let move = app.element("plan529-sheet-move")
        XCTAssertTrue(reveal(move, in: app))
        move.tap()
        let empty = app.element("plan529-move-day-2031-03-09")
        XCTAssertTrue(empty.waitForExistence(timeout: 15), "Move should list the week's days.")
        XCTAssertEqual(empty.label, "Sun 9. Nothing booked")
        XCTAssertEqual(app.element("plan529-move-day-2031-03-03").label, "Mon 3. Studio ski 2.1 \u{00B7} Coach A")
        XCTAssertEqual(app.element("plan529-move-day-2031-03-05").label, "Wed 5. Nothing booked", "A skipped session books nothing.")
        empty.tap()
        XCTAssertEqual(app.element("plan529-move-go").label, "Move to Sun 9")
        attach(app, "RD05 move")
        app.element("plan529-move-cancel").tap()
        let skip = app.element("plan529-sheet-skip")
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        XCTAssertTrue(reveal(skip, in: app))
        skip.tap()
        XCTAssertTrue(app.element("plan529-skip-meaning").waitForExistence(timeout: 15))
        attach(app, "RD06 skip")
        app.element("plan529-skip-go").tap()
        let result = app.element("plan529-sheet-result")
        XCTAssertTrue(result.waitForExistence(timeout: 20), "The skipped session should say so.")
        XCTAssertEqual(result.label, "Coach run skipped")
        XCTAssertTrue(app.element("plan529-sheet-undo").exists)
        attach(app, "RD07 skipped with undo")
        app.element("plan529-sheet-undo").tap()
        XCTAssertTrue(result.waitForNonExistence(timeout: 20), "Undo should take the line away.")
    }

    func testTheFinishedWeekIsTheHoursDoneAndATickedRowPerSession() throws {
        let app = try openWeek("2031-W09")
        XCTAssertTrue(app.element("plan529-week-done").waitForExistence(timeout: 20))
        XCTAssertTrue(app.element("pf-workout-syn-d1").exists)
        attach(app, "RD09 finished week")
    }

    func testAFinishedRunShowsItsReport() throws {
        let app = try openSession("2031-W09", "syn-d1")
        XCTAssertTrue(app.element("pf-report-headline").waitForExistence(timeout: 20), "The report should lead with its result.")
        XCTAssertTrue(app.element("pf-report-check-0").exists)
        XCTAssertTrue(app.element("pf-report-truecoach").exists, "A value read from TrueCoach should show with the results.")
        attachPages(app, "RD08 report", until: app.element("plan529-sheet-note"))
        for block in ["results", "target", "pieces", "heart", "form", "recovery", "load", "gaps"] {
            XCTAssertTrue(app.element("pf-report-\(block)").exists, "The report should draw \(block).")
        }
        for box in ["result", "heart", "form", "recovery"] {
            XCTAssertTrue(app.element("pf-report-meaning-\(box)").exists, "The \(box) box should be there.")
        }
        let edit = app.element("plan529-sheet-describe")
        XCTAssertTrue(reveal(edit, in: app), "A finished workout should keep Edit under its report.")
        edit.tap()
        XCTAssertTrue(reveal(app.element("plan544-effort-save"), in: app), "Edit should hold how hard and how long.")
        XCTAssertFalse(app.element("plan529-edit-swap").exists, "A finished workout is not swapped.")
        XCTAssertFalse(app.element("plan529-edit-optional").exists, "A finished workout is not made optional.")
        attach(app, "RD14 edit a finished workout")
    }

    /// ··· then Edit on a planned workout.
    private func openEdit(_ app: XCUIApplication) {
        let menu = app.element("plan529-sheet-menu")
        XCTAssertTrue(reveal(menu, in: app), "The session should have its three dots.")
        menu.tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 10), "The three dots should offer Edit.")
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.element("plan529-describe").waitForExistence(timeout: 15), "The Edit sheet should open.")
    }

    func testTheEditSheetHoldsHowHardTheSwapAndMakeOptional() throws {
        let app = try openSession("2031-W10", "syn-a")
        openEdit(app)
        let optional = app.element("plan529-edit-optional")
        XCTAssertTrue(reveal(optional, in: app), "A session that is not required can be made optional.")
        XCTAssertEqual(optional.label, "Make optional")
        XCTAssertTrue(app.element("plan544-effort-save").exists, "How hard and how long should be in Edit.")
        XCTAssertTrue(app.element("plan529-edit-swap").exists, "Swap should be in Edit.")
        attach(app, "RD15 edit options")
        optional.tap()
        XCTAssertTrue(app.element("plan529-edit-optional-result").waitForExistence(timeout: 20), "The change should be said.")
        let swap = app.element("plan529-edit-swap")
        XCTAssertTrue(reveal(swap, in: app))
        swap.tap()
        XCTAssertTrue(app.element("plan529-swap-kind-hyrox").waitForExistence(timeout: 15), "Swap should offer the workout kinds.")
        attach(app, "RD15 swap from edit")
    }

    func testARequiredCoachSessionOffersNoDeleteAndNoMakeOptional() throws {
        let app = try openSession("2031-W10", "syn-c")
        let menu = app.element("plan529-sheet-menu")
        XCTAssertTrue(reveal(menu, in: app))
        menu.tap()
        XCTAssertTrue(app.buttons["Note"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Delete"].exists, "A required coach session is removed by Skip, not Delete.")
        attach(app, "RD16 required session menu")
        app.buttons["Edit"].tap()
        let swap = app.element("plan529-edit-swap")
        XCTAssertTrue(reveal(swap, in: app), "A required session can still be swapped.")
        XCTAssertFalse(app.element("plan529-edit-optional").exists, "A required session is not offered Make optional.")
        attach(app, "RD16 required session edit")
    }

    func testASkippedCoachSessionSaysSkippedAndOffersMoveOnly() throws {
        let app = try openSession("2031-W10", "syn-skip")
        XCTAssertTrue(app.element("plan529-session-state").waitForExistence(timeout: 15), "The screen should say its state.")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Skipped")).firstMatch.exists)
        let move = app.element("plan529-sheet-move")
        XCTAssertTrue(reveal(move, in: app), "A skipped session can still be moved.")
        XCTAssertFalse(app.element("plan529-sheet-skip").exists, "A skipped session is not offered Skip again.")
        attach(app, "RD17 skipped session")
    }

    func testNotNowPutsOneQuestionCardAwayAndLeavesTheChangesScreen() throws {
        let app = try launch(open: "week:2031-W10", withRequiredQuestion: true)
        app.openTab("Plan")
        let notice = app.element("plan529-needs-strip")
        XCTAssertTrue(notice.waitForExistence(timeout: 30))
        notice.tap()
        let card = app.element("plan529-questions-90000000033")
        XCTAssertTrue(card.waitForExistence(timeout: 15), "The question should be on the Changes screen.")
        let notNow = app.element("pf-after-not-now")
        XCTAssertTrue(reveal(notNow, in: app))
        attach(app, "RD18 question card on changes")
        notNow.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 10), "Not now should put the card away.")
        XCTAssertTrue(app.element("plan529-change-accept-syn-add-1").exists, "The Changes screen should stay open.")
        attach(app, "RD18 after not now")
    }

    func testAfterAWorkoutOnlyTheMissingPaceAndTheOptionalEffortAndNoteAreAsked() throws {
        let app = try openSession("2031-W09", "syn-d2")
        let open = app.element("pf-after-open")
        XCTAssertTrue(reveal(open, in: app), "The report should offer the questions.")
        open.tap()
        XCTAssertTrue(app.element("pf-after-truecoach").waitForExistence(timeout: 20), "It should say the TrueCoach results are in.")
        let pace = app.element("plan529-q-input-row.pace_500m_s")
        XCTAssertTrue(pace.exists, "The optional row pace should have its box.")
        XCTAssertTrue(app.element("pf-after-effort-7").exists)
        XCTAssertTrue(app.element("pf-after-note").exists)
        attach(app, "RD10 after workout")
        app.element("pf-after-effort-7").tap()
        pace.tap()
        pace.typeText("2:05\n")
        let save = app.element("pf-after-save")
        XCTAssertTrue(reveal(save, in: app))
        XCTAssertTrue(save.isEnabled)
        attach(app, "RD10 after workout filled")
        save.tap()
        XCTAssertTrue(app.element("pf-after-result").waitForExistence(timeout: 20), "A saved answer should say so.")
    }

    func testARideWithoutASessionOpensItsReport() throws {
        let app = try openWeek("2031-W09")
        let row = app.element("plan529-open-\(ride)")
        XCTAssertTrue(reveal(row, in: app))
        row.tap()
        XCTAssertTrue(app.element("pf-report-heart").waitForExistence(timeout: 20))
        attach(app, "RD11 ride report")
    }

    func testAFinishedWorkoutWithoutAReportKeepsTheEarlierScreen() throws {
        let app = try openSession("2031-W09", "syn-d3")
        XCTAssertTrue(app.element("plan529-session-did").waitForExistence(timeout: 20), "Without a report the screen is as before.")
        XCTAssertFalse(app.element("pf-report").exists)
        attach(app, "RD12 no report")
    }
}
