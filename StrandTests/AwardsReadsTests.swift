import XCTest
import SQLite3
import WhoopStore
@testable import Strand

/// What the awards count from: the whole strap history or nothing, and a signal that the workout list changed.
@MainActor
final class AwardsReadsTests: XCTestCase {
    private let source = "my-whoop"

    private func day(_ key: String) -> DailyMetric {
        DailyMetric(day: key, totalSleepMin: 450, efficiency: 0.9, deepMin: 90, remMin: 100, lightMin: 260,
                    disturbances: 1, restingHr: 50, avgHrv: 50, recovery: 60, strain: 10, exerciseCount: 0)
    }

    private func makeRepo(_ store: WhoopStore) -> Repository {
        let repo = Repository(deviceId: source)
        repo.setStoreForTesting(store)
        return repo
    }

    private func workout(_ start: Int, source: String = "manual") -> WorkoutRow {
        WorkoutRow(startTs: start, endTs: start + 1_800, sport: "Synthetic", source: source, durationS: 1_800,
                   energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil,
                   steps: nil)
    }

    /// A store on disk with one strap day, and its path.
    private func storeOnDisk() async throws -> (WhoopStore, String) {
        let path = NSTemporaryDirectory() + "awards-reads-\(UUID().uuidString).sqlite"
        addTeardownBlock { try? FileManager.default.removeItem(atPath: path) }
        let store = try await WhoopStore(path: path)
        _ = try await store.upsertDailyMetrics([day("2030-03-01")], deviceId: source + "-noop")
        return (store, path)
    }

    private func run(_ sql: String, at path: String) {
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 5_000)
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
    }

    func testAReadableHistoryGivesEveryStrapDay() async throws {
        let (store, _) = try await storeOnDisk()
        let days = await makeRepo(store).fullStrapDays()
        XCTAssertEqual(days?.map(\.day), ["2030-03-01"])
    }

    func testAHistoryOnlyPartlyReadableIsNotGivenAsTheWholeOne() async throws {
        // The daily rows still read; the sleep sessions do not.
        let (store, path) = try await storeOnDisk()
        run("DROP TABLE sleepSession", at: path)
        let days = await makeRepo(store).fullStrapDays()
        XCTAssertNil(days)
    }

    func testSavingAWorkoutMovesTheEditCount() async throws {
        let repo = makeRepo(try await WhoopStore.inMemory())
        await repo.saveManualWorkout(workout(1_900_000_000))
        XCTAssertEqual(repo.workoutEditSeq, 1)
    }

    func testDeletingAWorkoutMovesTheEditCount() async throws {
        let repo = makeRepo(try await WhoopStore.inMemory())
        await repo.deleteWorkout(workout(1_900_000_000))
        XCTAssertEqual(repo.workoutEditSeq, 1)
    }

    func testDismissingADetectedWorkoutMovesTheEditCount() async throws {
        let repo = makeRepo(try await WhoopStore.inMemory())
        let spans = repo.dismissedDetectedSpans
        defer { repo.dismissedDetectedSpans = spans }
        await repo.dismissDetected(workout(1_900_000_000, source: source + "-noop"))
        XCTAssertEqual(repo.workoutEditSeq, 1)
    }

    func testMergingWorkoutsMovesTheEditCount() async throws {
        let repo = makeRepo(try await WhoopStore.inMemory())
        await repo.mergeWorkouts([workout(1_900_000_000), workout(1_900_001_800)], into: workout(1_900_000_000))
        XCTAssertGreaterThan(repo.workoutEditSeq, 0)
    }
}
