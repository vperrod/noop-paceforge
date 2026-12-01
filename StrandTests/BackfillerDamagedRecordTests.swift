import XCTest
@testable import Strand
import WhoopProtocol
import WhoopStore

/// A history frame whose payload CRC32 fails holds the acknowledgement, so the strap keeps its copy and sends
/// it again. The same damaged content in a later session is damaged on the strap, and is acknowledged. Every
/// frame here is built from made-up bytes, over a real on-disk store.
@MainActor
final class BackfillerDamagedRecordTests: XCTestCase {
    private final class Spy {
        var acked: [UInt32] = []
        var archived: [[UInt8]] = []
        var archiveSucceeds = true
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
    private func launch() async throws -> Backfiller {
        let spy = self.spy
        return Backfiller(store: try await WhoopStore(path: path), deviceId: "test",
                          ackTrim: { trim, _ in spy.acked.append(trim) },
                          rejectedSink: { frames, _, _ in
                              if spy.archiveSucceeds { spy.archived += frames }
                              return spy.archiveSucceeds
                          })
    }

    /// One session: the frames, then a HISTORY_END carrying `trim`.
    private func sync(_ backfiller: Backfiller, _ frames: [[UInt8]], trim: UInt32 = 500) async {
        backfiller.begin(family: .whoop4)
        for frame in frames { await backfiller.ingest(frame) }
        await backfiller.ingest(end(trim: trim))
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

    func testANewDamagedRecordHoldsTheAck() async throws {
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

    func testADifferentDamageHoldsAgain() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record, at: 13)])
        XCTAssertEqual(spy.acked, [])
    }

    func testADifferentDamageToTheSameByteHoldsAgain() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record)])
        await sync(backfiller, [damaged(record, mask: 0x02)])
        XCTAssertEqual(spy.acked, [])
    }

    func testAPermanentDamageSeenBesideAPassingOneDoesNotHoldOnceItArrivesAlone() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record), damaged(record, at: 13)])
        await sync(backfiller, [damaged(record), record])
        XCTAssertEqual(spy.acked, [500])
    }

    func testAnUnmappedLayoutThatPassesCRCIsArchivedAndAcknowledged() async throws {
        let backfiller = try await launch()
        await sync(backfiller, [record])
        XCTAssertEqual(spy.acked, [500])
        XCTAssertEqual(spy.archived, [record])
    }

    func testTheMemoryOfADamagedRecordSurvivesAnAppRestart() async throws {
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
        spy.archiveSucceeds = false
        await sync(backfiller, [damaged(record)])
        spy.archiveSucceeds = true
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

    func testADamagedFrameAheadOfAStartStillHolds() async throws {
        let start = frameFromPayload([], type: 49, seq: 0, cmd: 1)
        let backfiller = try await launch()
        await sync(backfiller, [damaged(record), start])
        XCTAssertEqual(spy.acked, [])
    }

    // MARK: which stray frames reach the offload

    func testARecordWhoseDamagedTypeReadsAsALiveTypeIsRouted() {
        // 47 with one bit cleared reads as 43, the live raw stream.
        XCTAssertTrue(Backfiller.isDamagedStrayHistoryFrame(damaged(record, at: 4, mask: 0x04), family: .whoop4))
    }

    func testARecordWhoseDamagedTypeReadsAsNoKnownTypeIsRouted() {
        XCTAssertTrue(Backfiller.isDamagedStrayHistoryFrame(damaged(record, at: 4, mask: 0x80), family: .whoop4))
    }

    func testADamagedLiveFrameIsNotRouted() {
        let live = frameFromPayload([UInt8](1...20), type: 40, seq: 3, cmd: 0)
        XCTAssertFalse(Backfiller.isDamagedStrayHistoryFrame(damaged(live), family: .whoop4))
    }

    func testAnIntactFrameIsNotRouted() {
        let live = frameFromPayload([UInt8](1...20), type: 43, seq: 3, cmd: 0)
        XCTAssertFalse(Backfiller.isDamagedStrayHistoryFrame(live, family: .whoop4))
    }

    // MARK: identity of a damaged frame

    private func key(_ frame: [UInt8], _ family: DeviceFamily = .whoop4) -> String {
        Backfiller.damagedFrameKey(frame, family: family, deviceId: "test")
    }

    func testTheLayoutVersionIsPartOfARecordsIdentity() {
        XCTAssertNotEqual(key(record), key(frameFromPayload([UInt8](1...40), type: 47, seq: 98, cmd: 0)))
    }

    func testTheFrameCounterIsNotPartOfAnEventFramesIdentity() {
        XCTAssertEqual(key(frameFromPayload([1, 2, 3, 4], type: 48, seq: 7, cmd: 1)),
                       key(frameFromPayload([1, 2, 3, 4], type: 48, seq: 8, cmd: 1)))
    }

    func testTheEnvelopeHeaderIsNotPartOfAWhoop5RecordsIdentity() {
        let first = puffinCommandFrame(cmd: 0, seq: 99, payload: [1, 2, 3, 4, 5], type: 47, header: [0x00, 0x01])
        let second = puffinCommandFrame(cmd: 0, seq: 99, payload: [1, 2, 3, 4, 5], type: 47, header: [0x01, 0x00])
        XCTAssertEqual(key(first, .whoop5), key(second, .whoop5))
    }

    func testEachStrapHasItsOwnMemory() {
        XCTAssertNotEqual(key(record), Backfiller.damagedFrameKey(record, family: .whoop4, deviceId: "other"))
    }
}
