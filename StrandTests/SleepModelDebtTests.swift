import XCTest
import WhoopStore
@testable import Strand

final class SleepModelDebtTests: XCTestCase {
    private func day(_ value: String, sleep: Double?, efficiency: Double? = nil) -> DailyMetric {
        DailyMetric(day: value, totalSleepMin: sleep, efficiency: efficiency,
                    deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil,
                    restingHr: nil, avgHrv: nil, recovery: nil, strain: nil,
                    exerciseCount: nil, spo2Pct: nil, skinTempDevC: nil, respRateBpm: nil)
    }

    func testComparisonExcludesSelectedNightFutureDuplicatesAndEmptyRows() {
        let days = [day("2026-06-02", sleep: 475), day("2026-06-03", sleep: 500),
                    day("2026-06-01", sleep: 380), day("2026-06-01", sleep: 390),
                    day("2026-05-31", sleep: nil)]
        let prior = SleepModel.priorNights(days, before: "2026-06-02")
        XCTAssertEqual(prior.count, 1)
        XCTAssertEqual(prior.first?.totalSleepMin, 390)
    }

    func testLaterSleepCannotRewriteEarlierPerformance() {
        let first = (1...14).map { day(String(format: "2026-06-%02d", $0), sleep: 420, efficiency: 0.9) }
        let later = (15...28).map { day(String(format: "2026-06-%02d", $0), sleep: 570, efficiency: 0.9) }
        let baseline = SleepModel.performanceSeries(days: first, importedSleep: [:]).series
        let extended = SleepModel.performanceSeries(days: first + later, importedSleep: [:]).series
        XCTAssertFalse(baseline.isEmpty)
        XCTAssertEqual(baseline, Array(extended.prefix(baseline.count)))
    }

    func testLocalFallbackLatestAgreesWithLedger() {
        let days = [day("2026-06-01", sleep: 360), day("2026-06-02", sleep: 480)]
        let metric = SleepModel.sleepDebtSeries(
            days: days, importedSleep: [:], napSleepMinByDay: [:])
        let ledger = SleepModel.debtLedger(days: days, napSleepMinByDay: [:])
        XCTAssertEqual(metric.latest ?? -1, ledger.magnitudeMin, accuracy: 1e-9)
    }

    func testImportedWhoopDebtRemainsVerbatim() {
        let days = [day("2026-06-01", sleep: 480)]
        let imported = ["2026-06-01": ImportedSleepFigures(
            performancePct: nil, consistencyPct: nil, needMin: nil, debtMin: 17.25)]
        let metric = SleepModel.sleepDebtSeries(
            days: days, importedSleep: imported, napSleepMinByDay: [:])
        XCTAssertEqual(metric.latest ?? -1, 17.25, accuracy: 1e-9)
    }
}
