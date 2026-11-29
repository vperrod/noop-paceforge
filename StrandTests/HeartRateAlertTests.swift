import XCTest
import Combine
import WhoopProtocol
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

    func testGoingToTheOtherSideAndBackDoesNotAlertAgain() {
        _ = run(120, seconds: 180)
        _ = run(40, seconds: 180)
        XCTAssertEqual(run(120, seconds: 180) + run(40, seconds: 180), [])
    }

    func testOneInsideReadingReArmsBothSides() {
        _ = run(120, seconds: 180)
        _ = run(40, seconds: 180)
        _ = run(100, seconds: 5)
        XCTAssertEqual(run(120, seconds: 180) + run(40, seconds: 180), [high, .low(limit: 45, minutes: 2)])
    }

    /// What the app does between launches: the alerted state is written out and read back into a new monitor.
    private func relaunch() throws {
        let data = try JSONEncoder().encode(XCTUnwrap(monitor.alerted))
        monitor = HeartRateAlertMonitor(alerted: try JSONDecoder().decode(HeartRateAlertMonitor.Alerted.self, from: data))
    }

    func testARelaunchDoesNotAlertAgainForTheSameCrossing() throws {
        _ = run(120, seconds: 180)
        try relaunch()
        XCTAssertEqual(run(120, seconds: 300), [])
    }

    func testAnInsideReadingAfterARelaunchReArms() throws {
        _ = run(120, seconds: 180)
        try relaunch()
        _ = run(100, seconds: 5)
        XCTAssertEqual(run(120, seconds: 180), [high])
    }

    func testNewLimitsAfterARelaunchStartAgain() throws {
        _ = run(130, seconds: 180)
        try relaunch()
        XCTAssertEqual(run(130, seconds: 180, limits: HeartRateAlertLimits(high: 120, low: 45, minutes: 2)),
                       [.high(limit: 120, minutes: 2)])
    }

    /// A captured WHOOP 4.0 realtime frame at 60 bpm with no R-R (`FrameIntegrityGateTests`).
    @MainActor
    func testARepeatedRealtimeFrameIsHandedOnEveryTime() {
        let frameHex = Array("aa1800ff28020f3de10128663c0000000000000000000000da855212")
        let frame = stride(from: 0, to: frameHex.count, by: 2).map { UInt8(String(frameHex[$0..<($0 + 2)]), radix: 16)! }
        let live = LiveState()
        let router = FrameRouter(state: live)
        var handedOn: [Int] = []
        var published: [Int?] = []
        var subscriptions = Set<AnyCancellable>()
        live.readableHeartRate.sink { handedOn.append($0) }.store(in: &subscriptions)
        live.$heartRate.dropFirst().sink { published.append($0) }.store(in: &subscriptions)

        for _ in 0..<3 { router.handle(frame: frame) }

        XCTAssertEqual([handedOn.map { Optional($0) }, published], [[60, 60, 60], [60]])
        XCTAssertEqual(live.rr, [])
    }

    @MainActor
    func testARepeatedStandardProfileSampleIsHandedOnEveryTimeOnceTheHeartRateHoldsIt() {
        let live = LiveState()
        let manager = BLEManager(state: live, collector: nil)
        var handedOn: [Int] = []
        var held: [Int?] = []
        var published = 0
        var subscriptions = Set<AnyCancellable>()
        live.readableHeartRate.sink { handedOn.append($0); held.append(live.heartRate) }.store(in: &subscriptions)
        live.$heartRate.dropFirst().sink { _ in published += 1 }.store(in: &subscriptions)

        for _ in 0..<3 { manager.parseStandardHR([0x00, 72]) }   // flags 0: a one-byte rate, no R-R

        XCTAssertEqual(handedOn, [72, 72, 72])
        XCTAssertEqual(held, [72, 72, 72])
        XCTAssertEqual(published, 1)
    }

    @MainActor
    func testAnUnreadableStandardProfileSampleIsNotHandedOn() {
        let live = LiveState()
        let manager = BLEManager(state: live, collector: nil)
        var handedOn: [Int] = []
        let subscription = live.readableHeartRate.sink { handedOn.append($0) }

        manager.parseStandardHR([0x00, 0])

        XCTAssertEqual(handedOn, [])
        subscription.cancel()
    }

    private func liftDefaults(stage: String?) throws -> UserDefaults {
        let name = "HeartRateAlertTests.lift"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        if let stage {
            // Started in 2004: how long ago a lift started does not matter.
            let json = """
            {"startSec": 1100000000, "plan": [{"exercise": "Squat", "secondaryMuscles": [], "targetSets": 1, "restSec": 60}],
             "stage": {"kind": "\(stage)"}, "sets": [], "stageStartedAt": 1100000000}
            """
            defaults.set(Data(json.utf8), forKey: LiftSessionPersistence.defaultsKey)
        }
        return defaults
    }

    func testNoStoredLiftIsNotInFlight() throws {
        XCTAssertFalse(LiftSessionPersistence.isInFlight(in: try liftDefaults(stage: nil)))
    }

    func testAnUnfinishedLiftIsInFlightHoweverOld() throws {
        XCTAssertTrue(LiftSessionPersistence.isInFlight(in: try liftDefaults(stage: "warmup")))
    }

    func testAFinishedLiftIsNotInFlight() throws {
        XCTAssertFalse(LiftSessionPersistence.isInFlight(in: try liftDefaults(stage: "finished")))
    }
}
