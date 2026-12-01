import XCTest
@testable import Strand
import WhoopProtocol
import WhoopStore

/// A history section holding a frame whose payload CRC32 fails is not acknowledged the first time, so the strap
/// keeps its copy and sends it again. The next time the same section (same trim cursor) arrives damaged, it is
/// acknowledged. Every frame here is built from made-up bytes, over a real on-disk store.
@MainActor
final class BackfillerDamagedRecordTests: XCTestCase {
    private final class Spy {
        var acked: [UInt32] = []
        var archived: [[UInt8]] = []
        var archiveResult = RawHistoryArchive.Result.written(count: 1)
        /// Gravity rows handed to the store, so a record that reached it can be counted.
        var rowsOffered = 0
    }

    /// A real store whose damaged-section memory can be made unreadable or unwritable.
    private final class FlakyStore: BackfillStoreWriting {
        struct Failure: Error {}
        let base: WhoopStore
        let failsReads: Bool
        let failsWrites: Bool
        let spy: Spy
        init(_ base: WhoopStore, spy: Spy, failsReads: Bool, failsWrites: Bool) {
            self.base = base
            self.spy = spy
            self.failsReads = failsReads
            self.failsWrites = failsWrites
        }
        func insert(_ streams: Streams, deviceId: String) async throws
            -> (hr: Int, rr: Int, events: Int, battery: Int, spo2: Int, skinTemp: Int, resp: Int, gravity: Int) {
            spy.rowsOffered += streams.gravity.count
            return try await base.insert(streams, deviceId: deviceId)
        }
        func enqueueRawBatch(_ meta: RawBatchMeta, frames: [[UInt8]]) async throws {
            try await base.enqueueRawBatch(meta, frames: frames)
        }
        func setCursor(_ name: String, _ value: Int) async throws {
            if failsWrites, name.hasPrefix("damaged:") { throw Failure() }
            try await base.setCursor(name, value)
        }
        func deleteCursor(_ name: String) async throws {
            try await base.deleteCursor(name)
        }
        func cursor(_ name: String) async throws -> Int? {
            if failsReads { throw Failure() }
            return try await base.cursor(name)
        }
    }

    private let spy = Spy()
    private var path = ""

    override func setUp() async throws {
        path = NSTemporaryDirectory() + "damaged-\(UUID().uuidString).sqlite"
    }

