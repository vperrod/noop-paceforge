import XCTest
@testable import Strand

final class HeartRateAlertTests: XCTestCase {
    private var monitor = HeartRateAlertMonitor()
    private var clock = 0
    private let start = Date(timeIntervalSince1970: 1_900_000_000)
    private let limits = HeartRateAlertLimits(high: 110, low: 45, minutes: 2)

    /// One reading every 5 seconds for `seconds`; returns the alerts raised along the way.
    private func run(_ bpm: Int?, seconds: Int, eligible: Bool = true,
                     limits changed: HeartRateAlertLimits? = nil) -> [HeartRateAlert] {
        var raised: [HeartRateAlert] = []
        for _ in 0..<(seconds / 5) {
            if let alert = monitor.feed(bpm: bpm, now: start.addingTimeInterval(TimeInterval(clock)), eligible: eligible,
                                        limits: changed ?? limits, maxGap: 10) {
                raised.append(alert)
            }
            clock += 5
        }
        return raised
    }

    private let high = HeartRateAlert.high(limit: 110, minutes: 2)

    func testLimitsNeedAllThreeValues() {
        XCTAssertNil(HeartRateAlertLimits(high: 110, low: 45, minutes: nil))
    }

    func testLowMustBeBelowHigh() {
        XCTAssertNil(HeartRateAlertLimits(high: 50, low: 50, minutes: 2))
    }

    func testNothingBeforeTheMinutesPass() {
        XCTAssertEqual(run(120, seconds: 120), [])
    }

    func testAlertsOnceWhenTheMinutesPass() {
        XCTAssertEqual(run(120, seconds: 600), [high])
    }

    func testAlertsAgainAfterAReadingInsideTheLimits() {
        _ = run(120, seconds: 180)
        _ = run(100, seconds: 5)
        XCTAssertEqual(run(120, seconds: 180), [high])
    }

    func testAMissingReadingRestartsTheTimer() {
        _ = run(120, seconds: 100)
        _ = run(nil, seconds: 5)
        XCTAssertEqual(run(120, seconds: 120), [])
    }

    func testAWorkoutRestartsTheTimer() {
        _ = run(120, seconds: 100)
        _ = run(120, seconds: 5, eligible: false)
        XCTAssertEqual(run(120, seconds: 120), [])
    }

    func testAGapInReadingsRestartsTheTimer() {
        _ = run(120, seconds: 100)
        clock += 60
        XCTAssertEqual(run(120, seconds: 120), [])
    }

    func testARestartDoesNotAlertTwiceForOneCrossing() {
        _ = run(120, seconds: 180)
        _ = run(nil, seconds: 5)
        XCTAssertEqual(run(120, seconds: 300), [])
    }

    func testEqualToALimitIsInside() {
        XCTAssertEqual(run(110, seconds: 300) + run(45, seconds: 300), [])
    }

    func testTheLowSideAlerts() {
        XCTAssertEqual(run(40, seconds: 180), [.low(limit: 45, minutes: 2)])
    }

    func testChangingSidesRestartsTheTimer() {
        _ = run(120, seconds: 100)
        XCTAssertEqual(run(40, seconds: 120), [])
    }

    func testChangedLimitsStartAgain() {
        _ = run(130, seconds: 100)
        XCTAssertEqual(run(130, seconds: 120, limits: HeartRateAlertLimits(high: 120, low: 45, minutes: 2)), [])
    }

    func testOneMinuteIsSingular() {
        XCTAssertEqual(HeartRateAlert.low(limit: 45, minutes: 1).body,
                       "For 1 minute, with no workout being recorded in this app. Not a medical or emergency alarm.")
    }
}
