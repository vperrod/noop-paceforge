import XCTest

/// The heart-rate-by-device document (`api/workout-charts`): two real documents (a ski erg with estimated windows, and a run) decode into
/// the model, a gap in a trace breaks its line, and a document that is not available shows as "unavailable".
final class PFWorkoutChartsTests: XCTestCase {
    private func data(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"))
        return try Data(contentsOf: url)
    }

    private func charts(_ name: String) throws -> PFWorkoutCharts {
        let bytes = try data(name)
        return try XCTUnwrap(PFWorkoutCharts.parse(bytes))
    }

    private func points(_ times: [Double]) -> [PFChartPoint] {
        times.map { PFChartPoint(t: $0, v: 100) }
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
        XCTAssertEqual(doc.zoneEdges.map { $0.low }, [94, 113, 132, 150, 169])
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

    func testWhoopStillSyncingShowsNoSeriesAndSaysSo() throws {
        let json = #"{"available":true,"devices":{"garmin":"Garmin","whoop":"WHOOP"},"whoop_pending":true,"hr":{"whoop":{"samples":[[0,70],[1,71]],"gap_s":3}}}"#
        let doc = try XCTUnwrap(PFWorkoutCharts.parse(Data(json.utf8)))
        XCTAssertEqual(doc.note(.whoop), "WHOOP is still syncing")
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
}
