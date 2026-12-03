import XCTest

/// Build 530, APP-2: the overview card (3a morning, 5d top evening) and the My Journal card (5a) on Today. It runs on the synthetic fixture
/// (its day is 2030-03-13) with `zzz-530-today.json` merged in. The phone picks the card by the clock, so each test forces the phase the
/// way the bookend row's clock is forced (`-PaceForgeMorning` / `-PaceForgeEvening`). Today's lower half is lazy: an element exists only
/// near the screen, so the tests scroll to each one. Screenshot names start with the screen code.
final class TodayCards530UITests: XCTestCase {
    private func launch(extra: [String] = [], journal: [String: Any]? = nil) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--demo-seed", "-theme.appearance", "dark", "-PaceForgeFixture"])
        app.launchArguments.append(contentsOf: extra)
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic fixture should be bundled with the UI tests.")
        var fixture = try Fixtures529.merged(Data(contentsOf: url))
        if let journal {
            var files = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(fixture.utf8)) as? [String: Any])
            files["data/journal-view.json"] = journal
            fixture = String(decoding: try JSONSerialization.data(withJSONObject: files), as: UTF8.self)
        }
        app.launchEnvironment["PF_FIXTURE_JSON"] = fixture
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

    private func isOnScreen(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        return !frame.isEmpty && frame.midY > 120 && frame.midY < app.frame.height * 0.85
    }

    @discardableResult
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 16) -> Bool {
        for _ in 0..<(maxSwipes * 2) {
            if isOnScreen(element, in: app) { return true }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        return isOnScreen(element, in: app)
    }

    private func waitForToday(_ app: XCUIApplication) {
        XCTAssertTrue(app.element("today-six-rings").waitForExistence(timeout: 30), "Today should be up.")
    }

    /// Scrolls to each id in turn (top to bottom) and returns the ones that were found.
    private func revealAll(_ ids: [String], in app: XCUIApplication) -> Set<String> {
        var found: Set<String> = []
        for id in ids where reveal(app.element(id), in: app) { found.insert(id) }
        return found
    }

    // MARK: 3a, the morning card

    func testMorningCardShowsTheVerdictBothDevicesTheEightMorningTrendTheReadingAndThreeRows() throws {
        let app = try launch(extra: ["-PaceForgeMorning"])
        waitForToday(app)
        let ids = ["today-overview-morning", "today-overview-verdict", "today-overview-device-WHOOP", "today-overview-device-Garmin",
                   "today-overview-trend-WHOOP", "today-overview-trend-Garmin", "today-overview-reading",
                   "today-overview-row-Today", "today-overview-row-Tonight", "today-overview-row-Tomorrow"]
        let found = revealAll(ids, in: app)
        for id in ids { XCTAssertTrue(found.contains(id), "The morning card should show \(id).") }
        XCTAssertTrue(app.element("today-overview-trend-WHOOP").label.contains("last 8 mornings"), "The trend should cover eight mornings.")
        XCTAssertFalse(app.element("today-overview-evening").exists, "The evening card should not show with the morning card.")
        attach(app, "3a morning card")
    }

    // MARK: 5d (top), the evening card

    func testEveningPhaseShowsTheEveningCardAndNotTheMorningCard() throws {
        let app = try launch(extra: ["-PaceForgeEvening"])
        waitForToday(app)
        let ids = ["today-overview-evening", "today-overview-verdict", "today-overview-against-plan", "today-overview-moved",
                   "today-overview-found", "today-overview-tonight"]
        let found = revealAll(ids, in: app)
        for id in ids { XCTAssertTrue(found.contains(id), "The evening card should show \(id).") }
        XCTAssertFalse(app.element("today-overview-morning").exists, "The morning card should not show with the evening card.")
        attach(app, "5d-top evening card")
    }

    // MARK: 5a, My Journal

    /// Made-up questions no other test answers, so the counts are the same whatever ran before.
    private func journal(morning: String, afternoon: String, prefix: String = "Synthetic row") -> [String: Any] {
        func question(_ key: String, _ window: String) -> [String: Any] {
            ["key": key, "label": key, "prompt": key, "kind": "yes_no", "window": window,
             "about": window == "morning" ? "yesterday" : "today"]
        }
        return ["as_of": "2030-03-13",
                "list": [question("\(prefix) one?", "morning"), question("\(prefix) two?", "morning"),
                         question("\(prefix) three?", "afternoon")],
                "prompts": [["window": "morning", "state": morning, "open": 2], ["window": "afternoon", "state": afternoon, "open": 1]]]
    }

    func testTodayShowsOneRowForTheOpenWindowOnly() throws {
        let app = try launch(journal: journal(morning: "due", afternoon: "waiting"))
        waitForToday(app)
        app.openChip("Health", "day")
        let row = app.element("today-journal-fill")
        XCTAssertTrue(reveal(row, in: app), "Today should offer the open window.")
        XCTAssertEqual(row.label, "Morning \u{00B7} 2 questions \u{00B7} 1 tap to fill out")
        XCTAssertFalse(app.element("today-journal-week").exists, "Today's card is the row only.")
        XCTAssertFalse(app.element("pf530-journal-row-Synthetic row one?").exists, "No question is inline on Today.")
        XCTAssertFalse(app.element("today-journal-missed-morning").exists, "Nothing is missed.")
        attach(app, "Journal Today one row")
        row.tap()
        XCTAssertTrue(app.element("pf530-journal-morning").waitForExistence(timeout: 20), "The row should open the questions in a sheet.")
        XCTAssertTrue(app.element("today-journal-sheet-done").exists, "The sheet should offer Done.")
    }

    func testAnAnswerTappedInTodaysSheetIsKeptWhenTheSheetIsSwipedAway() throws {
        let app = try launch(journal: journal(morning: "due", afternoon: "waiting", prefix: "Synthetic kept"))
        waitForToday(app)
        app.openChip("Health", "day")
        let row = app.element("today-journal-fill")
        XCTAssertTrue(reveal(row, in: app), "Today should offer the open window.")
        row.tap()
        let yes = app.element("pf530-journal-yes-Synthetic kept one?")
        XCTAssertTrue(yes.waitForExistence(timeout: 20), "The sheet should ask the question.")
        yes.tap()
        let sheet = app.element("pf530-journal-morning")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.12))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.95)))
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: sheet)
        waitForExpectations(timeout: 20)
        expectation(for: NSPredicate(format: "label == %@", "Morning \u{00B7} 1 question \u{00B7} 1 tap to fill out"), evaluatedWith: row)
        waitForExpectations(timeout: 20)
        row.tap()
        XCTAssertTrue(yes.waitForExistence(timeout: 20), "The sheet should open again.")
        expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: yes)
        waitForExpectations(timeout: 20)
        attach(app, "Journal Today sheet reopened, answer kept")
    }

    // MARK: The day graph under the card

    private func openDayGraph() throws -> (app: XCUIApplication, graph: XCUIElement) {
        let app = try launch(extra: ["-PaceForgeMorning"])
        waitForToday(app)
        app.openChip("Health", "day")
        let graph = app.element("myday-strip")
        XCTAssertTrue(graph.waitForExistence(timeout: 30), "My Day should draw its graph.")
        return (app, graph)
    }

    func testASwipeStartingOnTheDayGraphScrollsToday() throws {
        let (app, graph) = try openDayGraph()
        let top = graph.frame.minY
        graph.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            .press(forDuration: 0.05, thenDragTo: graph.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.8)),
                   withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertLessThan(graph.frame.minY, top - 50, "A vertical swipe on the graph should scroll the page.")
        attach(app, "Day graph swiped up")
    }

    func testASidewaysDragOnTheDayGraphStillScrubs() throws {
        let (app, graph) = try openDayGraph()
        let before = app.element("myday-readout").label
        graph.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4))
            .press(forDuration: 0.05, thenDragTo: graph.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.4)))
        let readout = app.element("myday-readout")
        for _ in 0..<8 where !isOnScreen(readout, in: app) { app.swipeDown() }
        XCTAssertNotEqual(readout.label, before, "A sideways drag should name the time under the finger.")
        attach(app, "Day graph scrubbed")
    }

    func testAMissedMorningFoldsToOneLineOnceTheNextWindowOpens() throws {
        let app = try launch(journal: journal(morning: "missed", afternoon: "due"))
        waitForToday(app)
        app.openChip("Health", "day")
        let missed = app.element("today-journal-missed-morning")
        XCTAssertTrue(reveal(missed, in: app), "The missed morning should be one line.")
        XCTAssertEqual(missed.label, "Morning missed \u{00B7} answer anyway")
        XCTAssertEqual(app.element("today-journal-fill").label, "Afternoon \u{00B7} 1 question \u{00B7} 1 tap to fill out")
        attach(app, "Journal Today missed morning line")
        missed.tap()
        XCTAssertTrue(app.element("pf530-journal-morning").waitForExistence(timeout: 20), "A missed window can still be answered.")
    }

    func testMyJournalCardShowsTheWeekRowTheLineAndItsButtons() throws {
        let app = try launch(extra: ["-PaceForgeMorning"])
        waitForToday(app)
        app.openChip("Health", "journal")
        let card = app.element("today-journal")
        XCTAssertTrue(reveal(card, in: app), "Health > Journal should show the My Journal card.")
        let line = app.element("today-journal-line")
        XCTAssertTrue(line.waitForExistence(timeout: 20), "The card should say what the devices answered and what is left for you.")
        XCTAssertTrue(line.label.contains("About Tuesday: 7 answered by your devices, 5 questions for you."), "The line was: \(line.label)")
        let ids = ["today-journal-week", "today-journal-fill", "today-journal-insights"]
        let found = revealAll(ids, in: app)
        for id in ids { XCTAssertTrue(found.contains(id), "The journal card should show \(id).") }
        XCTAssertTrue(app.element("today-journal-day-0").exists, "The week row should have today's cell.")
        let cards = app.descendants(matching: .any).matching(identifier: "today-journal")
        XCTAssertEqual(cards.count, 1, "There should be one journal card.")
        XCTAssertFalse(app.element("today-journal-logged").exists, "The old folded journal row should not show next to My Journal.")
        attach(app, "5a my journal card")
    }

    func testMyJournalButtonsOpenTheirRoutes() throws {
        let app = try launch(extra: ["-PaceForgeMorning"])
        waitForToday(app)
        app.openChip("Health", "day")
        let fill = app.element("today-journal-fill")
        XCTAssertTrue(reveal(fill, in: app), "Health > Day should show Fill out.")
        fill.tap()
        XCTAssertTrue(app.element("pf530-journal-morning").waitForExistence(timeout: 20), "Fill out should open the morning questions.")
    }

    // MARK: Order

    /// Build 554: WHOOP's Home puts its written card directly under the dials, ahead of the day graph and the call, so the
    /// overview card moved there too; the Health tile is still the last block of Today. Each id is noted where the scroll
    /// first meets it (the step, then the height on screen); an element met in a later step lies lower on the page. (The
    /// Stress tile gives way to the Stress Monitor chart when PaceForge is set up, so the Health tile stands for the tiles.)
    func testTheRingsAndTheOverviewCardComeBeforeTheDayGraphTheCallAndTheTilesInTheScrollOrder() throws {
        let app = try launch(extra: ["-PaceForgeMorning"])
        waitForToday(app)
        let ids = ["today-six-rings", "today-overview-morning", "today-daygraph", "pf-today-card-the-call", "look-health-tile"]
        var first: [String: (step: Int, y: CGFloat)] = [:]
        func note(_ step: Int) {
            for id in ids where first[id] == nil {
                let element = app.element(id)
                if element.exists, !element.frame.isEmpty { first[id] = (step, element.frame.minY) }
            }
        }
        note(0)
        for step in 1...20 {
            app.swipeUp()
            note(step)
        }
        for id in ids { XCTAssertNotNil(first[id], "Today should show \(id).") }
        func isBefore(_ a: String, _ b: String) -> Bool {
            guard let x = first[a], let y = first[b] else { return false }
            return x.step < y.step || (x.step == y.step && x.y < y.y)
        }
        XCTAssertTrue(isBefore("today-six-rings", "today-overview-morning"), "The rings should come before the overview card.")
        XCTAssertTrue(isBefore("today-overview-morning", "today-daygraph"), "The overview card should come before the My Day graph.")
        XCTAssertTrue(isBefore("today-overview-morning", "pf-today-card-the-call"), "The overview card should come before the call.")
        XCTAssertTrue(isBefore("today-overview-morning", "look-health-tile"), "The Health tile should come after the overview card, at the bottom.")
    }
}