    override func tearDown() async throws {
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) }
    }

    /// A Backfiller over the store at `path`, as a freshly launched app would build it.
    private func launch(failsReads: Bool = false, failsWrites: Bool = false) async throws -> Backfiller {
        let spy = self.spy
        let store = FlakyStore(try await WhoopStore(path: path), spy: spy, failsReads: failsReads, failsWrites: failsWrites)
        return Backfiller(store: store, deviceId: "test",
                          ackTrim: { trim, _ in spy.acked.append(trim) },
                          rejectedSink: { frames, _, _ in
                              if case .written = spy.archiveResult { spy.archived += frames }
                              return spy.archiveResult
                          })
    }

    /// One session: the frames, then a HISTORY_END carrying `trim`.
    private func sync(_ backfiller: Backfiller, _ frames: [[UInt8]], trim: UInt32 = 500) async {
        backfiller.begin(family: .whoop4)
        for frame in frames { await backfiller.ingest(frame) }
        await backfiller.ingest(end(trim: trim))
    }

    private let start = frameFromPayload([], type: 49, seq: 0, cmd: 1)

    /// An intact WHOOP 4.0 version-25 record (invented values: the stated second, gravity of exactly 1 g) that
    /// decodes to one gravity row.
    private func v25Record(unix: UInt32) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: 76)
        for i in 0..<4 { data[4 + i] = UInt8((unix >> (8 * UInt32(i))) & 0xFF) }
        data[70] = 0x00; data[71] = 0x40   // gravity z = 16384 / 16384 g
        return frameFromPayload(data, type: 47, seq: 25, cmd: 0)
    }

    private func live(type: UInt8) -> [UInt8] {
        frameFromPayload([UInt8](1...20), type: type, seq: 3, cmd: 0)
    }

    private func end(trim: UInt32) -> [UInt8] {
        let unix: [UInt8] = [0x00, 0xF1, 0x53, 0x65]
        let cursor = (0..<4).map { UInt8((trim >> (8 * $0)) & 0xFF) }
        return frameFromPayload(unix + [0, 0, 0, 0, 0, 0] + cursor, type: 49, seq: 0, cmd: 2)
    }

    /// An intact history record of a layout nothing maps (version 99).
    private let record = frameFromPayload([UInt8](1...40), type: 47, seq: 99, cmd: 0)

    private func damaged(_ frame: [UInt8], at index: Int = 12, mask: UInt8 = 0x01) -> [UInt8] {
        var copy = frame
        copy[index] ^= mask
        return copy
    }

    // MARK: the acknowledgement

    func testANewDamagedSectionHoldsTheAck() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(spy.acked, [])
    }

    func testADamagedRecordIsArchivedWhileTheAckIsHeld() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(spy.archived, [damaged(record)])
    }

    func testTheSameDamageInALaterSessionIsAcknowledged() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(spy.acked, [500])
    }

    func testDifferentDamageOnTheSecondDeliveryOfTheSameSectionIsAcknowledged() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record, at: 13, mask: 0x02)])
        XCTAssertEqual(spy.acked, [500])
    }

    func testADifferentDamagedSectionHoldsOnce() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record)], trim: 501)
        XCTAssertEqual(spy.acked, [500])
        await sync(backfiller, [damaged(record)], trim: 501)
        XCTAssertEqual(spy.acked, [500, 501])
    }

    // MARK: nothing ahead of a lost END is lost

    func testAnIntactV25RecordReachesTheStore() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [v25Record(unix: 1_700_000_100)])
        XCTAssertEqual(spy.rowsOffered, 1)
    }

    func testRecordsAheadOfADamagedEndAreStoredWithTheNextSection() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [start, v25Record(unix: 1_700_000_100), damaged(end(trim: 499)),
                                start, v25Record(unix: 1_700_000_101)])
        XCTAssertEqual(spy.rowsOffered, 2)
    }

    func testRecordsAheadOfAnEndDamagedDifferentlyTheSecondTimeAreStoredBeforeTheAck() async throws {
        let backfiller = try await launch()
        let first = [start, v25Record(unix: 1_700_000_100), damaged(end(trim: 499)),
                     start, v25Record(unix: 1_700_000_101)]
        let second = [start, v25Record(unix: 1_700_000_100), damaged(end(trim: 499), at: 13, mask: 0x02),
                      start, v25Record(unix: 1_700_000_101)]
        await sync(backfiller, first)
        await sync(backfiller, second)
        XCTAssertEqual(spy.acked, [500])
        XCTAssertEqual(spy.rowsOffered, 4)
    }

    func testRecordsAheadOfAStartWithoutAnEndAreStoredWithTheNextSection() async throws {
        // The END is gone, as when the reassembler drops it for a bad header.
        let backfiller = try await launch()
        await sync(backfiller, [start, v25Record(unix: 1_700_000_100), start, v25Record(unix: 1_700_000_101)])
        XCTAssertEqual(spy.rowsOffered, 2)
    }

    // MARK: a trim value that comes round again starts fresh

    func testASettledSectionIsForgottenSoTheSameTrimLaterHoldsAgain() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(spy.acked, [500])
    }

    // MARK: damaged live frames hold nothing

    func testADamagedRealtimeFrameDoesNotHold() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(live(type: 43))])
        XCTAssertEqual(spy.acked, [500])
    }

    func testADamagedEventFrameDoesNotHold() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(live(type: 48))])
        XCTAssertEqual(spy.acked, [500])
    }

    func testADamagedConsoleFrameDoesNotHold() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(live(type: 50))])
        XCTAssertEqual(spy.acked, [500])
        XCTAssertNil(backfiller.damagedSyncBanner)
    }

    // MARK: the message

    func testAHeldSyncShowsTheHoldMessage() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(backfiller.damagedSyncBanner, Backfiller.damagedHoldBanner)
    }

    func testAConfirmedSectionSaysItArrivedTwiceAndTheCopyWasKept() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(backfiller.damagedSyncBanner,
                       "Part of the strap's history arrived damaged twice, so NOOP confirmed it to the strap. The damaged copy was kept.")
    }

    func testAConfirmedSectionWithAFullArchiveClaimsNoCopy() async throws {
        let backfiller = try await launch()
        spy.archiveResult = .capReached(count: 1)
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(backfiller.damagedSyncBanner,
                       "Part of the strap's history arrived damaged twice, so NOOP confirmed it to the strap. The archive is full, so no copy was kept.")
    }

    // MARK: a memory that fails

    func testAnUnreadableMemoryAcknowledgesInsteadOfStalling() async throws {
        let backfiller = try await launch(failsReads: true)
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(spy.acked, [500])
        XCTAssertEqual(backfiller.damagedSyncBanner, Backfiller.confirmedDamageBanner(isRepeat: false, hasCopy: true))
    }

    func testAnUnwritableMemoryHoldsAsAStoreFailure() async throws {
        let backfiller = try await launch(failsWrites: true)
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(spy.acked, [])
        XCTAssertTrue(backfiller.persistStalled)
    }

    func testAnUnmappedLayoutThatPassesCRCIsArchivedAndAcknowledged() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [record])
        XCTAssertEqual(spy.acked, [500])
        XCTAssertEqual(spy.archived, [record])
    }

    func testTheMemoryOfADamagedSectionSurvivesAnAppRestart() async throws {
        await sync(try await launch(), [damaged(record)])
        await sync(try await launch(), [damaged(record)])
        XCTAssertEqual(spy.acked, [500])
    }

    func testALaterEndInTheHeldSessionIsNotAcknowledged() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        await backfiller.ingest(end(trim: 501))
        XCTAssertEqual(spy.acked, [])
    }

    func testARepeatInsideTheSameSessionStillHolds() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        await backfiller.ingest(damaged(record))
        await backfiller.ingest(end(trim: 500))
        XCTAssertEqual(spy.acked, [])
    }

    func testAFailedArchiveRemembersNothing() async throws {
        let backfiller = try await launch()
        spy.archiveResult = .failed
        await sync(backfiller, [damaged(record)])
        spy.archiveResult = .written(count: 1)
        await sync(backfiller, [damaged(record)])
        XCTAssertEqual(spy.acked, [])
    }

    func testARecordWithADamagedTypeByteHoldsAndIsArchived() async throws {
        let frame = damaged(record, at: 4, mask: 0x80)
        let backfiller = try await launch()
        await sync(backfiller, [frame])
        XCTAssertEqual(spy.acked, [])
        XCTAssertEqual(spy.archived, [frame])
    }

    func testADamagedEndAheadOfAStartStillHolds() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(end(trim: 499)), start])
        XCTAssertEqual(spy.acked, [])
    }

    // MARK: what counts as damaged history

    private func isHistory(_ frame: [UInt8]) -> Bool {
        Backfiller.isDamagedHistoryContent(frame, family: .whoop4)
    }

    func testARecordWhoseDamagedTypeReadsAsARealtimeTypeCounts() {
        // 47 with one bit cleared reads as 43, the live raw stream.
        XCTAssertTrue(isHistory(damaged(record, at: 4, mask: 0x04)))
    }

    func testARecordWhoseDamagedTypeReadsAsAnEventCounts() {
        // 47 ^ 0x1F reads as 48.
        XCTAssertTrue(isHistory(damaged(record, at: 4, mask: 0x1F)))
    }

    func testDamagedSyncMetadataCounts() {
        XCTAssertTrue(isHistory(damaged(end(trim: 500))))
    }

    func testADamagedRealtimeFrameDoesNotCount() {
        XCTAssertFalse(isHistory(damaged(live(type: 40))))
    }

    func testAnIntactRecordDoesNotCount() {
        XCTAssertFalse(isHistory(record))
    }

    // MARK: the memory is per strap and section

    func testEachStrapHasItsOwnMemory() {
        XCTAssertNotEqual(Backfiller.damagedSectionKey(deviceId: "test", trim: 500),
                          Backfiller.damagedSectionKey(deviceId: "other", trim: 500))
    }
}
