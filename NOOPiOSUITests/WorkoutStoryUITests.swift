import XCTest

/// The one full view of a finished workout on the results sheet: the verdict with its review collapsed, what went well, the heart-rate
/// trace with the planned pieces, a list of those pieces, readouts, running technique and the strength log. A matched workout opened from
/// My Day lands on it. Synthetic fixture only (`Fixtures529/zzzz-558-workout-story.json`).
final class WorkoutStoryUITests: XCTestCase {
    private func launch(_ extra: [String] = [], myDay: Bool = false, correction: Bool = false, notesOnly: Bool = false, chartVariant: String? = nil) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--demo-seed", "-PaceForgeFixture"] + extra)
        if myDay { app.launchArguments += ["-MyDayFixture", "full", "-PaceForgeMyDayRun"] }
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic fixture should be bundled with the UI tests.")
        let merged = try Fixtures529.merged(Data(contentsOf: url))
        var files = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(merged.utf8)) as? [String: Any])
        let chartsKey = "api/workout-charts?activity_id=9000000001"
        var charts: [String: Any] = ["available": true, "activity_id": "9000000001", "revision": "Synthetic-before",
            "kind": "run", "devices": ["garmin": "Garmin", "whoop": "WHOOP"],
            "hr": ["garmin": ["samples": [[0, 100], [10, 110], [20, 105]], "gap_s": 30],
                   "whoop": ["samples": [[0, 102], [10, 112], [20, 107]], "gap_s": 30]],
            "blocks": [["id": "Synthetic-block", "label": "Synthetic original chart block", "basis": "estimated", "estimated": true,
                        "garmin": ["avg": 105, "peak": 110]]]]
        if chartVariant == "detected-efforts" {
            charts["kind"] = "ski"
            charts["elapsed_s"] = 480
            var spans: [[String: Any]] = []
            for n in 1...4 {
                let t = (n - 1) * 120
                let work: [String: Any] = ["id": "effort-\(n)", "kind": "work", "rep": n, "label": "Block \(n)",
                    "basis": "hr_detected", "start_s": t, "end_s": t + 90,
                    "garmin": ["avg": 110 + n], "whoop": ["avg": 130 + n]]
                spans.append(work)
                if n < 4 {
                    spans.append(["id": "rest-\(n)", "kind": "rest", "basis": "hr_detected", "start_s": t + 90, "end_s": t + 120])
                }
            }
            charts["windows"] = spans
            charts["blocks"] = spans
            charts["hr"] = ["garmin": ["samples": (0...48).map { [$0 * 10, 110 + $0 % 12] }, "gap_s": 15],
                            "whoop": ["samples": (0...48).map { [$0 * 10, 130 + $0 % 12] }, "gap_s": 15]]
        }
        if chartVariant == "coach-from-train" || chartVariant == "coach-only" {
            let key = "api/workout-story?activity_id=9000000001"
            var story = try XCTUnwrap(files[key] as? [String: Any])
            story["coaching_status"] = "ready"
            story["coaching_units"] = [["id": "run", "name": "Steady running"]]
            let coaching: [String: Any] = [
                "summary": "Your stride held up as the run went on. You kept the same rhythm after warming up and covered almost the same ground with each step. Your heart rate rose a little at the same power. If you could still talk comfortably at the end, I’d leave your form alone.",
                "wentWell": ["Your cadence stayed steady through the closing stretch."],
                "workOn": ["Keep the first ten minutes relaxed so you can settle into an easy rhythm."],
                "nextTime": ["Choose two flat stretches at the same pace. On the second stretch, check whether you can still say a full sentence without needing an extra breath."],
                "improve": "Let the pace come to you on easy days. Save the faster turnover for your next interval session.",
                "reasoning": "You held the same power and your heart rate rose by seven beats a minute. Shorter steps would have given me a reason to check for fatigue. Here your steps stayed just as long.",
                "comparison": "Use this run as a reference. Next time, compare the same part of the route after the warm-up.",
                "exercise_assessments": [["id": "run", "verdict": "maintained",
                    "assessment": "Your rhythm barely changed between the two stretches. You took one extra step a minute late in the run without losing length."]]
            ]
            story["reading"] = ["structured": coaching]
            story["review_assessment"] = []
            story["workout_summary"] = nil
            if chartVariant == "coach-from-train" {
                let comparisons: [[String: Any]] = [
                    ["title": "Stride", "left": "Early", "right": "Late", "rows":
                        [["Cadence · steps/min", "168", "169"], ["Stride · m", "1.02", "1.03"]]],
                    ["title": "Effort", "left": "Early", "right": "Late", "rows":
                        [["Power · W", "215", "215"], ["Heart rate · bpm", "132", "139"]]]
                ]
                story["workout_summary"] = [
                    "title": "Early and late in the run", "sport": "run", "comparisons": comparisons,
                    "note": "Typical readings from minutes 5–10 and 25–30.",
                    "rows": [["heading": "Cadence", "text": "168 → 169 steps/min"],
                             ["heading": "Stride", "text": "1.02 → 1.03 m"],
                             ["heading": "Power", "text": "215 → 215 W"],
                             ["heading": "Heart rate", "text": "132 → 139 bpm"]]
                ] as [String: Any]
            }
            files[key] = story
            if extra.contains("week:2026-W46") {
                let path = "data/plan-week/2026-W46.json"
                var week = try XCTUnwrap(files[path] as? [String: Any])
                var days = try XCTUnwrap(week["days"] as? [[String: Any]])
                var items = try XCTUnwrap(days[0]["items"] as? [[String: Any]])
                items[0]["activity_id"] = "9000000001"
                items[0]["title"] = "Easy run"
                days[0]["items"] = items
                week["days"] = days
                files[path] = week
            }
        }
        if chartVariant == "review-assessment" {
            let key = "api/workout-story?activity_id=9000000001"
            var story = try XCTUnwrap(files[key] as? [String: Any])
            story["workout_summary"] = [
                "title": "Running form", "sport": "run",
                "comparisons": [
                    ["title": "Effort", "left": "Early", "right": "Late",
                     "rows": [["Heart rate", "132", "139"]], "note": "Synthetic steady stretches."],
                    ["title": "Stride", "left": "Early", "right": "Late",
                     "rows": [["Stride · m", "1.02", "1.03"]], "note": "Synthetic step length."]
                ],
                "rows": [["heading": "Cadence", "text": "156 → 157 steps/min"]],
                "sections": [["heading": "A closer look", "text": "Synthetic stride comparison."]]
            ] as [String: Any]
            story["review_assessment"] = [
                ["heading": "Your result", "text": "Synthetic pace target met."],
                ["heading": "Next time", "text": "Repeat the same recovery."],
            ]
            files[key] = story
        }
        if chartVariant == "set-history" || chartVariant == "race-goal" {
            let key = "api/workout-story?activity_id=9000000001"
            var story = try XCTUnwrap(files[key] as? [String: Any])
            var summary: [String: Any] = [
                "title": "Synthetic outcome",
                "rows": [["heading": "Session", "text": "Completed"]],
                "verdict": [["heading": "The result", "text": "Synthetic comparison."]]
            ]
            if chartVariant == "set-history" {
                summary["sport"] = "strength"
                let lift: [String: Any] = ["name": "Press", "unit": "reps",
                    "dates": ["2025-01-02", "2025-01-09", "2025-01-16"],
                    "sets": [[8, 7, 6, 5], [9, 8, 6, 5], [10, 9, 6, 4]]]
                summary["set_history"] = [lift]
            } else {
                summary["sport"] = "race"
                summary["goal_scenario"] = ["finish": 3760, "plan": 3640, "goal": 3600,
                    "gaps": [["Running", 60]], "reference_date": "2025-01-02"] as [String: Any]
            }
            story["workout_summary"] = summary
            files[key] = story
        }
        if chartVariant == "empty-detail" {
            charts["performance"] = ["series": [], "weeks": []]
            charts["zones"] = ["time_in_zone": ["whoop": ["1": 100.0, "2": 200.0]]]
            charts["run"] = ["channels": ["cadence": ["title": "Cadence", "unit": "spm", "samples": [[0, 170], [10, 172], [20, 171]], "gap_s": 30]]]
            let key = "api/workout-story?activity_id=9000000001"
            var story = try XCTUnwrap(files[key] as? [String: Any])
            story["blocks"] = []; story["readouts"] = []; story["limits"] = []
            story["technique"] = NSNull()
            files[key] = story
        }
        if chartVariant == "compact-zones" {
            charts["elapsed_s"] = 400
            charts["windows"] = [["kind": "warmup", "label": "Warm-up", "start_s": 0, "end_s": 120, "basis": "recorded"],
                                 ["kind": "work", "label": "Work1", "start_s": 120, "end_s": 240, "basis": "recorded"],
                                 ["kind": "rest", "label": "Rest1", "start_s": 240, "end_s": 330, "basis": "recorded"],
                                 ["kind": "work", "label": "Work2", "start_s": 330, "end_s": 400, "basis": "estimated"]]
            charts["zones"] = ["time_in_zone": ["garmin": ["1": 120.0, "2": 180.0, "3": 60.0, "4": 30.0, "5": 10.0],
                                                      "whoop": ["1": 100.0, "2": 200.0, "3": 50.0, "4": 30.0, "5": 20.0]]]
        }
        if chartVariant == "early-start" {
            charts["elapsed_s"] = 4500
            charts["hr"] = ["garmin": ["samples": [[3600, 100], [4000, 110], [4499, 105]], "gap_s": 1500],
                            "whoop": ["samples": [[0, 90], [900, 110], [1800, 100], [2700, 115], [3600, 102], [4499, 107]], "gap_s": 3000]]
            charts["blocks"] = []
        }
        if chartVariant == "run" {
            charts["run"] = ["pace": ["samples": [[0, 320], [300, 300], [600, 310]], "gap_s": 900],
                             "efficiency": [["start_s": 0, "end_s": 300, "m_per_beat": 1.2], ["start_s": 300, "end_s": 600, "m_per_beat": 1.3]]]
        } else if chartVariant == "bike" {
            charts["kind"] = "bike"
            charts["bike"] = ["power": ["samples": [[0, 190], [300, 210], [600, 200]], "gap_s": 900],
                              "ftp_w": 220, "ftp_date": "2026-01-01", "caveat": "Synthetic FTP is stale; compare with caution."]
        }
        if chartVariant == "erg-progress" {
            charts["kind"] = "ski"
            charts["erg"] = ["channels": [
                "power_w": ["title": "Recorded power", "unit": "W", "averaged_s": 5, "samples": [[0, 250], [300, 270], [600, 290]], "gap_s": 900],
                "speed_m_s": ["title": "Recorded speed", "unit": "m/s", "averaged_s": 5, "samples": [[0, 4], [300, 4.5], [600, 4.2]], "gap_s": 900],
                "pace_500m_s": ["title": "Pace per 500 m", "unit": "s/500m", "samples": [[0, 125], [300, 111], [600, 119]], "gap_s": 900]]]
            charts["performance"] = ["series": [
                ["id": "power_w", "title": "Power", "unit": "W", "current": 270, "baseline": 250, "n": 5,
                 "recent": 260, "prior": 250, "recent_n": 3, "prior_n": 3,
                 "samples": [[1735689600, 240], [1736294400, 250], [1736899200, 260], [1738368000, 250], [1738972800, 260], [1739577600, 270]]]],
                "weeks": [["from": "2025-02-08T10:00", "through": "2025-02-15T10:00", "recordings": 4, "recorded_minutes": 125.5],
                          ["from": "2025-02-01T10:00", "through": "2025-02-08T10:00", "recordings": 3, "recorded_minutes": 110]]]
            let key = "api/workout-story?activity_id=9000000001"
            var story = try XCTUnwrap(files[key] as? [String: Any])
            story["review"] = ["verdict": "Synthetic erg component evaluation", "sections": [
                ["heading": "TrueCoach feedback", "text": "Your coach (synthetic): focus on steady stroke rate."],
                ["heading": "Heart-rate recovery", "text": "Synthetic Garmin 2-minute recovery is separate from interval rebound."]]]
            files[key] = story
        }
        if chartVariant == "pending-pace", var activities = files["data/activities.json"] as? [[String: Any]] {
            for index in activities.indices where String(describing: activities[index]["activity_id"] ?? "") == "9000000001" {
                activities[index]["pace_status"] = "awaiting_athlete"
                activities[index]["pace_trusted"] = false
            }
            files["data/activities.json"] = activities
        }
        if chartVariant == "pacing-review" || chartVariant == "pending-evidence" {
            let key = "api/workout-story?activity_id=9000000001"
            var story = try XCTUnwrap(files[key] as? [String: Any])
            story["shared_review"] = true
            if chartVariant == "pending-evidence" {
                story["coaching_status"] = "waiting"
                story["pending_evidence"] = "You reported higher loading on the trap bar."
            } else {
                story["coaching_status"] = "ready"
                story["coaching_units"] = [["id": "p1", "name": "Work interval"]]
                story["reading"] = ["assessment_kind": "recorded_pacing", "structured": [
                    "summary": "The pace review compares supported work paces with the written range.",
                    "wentWell": ["Athlete-reported pace stayed in range."], "workOn": [String](),
                    "nextTime": ["Follow the written pace."], "improve": "Finish with the written reserve.",
                    "reasoning": "Pace and interval timing carry separate evidence.",
                    "comparison": "Consider this a reference for a comparable run.",
                    "exercise_assessments": [["id": "p1", "verdict": "maintained",
                                              "assessment": "Athlete-reported pace was in range."]]]]
            }
            files[key] = story
        }
        if chartVariant == "health-evidence" {
            let path = "data/healthspan.json"
            var doc = try XCTUnwrap(files[path] as? [String: Any])
            var items = try XCTUnwrap(doc["items"] as? [String: Any])
            var item = try XCTUnwrap(items["healthspan"] as? [String: Any])
            var metric = try XCTUnwrap(item["metric"] as? [String: Any])
            metric["garmin_fitness_age"] = ["value": 37.6, "date": "2030-03-12"] as [String: Any]
            item["metric"] = metric
            items["healthspan"] = item
            doc["items"] = items
            files[path] = doc
        }
        if chartVariant == "running-evidence" {
            var standing = try XCTUnwrap(files["data/standing.json"] as? [String: Any])
            var domains = try XCTUnwrap(standing["domains"] as? [[String: Any]])
            let i = try XCTUnwrap(domains.firstIndex { ($0["id"] as? String) == "running" })
            domains[i]["metrics"] = [
                ["id": "run_5k", "label": "5K", "value": 1212, "unit": "time", "display": "20:12",
                 "effort_detail": "9 Mar 2030 · Treadmill · 5.00 km", "note": "Recorded on a treadmill."],
                ["id": "run_10k", "label": "10K", "value": 2541, "unit": "time", "display": "42:21",
                 "effort_detail": "5 Feb 2030 · Run · 10.04 km"]
            ] as [[String: Any]]
            standing["domains"] = domains
            files["data/standing.json"] = standing
        }
        if chartVariant?.hasPrefix("band-") == true {
            var activities = try XCTUnwrap(files["data/activities.json"] as? [[String: Any]])
            for i in activities.indices where String(describing: activities[i]["activity_id"] ?? "") == "9000000001" {
                activities[i]["activity_type"] = "indoor_cardio"
                activities[i]["name"] = "SkiErg test · 5 × 90 sec"
                activities[i]["duration_seconds"] = 900
                activities[i]["distance_meters"] = nil
            }
            files["data/activities.json"] = activities
            files["data/analyses/9000000001.md"] = "## Coach assessment\nThe five work intervals and five active recoveries lasted 7:30 each. Your rhythm stayed steady across the final two efforts."
            let key = "api/workout-story?activity_id=9000000001"
            let review = ["verdict": "You completed all five efforts at the planned duration. Each recovery lasted 90 seconds.",
                          "next": "Keep the same rhythm at the start of the next session."]
            var story: [String: Any] = ["activity_id": "9000000001", "available": true,
                                        "kind": "intervals", "elapsed_s": 900, "review": review]
            charts["kind"] = "ski"
            charts["elapsed_s"] = 900
            charts["windows"] = (0..<5).map { i -> [String: Any] in
                ["kind": "work", "id": "p\(i)", "start_s": i * 180, "end_s": i * 180 + 90, "basis": "confirmed"]
            }
            if chartVariant != "band-original" { story["whoop_supplement"] = bandTestSupplement() }
            if chartVariant == "band-waiting" { story["coaching_status"] = "awaiting_answers" }
            if chartVariant == "band-assessment" {
                story["review_assessment"] = [["heading": "Your result", "text": "Five consistent efforts."]]
            }
            files[key] = story
        }
        files[chartsKey] = charts
        if correction {
            let key = "api/workout-story?activity_id=9000000001"
            var story = try XCTUnwrap(files[key] as? [String: Any])
            let pieces: [[String: String]] = notesOnly ? [] : [["id": "p1", "label": "Main section"]]
            story["correction"] = ["activity_id": "9000000001", "revision": "synthetic-revision",
                                   "pieces": pieces, "observations": ""]
            files[key] = story
            var updatedCharts = charts
            updatedCharts["revision"] = "Synthetic-after"
            updatedCharts["blocks"] = [["id": "Synthetic-block", "label": "Synthetic corrected chart block", "basis": "confirmed",
                                        "garmin": ["avg": 108, "peak": 115]]]
            files[chartsKey + ".after-correction"] = updatedCharts
            files["api/app/job"] = ["ok": true, "job": "workout-correction", "id": "1001", "state": "done",
                                    "result": ["saved": true, "queued": true]]
            app.launchEnvironment["PF_FIXTURE_JSON"] = String(decoding: try JSONSerialization.data(withJSONObject: files), as: UTF8.self)
        } else {
            app.launchEnvironment["PF_FIXTURE_JSON"] = String(decoding: try JSONSerialization.data(withJSONObject: files), as: UTF8.self)
        }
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

    /// Stop as soon as the target is reachable. Rows above the visible area need a downward drag.
    @discardableResult
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 24) -> Bool {
        for _ in 0..<maxSwipes {
            let present = element.exists
            if present && element.isHittable { return true }
            let above = present && element.frame.midY < app.frame.midY
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? 0.3 : 0.7))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? 0.7 : 0.3))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        return element.exists && element.isHittable
    }

    private func openResults(of session: String, in app: XCUIApplication) {
        app.openChip("Plan", "week")
        let row = app.element("pf-workout-\(session)")
        XCTAssertTrue(reveal(row, in: app, maxSwipes: 60), "The finished session \(session) should be a row on the Week page.")
        row.tap()
        XCTAssertTrue(app.element("pf-results-sheet").waitForExistence(timeout: 30), "A done session should open its results.")
    }

    private func openTab(_ tab: String, in app: XCUIApplication) {
        let button = app.element("workout-tab-\(tab)")
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        for _ in 0..<18 {
            if button.isHittable { break }
            app.swipeDown()
        }
        XCTAssertTrue(button.isHittable)
        button.tap()
    }

    func testWorkoutPacingIsIdentifiedAsEvidenceReview() throws {
        let app = try launch(chartVariant: "pacing-review")
        openResults(of: "s-mon", in: app)
        XCTAssertTrue(reveal(app.staticTexts["Workout pacing"], in: app))
        XCTAssertTrue(app.element("pf-coach-assessment").exists)
        XCTAssertFalse(app.element("pf-coach-pending").exists)
    }

    func testPendingCoachShowsSourceEvidenceWithoutReadyAssessment() throws {
        let app = try launch(chartVariant: "pending-evidence")
        openResults(of: "s-mon", in: app)
        XCTAssertTrue(reveal(app.element("pf-coach-pending"), in: app))
        XCTAssertTrue(reveal(app.staticTexts["You reported higher loading on the trap bar."], in: app))
        XCTAssertFalse(app.element("pf-coach-assessment").exists)
    }

    func testEarlierSessionStartRejectsInvalidMinutesAndCanResetAndSave() throws {
        let app = try launch(correction: true, notesOnly: true)
        openResults(of: "s-mon", in: app)
        let correct = app.element("pf-workout-correction")
        XCTAssertTrue(reveal(correct, in: app))
        correct.tap()
        let minutes = app.textFields["pf-correction-minutes-before"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 10))
        minutes.tap()
        minutes.typeText("999")
        app.buttons["pf-workout-correction-save"].tap()
        XCTAssertTrue(app.staticTexts["Minutes before Garmin must be a whole number from 0 to 360."].waitForExistence(timeout: 10))
        app.buttons["Reset correction"].tap()
        XCTAssertEqual(minutes.value as? String, "0")
        attach(app, "Q Earlier-start correction after reset, synthetic")
        minutes.tap()
        minutes.typeText("60")
        app.buttons["pf-workout-correction-save"].tap()
        XCTAssertTrue(minutes.waitForNonExistence(timeout: 15))
    }

    func testPendingTreadmillPaceAndDistanceAreWithheldFromTheSummary() throws {
        let app = try launch(chartVariant: "pending-pace")
        openResults(of: "s-mon", in: app)
        let summary = app.element("pf-results-summary")
        XCTAssertTrue(summary.waitForExistence(timeout: 20))
        XCTAssertTrue(summary.staticTexts["Time"].exists)
        XCTAssertFalse(summary.staticTexts["Pace"].exists)
        XCTAssertFalse(summary.staticTexts["Distance"].exists)
        attach(app, "P Pending treadmill pace withheld, synthetic")
    }

    func testRecordedRunPaceAndEfficiencyAreShown() throws {
        let app = try launch(chartVariant: "run")
        openResults(of: "s-mon", in: app)
        openTab("execution", in: app)
        XCTAssertTrue(app.element("pf-charts-pace").waitForExistence(timeout: 20))
        XCTAssertTrue(app.element("pf-charts-efficiency").exists)
        XCTAssertTrue(reveal(app.staticTexts["Faster pace is higher. Lines break where samples are missing."], in: app))
        XCTAssertFalse(app.staticTexts["0:00/km"].exists)
        attach(app, "N1 Recorded running pace, full card, synthetic")
        XCTAssertTrue(reveal(app.staticTexts["Each five minutes: recorded speed divided by Garmin heart rate. Higher means more distance per beat."], in: app))
        attach(app, "N2 Running efficiency, full card, synthetic")
    }

    func testCyclingPowerCarriesTheFTPReferenceAndItsCaveat() throws {
        let app = try launch(chartVariant: "bike")
        openResults(of: "s-mon", in: app)
        openTab("execution", in: app)
        let power = app.element("pf-charts-bike-power")
        XCTAssertTrue(power.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Synthetic FTP is stale; compare with caution."].exists)
        XCTAssertTrue(reveal(app.staticTexts["Synthetic FTP is stale; compare with caution."], in: app))
        attach(app, "O Cycling power, FTP and caveat, full card, synthetic")
    }

    func testReportedWindowShowsTheEarlierWhoopAndLateGarminTogether() throws {
        let app = try launch(chartVariant: "early-start")
        openResults(of: "s-mon", in: app)
        openTab("execution", in: app)
        let source = app.element("pf-charts-source")
        XCTAssertTrue(source.waitForExistence(timeout: 20))
        XCTAssertTrue(reveal(source, in: app))
        source.tap()
        let both = app.buttons["Compare Garmin and WHOOP"].firstMatch
        XCTAssertTrue(both.waitForExistence(timeout: 10))
        both.tap()
        let note = app.staticTexts["A gap between the two is a disagreement, not proof either device is wrong."]
        XCTAssertTrue(reveal(note, in: app))
        attach(app, "R Full75-minute window, WHOOP from start and Garmin from60, synthetic")
    }

    func testErgPowerPaceFeedbackAndPerformanceHistoryAreVisible() throws {
        let app = try launch(chartVariant: "erg-progress")
        openResults(of: "s-mon", in: app)
        let toggle = app.element("pf-story-review-toggle")
        let reviewLabel = toggle.staticTexts["Full coach review"]
        XCTAssertTrue(reveal(reviewLabel, in: app))
        reviewLabel.tap()
        XCTAssertTrue(app.element("pf-story-review-full").waitForExistence(timeout: 10), "The review must expand before checking its sections.")
        XCTAssertEqual(toggle.value as? String, "Expanded")
        XCTAssertTrue(reveal(app.staticTexts["TrueCoach feedback"], in: app))
        XCTAssertTrue(reveal(app.staticTexts["Heart-rate recovery"], in: app))
        attach(app, "S0 Expanded TrueCoach feedback and heart-rate recovery, synthetic")
        openTab("execution", in: app)
        XCTAssertTrue(reveal(app.staticTexts["Faster pace is higher. Lines break where samples are missing."], in: app))
        attach(app, "S1 Erg pace per500m, synthetic")
        XCTAssertTrue(reveal(app.staticTexts["Recorded power is shown as a 5-second average."], in: app))
        attach(app, "S2 Erg power full channel, synthetic")
        XCTAssertTrue(reveal(app.staticTexts["Recorded speed is shown as a 5-second average."], in: app))
        attach(app, "S3 Erg speed full channel, synthetic")
        openTab("progress", in: app)
        XCTAssertTrue(reveal(app.staticTexts.matching(NSPredicate(format: "label == %@", "Matching written protocols and surface/incline only. These are differences, not proof of improvement: effort, conditions and recovery method still matter.")).firstMatch, in: app))
        XCTAssertTrue(app.element("pf-charts-progress-selector").exists)
        attach(app, "S4 Matching workout performance and28-day comparison, synthetic")
        XCTAssertTrue(reveal(app.staticTexts.matching(NSPredicate(format: "label == %@", "Equal rolling 7-day windows ending with this activity record. Recorded or reported time may omit earlier work. More training time alone is not performance improvement.")).firstMatch, in: app))
        XCTAssertTrue(app.staticTexts["125.5 minutes · 4 recordings"].exists)
        attach(app, "S5 Equal training windows, synthetic")
    }

    func testMissingOptionalContentDoesNotLeaveEmptyCards() throws {
        let app = try launch(chartVariant: "empty-detail")
        openResults(of: "s-mon", in: app)
        openTab("execution", in: app)
        XCTAssertTrue(reveal(app.element("pf-charts-hr-chart"), in: app))
        XCTAssertFalse(app.element("pf-story").exists)
        XCTAssertFalse(app.element("pf-story-technique").exists)
        XCTAssertFalse(app.element("pf-charts-progress").exists, "Empty history must not leave a placeholder card.")
        XCTAssertFalse(app.element("pf-charts-zones").exists, "WHOOP-only zones must not leave an empty Garmin card.")
        XCTAssertTrue(app.element("pf-zones").exists, "Legacy Garmin zones remain available when only WHOOP replacement zones exist.")
        let source = app.element("pf-charts-source")
        for _ in 0..<8 where !source.isHittable { app.swipeDown() }
        source.tap()
        app.buttons["Heart rate · WHOOP"].firstMatch.tap()
        XCTAssertTrue(reveal(app.element("pf-charts-zones-whoop"), in: app))
        attach(app, "Missing optional sections stay absent, WHOOP zones available, synthetic")
    }

    func testDetectedEffortsOnReviewAndExecution() throws {
        let app = try launch(chartVariant: "detected-efforts")
        openResults(of: "s-mon", in: app)
        XCTAssertFalse(app.element("pf-charts-hr-chart").exists)
        openTab("execution", in: app)
        XCTAssertTrue(reveal(app.element("pf-effort-1"), in: app))
        let source = app.element("pf-charts-source")
        XCTAssertTrue(reveal(source, in: app))
        source.tap()
        app.buttons["Compare Garmin and WHOOP"].firstMatch.tap()
        for n in 1...4 {
            app.element("pf-effort-\(n)").tap()
            let label = app.element("pf-effort-reading").label
            XCTAssertTrue(label.contains("Block \(n)"))
            XCTAssertTrue(label.contains("Garmin \(110 + n) bpm"))
            XCTAssertTrue(label.contains("WHOOP \(130 + n) bpm"))
            XCTAssertTrue(label.contains("Estimated from heart rate"))
        }
        attach(app, "Detected intervals on execution")
        openTab("review", in: app)
        XCTAssertFalse(app.element("pf-charts-hr-chart").exists)
    }

    func testCompactZonesAndOneHeartRateView() throws {
        let app = try launch(chartVariant: "compact-zones")
        openResults(of: "s-mon", in: app)
        openTab("execution", in: app)
        XCTAssertTrue(reveal(app.element("pf-charts-hr-chart"), in: app))
        XCTAssertLessThan(app.element("pf-charts-card").frame.minY, app.element("pf-story").frame.minY, "The primary HR chart leads the section list, matching the web view.")
        XCTAssertFalse(app.element("pf-story-hr-chart").exists)
        XCTAssertFalse(app.element("pf-zones").exists)
        let zones = app.element("pf-charts-zones")
        XCTAssertTrue(reveal(zones, in: app))
        XCTAssertLessThan(zones.frame.height, 240, "One source's zone amounts should fit in a compact card.")
        XCTAssertTrue(app.element("pf-charts-zones-garmin").exists)
        XCTAssertFalse(app.element("pf-charts-zones-whoop").exists)
        for _ in 0..<8 where zones.frame.maxY > app.frame.maxY - 30 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertLessThanOrEqual(zones.frame.maxY, app.frame.maxY - 30, "Capture the complete compact zone card.")
        for label in ["Z1, 2:00, 30 percent", "Z2, 3:00, 45 percent", "Z3, 1:00, 15 percent", "Z4, 0:30, 8 percent", "Z5, 0:10, 3 percent"] {
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch.exists)
        }
        attach(app, "Compact zone amounts and one device HR view, synthetic")
    }

    func testCorrectionRejectsAnIncompleteWindowAndSavesACompleteOne() throws {
        let app = try launch(correction: true)
        openResults(of: "s-mon", in: app)
        let correct = app.element("pf-workout-correction")
        XCTAssertTrue(reveal(correct, in: app))
        correct.tap()
        let start = app.textFields["pf-correction-start-p1"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        start.typeText("300")
        let save = app.buttons["pf-workout-correction-save"]
        XCTAssertTrue(save.exists)
        save.tap()
        XCTAssertTrue(app.staticTexts["Enter a start and end for the section or leave both blank."].waitForExistence(timeout: 10))
        let end = app.textFields["pf-correction-end-p1"]
        XCTAssertTrue(end.waitForExistence(timeout: 10))
        end.tap()
        end.typeText("1800")
        XCTAssertTrue(save.exists)
        save.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 15), "A saved and queued correction should close the form.")
    }

    func testCorrectionRefreshesTheDeviceChartsWithoutReopeningTheWorkout() throws {
        let app = try launch(correction: true)
        openResults(of: "s-mon", in: app)
        openTab("execution", in: app)
        let original = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Synthetic original chart block")).firstMatch
        XCTAssertTrue(reveal(original, in: app))
        openTab("review", in: app)
        let correct = app.element("pf-workout-correction")
        XCTAssertTrue(correct.exists)
        correct.tap()
        let start = app.textFields["pf-correction-start-p1"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        start.typeText("300")
        app.textFields["pf-correction-end-p1"].tap()
        app.textFields["pf-correction-end-p1"].typeText("600")
        app.buttons["pf-workout-correction-save"].tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 15))
        openTab("execution", in: app)
        let updated = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Synthetic corrected chart block")).firstMatch
        XCTAssertTrue(updated.waitForExistence(timeout: 20), "Saving a correction must refetch the chart document for the same recording.")
        XCTAssertFalse(original.exists)
    }

    func testANotesOnlyCorrectionCanResetAndSaveWithoutSectionTimes() throws {
        let app = try launch(correction: true, notesOnly: true)
        openResults(of: "s-mon", in: app)
        let correct = app.element("pf-workout-correction")
        XCTAssertTrue(reveal(correct, in: app))
        correct.tap()
        let notes = app.element("pf-correction-notes")
        XCTAssertTrue(notes.waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["pf-correction-start-p1"].exists)
        notes.tap()
        notes.typeText("Wrong load")
        app.buttons["Reset correction"].tap()
        notes.tap()
        notes.typeText("Three sets at 20 kg")
        app.buttons["pf-workout-correction-save"].tap()
        XCTAssertTrue(notes.waitForNonExistence(timeout: 15), "A notes-only correction should be saved and queued.")
    }

    func testThreeSessionsSeparateTheOpeningAndClosingSets() throws {
        let app = try launch(chartVariant: "set-history")
        openResults(of: "s-mon", in: app)
        let cue = app.element("pf-open-assessment")
        XCTAssertTrue(reveal(cue, in: app))
        cue.tap()
        let picker = app.element("pf-trend")
        XCTAssertTrue(reveal(picker, in: app))
        attach(app, "Strength history")
        picker.tap()
        let second = app.buttons["Press · Reps in sets 3 and 4"].firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        second.tap()
        XCTAssertTrue(app.staticTexts["Press · Reps in sets 3 and 4"].firstMatch.waitForExistence(timeout: 5))
        app.element("pf-review-Breakdown").tap()
        XCTAssertTrue(app.staticTexts["What the total hides"].waitForExistence(timeout: 5))
    }

    func testRaceSavingsAreReversibleAndLabelTheProvisionalReference() throws {
        let app = try launch(chartVariant: "race-goal")
        openResults(of: "s-mon", in: app)
        let cue = app.element("pf-open-assessment")
        XCTAssertTrue(reveal(cue, in: app))
        cue.tap()
        let slider = app.sliders.firstMatch
        XCTAssertTrue(reveal(slider, in: app))
        XCTAssertTrue(app.staticTexts["Provisional comparison using the saved splits from 2025-01-02. The finish times match."].exists)
        XCTAssertTrue(app.element("pf-forecast").label == "1:02:40")
        slider.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(app.element("pf-forecast").label, "1:01:40")
        attach(app, "Race pacing")
        let reset = app.buttons["Reset"].firstMatch
        XCTAssertTrue(reveal(reset, in: app))
        reset.tap()
        XCTAssertEqual(app.element("pf-forecast").label, "1:02:40")
    }

    /// Enter through the production tab buttons, without a screen-specific launch flag.
    func testPastWeekAssessmentReturnsToTheSameWeek() throws {
        let app = try launch(["-Plan529Open", "week:2026-W46"], chartVariant: "coach-from-train")
        app.openTab("Plan")
        let week = app.element("plan529-week-label")
        let row = app.element("plan529-report-session-858a201b")
        let assessment = app.element("plan529-assessment-858a201b")
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertTrue(week.label.contains("46"))
        XCTAssertGreaterThanOrEqual(assessment.frame.height, 44)
        XCTAssertLessThanOrEqual(row.frame.maxX, assessment.frame.minX)
        XCTAssertTrue(row.isHittable)
        XCTAssertTrue(assessment.isHittable)
        attach(app, "15 Past week")
        assessment.tap()
        let verdict = app.element("pf-review-section-0")
        XCTAssertTrue(verdict.waitForExistence(timeout: 30))
        XCTAssertTrue(verdict.label.contains("Your stride held up"))
        attach(app, "16 Assessment from past week")
        let direct = app.element("assessment-back-to-week")
        XCTAssertTrue(direct.waitForExistence(timeout: 10))
        direct.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(week.label.contains("46"))
        row.tap()
        let cue = app.element("pf-open-assessment")
        XCTAssertTrue(cue.waitForExistence(timeout: 20))
        XCTAssertFalse(verdict.exists)
        XCTAssertTrue(reveal(cue, in: app))
        cue.tap()
        let back = app.element("pf-return-workout")
        XCTAssertTrue(reveal(back, in: app))
        back.tap()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(week.label.contains("46"))
    }

    func testCoachWithoutComparisonSummary() throws {
        let app = try launch(chartVariant: "coach-only")
        openResults(of: "s-mon", in: app)
        let assessment = app.element("pf-open-assessment")
        XCTAssertTrue(reveal(assessment, in: app))
        assessment.tap()
        let verdict = app.element("pf-review-section-0")
        XCTAssertTrue(verdict.waitForExistence(timeout: 20))
        XCTAssertTrue(verdict.label.contains("Your stride held up"))
    }

    func testTrainOpensCompleteCoachReviewAndExecution() throws {
        let app = try launch(myDay: true, chartVariant: "coach-from-train")
        let train = app.element("look-tab-train")
        XCTAssertTrue(train.waitForExistence(timeout: 30))
        train.tap()
        let run = app.element("pf-recording-9000000001")
        XCTAssertTrue(run.waitForExistence(timeout: 30))
        XCTAssertTrue(reveal(run, in: app))
        run.tap()
        let summary = app.element("pf-workout-outcome")
        XCTAssertTrue(app.element("pf-heat-chip").waitForExistence(timeout: 20))
        XCTAssertTrue(summary.waitForExistence(timeout: 30))
        let assessment = app.element("pf-open-assessment")
        XCTAssertTrue(reveal(assessment, in: app))
        attach(app, "10 Run review from Train")
        assessment.tap()
        let verdict = app.element("pf-review-section-0")
        XCTAssertTrue(verdict.waitForExistence(timeout: 20))
        XCTAssertTrue(verdict.label.contains("Your stride held up"))
        XCTAssertTrue(verdict.label.contains("Your heart rate rose"))
        attach(app, "11 Coach verdict")
        app.element("pf-review-Breakdown").tap()
        let reasoning = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "seven beats a minute")).firstMatch
        XCTAssertTrue(reasoning.waitForExistence(timeout: 10))
        attach(app, "12 Coach breakdown")
        app.element("pf-review-Next session").tap()
        let prescription = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Choose two flat stretches")).firstMatch
        XCTAssertTrue(prescription.waitForExistence(timeout: 10))
        attach(app, "13 Coach next session")
        let back = app.element("pf-return-workout")
        XCTAssertTrue(reveal(back, in: app))
        back.tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 15))
        openTab("execution", in: app)
        XCTAssertFalse(summary.exists)
        XCTAssertTrue(app.element("workout-tab-execution").isSelected)
        attach(app, "14 Run execution from Train")
    }

    func testRunningResultsAndForecastHaveDistinctSources() throws {
        let app = try launch(myDay: true, chartVariant: "running-evidence")
        let tab = app.element("look-tab-train")
        XCTAssertTrue(tab.waitForExistence(timeout: 35))
        tab.tap()
        let running = app.element("train-chip-running")
        XCTAssertTrue(running.waitForExistence(timeout: 20))
        XCTAssertTrue(reveal(running, in: app))
        running.tap()
        let result = app.element("athlete-run-run_5k")
        let forecast = app.element("athlete-predictions")
        XCTAssertTrue(result.waitForExistence(timeout: 20))
        XCTAssertTrue(forecast.waitForExistence(timeout: 20))
        XCTAssertTrue(result.label.contains("20:12"))
        XCTAssertTrue(result.label.contains("5.00 km"))
        XCTAssertTrue(result.label.contains("Treadmill"))
        XCTAssertTrue(forecast.label.contains("20:30"))
        XCTAssertFalse(app.element("athlete-run-hm_shape").exists)
        attach(app, "Running times and watch forecast")
        result.tap()
        let done = app.element("pf-standing-metric-done")
        XCTAssertTrue(done.waitForExistence(timeout: 15))
        done.tap()
        XCTAssertTrue(reveal(forecast, in: app))
        forecast.tap()
        XCTAssertTrue(app.element("athlete-predictions-done").waitForExistence(timeout: 15))
        attach(app, "Forecast pace by distance")
    }

    func testAgeShowsTheInputsAndProfile() throws {
        let app = try launch(myDay: true, chartVariant: "health-evidence")
        let tab = app.element("look-tab-health")
        XCTAssertTrue(tab.waitForExistence(timeout: 35))
        tab.tap()
        let estimate = app.element("health-age-estimate")
        XCTAssertTrue(estimate.waitForExistence(timeout: 30))
        XCTAssertTrue(estimate.label.contains("Profile age 40"))
        XCTAssertTrue(estimate.label.contains("9 of 9"))
        let fitness = app.element("garmin-fitness-age")
        XCTAssertTrue(fitness.waitForExistence(timeout: 10))
        XCTAssertTrue(fitness.label.contains("37.6"))
        XCTAssertTrue(fitness.label.contains("2030-03-12"))
        attach(app, "Profile and estimated age")
        estimate.tap()
        XCTAssertTrue(app.element("pf-body-age-range").waitForExistence(timeout: 20))
        attach(app, "Health calculation")
    }

    func testEveryPrimaryDestinationFromToday() throws {
        let app = try launch(myDay: true)
        let home = app.element("look-day-title")
        XCTAssertTrue(home.waitForExistence(timeout: 45))
        let calendarDate = DateFormatter()
        calendarDate.locale = Locale(identifier: "en_GB")
        calendarDate.dateFormat = "EEE d MMM"
        XCTAssertTrue(home.label.contains(calendarDate.string(from: Date())), home.label)
        XCTAssertTrue(app.element("today-six-rings").waitForExistence(timeout: 20))
        let coach = app.element("look-coach")
        XCTAssertTrue(coach.waitForExistence(timeout: 15))
        XCTAssertTrue(coach.isHittable)
        XCTAssertGreaterThanOrEqual(coach.frame.minX, home.frame.maxX)
        XCTAssertGreaterThanOrEqual(app.frame.maxX - coach.frame.maxX, 10)
        let profile = app.element("today-settings")
        let inbox = app.element("today-alerts")
        XCTAssertGreaterThanOrEqual(profile.frame.minX, 10)
        XCTAssertTrue(inbox.waitForExistence(timeout: 10))
        for button in [profile, home, inbox, coach] {
            XCTAssertTrue(button.isHittable)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            XCTAssertGreaterThanOrEqual(button.frame.width, 44)
            XCTAssertGreaterThanOrEqual(button.frame.minY, app.frame.minY + 40)
        }
        XCTAssertLessThanOrEqual(profile.frame.maxX, home.frame.minX)
        XCTAssertLessThanOrEqual(home.frame.maxX, inbox.frame.minX)
        XCTAssertLessThanOrEqual(inbox.frame.maxX, coach.frame.minX)
        attach(app, "01 Today")
        let screens = [
            ("myday", "myday-strip", "02 My Day"),
            ("sleep", "noop-header-home", "03 Sleep"),
            ("plan", "calendar-chip-week", "04 Plan"),
            ("train", "train-chip-content-workouts", "05 Train"),
            ("health", "health-overview-stress", "06 Health"),
            ("journal", "journal-review-habits", "07 Journal"),
            ("more", "more-settings", "08 More")
        ]
        for (destination, marker, name) in screens {
            let item = app.element("look-tab-" + destination)
            guard item.waitForExistence(timeout: 15), item.isHittable else {
                XCTFail("Unreachable tab \(destination)")
                return
            }
            item.tap()
            XCTAssertTrue(app.element(marker).waitForExistence(timeout: 20), name)
            if destination == "health" {
                XCTAssertTrue(app.element("health-chip-vitals").isHittable)
                XCTAssertTrue(app.element(marker).isHittable)
            }
            if destination != "more" {
                XCTAssertTrue(app.element("noop-header-home").waitForExistence(timeout: 10))
                XCTAssertTrue(app.element("look-coach").isHittable)
                XCTAssertTrue(item.isSelected, name)
            }
            attach(app, name)
        }
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.tap()
        let back = app.element("noop-header-home")
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        coach.tap()
        XCTAssertTrue(app.element("coach-host").waitForExistence(timeout: 20))
        attach(app, "09 Coach")
    }

    func testReviewAssessmentKeepsFullAnalysisAvailable() throws {
        let app = try launch(chartVariant: "review-assessment")
        openResults(of: "s-mon", in: app)
        let cue = app.element("pf-open-assessment")
        XCTAssertTrue(cue.waitForExistence(timeout: 30))
        XCTAssertTrue(app.element("pf-workout-outcome").exists)
        XCTAssertFalse(app.element("pf-review-section-0").exists)
        XCTAssertTrue(reveal(cue, in: app))
        attach(app, "Workout review")
        cue.tap()
        let result = app.element("pf-review-section-0")
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        XCTAssertTrue(result.label.contains("Synthetic pace target met"))
        let compare = app.element("pf-compare")
        XCTAssertTrue(reveal(compare, in: app))
        attach(app, "Assessment verdict")
        compare.tap()
        let stride = app.buttons["Stride"].firstMatch
        XCTAssertTrue(stride.waitForExistence(timeout: 5))
        stride.tap()
        XCTAssertTrue(app.staticTexts["Synthetic step length."].waitForExistence(timeout: 5))
        let breakdown = app.element("pf-review-Breakdown")
        XCTAssertTrue(reveal(breakdown, in: app))
        breakdown.tap()
        XCTAssertTrue(app.staticTexts["Synthetic stride comparison."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic step length."].exists)
        attach(app, "Assessment breakdown")
        app.element("pf-review-Next session").tap()
        XCTAssertTrue(app.staticTexts["Repeat the same recovery."].exists)
        let details = app.element("pf-review-details")
        XCTAssertTrue(reveal(details, in: app))
        attach(app, "Review assessment")
        details.tap()
        XCTAssertTrue(app.element("pf-story-verdict").waitForExistence(timeout: 10))
        let back = app.element("pf-return-workout")
        XCTAssertTrue(reveal(back, in: app))
        back.tap()
        XCTAssertTrue(cue.waitForExistence(timeout: 5))
        XCTAssertTrue(app.element("pf-inspect-execution").exists)
    }

    /// Synthetic data only. Keep both runs identical apart from the optional supplement.
    private func bandTestSupplement() -> [String: Any] {
        let labels = ["Effort", "WHOOP Motion load", "WHOOP Z4–5", "WHOOP In motion", "WHOOP High motion", "WHOOP Cardio load", "Recorded"]
        let values = ["39.3", "42", "5:14", "14:20", "8:15", "44.1", "15:00"]
        let units = ["/100", "/100", "", "", "", "TRIMP", ""]
        let figures = labels.enumerated().map { i, label in
            ["label": label, "value": values[i], "unit": units[i]]
        }
        var stats = figures
        stats[1]["explanation"] = "Higher scores mean more movement of the strap over the recording."
        let pairs = [(84, 18), (78, 20), (80, 31), (83, 39), (81, 41)]
        var rows: [[String: Any]] = []
        var recoveries: [[String: Int]] = []
        for (i, pair) in pairs.enumerated() {
            rows.append(["label": "Round \(i+1)", "value": pair.0, "display": "\(pair.0)%",
                         "second": pair.1, "second_display": "\(pair.1)%"])
            recoveries.append(["end_s": 90 + 180*i, "fall_60": [17, 12, 4, 0, -2][i]])
        }
        let movement: [String: Any] = ["title": "Time in high motion", "source": "WHOOP · share of each interval",
                                       "context": "Share of each 90-second interval with high strap movement.",
                                       "legend": ["Work", "Recovery"], "style": "movement", "rows": rows]
        let cue = ["comparison": "High movement during recovery rose from 18% to 41%. During work it stayed close to 80%.",
                   "next_time": "Relax your grip as each easy interval starts."]
        let merged: [String: Any] = [
            "figures": [stats[4], stats[2], stats[1]], "more": [stats[3], stats[5]],
            "intervals": [["start_s": 0, "end_s": 90, "text": "High wrist movement for 1:15."] as [String: Any]],
            "post": "WHOOP recorded a 15 bpm drop."
        ]
        return ["integrated": merged, "whoop_metrics": ["workout": stats], "supplemental_coaching": cue,
                "whoop_assessment": ["duration_s": 900, "recoveries": recoveries] as [String: Any],
                "workout_response": ["execution": [movement]]]
    }

    func testBandAdditionPreservesNativeWorkoutReview() throws {
        var before: [CGRect] = []
        var originalValues: [String] = []
        var reviewText: [String] = []
        for variant in ["band-original", "band-added"] {
            let app = try launch(["-AppleInterfaceStyle", "Dark"], chartVariant: variant)
            openResults(of: "s-mon", in: app)
            let toggle = app.element("pf-story-review-toggle")
            XCTAssertTrue(toggle.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["Coach analysis"].exists)
            XCTAssertTrue(app.staticTexts["Coach takeaways"].exists)
            XCTAssertTrue(app.staticTexts["Coach assessment"].exists)
            let original = app.element("pf-results-summary")
            let coach = app.element("pf-workout-full-study")
            XCTAssertTrue(coach.waitForExistence(timeout: 15))
            let labels = ["Time", "Avg HR", "Max HR", "Calories", "Aerobic TE", "Anaerobic TE"]
            let figures = labels.map { original.staticTexts[$0] }
            for figure in figures { XCTAssertTrue(figure.exists) }
            XCTAssertTrue(toggle.staticTexts["Full coach review"].exists)
            let frames = figures.map { $0.frame }
            let values = original.staticTexts.allElementsBoundByIndex.map { $0.label }
            XCTAssertTrue(values.contains("15:00"))
            XCTAssertTrue(values.contains("142"))
            XCTAssertTrue(values.contains("161"))
            XCTAssertEqual(app.element("pf-story-verdict").label, "You completed all five efforts at the planned duration. Each recovery lasted 90 seconds.")
            attach(app, "Native Review " + variant)
            let added = original.staticTexts["WHOOP High motion"]
            if variant == "band-original" {
                before = frames
                originalValues = values
                XCTAssertFalse(added.exists)
            } else {
                XCTAssertEqual(frames, before)
                XCTAssertTrue(originalValues.allSatisfy { values.contains($0) })
                XCTAssertEqual(original.staticTexts.matching(identifier: "WHOOP High motion").count, 1)
                XCTAssertFalse(app.element("pf-whoop-figures").exists)
                XCTAssertEqual(added.frame.minX, frames[0].minX, accuracy: 1)
                XCTAssertGreaterThan(added.frame.minY, frames[5].maxY)
                XCTAssertEqual(original.buttons.matching(identifier: "More stats").count, 1)
                let more = original.buttons["More stats"]
                more.tap()
                XCTAssertTrue(reveal(original.staticTexts["WHOOP In motion"], in: app))
                XCTAssertTrue(reveal(more, in: app))
                more.tap()
                let cue = app.element("pf-coach-analysis").staticTexts["Relax your grip as each easy interval starts."]
                XCTAssertTrue(reveal(cue, in: app))
                attach(app, "Integrated workout review")
            }
            XCTAssertTrue(reveal(toggle, in: app, maxSwipes: 45))
            toggle.tap()
            XCTAssertTrue(app.element("pf-story-review-full").waitForExistence(timeout: 10))
            let expanded = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "five active recoveries"))
                .allElementsBoundByIndex.map { $0.label }
            XCTAssertFalse(expanded.isEmpty)
            if variant == "band-original" { reviewText = expanded } else { XCTAssertEqual(expanded, reviewText) }
            attach(app, "Expanded review " + variant)
            for tab in ["execution", "recovery", "progress", "body"] {
                openTab(tab, in: app)
                XCTAssertFalse(added.exists)
                attach(app, "Workout " + tab + " " + variant)
                XCTAssertFalse(app.staticTexts["Time in high motion"].exists)
                XCTAssertFalse(app.element("pf-whoop-between-efforts").exists)
                if variant == "band-added" && tab == "execution" {
                    let pick = app.element("pf-effort-1")
                    XCTAssertTrue(reveal(pick, in: app))
                    pick.tap()
                    XCTAssertTrue(reveal(app.element("pf-effort-context"), in: app))
                    app.element("pf-effort-2").tap()
                    XCTAssertFalse(app.element("pf-effort-context").exists)
                }
            }
            app.terminate()
        }
    }

    func testBandAdditionRespectsReviewAndPrivacyStates() throws {
        for variant in ["band-waiting", "band-hidden", "band-assessment"] {
            let args = ["-AppleInterfaceStyle", "Light", "-noop.hide.scores", variant == "band-hidden" ? "YES" : "NO"]
            let app = try launch(args, chartVariant: variant)
            openResults(of: "s-mon", in: app)
            let band = app.element("pf-results-summary").staticTexts["WHOOP High motion"]
            if variant == "band-assessment" {
                let assessment = app.element("pf-open-assessment")
                XCTAssertTrue(assessment.waitForExistence(timeout: 20))
                XCTAssertTrue(reveal(band, in: app, maxSwipes: 45))
                attach(app, "Light workout figures")
                XCTAssertTrue(reveal(assessment, in: app, maxSwipes: 45))
                assessment.tap()
                XCTAssertTrue(app.element("pf-review-details").waitForExistence(timeout: 15))
            } else {
                let anchor = variant == "band-hidden" ? app.element("pf-story-verdict") :
                    app.staticTexts["The coach is waiting for your input. You can still explore the recorded session."]
                XCTAssertTrue(anchor.waitForExistence(timeout: 20))
                XCTAssertTrue(reveal(app.element("pf-match-card"), in: app, maxSwipes: 45))
                XCTAssertFalse(band.exists)
                openTab("execution", in: app)
                XCTAssertFalse(app.staticTexts["Time in high motion"].exists)
            }
            app.terminate()
        }
    }

    func testARunsResultsShowACollapsedReviewTheStoryAndTechnique() throws {
        let app = try launch()
        openResults(of: "s-mon", in: app)
        XCTAssertTrue(app.element("pf-story-verdict").waitForExistence(timeout: 30), "The coach's verdict line should show.")
        XCTAssertFalse(app.staticTexts["Garmin heart rate · gaps are not filled from another device"].exists,
                       "The legacy story HR caption must not repeat the primary device chart.")
        XCTAssertTrue(app.element("pf-story-chip").exists, "The verdict should carry the headline chip.")
        let toggle = app.element("pf-story-review-toggle")
        XCTAssertTrue(toggle.exists, "The full coach review should sit behind a toggle.")
        XCTAssertFalse(app.element("pf-story-review-full").exists, "The full review should stay hidden until the toggle is tapped.")
        attach(app, "A Run results, review collapsed")
        XCTAssertTrue(app.element("pf-story-well").exists)
        XCTAssertTrue(reveal(app.element("pf-story-reading"), in: app))
        XCTAssertFalse(app.element("pf-charts-hr-chart").exists)
        openTab("execution", in: app)
        let sections = app.element("pf-story-details")
        XCTAssertTrue(sections.waitForExistence(timeout: 30))
        XCTAssertFalse(app.element("pf-story-row-1").exists, "The interval chart should lead the card.")
        XCTAssertTrue(reveal(sections, in: app))
        sections.tap()
        XCTAssertTrue(app.element("pf-story-row-1").waitForExistence(timeout: 30))
        XCTAssertTrue(app.element("pf-story-readout-hr_drift").exists)
        XCTAssertFalse(app.element("plan529-did-row-0").exists)
        XCTAssertTrue(app.element("pf-story-row-1").label.contains("\u{2248} 5:00\u{2013}30:00"))
        XCTAssertFalse(app.element("pf-story-row-3").label.contains("\u{2248}"))
        XCTAssertTrue(reveal(app.element("pf-story-row-1"), in: app), "The piece rows should scroll into view.")
        attach(app, "C Run piece rows")
        XCTAssertTrue(reveal(app.element("pf-story-row-3"), in: app), "The unplaced piece should still be listed.")
        attach(app, "C2 Unplaced piece row")

        openTab("execution", in: app)
        XCTAssertTrue(app.element("pf-story-technique").waitForExistence(timeout: 10), "A run should carry the technique card.")
        XCTAssertTrue(reveal(app.element("pf-charts-hr-chart"), in: app), "The heart-rate chart should be on the screen.")
        let plot = app.element("pf-charts-hr-chart")
        let start = plot.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
        let end = plot.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        let cursor = app.element("pf-effort-cursor")
        XCTAssertTrue(cursor.exists)
        XCTAssertNotEqual(cursor.label, "Drag across the chart")
        attach(app, "B Run heart-rate chart with the pieces")
        let previousY = plot.frame.minY
        let up = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        plot.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: up, withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertLessThan(plot.frame.minY, previousY - 30, "A vertical drag on the chart must scroll the workout.")
        XCTAssertTrue(reveal(app.element("pf-story-technique-cadence"), in: app), "The technique charts should scroll into view.")
        attach(app, "D Run technique")
    }

    func testTappingTheReviewToggleOpensTheFullReview() throws {
        let app = try launch()
        openResults(of: "s-mon", in: app)
        let toggle = app.element("pf-story-review-toggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 30), "The review toggle should show.")
        XCTAssertTrue(toggle.isHittable, "The toggle sits at the top of the results.")
        toggle.tap()
        XCTAssertTrue(app.element("pf-story-review-full").waitForExistence(timeout: 10), "Tapping should open the full review.")
        XCTAssertTrue(app.staticTexts["Session summary"].waitForExistence(timeout: 10), "The review sections should show their headings.")
        attach(app, "E Run results, review open")
    }

    /// A class or strength session is not segmented with confidence: the server sends no pieces, readouts or headline. The screen shows the
    /// heart-rate trace unshaded, no piece rows and no chip, and keeps the review, what went well and the strength log.
    func testAStrengthSessionWithoutPiecesShowsTheTraceTheReviewAndTheLog() throws {
        let app = try launch(["-PaceForgeStrengthNotRace"])
        openResults(of: "s-tue", in: app)
        XCTAssertTrue(app.element("pf-story-verdict").waitForExistence(timeout: 30), "The coach's verdict should show.")
        XCTAssertTrue(app.element("pf-story-review-toggle").exists, "The full review should still sit behind its toggle.")
        XCTAssertTrue(app.element("pf-story-well").exists, "What went well / what didn't should still show.")
        XCTAssertFalse(app.element("pf-story-hr-chart").exists)
        openTab("execution", in: app)
        XCTAssertFalse(app.element("pf-story-chip").exists, "No headline means no chip.")
        XCTAssertFalse(app.element("pf-story-row-0").exists, "No pieces means no piece rows.")
        XCTAssertFalse(app.element("pf-story-readout-rest_drops").exists, "No readouts should be listed.")
        XCTAssertFalse(app.element("pf-story-technique").exists, "A strength session has no running technique.")
        // This fixture has a workout-story trace and no device-charts document.
        XCTAssertFalse(app.element("pf-charts-hr-chart").exists)
        XCTAssertTrue(reveal(app.element("pf-story-hr-chart"), in: app), "The recorded strength heart rate should be on the screen.")
        attach(app, "F Strength heart-rate chart without pieces")
        XCTAssertTrue(reveal(app.element("pf-story-log"), in: app), "The log should scroll into view.")
        attach(app, "G Strength log")
    }

    func testAMyDayWorkoutOpensOnTheStoryAndItsStrapRecordingOpensAtTheTop() throws {
        let app = try launch(myDay: true)
        let myDay = app.element("look-tab-myday")
        XCTAssertTrue(myDay.waitForExistence(timeout: 20))
        myDay.tap()
        XCTAssertTrue(app.element("myday-strip").waitForExistence(timeout: 20), "My Day should draw its 24 h strip.")
        let row = app.element("myday-row-workout-garmin")
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.exists && row.isHittable, "The run should be listed on My Day.")
        row.tap()
        XCTAssertTrue(app.element("pf-results-sheet").waitForExistence(timeout: 30), "The workout should open on its results.")
        openTab("execution", in: app)
        XCTAssertTrue(app.element("pf-story-row-1").waitForExistence(timeout: 30), "The results should list the story's pieces.")
        XCTAssertTrue(app.element("pf-story-readout-time_to_zone").exists, "The results should carry the readouts.")
        attach(app, "I Full view from My Day, top")
        // The My Day tempo run only has a story trace, unlike the device-chart fixture on the Week tab.
        XCTAssertFalse(app.element("pf-charts-hr-chart").exists)
        XCTAssertTrue(reveal(app.element("pf-story-hr-chart"), in: app), "The tempo run's heart rate should scroll into view.")
        attach(app, "J Full view from My Day, chart")
        XCTAssertTrue(reveal(app.element("pf-story-row-3"), in: app), "The rows should scroll into view.")
        attach(app, "K Full view from My Day, rows")
        openTab("recovery", in: app)
        let strap = app.element("workout-strap-recording")
        XCTAssertTrue(reveal(strap, in: app), "The results should offer the strap recording.")
        attach(app, "L Strap recording row")
        strap.tap()
        let header = app.element("workout-detail-header")
        XCTAssertTrue(header.waitForExistence(timeout: 20), "\"Strap recording\" should open the strap detail.")
        app.assertWorkoutDetailStaysAtItsTop()
        XCTAssertFalse(app.element("workout-full-analysis").exists, "The detail offers no way back into the analysis.")
        attach(app, "M Strap recording, detail top")
    }
}
