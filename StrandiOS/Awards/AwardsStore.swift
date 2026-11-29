import Foundation
import StrandDesign
import WhoopStore

// The awards' readings and what is kept: the ledger (install day, highest step per award, celebrations not yet closed) and the
// challenges. The WHOOP awards read every strap day in the store; Activities counts the whole Workouts list.

@MainActor
final class AwardsStore: ObservableObject {
    static let shared = AwardsStore()

    @Published private(set) var counts: AwardCounts?
    @Published private(set) var days: [AwardDay] = []
    /// The local day of every activity on the Workouts list; nil when the list could not be read.
    @Published private(set) var activityDays: [String]?
    @Published private(set) var today = ""
    @Published private(set) var challenges: [AwardChallenge] = []
    @Published private(set) var ledger: AwardLedger?

    /// What a reading depends on besides the day: a data refresh or a workout write. The asking views re-read on it.
    static func dataKey(_ repo: Repository) -> String { "\(repo.refreshSeq)|\(repo.workoutEditSeq)" }

    /// The data and day the reading on show belongs to, and the read now running: the history is read once for each.
    private var loadedKey: String?
    private var reading: Task<Void, Never>?

    private static let ledgerKey = "noop.awards.ledger"
    private static let challengesKey = "noop.awards.challenges"

    private init() {
        guard !isFixture else { return }
        ledger = Self.stored(Self.ledgerKey)
        challenges = Self.stored(Self.challengesKey) ?? []
    }

    /// Celebrations earned and not yet closed, oldest first.
    var celebrations: [AwardCelebration] { presentsCelebrations ? ledger?.pending ?? [] : [] }

    func highest(_ kind: AwardKind) -> Int? { ledger?.highest[kind.rawValue] }

    /// A challenge's count, or nil when what it counts cannot be read.
    func progress(_ challenge: AwardChallenge) -> Int? {
        if challenge.kind == .activities {
            return activityDays.map { challenge.progress(days: days, activityDays: $0) }
        }
        return days.isEmpty ? nil : challenge.progress(days: days, activityDays: [])
    }

    func refresh(repo: Repository, now: Date = Date()) async {
        #if DEBUG
        if let fixture = AwardsFixture.reading {
            guard counts == nil else { return }
            ledger = fixture.ledger
            apply(days: fixture.days, activityDays: fixture.activityDays, today: fixture.today)
            return
        }
        #endif
        while let running = reading { await running.value }
        let today = Repository.logicalDayKey(now)
        let key = "\(Self.dataKey(repo))|\(today)"
        guard loadedKey != key else { return }
        // Not tied to the asking view: a screen that closes does not stop the read another one is waiting on.
        let task = Task {
            await read(repo: repo, today: today, key: key)
            reading = nil
        }
        reading = task
        await task.value
    }

    private func read(repo: Repository, today: String, key: String) async {
        // Strap days that cannot be read are not counted, the same as having none.
        let strap = (await repo.fullStrapDays() ?? []).map { row in
            AwardDay(day: row.day, charge: row.recovery, asleepMin: row.totalSleepMin,
                     strain21: row.strain.map { UnitFormatter.effortValue($0, scale: .whoop) })
        }
        let activity = await repo.countableWorkoutRows()?.map {
            Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval($0.startTs)))
        }
        apply(days: strap, activityDays: activity, today: today)
        // A failed or empty read is tried again on the next ask.
        loadedKey = activity == nil || strap.isEmpty ? nil : key
    }

    private func apply(days: [AwardDay], activityDays: [String]?, today: String) {
        var updated = ledger ?? AwardLedger(installDay: today)
        let counts = updated.record(days: days, activityDays: activityDays, today: today)
        if self.days != days { self.days = days }
        if self.activityDays != activityDays { self.activityDays = activityDays }
        if self.today != today { self.today = today }
        if self.counts != counts { self.counts = counts }
        save(updated)
    }

    func closeCelebration() {
        guard var updated = ledger else { return }
        updated.closeFirst()
        save(updated)
    }

    /// One value, so a step is never saved as dealt with while its waiting celebration is not.
    private func save(_ updated: AwardLedger) {
        guard ledger != updated else { return }
        ledger = updated
        store(updated, Self.ledgerKey)
    }

    private static func stored<Value: Decodable>(_ key: String) -> Value? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private func store<Value: Encodable>(_ value: Value, _ key: String) {
        guard !isFixture, let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    // MARK: Challenges

    func start(kind: AwardKind, target: Int, endDay: String) {
        challenges.append(AwardChallenge(id: UUID().uuidString, kind: kind, target: target, startDay: today, endDay: endDay))
        store(challenges, Self.challengesKey)
    }

    func remove(_ challenge: AwardChallenge) {
        challenges.removeAll { $0.id == challenge.id }
        store(challenges, Self.challengesKey)
    }

    // MARK: UI tests

    private var isFixture: Bool {
        #if DEBUG
        return AwardsFixture.reading != nil
        #else
        return false
        #endif
    }

    private var presentsCelebrations: Bool {
        #if DEBUG
        // Other UI tests seed history while they run; only an awards fixture may put a celebration over their screens.
        if CommandLine.arguments.contains("--demo-seed") { return isFixture }
        #endif
        return true
    }
}

#if DEBUG
/// Made-up history for simulator screenshots and UI tests: `-AwardsFixture normal | celebrate`. Nothing here is real data.
enum AwardsFixture {
    struct Reading {
        var days: [AwardDay]
        var activityDays: [String]
        var today: String
        var ledger: AwardLedger
    }

    static let reading: Reading? = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "-AwardsFixture"), args.index(after: i) < args.endIndex else { return nil }
        let celebrates = args[args.index(after: i)] == "celebrate"
        let today = "2030-03-13"
        let green = celebrates ? 25 : 17
        let days = (0..<38).map { back in
            AwardDay(day: DailyTiming.addDays(today, back - 37), charge: back < green ? 78 : 52,
                     asleepMin: back % 2 == 0 ? 440 : 395, strain21: back % 14 == 0 ? 15.2 : 11.0)
        }
        let activity = (0..<37).map { DailyTiming.addDays(today, -$0) }
        // For the celebration the awards were installed 17 days ago, before the 25th green day.
        let ledger = celebrates
            ? AwardLedger(installDay: DailyTiming.addDays(today, -17),
                          counted: Set(AwardKind.allCases.map(\.rawValue)),
                          highest: ["chargeStreak": 30, "greenDays": 10, "sevenHourNights": 5, "hardDays": 1, "activities": 25])
            : AwardLedger(installDay: today)
        return Reading(days: days, activityDays: activity, today: today, ledger: ledger)
    }()
}
#endif
