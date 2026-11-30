import XCTest

/// Build 529, Plan > Week: the coming week as one row per session (W1), the session screen (W2), a change opened (W3), Change today (W4)
/// and a finished week as its report (R1). Fixture-backed (`Fixtures529/week.json` over the contract examples): the weeks are
/// 2026-W46 (finished, the report), 2026-W47 (coming, three changes) and 2026-W48 (coming). `-Plan529Open` opens a week or a sheet.
final class Plan529WeekUITests: XCTestCase {
    private func launch(open target: String) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--demo-seed", "-theme.appearance", "dark", "-PaceForgeFixture", "-Plan529Open", target])
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic fixture should be bundled with the UI tests.")
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        dumpHierarchyOnFailure(app)
        return app
    }

    /// The Week chip on a given week.
    private func launchWeek(_ week: String) throws -> XCUIApplication {
        let app = try launch(open: "week:\(week)")
        app.openTab("Plan")
        XCTAssertTrue(app.element("plan529-week-label").waitForExistence(timeout: 30), "The Week page should show its week.")
        return app
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// Scrolls until the element can be tapped and sits clear of the floating tab bar (a tap under the bar lands on whatever the bar covers),
    /// or of the keyboard when it is up: a drag that starts on the keyboard scrolls nothing. The last thing on a page cannot be dragged any
    /// higher, so an element that can be tapped and did not move is as far as it goes.
    @discardableResult
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 60) -> Bool {
        let height = app.windows.firstMatch.frame.height
        for _ in 0..<maxSwipes {
            let keyboard = app.keyboards.firstMatch
            let isTyping = keyboard.exists
            let floor = isTyping ? keyboard.frame.minY : height * 0.8
            if element.exists && element.isHittable && element.frame.minY > height * 0.15 && element.frame.maxY < floor { return true }
            let up = !element.exists || element.frame.minY > height * 0.15
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? (isTyping ? 0.45 : 0.62) : 0.35))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? (isTyping ? 0.25 : 0.40) : 0.57))
            let before = element.exists ? element.frame : nil
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
            if !isTyping, let before, element.exists, element.isHittable, abs(element.frame.minY - before.minY) < 2 { return true }
        }
        return element.exists && element.isHittable
    }

    private func text(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Opens a session from its row on the Week page and waits for its screen.
    private func openSession(_ app: XCUIApplication, _ id: String) {
        let row = app.element("pf-workout-\(id)")
        XCTAssertTrue(reveal(row, in: app), "The session \(id) should be a row on the Week page.")
        row.tap()
        XCTAssertTrue(app.element("plan529-session-title").waitForExistence(timeout: 30), "The session screen should open.")
    }

    /// Opens Week notes (the strip of the seven days, the hours, the coach's week and the changes live there since build 543).
    private func openWeekNotes(_ app: XCUIApplication) {
        let notes = app.element("plan529-week-notes")
        XCTAssertTrue(reveal(notes, in: app), "The week should offer its Week notes.")
        notes.tap()
        XCTAssertTrue(app.element("plan529-notes").waitForExistence(timeout: 15), "Week notes should open.")
    }

    // MARK: W1

    func testComingWeekShowsTheSeasonPlaceTheWhyTheStripAndTheHoursUnderWeekNotes() throws {
        let app = try launchWeek("2026-W47")
        XCTAssertEqual(app.element("plan529-week-label").label, "Week 47 \u{00B7} 16\u{2013}22 Nov")
        attach(app, "W1 week coming")
        openWeekNotes(app)
        XCTAssertTrue(app.element("plan529-why").exists, "Week notes should say why.")
        XCTAssertTrue(app.element("plan529-strip-day-2026-11-17").exists, "The seven days should show at once.")
        XCTAssertTrue(reveal(app.element("plan529-hours-title"), in: app), "The hours should show as one bar.")
    }

    func testEveryWorkoutIsOneRowAndItsWhyHowHardAndBadMorningLineAreOnItsScreen() throws {
        let app = try launchWeek("2026-W47")
        let row = app.element("pf-workout-448dbb84")
        XCTAssertTrue(reveal(row, in: app), "The Wednesday class should have a row.")
        XCTAssertTrue(row.label.lowercased().contains("wednesday"), "The row should read as one sentence starting with the day: \(row.label)")
        attach(app, "W1 week coming workout rows")
        row.tap()
        XCTAssertTrue(app.element("plan529-session-title").waitForExistence(timeout: 30))
        let why = app.element("plan529-session-why-toggle")
        XCTAssertTrue(reveal(why, in: app), "The session screen should hold why it is in the plan.")
        why.tap()
        for label in ["Why this session", "How hard", "If you wake up red"] {
            XCTAssertTrue(text(app, label).waitForExistence(timeout: 5), "The session screen should carry the \(label) line one tap down.")
        }
    }

    func testThePlusButtonOffersToPlanAWorkoutOrLogWhatIDid() throws {
        let app = try launchWeek("2026-W47")
        let add = app.element("plan529-add")
        XCTAssertTrue(add.waitForExistence(timeout: 15), "The week should have one plus button.")
        add.tap()
        XCTAssertTrue(app.element("plan529-add-plan").waitForExistence(timeout: 15), "It should offer Plan a workout.")
        XCTAssertTrue(app.element("plan529-add-log").exists, "It should offer Log what I did.")
        app.element("plan529-add-plan").tap()
        XCTAssertTrue(app.element("plan529-addsheet").waitForExistence(timeout: 15), "Plan a workout should open its form.")
    }

    func testChangesWaitingCanBeAcceptedAllAtOnce() throws {
        let app = try launchWeek("2026-W47")
        let strip = app.element("plan529-needs-strip")
        XCTAssertTrue(strip.waitForExistence(timeout: 15), "Changes waiting should show in the needs-you strip.")
        strip.tap()
        let all = app.element("plan529-accept-all")
        XCTAssertTrue(reveal(all, in: app), "Three changes should offer Accept all 3.")
        XCTAssertEqual(all.label, "Accept all 3")
        all.tap()
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        XCTAssertFalse(app.element("plan529-changes-failed").waitForExistence(timeout: 3), "The server took the answers.")
    }

    func testTellTheCoachRunsTheChangeMyPlanJob() throws {
        let app = try launchWeek("2026-W47")
        openWeekNotes(app)
        let input = app.element("plan529-tell-input")
        XCTAssertTrue(reveal(input, in: app), "The coach field should be under Week notes.")
        input.tap()
        input.typeText("Move Thursday to Friday")
        app.element("plan529-tell-send").tap()
        XCTAssertTrue(app.element("plan529-tell-reply").waitForExistence(timeout: 20), "The coach's answer should show.")
    }

    // MARK: Arrows and R1

    func testArrowsMoveToTheFinishedWeekAndItsReport() throws {
        let app = try launchWeek("2026-W47")
        // The page under the arrows loads after the arrows draw; an arrow tapped while it swaps in is lost.
        XCTAssertTrue(app.element("plan529-week-notes").waitForExistence(timeout: 30), "The week should have loaded.")
        app.element("plan529-week-prev").tap()
        XCTAssertTrue(app.element("plan529-verdict").waitForExistence(timeout: 20), "A finished week should be its report.")
        XCTAssertEqual(app.element("plan529-week-label").label, "Week 46 \u{00B7} 9\u{2013}15 Nov")
        XCTAssertTrue(app.element("plan529-verdict").label.hasPrefix("Two races in four days"), "The verdict leads with the races.")
        XCTAssertTrue(app.element("plan529-story").exists, "The story should sit under the verdict.")
        XCTAssertTrue(app.element("plan529-insight-0").exists, "The insights should sit under the story.")
        attach(app, "R1 week report")
    }

    func testReportListsRacesAndOpensTheResultsSheet() throws {
        let app = try launchWeek("2026-W46")
        app.openSection("week-sessions")
        let race = app.element("plan529-race-9100000001")
        XCTAssertTrue(reveal(race, in: app), "The report should list the doubles race.")
        race.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 20), "A race should open the results sheet.")
    }

    func testReportShowsEachDevicesNightsInItsOwnChart() throws {
        let app = try launchWeek("2026-W46")
        app.openSection("week-sessions")
        XCTAssertTrue(reveal(app.element("plan529-nights-title-whoop"), in: app), "WHOOP's nights should have a chart.")
        XCTAssertTrue(reveal(app.element("plan529-nights-title-garmin"), in: app), "Garmin's nights should have their own chart.")
        attach(app, "R1 week report nights")
    }

    func testReportEndsInTheDecisionForNextWeek() throws {
        let app = try launchWeek("2026-W46")
        app.openSection("week-change")
        let look = app.element("plan529-look-next")
        XCTAssertTrue(reveal(look, in: app), "The report should end with the decision for next week.")
        XCTAssertTrue(app.element("plan529-accept-next").exists, "Accept next week should be offered while changes wait.")
        look.tap()
        XCTAssertTrue(app.element("plan529-week-notes").waitForExistence(timeout: 20), "Open the plan should open next week.")
        XCTAssertEqual(app.element("plan529-week-label").label, "Week 47 \u{00B7} 16\u{2013}22 Nov")
        XCTAssertTrue(app.element("plan529-week-label").isHittable, "The next week should open at its top, on screen.")
        attach(app, "R1 next week opened from the report")
    }

    func testReportLinksToTheWeeklyReadingScreen() throws {
        let app = try launchWeek("2026-W46")
        app.openSection("week-experts")
        let link = app.element("plan529-link-experts")
        XCTAssertTrue(reveal(link, in: app), "The expert reading should be one tap away.")
        link.tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15), "The weekly reading screen should open.")
    }

    // MARK: W2, W3, W4

    func testSessionScreenHasMoveSkipAndTheThreeDots() throws {
        let app = try launch(open: "session:2026-W47:448dbb84")
        app.openTab("Plan")
        XCTAssertTrue(app.element("plan529-session-title").waitForExistence(timeout: 30), "The session screen should load its session.")
        for control in ["move", "skip", "menu"] {
            XCTAssertTrue(app.element("plan529-sheet-\(control)").exists, "The screen should offer \(control).")
        }
        XCTAssertTrue(app.element("plan529-session-notes").exists || reveal(app.element("plan529-session-notes"), in: app),
                      "The notes for the Coach should be on the screen of an earlier server's session.")
        attach(app, "W2 session screen")
    }

    func testTheThreeDotsHoldEditAndNoteAndNoDeleteTheServerDoesNotOffer() throws {
        let app = try launch(open: "session:2026-W47:448dbb84")
        app.openTab("Plan")
        XCTAssertTrue(app.element("plan529-session-title").waitForExistence(timeout: 30))
        app.element("plan529-sheet-menu").tap()
        for title in ["Edit", "Note"] {
            XCTAssertTrue(app.buttons[title].waitForExistence(timeout: 10), "The three dots should offer \(title).")
        }
        XCTAssertFalse(app.buttons["Delete"].exists, "This session's document offers no delete.")
    }

    func testSessionScreenShowsATextReplacementComposer() throws {
        let app = try launch(open: "session:2026-W47:448dbb84")
        app.openTab("Plan")
        XCTAssertTrue(app.element("plan529-session-title").waitForExistence(timeout: 30))
        let toggle = app.element("plan529-session-words-toggle")
        XCTAssertTrue(reveal(toggle, in: app), "A planned workout should offer to be changed in plain text.")
        toggle.tap()
        let input = app.element("plan529-session-text-edit-input")
        let send = app.element("plan529-session-text-edit-send")
        XCTAssertTrue(reveal(input, in: app), "A planned workout should be editable in plain text from its own screen.")
        XCTAssertTrue(reveal(send, in: app))
        XCTAssertFalse(send.isEnabled, "The coach request should stay disabled until text is entered.")
        input.tap()
        input.typeText("40 minutes easy with 6 relaxed strides")
        XCTAssertTrue(reveal(send, in: app))
        XCTAssertTrue(send.isEnabled, "The athlete should be able to submit the text change to Coach.")
        app.terminate()
    }

    func testSessionScreenSubmitsTheTextReplacementToCoach() throws {
        let app = try launch(open: "session:2026-W47:448dbb84")
        app.openTab("Plan")
        XCTAssertTrue(app.element("plan529-session-title").waitForExistence(timeout: 30))
        let toggle = app.element("plan529-session-words-toggle")
        XCTAssertTrue(reveal(toggle, in: app))
        toggle.tap()
        let input = app.element("plan529-session-text-edit-input")
        let send = app.element("plan529-session-text-edit-send")
        XCTAssertTrue(reveal(input, in: app))
        input.tap()
        input.typeText("40 minutes easy with 6 relaxed strides")
        XCTAssertTrue(reveal(send, in: app))
        send.tap()
        let status = app.element("plan529-session-text-edit-status")
        XCTAssertTrue(status.waitForExistence(timeout: 10), "The app should acknowledge that Coach received the edit request.")
        XCTAssertTrue(status.label.contains("Sent"), status.label)
        app.terminate()
    }

    func testChangeSheetShowsBeforeAfterAndTheThreeAnswers() throws {
        let app = try launch(open: "change:0dfc53f2")
        app.openTab("Plan")
        XCTAssertTrue(app.element("plan529-change-before").waitForExistence(timeout: 30), "The change should show what is now.")
        XCTAssertTrue(app.element("plan529-change-after").exists, "The change should show what is proposed.")
        XCTAssertTrue(text(app, "What the data says").exists, "The data should show.")
        XCTAssertTrue(text(app, "If you keep it").exists, "What keeping it means should show.")
        XCTAssertTrue(app.element("plan529-change-accept").exists, "Accept should be offered.")
        attach(app, "W3 change sheet")
    }

    func testChangeTodayHoldsAdjustTodayEasyModeNigglesAndSayIt() throws {
        let app = try launch(open: "change-today")
        app.openTab("Plan")
        XCTAssertTrue(app.element("plan529-change-today").waitForExistence(timeout: 30), "Change today should open.")
        XCTAssertTrue(app.element("pf-adjust-tired").exists, "Tired should be there.")
        XCTAssertTrue(app.element("pf-adjust-45").exists, "Short on time should offer 45 minutes.")
        XCTAssertTrue(reveal(app.element("pf-easy-card"), in: app), "The easy mode that is on should show its card.")
        XCTAssertTrue(reveal(app.element("pf-niggle-site-knee"), in: app), "Something hurts should list the areas.")
        XCTAssertTrue(app.element("pf-niggle-resolve-a1b2c3d4").exists, "An open niggle should offer Resolved.")
        XCTAssertTrue(reveal(app.element("plan529-say-input"), in: app), "Or say it should hold the coach field.")
        attach(app, "W4 change today")
    }

    func testTiredAdjustsTodayAndSaysWhatItDid() throws {
        let app = try launch(open: "change-today")
        app.openTab("Plan")
        let tired = app.element("pf-adjust-tired")
        XCTAssertTrue(tired.waitForExistence(timeout: 30))
        tired.tap()
        XCTAssertTrue(app.element("pf-adjust-result").waitForExistence(timeout: 20), "The sheet should say what it did.")
    }

    // MARK: W5

    /// ··· then Edit, then Swap for another workout.
    private func openSwapFromEdit(_ app: XCUIApplication) {
        let menu = app.element("plan529-sheet-menu")
        XCTAssertTrue(menu.waitForExistence(timeout: 15), "The session should have its three dots.")
        menu.tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 10), "The three dots should offer Edit.")
        app.buttons["Edit"].tap()
        let swap = app.element("plan529-edit-swap")
        XCTAssertTrue(reveal(swap, in: app), "Edit should offer Swap for another workout.")
        swap.tap()
    }

    func testChangeWorkoutBuildsARunAndOpensItAsAChange() throws {
        let app = try launchWeek("2026-W48")
        openSession(app, "448dbb84")
        openSwapFromEdit(app)
        XCTAssertTrue(app.element("plan529-swap-ask").waitForExistence(timeout: 15), "The picker should open.")
        XCTAssertTrue(app.element("plan529-swap-kind-hyrox").exists, "HYROX conditioning should be a choice.")
        XCTAssertTrue(app.element("plan529-swap-kind-strength").exists, "Strength should be a choice.")
        XCTAssertTrue(app.element("plan529-swap-kind-bike").exists, "Cycling should be a choice.")
        app.element("plan529-swap-kind-run").tap()
        app.element("plan529-swap-len-30").tap()
        attach(app, "W5 change workout")
        app.element("plan529-swap-ask").tap()
        XCTAssertTrue(app.element("plan529-change-built-title").waitForExistence(timeout: 30), "The built workout should show as a change.")
        XCTAssertTrue(app.element("plan529-change-warning").exists, "A rule the swap breaks should be a warning.")
        XCTAssertTrue(app.element("plan529-change-again").exists, "Try another should be offered.")
        attach(app, "W5 change workout result")
        app.element("plan529-change-keep").tap()
        XCTAssertTrue(app.element("plan529-change-keep").waitForNonExistence(timeout: 10), "Keep the original should close the sheet.")
    }

    func testTryAnotherAsksAgainForTheSameWorkout() throws {
        let app = try launchWeek("2026-W48")
        openSession(app, "448dbb84")
        openSwapFromEdit(app)
        XCTAssertTrue(app.element("plan529-swap-kind-run").waitForExistence(timeout: 15))
        app.element("plan529-swap-kind-run").tap()
        app.element("plan529-swap-ask").tap()
        let again = app.element("plan529-change-again")
        XCTAssertTrue(again.waitForExistence(timeout: 30))
        again.tap()
        XCTAssertTrue(app.element("plan529-change-built-title").waitForExistence(timeout: 30), "Another variant should come back as a change.")
    }

    // MARK: Review fixes (F1, F2, F7)

    func testSkippingASessionAsksFirstAndSaysSo() throws {
        let app = try launchWeek("2026-W47")
        openSession(app, "c10def6f")
        let skip = app.element("plan529-sheet-skip")
        XCTAssertTrue(reveal(skip, in: app), "Skip should be a button on the session.")
        skip.tap()
        let confirm = app.element("plan529-skip-go")
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "Skip should ask first.")
        confirm.tap()
        XCTAssertTrue(app.element("plan529-sheet-result").waitForExistence(timeout: 20), "The skipped session should say so.")
    }

    func testTheCurrentWeekSaysHowFarItIs() throws {
        let app = try launch(open: "chip:week")
        app.openTab("Plan")
        let line = app.element("plan529-progress")
        XCTAssertTrue(line.waitForExistence(timeout: 30), "The current week should carry a progress line.")
        XCTAssertTrue(line.label.hasPrefix("2 of 7 done"), "It should count the week's own sessions: \(line.label)")
    }

    func testAFinishedWeekWithoutAReportSaysHowItWentAndOffersNoMoveOrSkip() throws {
        let app = try launchWeek("2026-W45")
        XCTAssertTrue(app.element("plan529-progress").label.hasPrefix("5 of 5 done"), "A finished week should say how it went.")
        XCTAssertFalse(app.element("plan529-add-2026-11-02").exists, "A rest day in the past should not offer to add a workout.")
        XCTAssertFalse(app.element("plan529-overlap-s-mon").exists, "A finished week should not offer to move or skip a session.")
    }
}
