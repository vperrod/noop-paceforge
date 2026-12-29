import XCTest

/// The heart-rate-by-device document (`api/workout-charts`): two synthetic documents (a ski erg with estimated windows, and a run) decode into
/// the model, a gap in a trace breaks its line, and a document that is not available shows as "unavailable".
final class PFWorkoutChartsTests: XCTestCase {
    private func data(_ name: String) throws -> Data {
        let ski = name == "ski-charts"
        let points = (0...140).filter { !ski || !(45...51).contains($0) }.map { [Double($0 * 10), 100.0 + Double($0 % 20)] }
        let windows: [[String: Any]] = (0..<11).map { index in
            ["id": "Synthetic-\(index)", "label": "Synthetic block \(index)", "kind": index % 2 == 0 ? "work" : "rest",
             "start_s": 80 + index * 100, "end_s": 180 + index * 100, "basis": "estimated"]
        }
        let blocks: [[String: Any]] = windows.map { window in
            window.merging(["estimated": true, "garmin": ["avg": 110, "peak": 125], "whoop": ["avg": 112, "peak": 127]]) { _, updated in updated }
        }
        let channels = Dictionary(uniqueKeysWithValues: ["cadence", "stride_m", "gct_ms", "vo_cm", "power_w"].map { key in
            (key, ["title": "Synthetic \(key)", "samples": points, "gap_s": 15] as [String: Any])
        })
        let document: [String: Any] = ["available": true, "activity_id": "Synthetic-activity", "revision": "Synthetic-revision",
            "kind": ski ? "ski" : "run", "devices": ["garmin": "Garmin", "whoop": "WHOOP"],
            "hr": ["garmin": ["samples": points, "gap_s": 15], "whoop": ["samples": points, "gap_s": 15]],
            "zones": ["lines": [80, 100, 120, 140, 160].enumerated().map { ["zone": $0.offset + 1, "low": $0.element] }],
            "windows": ski ? windows : [], "blocks": ski ? blocks : [], "run": ["channels": channels]]
        return try JSONSerialization.data(withJSONObject: document)
    }

    private func charts(_ name: String) throws -> PFWorkoutCharts {
        let bytes = try data(name)
        return try XCTUnwrap(PFWorkoutCharts.parse(bytes))
    }

    private func points(_ times: [Double]) -> [PFChartPoint] {
        times.map { PFChartPoint(t: $0, v: 100) }
    }

    func testIntervalAxisAndComparisonStopAtRecordingGaps() throws {
        XCTAssertEqual(PFWorkoutCharts.timeTicks(1096), [0, 300, 600, 900, 1096])
        XCTAssertEqual(PFWorkoutCharts.timeTicks(0), [0])
        let data = Data(#"""
        {"available":true,"elapsed_s":40,"excluded":false,
         "hr":{"garmin":{"gap_s":10,"gaps":[[5,35]],"samples":[[0,100],[5,110],[35,120],[40,130]]},
               "whoop":{"gap_s":15,"samples":[[0,120],[5,130],[15,135],[25,137],[35,140],[40,150]]}},
         "disagreement":{"regions":[{"start_s":0,"end_s":40}]}}
        """#.utf8)
        let chart = try XCTUnwrap(PFWorkoutCharts.parse(data))
        XCTAssertEqual(chart.excluded?.excluded, false)
        XCTAssertEqual(chart.disagreementPolygons.count, 2)
        XCTAssertEqual(chart.disagreementPolygons.first?.map(\.t), [0, 5, 5, 0])
        XCTAssertEqual(chart.disagreementPolygons.last?.map(\.t), [35, 40, 40, 35])
        XCTAssertNil(chart.sample(at: 6, device: .garmin))
    }

    func testDetectedWorkAndRestUseMeasuredWindowsAndDeviceIDs() throws {
        let data = Data(#"""
        {"available":true,"elapsed_s":245,"kind":"ski","excluded":{"excluded":true},
         "hr":{"garmin":{"samples":[[0,101],[5,111],[240,123],[245,129]],"gap_s":10}},
         "windows":[
           {"id":"a","kind":"work","start_s":0,"end_s":90,"rep":1,"basis":"hr_detected"},
           {"id":"r","kind":"rest","start_s":90,"end_s":150,"basis":"hr_detected"},
           {"id":"b","kind":"work","start_s":150,"end_s":255,"rep":2,"basis":"hr_detected"}],
         "blocks":[{"id":"b","kind":"work","garmin":{"avg":126},"whoop":{"avg":135}},
                   {"id":"a","kind":"work","garmin":{"avg":106}}],
         "reference_windows":[{"id":"plan","kind":"work","basis":"planned","start_s":0,"end_s":120}]}
        """#.utf8)
        let chart = try XCTUnwrap(PFWorkoutCharts.parse(data))
        XCTAssertEqual(chart.chartBands.map(\.kind), ["work", "rest", "work"])
        XCTAssertEqual(chart.efforts.map(\.tag), ["W1", "W2"])
        XCTAssertEqual(chart.efforts.map { $0.endS - $0.startS }, [90, 95])
        let first = try XCTUnwrap(chart.efforts.first)
        let last = try XCTUnwrap(chart.efforts.last)
        XCTAssertEqual(first.timingLabel, "Estimated from heart rate")
        XCTAssertNil(chart.average(for: first, device: .whoop))
        XCTAssertEqual(chart.average(for: last, device: .garmin), 126)
        XCTAssertEqual(chart.average(for: last, device: .whoop), 135)
        XCTAssertEqual(chart.halfMedians(.garmin)?.0, 106)
        XCTAssertEqual(chart.halfMedians(.garmin)?.1, 126)
        XCTAssertNil(chart.sample(at: 120, device: .garmin))
        XCTAssertEqual(chart.sample(at: 240, device: .garmin), 123)
        XCTAssertEqual(chart.excluded?.excluded, true)
    }

    func testShortMotionRepsKeepTheirNumbersAndSource() throws {
        for kind in ["ski", "row"] {
            let windows: [[String: Any]] = (1...12).map { rep in
                ["id": "effort-\(rep)", "kind": "work", "basis": "estimated", "source": "whoop_motion", "rep": rep,
                 "start_s": rep * 100, "end_s": rep * 100 + 30]
            }
            let doc: [String: Any] = ["available": true, "kind": kind, "elapsed_s": 1500, "windows": windows]
            let data = try JSONSerialization.data(withJSONObject: doc)
            let result = try XCTUnwrap(PFWorkoutCharts.parse(data))
            XCTAssertEqual(result.efforts.compactMap(\.tag), (1...12).map { String($0) })
            XCTAssertEqual(result.windowSpans.compactMap { $0.motionRep }, Array(1...12))
            XCTAssertTrue(result.windowBasisCaption?.contains("WHOOP") == true)
        }
    }

    func testSkiDocumentKind() throws {
        XCTAssertEqual(try charts("ski-charts").kind, "ski")
    }

    func testRunDocumentKind() throws {
        XCTAssertEqual(try charts("run-charts").kind, "run")
    }

    func testDeviceNamesAreTheOnesTheServerGives() throws {
        let doc = try charts("ski-charts")
        XCTAssertEqual(doc.deviceName(.garmin) + "/" + doc.deviceName(.whoop), "Garmin/WHOOP")
    }

    func testSkiGarminHasSamples() throws {
        let doc = try charts("ski-charts")
        XCTAssertGreaterThan(PFChartSegments.points(doc.hr?.garmin?.samples).count, 0)
    }

    func testRunGarminHasSamples() throws {
        let doc = try charts("run-charts")
        XCTAssertGreaterThan(PFChartSegments.points(doc.hr?.garmin?.samples).count, 0)
    }

    func testSkiHasElevenBlocks() throws {
        XCTAssertEqual(try charts("ski-charts").blockRows.count, 11)
    }

    func testEverySkiBlockIsEstimated() throws {
        let doc = try charts("ski-charts")
        XCTAssertEqual(doc.blockRows.filter { !$0.isEstimated }.count, 0)
    }

    func testSkiRepWindowsAreShadedAndRestsAreNot() throws {
        XCTAssertEqual(try charts("ski-charts").estimatedWindowSpans.count, 6)
    }

    func testSkiGarminTraceBreaksAtItsGaps() throws {
        let doc = try charts("ski-charts")
        XCTAssertGreaterThan(doc.series(.garmin).count, 1)
    }

    func testRunGarminTraceIsOneLine() throws {
        let doc = try charts("run-charts")
        XCTAssertEqual(doc.series(.garmin).count, 1)
    }

    func testRunCarriesItsChannels() throws {
        let doc = try charts("run-charts")
        XCTAssertEqual(doc.runChannels.map { $0.id }, ["cadence", "stride_m", "gct_ms", "vo_cm", "power_w"])
    }

    func testZoneFloorsFollowTheDocument() throws {
        let doc = try charts("ski-charts")
        XCTAssertEqual(doc.zoneEdges.map { $0.low }, [80, 100, 120, 140, 160])
    }

    func testGapBreaksTheLineIntoTwoSegments() {
        let segments = PFChartSegments.split(samples: points([0, 1, 2, 10, 11]), gap: 3)
        XCTAssertEqual(segments.map { $0.count }, [3, 2])
    }

    func testJumpOfExactlyTheGapStaysOneSegment() {
        let segments = PFChartSegments.split(samples: points([0, 3, 6]), gap: 3)
        XCTAssertEqual(segments.count, 1)
    }

    func testNoGapGivenSplitsNothing() {
        let segments = PFChartSegments.split(samples: points([0, 100]), gap: nil)
        XCTAssertEqual(segments.count, 1)
    }

    func testNoSamplesGiveNoSegments() {
        XCTAssertEqual(PFChartSegments.split(samples: [], gap: 3).count, 0)
    }

    func testThinningKeepsEveryBreak() {
        let segments = PFChartSegments.split(samples: points((0..<100).map { Double($0) } + (200..<300).map { Double($0) }), gap: 3)
        XCTAssertEqual(PFChartSegments.thinned(segments, limit: 20).count, 2)
    }

    func testNullsInsideArraysAreDropped() throws {
        let json = #"{"available":true,"kind":"ski","hr":{"garmin":{"samples":[[0,70],null,[1,null],[2,72]],"gap_s":3}},"windows":[null],"blocks":[null],"missing":[null]}"#
        let doc = try XCTUnwrap(PFWorkoutCharts.parse(Data(json.utf8)))
        XCTAssertEqual(PFChartSegments.points(doc.hr?.garmin?.samples).count, 2)
    }

    func testUnknownKeysAreIgnored() throws {
        let json = #"{"available":true,"kind":"bike","bike":{"anything":[1,2]},"something_new":{"a":1}}"#
        XCTAssertEqual(try XCTUnwrap(PFWorkoutCharts.parse(Data(json.utf8))).kind, "bike")
    }

    func testPendingWhoopDoesNotClaimAnActiveSync() throws {
        let json = #"{"available":true,"activity_id":"test-session","devices":{"garmin":"Garmin","whoop":"WHOOP"},"whoop_pending":true,"hr":{"whoop":{"samples":[[0,70],[1,71]],"gap_s":3}}}"#
        let doc = try XCTUnwrap(PFWorkoutCharts.parse(Data(json.utf8)))
        XCTAssertEqual(doc.note(.whoop), "Waiting for WHOOP heart rate for this workout.")
        XCTAssertTrue(PFChartsPhase.ready(doc).waitingForWhoop(activityID: "test-session"))
        XCTAssertFalse(PFChartsPhase.ready(doc).waitingForWhoop(activityID: "different"))
        XCTAssertFalse(PFChartsPhase.loading.waitingForWhoop(activityID: "different"))
    }

    func testDocumentThatIsNotAvailableIsUnavailable() {
        let phase = PFChartsPhase.resolve(Data(#"{"available":false}"#.utf8), failed: false)
        guard case .unavailable = phase else { return XCTFail("expected unavailable") }
    }

    func testUnreadableDocumentIsUnavailable() {
        let phase = PFChartsPhase.resolve(Data("not json".utf8), failed: false)
        guard case .unavailable = phase else { return XCTFail("expected unavailable") }
    }

    func testFailedFetchIsFailed() {
        let phase = PFChartsPhase.resolve(nil, failed: true)
        guard case .failed = phase else { return XCTFail("expected failed") }
    }

    func testAvailableDocumentIsReady() throws {
        let bytes = try data("ski-charts")
        let phase = PFChartsPhase.resolve(bytes, failed: false)
        guard case .ready = phase else { return XCTFail("expected ready") }
    }
    func testFailedFetchCannotPresentCachedChartsAsCurrent() throws {
        let bytes = try data("ski-charts")
        guard case .failed = PFChartsPhase.resolve(bytes, failed: true) else { return XCTFail("cached charts must not be current") }
    }

    func testChartIdentityAndRevisionAreRequiredForTheRequestedRecording() throws {
        let bytes = try data("ski-charts")
        guard case .ready = PFChartsPhase.resolve(bytes, failed: false, activityID: "Synthetic-activity") else { return XCTFail("matching recording") }
        guard case .failed = PFChartsPhase.resolve(bytes, failed: false, activityID: "other") else { return XCTFail("wrong recording") }
        let missing = Data(#"{"available":true,"activity_id":"Synthetic-activity"}"#.utf8)
        guard case .failed = PFChartsPhase.resolve(missing, failed: false, activityID: "Synthetic-activity") else { return XCTFail("missing revision") }
    }

    func testRecordedGapSurvivesAveragedPointSpacing() {
        let segments = PFChartSegments.split(samples: points([7998, 8009]), gap: 12, recordedGaps: [[7999, 8008]])
        XCTAssertEqual(segments.count, 2)
    }

    func testPaceEfficiencyAndBikePowerAreNotDiscarded() throws {
        let bytes = Data(#"{"available":true,"run":{"pace":{"samples":[[0,300],[5,295]],"gap_s":15},"efficiency":[{"start_s":0,"end_s":300,"m_per_beat":1.2},{"start_s":300,"end_s":300,"m_per_beat":2}]},"bike":{"power":{"samples":[[0,200],[5,210]],"gap_s":15},"ftp_w":220,"ftp_date":"2026-01-01","caveat":"Synthetic stale test"}}"#.utf8)
        let charts = try XCTUnwrap(PFWorkoutCharts.parse(bytes))
        XCTAssertEqual(charts.paceChannel?.series.first?.points.map(\.v), [300, 295])
        XCTAssertEqual(charts.efficiencyRows.count, 1)
        XCTAssertEqual(charts.bikePowerChannel?.usual, 220)
        XCTAssertEqual(charts.bike?.caveat, "Synthetic stale test")
    }

    func testRecordedAndConfirmedWorkWindowsRemainVisibleAfterCorrection() throws {
        let bytes = Data(#"{"available":true,"windows":[{"kind":"work","start_s":0,"end_s":60,"basis":"recorded"},{"kind":"rest","start_s":60,"end_s":120,"basis":"confirmed"},{"kind":"work","start_s":120,"end_s":180,"basis":"confirmed"}]}"#.utf8)
        let charts = try XCTUnwrap(PFWorkoutCharts.parse(bytes))
        XCTAssertEqual(charts.windowSpans.count, 2)
        XCTAssertEqual(charts.estimatedWindowSpans.count, 0)
        XCTAssertTrue(charts.windowBasisCaption?.contains("recorded") == true)
        XCTAssertTrue(charts.windowBasisCaption?.contains("confirmed") == true)
    }

    func testPrimaryChartRetainsWorkloadLabelsKindsAndTimingBasis() throws {
        let bytes = Data(#"{"available":true,"windows":[{"kind":"warmup","label":"Warm-up","start_s":0,"end_s":120,"basis":"recorded"},{"kind":"work","label":"Rep1","start_s":120,"end_s":240,"basis":"estimated"},{"kind":"rest","label":"Rest1","start_s":240,"end_s":330,"basis":"estimated"}]}"#.utf8)
        let charts = try XCTUnwrap(PFWorkoutCharts.parse(bytes))
        XCTAssertEqual(charts.windowSpans.map(\.kind), ["warmup", "work"])
        XCTAssertEqual(charts.windowSpans.map(\.label), ["Warm-up", "Rep1"])
        XCTAssertEqual(charts.windowSpans.map(\.basis), ["recorded", "estimated"])
        XCTAssertEqual(charts.estimatedWindowSpans.count, 1)
    }

    func testPlannedReferencesAreVisibleWithoutBecomingActualTiming() throws {
        let bytes = Data(#"{"available":true,"windows":[],"reference_windows":[{"kind":"work","label":"SkiErg 1","start_s":0,"end_s":90,"basis":"planned"},{"kind":"rest","start_s":90,"end_s":180,"basis":"planned"}]}"#.utf8)
        let charts = try XCTUnwrap(PFWorkoutCharts.parse(bytes))
        XCTAssertEqual(charts.windowSpans.map(\.label), ["SkiErg 1"])
        XCTAssertEqual(charts.windowSpans.map(\.basis), ["planned"])
        XCTAssertTrue(charts.estimatedWindowSpans.isEmpty)
        XCTAssertTrue(charts.blockRows.isEmpty)
        XCTAssertEqual(charts.windowBasisCaption, "Dashed bands show prescribed positions from an assumed start, not detected execution.")
    }

    func testPlannedReferencesClipToTheRecordingWithoutChangingThePlan() throws {
        let bytes = Data(#"{"available":true,"elapsed_s":50,"reference_windows":[{"kind":"work","start_s":-10,"end_s":90,"basis":"planned"},{"kind":"work","start_s":180,"end_s":270,"basis":"planned"}]}"#.utf8)
        let charts = try XCTUnwrap(PFWorkoutCharts.parse(bytes))
        XCTAssertEqual(charts.windowSpans.count, 1)
        XCTAssertEqual(charts.windowSpans.first?.startS, 0)
        XCTAssertEqual(charts.windowSpans.first?.endS, 50)
        XCTAssertEqual(charts.referenceWindows?.compactMap { $0 }.first?.endS, 90)
    }

    func testActualWindowsTakePrecedenceOverPlannedReferences() throws {
        let bytes = Data(#"{"available":true,"windows":[{"kind":"work","label":"Actual","start_s":20,"end_s":110,"basis":"confirmed"}],"reference_windows":[{"kind":"work","label":"Plan","start_s":0,"end_s":90,"basis":"planned"}]}"#.utf8)
        let charts = try XCTUnwrap(PFWorkoutCharts.parse(bytes))
        XCTAssertEqual(charts.windowSpans.map(\.label), ["Actual"])
        XCTAssertFalse(charts.windowBasisCaption?.contains("assumed") == true)
    }

    func testActivityDecoderRetainsTheServersPaceEvidenceStatus() throws {
        let activity = try XCTUnwrap(PFBuilder.activity(PFJ(["activity_id": "Synthetic-id", "activity_type": "treadmill_running",
                                                           "pace_status": "awaiting_athlete", "pace_trusted": false, "avg_pace_sec_per_km": 300])))
        XCTAssertEqual(activity.paceStatus, "awaiting_athlete")
        XCTAssertEqual(activity.paceTrusted, false)
    }

    func testReportedSessionWindowRetainsTheLateGarminAndEarlierWhoopClocks() throws {
        let bytes = Data(#"{"available":true,"elapsed_s":4500,"hr":{"garmin":{"samples":[[3600,100],[4499,120]],"gap_s":1000},"whoop":{"samples":[[0,90],[4499,120]],"gap_s":5000}}}"#.utf8)
        let charts = try XCTUnwrap(PFWorkoutCharts.parse(bytes))
        XCTAssertEqual(charts.elapsedS, 4500)
        XCTAssertEqual(charts.series(.garmin).first?.points.first?.t, 3600)
        XCTAssertEqual(charts.series(.whoop).first?.points.first?.t, 0)
    }

    func testErgUnitsAndPerformanceHistoryRetainDatesBaselinesAndTrainingMinutes() throws {
        let bytes = Data(#"{"available":true,"erg":{"channels":{"power_w":{"title":"Power","unit":"W","samples":[[0,250],[10,270]],"gap_s":30},"pace_500m_s":{"title":"Pace","unit":"s/500m","samples":[[0,120],[10,110]],"gap_s":30}}},"performance":{"series":[{"id":"power_w","title":"Power","unit":"W","current":270,"baseline":250,"n":3,"samples":[[1735689600,250],[1736294400,270]]}],"weeks":[{"recordings":4,"recorded_minutes":125.5}]}}"#.utf8)
        let charts = try XCTUnwrap(PFWorkoutCharts.parse(bytes))
        XCTAssertEqual(charts.ergChannels.first?.unit, "W")
        XCTAssertEqual(charts.ergPaceChannel?.unit, "s/500m")
        XCTAssertEqual(charts.progressRows.first?.points.first?.t, 1_735_689_600)
        XCTAssertEqual(charts.progressRows.first?.baseline, 250)
        XCTAssertEqual(charts.trainingWeekRows.first?.recordedMinutes, 125.5)
    }

    func testMissingAndInvalidPerformanceRowsDoNotHideTheRestOfTheDocument() throws {
        let bytes = Data(#"{"available":true,"performance":{"series":[null,{"id":"missing-current","samples":[[1735689600,250]]},{"id":"bad-date","current":100,"samples":[[1e99,250]]}],"weeks":[null,{"recorded_minutes":-1,"recordings":2}]}}"#.utf8)
        let charts = try XCTUnwrap(PFWorkoutCharts.parse(bytes))
        XCTAssertTrue(charts.progressRows.isEmpty)
        XCTAssertTrue(charts.trainingWeekRows.isEmpty)
        XCTAssertTrue(charts.ergChannels.isEmpty)
    }

    func testMetricDomainsPreserveStrideAndPaceDetailWithoutInventingZero() {
        let stride = PFChartMark.domain([1.24, 1.28, 1.33])
        XCTAssertGreaterThan(stride.lowerBound, 1.0)
        XCTAssertLessThan(stride.upperBound, 1.5)
        let pace = PFChartMark.domain([-310, -295, -300])
        XCTAssertLessThan(pace.upperBound, -290)
        XCTAssertLessThan(pace.lowerBound, -310)
        let power = PFChartMark.domain([0, 250, 300])
        XCTAssertTrue(power.contains(0) && power.contains(300))
        XCTAssertEqual(PFChartMark.domain([.nan, .infinity]), 0...1)
    }

}

final class PFStrapResponseTests: XCTestCase {
    func testMissingOrHeld() {
        XCTAssertNil(PFStrapResponse(PFJ(nil)))
        let data: [String: Any] = ["duration_s": 180, "recoveries": [["end_s": 100, "fall_60": 5]]]
        XCTAssertNil(PFStrapResponse(PFJ(["whoop_assessment": data, "coaching_status": "awaiting_answers"])))
    }

    func testReadOnlyObservedPeriodsAndSignedChanges() throws {
        let data: [String: Any] = [
            "duration_s": 360,
            "movement_profile": [
                ["kind": "work", "start_s": 0, "end_s": 60, "relative_pct": 111, "avg_bpm": 149],
                ["kind": "rest", "start_s": 60, "end_s": 105, "relative_pct": 78],
                ["start_s": 300, "end_s": 361, "relative_pct": 80]
            ],
            "recoveries": [["end_s": 240, "round": 3, "end_bpm": 165.2, "fall_60": -3.4, "fall_120": 0], ["end_s": 350, "fall_60": 1]],
            "short_rests": [["end_s": 60, "duration_s": 45, "fall": 7], ["end_s": 120, "duration_s": 65, "fall": 9]],
            "sections": [["heading": "WHOOP · before training", "text": "Resting heart rate 50 bpm."]]
        ]
        let result = try XCTUnwrap(PFStrapResponse(PFJ(["whoop_assessment": data])))
        XCTAssertEqual(result.periods.map(\.movement), [111, 78])
        XCTAssertNil(result.periods.last?.bpm)
        XCTAssertEqual(result.changes.map(\.seconds), [45, 60, 120])
        XCTAssertEqual(result.changesByEffort.map { $0.map(\.seconds) }, [[45], [60, 120]])
        XCTAssertEqual(result.changes[1].heading(at: "4:00"), "Round 3 · End 4:00 · 165.2 bpm")
        XCTAssertEqual(result.changes[0].heading(at: "1:00"), "End 1:00")
        XCTAssertEqual(result.changes.map(\.signedChange), ["↓ 7 bpm", "↑ 3.4 bpm", "Unchanged"])
        XCTAssertTrue(result.changes[0].difference.contains("lower"))
        XCTAssertTrue(result.changes[1].difference.contains("higher"))
        XCTAssertEqual(result.changes.last?.difference, "unchanged")
        XCTAssertNil(PFStrapResponse(PFJ(["whoop_assessment": ["sections": data["sections"]!]])))
    }
}

final class PFResponseGraphTests: XCTestCase {
    func testTabsLabelsBoundsAndHolds() throws {
        let chart: [String: Any] = ["title":"Load", "source":"Reported sets", "legend":["Work","Recovery"],
                                    "rows":[["label":"Round 1","value":6.2,"display":"6.2","second":8.4,"second_display":"8.4"],
                                            ["label":"Round 2","value":-1,"display":"invalid"]]]
        let panels = ["review":[chart]]
        let result = try XCTUnwrap(PFResponseGraph.panels(PFJ(["workout_response":panels]))["review"]?.first)
        XCTAssertEqual(result.rows.count, 1)
        XCTAssertEqual(result.maximum, 8.4)
        XCTAssertEqual(result.rows.first?.secondDisplay, "8.4")
        XCTAssertTrue(PFResponseGraph.panels(PFJ(["workout_response":panels,"coaching_status":"awaiting_answers"])).isEmpty)
    }
}

final class PFBandFigureTests: XCTestCase {
    func testFiguresHaveSeparateSourcesAndSkipMissingValues() throws {
        let fields = ["workout": [["label":"Motion load","value":"32","unit":"/100","explanation":"Band movement"],
                                  ["label":"High motion","value":"0:00","unit":""],["label":"Missing"]],
                      "morning": [["label":"REM sleep","value":"78","unit":"min"]]]
        let data = try XCTUnwrap(PFBandFigures(PFJ(["whoop_metrics":fields])))
        XCTAssertEqual(data.workout.map(\.value), ["32","0:00"])
        XCTAssertEqual(data.workout.first?.explanation, "Band movement")
        XCTAssertNil(data.workout.last?.unit)
        XCTAssertNil(PFBandFigures(PFJ(["whoop_metrics":fields,"coaching_status":"awaiting_answers"])))
        XCTAssertNil(PFBandFigures(PFJ([:])))
    }
}

final class PFWhoopSupplementTests: XCTestCase {
    func testSeparateFromPublishedReview() throws {
        let saved = PFJ(["reading": ["text": "Original"], "summary": ["strain": 9]])
        XCTAssertNil(PFWhoopSupplement(saved["whoop_supplement"]))
        XCTAssertNil(PFWhoopSupplement(saved))
        XCTAssertNil(PFWhoopSupplement(PFJ(["supplemental_coaching": ["old", "unlabelled"]])))
        let cue = ["next_time": "Easy start", "comparison": "New insight"]
        let extra = try XCTUnwrap(PFWhoopSupplement(PFJ(["supplemental_coaching": cue])))
        XCTAssertEqual(extra.comparison, "New insight")
        XCTAssertEqual(extra.nextTime, "Easy start")
        XCTAssertNil(extra.figures)
        XCTAssertTrue(extra.charts.isEmpty)
    }
}

final class PFIntegratedWorkoutTests: XCTestCase {
    func testMatchExactMeasuredEffortOnly() throws {
        let data: [String: Any] = [
            "whoop_metrics": ["workout": [["label":"High motion","value":"1:15"]]],
            "integrated": [
                "figures": [["label":"High motion","value":"1:15"]],
                "more": [["label":"Motion load","value":"33"]],
                "intervals": [["start_s": 0, "end_s": 90, "text":"First round"] as [String:Any]],
                "post":"Pulse fell after stopping."
            ] as [String:Any]
        ]
        let band = try XCTUnwrap(PFWhoopSupplement(PFJ(data)))
        XCTAssertEqual(band.figures?.summary.first?.value, "1:15")
        XCTAssertEqual(band.figures?.more.first?.label, "Motion load")
        XCTAssertEqual(band.postStop, "Pulse fell after stopping.")
        func read(_ end: Double, _ basis: String, _ kind: String = "work") -> String? {
            band.reading(for: PFChartSpan(id: 1, startS: 0, endS: end, kind: kind, label: nil, basis: basis))
        }
        XCTAssertEqual(read(90, "confirmed"), "First round")
        XCTAssertEqual(read(90, "recorded"), "First round")
        XCTAssertNil(read(90, "estimated"))
        XCTAssertNil(read(89, "confirmed"))
        XCTAssertNil(read(90, "confirmed", "rest"))
    }
}

final class PFRoundTests: XCTestCase {
    func testWristMotionRequiresAlignedObservedPairs() throws {
        let sections = (0..<6).map { i in
            PFIntervalTrend.Section(kind: i % 2 == 0 ? "work" : "rest", start: Double(120*i), end: Double(120*i+120), approximate: false)
        }
        let evidence = sections.enumerated().map { i, block in
            PFJ(["kind": block.kind, "start_s": i*120, "end_s": i*120+120, "high_s": i*10,
                 "observed_s": i == 2 ? 80 : 119, "basis": "confirmed"] as [String: Any])
        }
        let line = try XCTUnwrap(PFIntervalTrend.sections(sections, motion: evidence))
        XCTAssertEqual(line.values, [[0, 10], [nil, 30], [40, 50]])
        XCTAssertNil(PFIntervalTrend.sections(sections, motion: evidence + [evidence[0]]))
        XCTAssertNil(PFIntervalTrend.sections(sections, motion: Array(evidence.dropLast())))
        XCTAssertNil(PFIntervalTrend.sections(sections, motion: []))
    }

    func testHeartRatePreservesGapsAndEstimates() throws {
        let data = Data(#"[{"kind":"work","garmin":{"avg":123}},{"kind":"work"},{"kind":"work","basis":"estimated","whoop":{"avg":145,"peak":156}}]"#.utf8)
        let blocks = try JSONDecoder().decode([PFWorkoutCharts.Block].self, from: data)
        let line = PFIntervalTrend.heart(blocks, phase: "work", peak: false)
        XCTAssertEqual(line.values, [[123,nil],[nil,nil],[nil,145]])
        XCTAssertTrue(line.estimated)
        XCTAssertEqual(PFIntervalTrend.heart(blocks, phase: "work", peak: true).values.last, [nil,156])
    }
}

final class PFWorkoutBandGateTests: XCTestCase {
    func testTopLevelQuestionsAndMotionWithoutHeartRate() throws {
        let trace = [["start": 10, "end": 20, "high": 50], ["start": 90, "end": 110, "high": 75]]
        let assessment: [String: Any] = ["duration_s": 100, "motion_trace": trace]
        var story: [String: Any] = ["whoop_supplement": ["whoop_assessment": assessment]]
        let band = try XCTUnwrap(PFWhoopSupplement.forStory(PFJ(story)))
        XCTAssertEqual(band.duration, 100)
        XCTAssertEqual(band.movement.map(\.end), [20])
        story["coaching_status"] = "awaiting_answers"
        XCTAssertNil(PFWhoopSupplement.forStory(PFJ(story)))
        story["coaching_status"] = "ready"
        story["pending_question"] = ["id": "unresolved"]
        XCTAssertNil(PFWhoopSupplement.forStory(PFJ(story)))
    }
}
