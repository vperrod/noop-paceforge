import SwiftUI

/// Fetches PaceForge's JSON with the sync client's endpoint and Keychain token.
/// UI tests run without a server: `-PaceForgeFixture` serves the files from `PF_FIXTURE_JSON` instead.
enum PFAPI {
    #if DEBUG
    @MainActor private static var fixtureCorrectionApplied = false
    #endif
    /// Path (relative to the PaceForge root) -> JSON value or markdown text, for the UI-test fixture.
    static let fixture: [String: Any]? = {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-PaceForgeFixture") else { return nil }
        let environment = ProcessInfo.processInfo.environment
        let data: Data?
        if let packed = environment["PF_FIXTURE_DEFLATE"] {
            // A real-size fixture (the perf tests) is too big for one launch variable as text: base64 of raw DEFLATE.
            data = Data(base64Encoded: packed).flatMap { try? ($0 as NSData).decompressed(using: .zlib) as Data }
        } else {
            data = environment["PF_FIXTURE_JSON"]?.data(using: .utf8)
        }
        guard let data, let files = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return files
        #else
        return nil
        #endif
    }()

    static var isFixture: Bool { fixture != nil }

    /// Whether the saved copies on the phone (the last good documents, the Today arrangement, the hidden cards, the Healthspan
    /// weeks) are in play. They always are on a real run; a fixture run ignores them so every UI test starts clean, unless a UI
    /// test asks to start from saved state (`PFSavedStateSeed`).
    static var usesPhoneState: Bool { !isFixture || PFSavedStateSeed.isRequested }

    /// The phone's today, or the fixed day a UI-test fixture is written for.
    static var todayISO: String {
        #if DEBUG
        if let day = fixture?["today"] as? String { return day }
        #endif
        return PFFormat.isoString(Date())
    }

    /// UI-test switches that swap one fixture file for its alternative, so a screen's second state can be
    /// captured: `-PaceForgeBehaviourInsufficient` serves a behaviour list with no qualifying question, and so on.
    #if DEBUG
    private static let fixtureVariants: [(flag: String, path: String, alternate: String)] = [
        ("-PaceForgeBehaviourInsufficient", "data/behaviour-impact.json", "data/behaviour-impact.insufficient.json"),
        // Race week on (the default fixture is outside race week, so the plain countdown still shows).
        ("-PaceForgeRaceWeek", "data/race-week.json", "data/race-week.active.json"),
        ("-PaceForgeSimsEmpty", "data/hyrox-sim-analysis.json", "data/hyrox-sim-analysis.empty.json"),
        ("-PaceForgeSimsEmpty", "data/hyrox-sims.json", "data/hyrox-sims.empty.json"),
        ("-PaceForgeEasyPending", "data/easy-mode.json", "data/easy-mode.pending.json"),
        ("-PaceForgeEasyIdle", "data/easy-mode.json", "data/easy-mode.idle.json"),
        ("-PaceForgeMuscleCalibrating", "data/muscle-check.json", "data/muscle-check.calibrating.json"),
        // "Where you stand" with sex and age missing: the not-applicable state.
        ("-PaceForgeStandingNotApplicable", "data/standing.json", "data/standing.na.json"),
        // No ride-metrics.json at all (rides hidden), and a ride whose stream file is missing (no chart).
        ("-PaceForgeRideNone", "data/ride-metrics.json", "data/ride-metrics.missing.json"),
        // A card hidden in PaceForge itself (dismissed.json), united with the ones hidden on the phone.
        ("-PaceForgeServerDismissed", "data/dismissed.json", "data/dismissed.server.json"),
        ("-PaceForgeRideNoStream", "data/bike/streams/2030-03-13.json", "data/bike/streams/2030-03-13.missing.json"),
        // A workout whose recording ended at the stop: Garmin's own readings after it (kind garmin_2min).
        ("-PaceForgeHRRGarmin", "data/details/9000000001.json", "data/details/9000000001.garmin.json"),
        // Insights v2 with little data behind it (every item's "not enough data" state), and no insights-v2.json at all.
        ("-PaceForgeInsightsSparse", "data/insights-v2.json", "data/insights-v2.sparse.json"),
        ("-PaceForgeInsightsMissing", "data/insights-v2.json", "data/insights-v2.missing.json"),
        // Daily intel: a vital far out of its range (the red Health monitor tile and its alert), every item unavailable, and no file.
        ("-PaceForgeIntelAlert", "data/daily-intel.json", "data/daily-intel.alert.json"),
        ("-PaceForgeIntelUnavailable", "data/daily-intel.json", "data/daily-intel.unavailable.json"),
        ("-PaceForgeIntelMissing", "data/daily-intel.json", "data/daily-intel.missing.json"),
        // Phase 4 documents: every one unavailable (the server's own reason), none served, a fresh install with no streak alive,
        // and a Journal impact with nothing clear yet.
        ("-PaceForgePhase4Unavailable", "data/healthspan.json", "data/healthspan.unavailable.json"),
        ("-PaceForgePhase4Unavailable", "data/journal-impact.json", "data/journal-impact.unavailable.json"),
        ("-PaceForgePhase4Unavailable", "data/highlights.json", "data/highlights.unavailable.json"),
        ("-PaceForgePhase4Unavailable", "data/monthly-report.json", "data/monthly-report.unavailable.json"),
        ("-PaceForgePhase4Unavailable", "data/my-plan.json", "data/my-plan.unavailable.json"),
        ("-PaceForgePhase4Missing", "data/healthspan.json", "data/healthspan.missing.json"),
        ("-PaceForgePhase4Missing", "data/journal-impact.json", "data/journal-impact.missing.json"),
        ("-PaceForgePhase4Missing", "data/highlights.json", "data/highlights.missing.json"),
        ("-PaceForgePhase4Missing", "data/monthly-report.json", "data/monthly-report.missing.json"),
        ("-PaceForgePhase4Missing", "data/my-plan.json", "data/my-plan.missing.json"),
        ("-PaceForgeNoStreak", "data/highlights.json", "data/highlights.nostreak.json"),
        ("-PaceForgeJournalImpactEmpty", "data/journal-impact.json", "data/journal-impact.empty.json"),
        // No journal-view.json at all (build 530): the journal screens say so, and the older Journal impact screen shows its earlier content.
        ("-PaceForgeJournalViewMissing", "data/journal-view.json", "data/journal-view.missing.json"),
        // A Garmin run at 07:10 on the fixture day with a coach analysis: the run My Day's synthetic day lists (`-MyDayFixture full`).
        ("-PaceForgeMyDayRun", "data/activities.json", "data/activities.myday.json"),
        ("-PaceForgeMyDayRun", "data/analyses/index.json", "data/analyses/index.myday.json"),
        // Things waiting on the athlete (the default fixture has none, so the Needs you card is absent).
        ("-PaceForgeNeedsYou", "data/needs-you.json", "data/needs-you.active.json"),
        // No today-call.json at all: the Today cards fall back to the snapshot's own data.
        ("-PaceForgeTodayCallMissing", "data/today-call.json", "data/today-call.missing.json"),
        // The synthetic strength session without its race stamp: a race has its own results layout and no workout story.
        ("-PaceForgeStrengthNotRace", "data/details/9000000002.json", "data/details/9000000002.plain.json"),
    ]
    #endif

    private static func fixtureKey(_ path: String) -> String {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        for variant in fixtureVariants where variant.path == path && arguments.contains(variant.flag) {
            return variant.alternate
        }
        #endif
        return path
    }

    static var isConfigured: Bool { isFixture || SelfHostedPushClient.paceForgeIsConfigured }

    static func fetch(_ path: String) async throws -> Data {
        if let files = fixture {
            #if DEBUG
            // Offline: every request fails, so the tab keeps showing what it read from the phone.
            if ProcessInfo.processInfo.arguments.contains("-PaceForgeFetchFails") { throw URLError(.notConnectedToInternet) }
            #endif
            var key = fixtureKey(path)
            #if DEBUG
            if await fixtureCorrectionApplied, files[key + ".after-correction"] != nil { key += ".after-correction" }
            #endif
            guard let value = files[key] else { throw CocoaError(.fileNoSuchFile) }
            if let text = value as? String { return Data(text.utf8) }
            return try JSONSerialization.data(withJSONObject: value)
        }
        let data: Data
        do {
            data = try await SelfHostedPushClient.paceForgeGet(path)
        } catch {
            if !isCancelled(error) {
                let code = (error as? URLError)?.errorCode ?? (error as NSError).code
                NoopDiag.crumb("pf.doc failed \(path)", ["error_code": Double(code)])
            }
            throw error
        }
        PFStore.write(data, path: path)
        // The big documents only (state, fitness, activities, ...), so one refresh does not fill the breadcrumb ring.
        if data.count >= 100_000 { NoopDiag.crumb("pf.doc \(path)", ["bytes": Double(data.count)]) }
        return data
    }

    /// The server answered, or it did not; a missing optional document just leaves its section out.
    static func fetchOptional(_ path: String) async -> Data? {
        try? await fetch(path)
    }

    /// One optional document of a refresh: its bytes, and whether the server could not be asked for it.
    struct OptionalDoc {
        var path: String
        var data: Data?
        var failed: Bool
    }

    /// An optional document of the refresh bundle. A document the server does not serve (404) is absent, not failed. When the
    /// server cannot be asked, the saved copy stands in and the path is reported failed, so an empty-looking section is told apart
    /// from a document that really is empty.
    static func fetchDoc(_ path: String) async -> OptionalDoc {
        do {
            return OptionalDoc(path: path, data: try await fetch(path), failed: false)
        } catch {
            if isAbsent(error) { return OptionalDoc(path: path, data: nil, failed: false) }
            let kept = usesPhoneState ? PFStore.read(path: path) : nil
            // A request that was cancelled says nothing about the server (see `load`), so it is no failure to report.
            return OptionalDoc(path: path, data: kept, failed: !isCancelled(error))
        }
    }

    /// The server answered "not found" (a fixture without the file counts the same).
    private static func isAbsent(_ error: Error) -> Bool {
        if let failure = error as? SelfHostedPushClient.Failure, case .httpStatus(404, _) = failure { return true }
        return (error as? CocoaError)?.code == .fileNoSuchFile
    }

    /// "data/needs-you.json" reads "needs you"; "data/analyses/index.json" reads "analyses".
    static func documentName(_ path: String) -> String {
        var parts = path.split(separator: "/").map(String.init)
        guard var last = parts.popLast() else { return path }
        if last == "index.json", let parent = parts.last { last = parent }
        return last.replacingOccurrences(of: ".json", with: "")
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
    }

    /// The one write the app makes: today's 1-5 "how do you feel" answer. Returns the server's answer body.
    /// In a UI-test fixture the `api/feel` entry stands in for the server, or the call fails when it has none.
    static func postFeel(_ value: Int) async throws -> Data {
        if let files = fixture {
            // `-PaceForgeFeelFails` makes the save fail, to capture the "couldn't save" message.
            if ProcessInfo.processInfo.arguments.contains("-PaceForgeFeelFails") { throw URLError(.notConnectedToInternet) }
            guard let reply = files["api/feel"] else { throw CocoaError(.fileNoSuchFile) }
            return try JSONSerialization.data(withJSONObject: reply)
        }
        return try await SelfHostedPushClient.paceForgePost("api/feel", body: ["feel": value])
    }

    /// The app's only other write: a typed tape or field-test phrase to `api/app/log`. Returns the status and body
    /// whatever the status, so the sheet can show the server's own plain-English refusal. In a UI-test fixture the
    /// `api/app/log` entry stands in for the server (200), or the call fails when it has none.
    static func postLog(kind: PFLogKind, text: String) async throws -> (status: Int, data: Data) {
        if let files = fixture {
            guard let reply = files["api/app/log"] else { throw CocoaError(.fileNoSuchFile) }
            let data = try JSONSerialization.data(withJSONObject: reply)
            return (200, data)
        }
        return try await SelfHostedPushClient.paceForgePostReturningStatus(
            "api/app/log", body: PFLog.requestBody(kind: kind, text: text))
    }

    /// `POST api/app/answer` with the app bearer: one answer to a Needs you item. Returns the status and body whatever the
    /// status, so the card can show the server's own plain-English refusal. In a UI-test fixture the `api/app/answer` entry
    /// stands in for the server (200), or the call fails when it has none or `-PaceForgeAnswerFails` is set.
    static func postAnswer(_ body: [String: Any]) async throws -> (status: Int, data: Data) {
        if let files = fixture {
            if ProcessInfo.processInfo.arguments.contains("-PaceForgeAnswerFails") { throw URLError(.notConnectedToInternet) }
            guard let reply = files["api/app/answer"] else { throw CocoaError(.fileNoSuchFile) }
            return (200, try JSONSerialization.data(withJSONObject: reply))
        }
        return try await SelfHostedPushClient.paceForgePostReturningStatus("api/app/answer", body: body)
    }

    /// Send one user message to the shared PaceForge Coach. The server runs the same coach job and
    /// stores its reply in `api/state`, which the iPhone refreshes into the existing transcript.
    static func postCoachMessage(_ message: String, sessionID: String? = nil,
                                 proposalOnly: Bool = false, reassessActivityID: String? = nil) async throws -> (status: Int, data: Data) {
        if let fixture {
            guard let reply = fixture["api/app/chat"] else { throw CocoaError(.fileNoSuchFile) }
            return (200, try JSONSerialization.data(withJSONObject: reply))
        }
        var body: [String: Any] = ["message": String(message.prefix(2_000))]
        if let sessionID, !sessionID.isEmpty { body["session_id"] = sessionID }
        if proposalOnly { body["proposal_only"] = true }
        if let reassessActivityID { body["reassess_activity_id"] = reassessActivityID }
        return try await SelfHostedPushClient.paceForgePostReturningStatus("api/app/chat", body: body)
    }

    /// `POST api/app/job` with the app bearer: the door to PaceForge's write actions (docs/app-job-contract.md). Returns the status, the
    /// body and the `Retry-After` seconds whatever the status. In a UI-test fixture the `api/app/job` entry stands in for the server (200),
    /// or the call fails when it has none or `-PaceForgeJobFails` is set.
    static func postJob(_ body: [String: Any], timeout: TimeInterval) async throws -> (status: Int, data: Data, retryAfter: Int?) {
        if let files = fixture {
            if ProcessInfo.processInfo.arguments.contains("-PaceForgeJobFails") { throw URLError(.notConnectedToInternet) }
            guard let reply = files["api/app/job"] else { throw CocoaError(.fileNoSuchFile) }
            #if DEBUG
            if body["job"] as? String == "workout-correction" {
                await MainActor.run { fixtureCorrectionApplied = true }
            }
            #endif
            return (200, try JSONSerialization.data(withJSONObject: reply), nil)
        }
        return try await SelfHostedPushClient.paceForgeJobRequest("POST", "api/app/job", body: body, timeout: timeout)
    }

    static func postGarminWatchFix(_ body: [String: Any]) async throws -> (status: Int, data: Data, retryAfter: Int?) {
        if fixture != nil {
            return (200, Data("{\"ok\":true}".utf8), nil)
        }
        return try await SelfHostedPushClient.paceForgeJobRequest("POST", "api/garmin/watch-fix", body: body, timeout: 45)
    }

    static func postErgBuilderSync() async throws -> (status: Int, data: Data, retryAfter: Int?) {
        if fixture != nil {
            return (200, Data("{\"ok\":true}".utf8), nil)
        }
        return try await SelfHostedPushClient.paceForgeJobRequest("POST", "api/ergbuilder/sync", body: [:], timeout: 45)
    }

    /// `GET api/app/job/<id>`: where a slow job stands. The id is digits only (`PFJobReply` checks it before it is used here). In a
    /// UI-test fixture the `api/app/job/status` entry stands in for the server.
    static func jobStatus(_ id: String) async throws -> (status: Int, data: Data, retryAfter: Int?) {
        if let files = fixture {
            guard let reply = files["api/app/job/status"] else { throw CocoaError(.fileNoSuchFile) }
            return (200, try JSONSerialization.data(withJSONObject: reply), nil)
        }
        return try await SelfHostedPushClient.paceForgeJobRequest("GET", "api/app/job/\(id)", body: nil, timeout: 30)
    }

    /// One line for the error card: the server host and why the request failed. No token, no path.
    static func failureDetail(_ error: Error) -> String {
        let host = SelfHostedPushClient.paceForgeHost ?? "no endpoint"
        let reason: String
        switch error {
        case let failure as SelfHostedPushClient.Failure:
            switch failure {
            case .httpStatus(let code, _): reason = "HTTP \(code)"
            default: reason = failure.localizedDescription
            }
        case let urlError as URLError:
            reason = "\(urlError.code.rawValue) \(urlError.localizedDescription)"
        case is CocoaError:
            reason = "unreadable data"
        default:
            reason = error.localizedDescription
        }
        return "\(host): \(reason)"
    }

    /// True when the server could not be asked (no connection, no route, no answer in time); false when it answered, with an error status,
    /// its login page or something unreadable.
    static func isUnreachable(_ error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        return PFReachability.isUnreachable(urlError.code)
    }

    /// The HTTP status the server answered with, when the failure was one.
    static func httpStatus(_ error: Error) -> Int? {
        guard let failure = error as? SelfHostedPushClient.Failure, case .httpStatus(let code, _) = failure else { return nil }
        return code
    }

    static func isCancelled(_ error: Error) -> Bool {
        (error as? URLError)?.code == .cancelled || error is CancellationError
    }

    /// One more attempt when the first was cancelled client-side (URLError.cancelled, code -999).
    static func fetchBundleRetryingCancel() async throws -> Fetched {
        do { return try await fetchDocuments() }
        catch where isCancelled(error) { return try await fetchDocuments() }
    }

    static func fetchBundle() async throws -> PFRawBundle { try await fetchDocuments().raw }

    /// The documents of one refresh, with a digest of their bytes: an unchanged digest means the snapshot built from the last
    /// fetch is still current, so it need not be built and published again.
    struct Fetched {
        var raw: PFRawBundle
        var digest: Int
        var bytes: Int
        /// Paths of the optional documents the server could not be asked for; each holds its saved copy, or nothing.
        var failed: [String]
    }

    static func fetchDocuments() async throws -> Fetched {
        async let projection = fetchDoc("data/projection.json")
        async let body = fetchDoc("data/body.json")
        async let hyrox = fetchDoc("data/hyrox_analysis.json")
        async let activities = fetchDoc("data/activities.json")
        async let analyses = fetchDoc("data/analyses/index.json")
        async let bodyProgress = fetchDoc("data/body-progress.json")
        async let alerts = fetchDoc("data/alerts.json")
        async let readiness = fetchDoc("data/readiness-explained.json")
        async let feelSummary = fetchDoc("data/feel-summary.json")
        async let whatChanged = fetchDoc("data/what-changed.json")
        async let explainers = fetchDoc("data/metric-explainers.json")
        async let behaviour = fetchDoc("data/behaviour-impact.json")
        async let raceWeek = fetchDoc("data/race-week.json")
        async let hyroxSims = fetchDoc("data/hyrox-sims.json")
        async let hyroxSimAnalysis = fetchDoc("data/hyrox-sim-analysis.json")
        async let easyMode = fetchDoc("data/easy-mode.json")
        async let muscle = fetchDoc("data/muscle-check.json")
        async let tape = fetchDoc("data/tape.json")
        async let standing = fetchDoc("data/standing.json")
        async let insightsV2 = fetchDoc("data/insights-v2.json")
        async let dailyIntel = fetchDoc("data/daily-intel.json")
        async let healthspan = fetchDoc(PFDocPath.healthspan)
        async let journalImpact = fetchDoc(PFDocPath.journalImpact)
        async let highlights = fetchDoc(PFDocPath.highlights)
        async let monthlyReport = fetchDoc(PFDocPath.monthlyReport)
        async let myPlan = fetchDoc(PFDocPath.myPlan)
        async let rideMetrics = fetchDoc("data/ride-metrics.json")
        async let dismissed = fetchDoc("data/dismissed.json")
        async let todayLayout = fetchDoc("data/today-layout.json")
        async let needsYou = fetchDoc("data/needs-you.json")
        async let todayCall = fetchDoc(PFDocs.todayCall)
        // Not part of the bundle's view models: fetched so My Day finds it saved on the phone (PFStore).
        async let workoutMatches = fetchDoc("data/workout-matches.json")
        async let profile = fetchDoc(PFDocs.profile)
        async let analytics = fetchDoc(PFDocs.analytics)
        async let benchmarks = fetchDoc(PFDocs.benchmarks)
        async let state = fetch("api/state")
        async let fitness = fetch("data/fitness.json")
        let (stateData, fitnessData) = try await (state, fitness)
        var hasher = Hasher()
        var bytes = 0
        var failed: [String] = []
        func take(_ data: Data?) -> PFJ {
            hasher.combine(data)
            bytes += data?.count ?? 0
            return PFJ(data: data)
        }
        func takeDoc(_ doc: OptionalDoc) -> PFJ {
            if doc.failed { failed.append(doc.path) }
            return take(doc.data)
        }
        var raw = PFRawBundle()
        raw.state = take(stateData)
        raw.fitness = take(fitnessData)
        raw.projection = takeDoc(await projection)
        raw.body = takeDoc(await body)
        raw.hyrox = takeDoc(await hyrox)
        raw.activities = takeDoc(await activities)
        raw.analysesIndex = takeDoc(await analyses)
        raw.bodyProgress = takeDoc(await bodyProgress)
        raw.alerts = takeDoc(await alerts)
        raw.readiness = takeDoc(await readiness)
        raw.feelSummary = takeDoc(await feelSummary)
        raw.whatChanged = takeDoc(await whatChanged)
        raw.explainers = takeDoc(await explainers)
        raw.behaviour = takeDoc(await behaviour)
        raw.raceWeek = takeDoc(await raceWeek)
        raw.hyroxSims = takeDoc(await hyroxSims)
        raw.hyroxSimAnalysis = takeDoc(await hyroxSimAnalysis)
        raw.easyMode = takeDoc(await easyMode)
        raw.muscle = takeDoc(await muscle)
        raw.tape = takeDoc(await tape)
        raw.standing = takeDoc(await standing)
        raw.insightsV2 = takeDoc(await insightsV2)
        raw.dailyIntel = takeDoc(await dailyIntel)
        raw.healthspan = takeDoc(await healthspan)
        raw.journalImpact = takeDoc(await journalImpact)
        raw.highlights = takeDoc(await highlights)
        raw.monthlyReport = takeDoc(await monthlyReport)
        raw.myPlan = takeDoc(await myPlan)
        raw.rideMetrics = takeDoc(await rideMetrics)
        raw.dismissed = takeDoc(await dismissed)
        raw.todayLayout = takeDoc(await todayLayout)
        raw.needsYou = takeDoc(await needsYou)
        raw.todayCall = takeDoc(await todayCall)
        raw.workoutMatches = takeDoc(await workoutMatches)
        raw.profile = takeDoc(await profile)
        raw.analytics = takeDoc(await analytics)
        raw.benchmarks = takeDoc(await benchmarks)
        return Fetched(raw: raw, digest: hasher.finalize(), bytes: bytes, failed: failed)
    }
}

/// Last good responses, kept in Application Support so the tab opens instantly offline.
enum PFStore {
    private static var directory: URL? {
        guard let base = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true) else { return nil }
        let dir = base.appendingPathComponent("PaceForge", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func file(_ path: String) -> URL? {
        directory?.appendingPathComponent(path.replacingOccurrences(of: "/", with: "__"))
    }

    static func write(_ data: Data, path: String) {
        guard let url = file(path) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func read(path: String) -> Data? {
        guard let url = file(path) else { return nil }
        return try? Data(contentsOf: url)
    }

    #if DEBUG
    static func remove(path: String) {
        guard let url = file(path) else { return }
        try? FileManager.default.removeItem(at: url)
    }
    #endif

    static func savedAt(path: String) -> Date? {
        guard let url = file(path),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
        return attrs[.modificationDate] as? Date
    }

    static func cachedBundle() -> PFRawBundle? { PFRawBundle.cached(read: { read(path: $0) }) }
}

/// What the tab shows: nothing yet, a first load, the "set up sync" prompt, an error or data.
enum PFPhase: Equatable {
    case loading
    case notSetUp
    case failed(String)
    case ready
}

/// A session's results documents, fetched when its results sheet opens.
struct PFSessionResults {
    var detail: PFDetail?
    var analysis: String?
}

@MainActor
final class PFModel: ObservableObject {
    @Published private(set) var phase: PFPhase = .loading
    @Published private(set) var snapshot: PFSnapshot?
    @Published private(set) var isRefreshing = false
    /// Set while saved data is on screen because the last refresh failed.
    @Published private(set) var offlineNote: String?
    /// Host and reason of the last failed refresh, shown as a caption under the generic message.
    @Published private(set) var failureDetail: String?
    @Published private(set) var savedAt: Date?
    /// Paths of the optional documents the last refresh could not fetch: each section shows its saved copy, or nothing if none was saved.
    @Published private(set) var staleDocs: [String] = []

    /// Why a Needs you answer was not saved, by item id; cleared when that item is answered again.
    @Published private(set) var needsNotes: [String: String] = [:]

    private var lastSuccess: Date?
    /// Needs you ids answered successfully: a refresh that started before the answer must not bring them back.
    private var needsAnswered: Set<String> = []
    @Published private(set) var savingWorkoutQuestions: Set<String> = []
    @Published private(set) var lastWorkoutAnswer: [String: String] = [:]
    @Published private(set) var savedQuestionNotes: [String: String] = [:]
    @Published private(set) var sendingQuestionIDs: Set<String> = []
    /// Idempotency keys by answer signature, so a retry after a lost reply cannot apply the answer twice.
    private var needsKeys: [String: String] = [:]
    /// The digest of the documents the snapshot on screen was built from, and the day it was built for.
    private var lastDigest: Int?
    private var lastBuiltToday: String?
    /// Beta refresh only: the coordinator's generation of the snapshot on screen.
    private var betaAppliedGeneration = -1
    /// The one load in flight. It runs in its own task so SwiftUI cancelling a caller (`.task` re-run,
    /// `.refreshable` ending, a tab switch) cannot cancel the network requests with URLError.cancelled.
    private var inFlight: Task<Void, Never>?
    /// The automatic retry waiting after a failed refresh, and how many refreshes in a row have failed.
    private var retryTask: Task<Void, Never>?
    private var failuresInARow = 0

    /// Called when the tab opens; skips the network when the data is only seconds old.
    func refreshIfStale() async {
        await refreshIfOlderThan(20)
    }

    /// Skips the network when the last good load is under `seconds` old. The app calls it with a minute when it returns to the foreground.
    func refreshIfOlderThan(_ seconds: TimeInterval) async {
        if let lastSuccess, Date().timeIntervalSince(lastSuccess) < seconds, snapshot != nil { return }
        await refresh()
    }

    /// Overlapping callers share the load already running instead of starting or skipping their own.
    func refresh() async {
        if let inFlight {
            await inFlight.value
            return
        }
        let task = Task { [self] in
            await load()
            inFlight = nil
        }
        inFlight = task
        await task.value
    }

    private func load() async {
        isRefreshing = true
        defer { isRefreshing = false }

        guard PFAPI.isConfigured else {
            snapshot = nil
            phase = .notSetUp
            return
        }
        let today = PFAPI.todayISO
        // Beta only (off by default, see PaceForgeBeta.swift): any failure of it runs the refresh below, the one build 477 had.
        if PFBeta.isOn, await loadBeta(today: today) { return }
        if snapshot == nil, PFAPI.usesPhoneState {
            // The saved documents (about 1.5 MB of JSON) are read, parsed and built off the main thread: on a phone that work
            // blocked the tab for a noticeable time on every first open.
            let cached = await Task.detached(priority: .userInitiated) { () -> PFSnapshot? in
                guard let raw = NoopDiag.measure("pf.cache.read", { PFStore.cachedBundle() }) else { return nil }
                return NoopDiag.measure("pf.build.cached") { PFBuilder.snapshot(from: raw, today: today) }
            }.value
            if snapshot == nil, let cached {
                snapshot = cached
                savedAt = PFStore.savedAt(path: "api/state")
                phase = .ready
            }
        }
        do {
            let fetch = NoopDiag.begin("pf.fetch")
            let fetched = try await PFAPI.fetchBundleRetryingCancel()
            fetch.end(["bytes": Double(fetched.bytes)])
            // The same bytes for the same day build the same snapshot: keep the one on screen, so neither the tab nor
            // NOOP Today (which observes the shared stores) re-renders for nothing.
            if fetched.digest != lastDigest || lastBuiltToday != today || snapshot == nil {
                let built = await Task.detached(priority: .userInitiated) { () -> PFSnapshot? in
                    NoopDiag.measure("pf.build.fetched") { PFBuilder.snapshot(from: fetched.raw, today: today) }
                }.value
                guard let built else { throw CocoaError(.fileReadCorruptFile) }
                NoopDiag.measure("pf.apply") {
                    snapshot = built
                    // Answered items leave the list for good once the server's own list no longer has them.
                    needsAnswered.formIntersection(built.needsYou.map { $0.id })
                    if !needsAnswered.isEmpty { snapshot?.needsYou.removeAll { needsAnswered.contains($0.id) } }
                    PFDailyIntelStore.shared.update(built.dailyIntel)
                    PFPhase4Store.shared.update(built.intelDocs)
                }
                NoopDiag.measure("pf.summary.publish") { PFSummaryWriter.publish(built) }
                lastDigest = fetched.digest
                lastBuiltToday = today
            }
            savedAt = Date()
            lastSuccess = Date()
            offlineNote = nil
            failureDetail = nil
            staleDocs = fetched.failed
            phase = .ready
            clearRetry()
        } catch {
            // A request that was cancelled even after a retry says nothing about the server, so it must
            // not replace what is on screen with an "offline" note.
            if PFAPI.isCancelled(error), snapshot != nil { return }
            failureDetail = PFAPI.failureDetail(error)
            let unreachable = PFAPI.isUnreachable(error)
            if snapshot != nil {
                offlineNote = PFOfflineNote.banner(unreachable: unreachable, status: PFAPI.httpStatus(error))
            } else {
                phase = .failed(PFOfflineNote.failedTitle(unreachable: unreachable))
            }
            scheduleRetry()
        }
    }

    /// Asks again by itself 10 s, 30 s and 2 min after a failure (`PFRetrySchedule`); the Retry button on the banner asks at once.
    private func scheduleRetry() {
        retryTask?.cancel()
        failuresInARow += 1
        guard let delay = PFRetrySchedule.delay(afterFailures: failuresInARow) else { return }
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    private func clearRetry() {
        retryTask?.cancel()
        retryTask = nil
        failuresInARow = 0
    }

    /// The beta refresh (`PFRefreshCoordinator`). True when it finished and the state is set; false after a `refresh.beta.fallback`
    /// breadcrumb, when the caller runs the build 477 refresh instead.
    private func loadBeta(today: String) async -> Bool {
        let coordinator = PFRefreshCoordinator.shared
        if snapshot == nil, PFAPI.usesPhoneState,
           let cached = await coordinator.cachedSnapshot(today: today), snapshot == nil, let saved = cached.snapshot {
            applyBeta(saved, generation: cached.generation)
            savedAt = PFStore.savedAt(path: "api/state")
            phase = .ready
        }
        do {
            let outcome = try await coordinator.refresh(.everything)
            guard let built = outcome.snapshot else {
                PFBeta.fallback("no-snapshot")
                return false
            }
            // The same generation is the snapshot already on screen: neither the tab nor NOOP Today (which observes the shared
            // stores) re-renders for nothing.
            if outcome.generation != betaAppliedGeneration || snapshot == nil { applyBeta(built, generation: outcome.generation) }
            savedAt = Date()
            lastSuccess = Date()
            offlineNote = nil
            failureDetail = nil
            staleDocs = []
            phase = .ready
            clearRetry()
            return true
        } catch {
            PFBeta.fallback(PFBeta.reason(error))
            return false
        }
    }

    private func applyBeta(_ built: PFSnapshot, generation: Int) {
        NoopDiag.measure("pf.apply") {
            snapshot = built
            // Answered items leave the list for good once the server's own list no longer has them.
            needsAnswered.formIntersection(built.needsYou.map { $0.id })
            if !needsAnswered.isEmpty { snapshot?.needsYou.removeAll { needsAnswered.contains($0.id) } }
        }
        betaAppliedGeneration = generation
    }

    /// Files today's feel answer. The card shows it at once; on a failure the previous summary comes back
    /// and this returns false. The server's own summary (with the fresh agreement sentence) replaces the
    /// optimistic one when it parses. Both the replacement and the rollback only touch the summary while it
    /// is still the optimistic one: a refresh that landed in between holds newer server data and wins.
    func submitFeel(_ value: Int) async -> Bool {
        guard (1...5).contains(value), var current = snapshot, let before = current.feel else { return false }
        let optimistic = before.answering(value)
        current.feel = optimistic
        snapshot = current
        do {
            let data = try await PFAPI.postFeel(value)
            if let saved = PFWave2Parse.feelSaved(PFJ(data: data)), var latest = snapshot, latest.feel == optimistic {
                latest.feel = saved.summary ?? latest.feel?.answering(saved.feel)
                snapshot = latest
            }
            if let latest = snapshot { await PFReminders.update(for: latest) }
            return true
        } catch {
            if var latest = snapshot, latest.feel == optimistic {
                latest.feel = before
                snapshot = latest
            }
            return false
        }
    }

    /// Keep the row mounted until the server confirms the save. On failure the
    /// form retains its draft and shows the reason in needsNotes.
    /// `key` replaces the generated idempotency key (the Plan section uses `accept-<id>`), `refreshes` false leaves the full reload to the
    /// caller (Accept all reloads once at the end). True when the server took the answer; false when it refused or nothing was sent (the
    /// item is already being answered, or no longer in the list).
    @discardableResult
    func submitAnswer(_ answer: PFNeedsAnswer, for item: PFNeedsItem, key explicitKey: String? = nil, refreshes: Bool = true) async -> Bool {
        guard !sendingQuestionIDs.contains(item.id),
              snapshot?.needsYou.contains(where: { $0.id == item.id }) == true else { return false }
        let recording = item.kind == .workoutQuestions || item.kind == .treadmillPace ? item.activityID : nil
        if let recording {
            guard !savingWorkoutQuestions.contains(recording) else { return false }
            savingWorkoutQuestions.insert(recording)
            lastWorkoutAnswer[recording] = nil
        }
        defer {
            if let recording { savingWorkoutQuestions.remove(recording) }
        }
        sendingQuestionIDs.insert(item.id)
        needsNotes[item.id] = nil
        savedQuestionNotes[item.id] = nil

        let signature = answer.signature(for: item.id)
        let key = explicitKey ?? needsKeys[signature] ?? "ios-" + UUID().uuidString.lowercased()
        needsKeys[signature] = key
        var body = answer.body
        body["key"] = key
        let outcome: PFAnswerOutcome
        do {
            let reply = try await PFAPI.postAnswer(body)
            outcome = await Task.detached(priority: .userInitiated) {
                PFAnswerOutcome.from(status: reply.status, data: reply.data)
            }.value
        } catch {
            outcome = .unreachable
        }
        sendingQuestionIDs.remove(item.id)

        guard outcome.isSaved else {
            needsNotes[item.id] = outcome.message
            return false
        }
        needsKeys[signature] = nil
        if let recording {
            switch answer {
            case .workoutSkip: lastWorkoutAnswer[recording] = "Skipped. The review will use the available evidence."
            default: lastWorkoutAnswer[recording] = "Answer saved. The next review will use your response."
            }
        }
        savedQuestionNotes[item.id] = outcome.message
        #if os(iOS)
        PFInboxStore529.shared.resolveQuestion(item.id)
        #endif
        needsAnswered.insert(item.id)
        if var latest = snapshot {
            latest.needsYou = (outcome.fresh ?? latest.needsYou).filter { !needsAnswered.contains($0.id) }
            snapshot = latest
        }
        // What the answer changed (a pace, a plan) reaches the other cards on the next load. A fixture has no server to ask.
        if refreshes && !PFAPI.isFixture { Task { await refresh() } }
        return true
    }

    /// Logs one tape or field-test phrase and, when the server took it, refreshes so the new numbers show at once.
    /// The outcome carries the server's confirmation or its plain-English reason for refusing.
    func submitLog(kind: PFLogKind, text: String) async -> PFLogOutcome {
        let outcome: PFLogOutcome
        do {
            let answer = try await PFAPI.postLog(kind: kind, text: text)
            outcome = PFLogOutcome.from(status: answer.status, body: answer.data)
        } catch {
            return .unreachable
        }
        if outcome.isSaved { await refresh() }
        return outcome
    }

    /// The details file and the coach's analysis for one activity; each falls back to the saved copy.
    func results(for activityId: String) async -> PFSessionResults {
        async let detailData = Self.fetchWithCache("data/details/\(activityId).json")
        async let analysisText = self.analysisText(for: activityId)
        var out = PFSessionResults()
        if let data = await detailData {
            let parsed = PFBuilder.detail(PFJ(data: data))
            if !parsed.samples.isEmpty || !parsed.splits.isEmpty || !parsed.zones.isEmpty || parsed.race != nil { out.detail = parsed }
        }
        out.analysis = await analysisText
        return out
    }

    /// The coach's written analysis of one activity (nil when the server has none); falls back to the saved copy.
    func analysisText(for activityId: String) async -> String? {
        guard let data = await Self.fetchWithCache("data/analyses/\(activityId).md"),
              let text = String(data: data, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func monthlyCoachRead(monthKey: String) async -> Data? {
        await Self.fetchWithCache("data/reviews/\(monthKey).json")
    }

    private static func fetchWithCache(_ path: String) async -> Data? {
        if let data = await PFAPI.fetchOptional(path) { return data }
        return PFAPI.usesPhoneState ? PFStore.read(path: path) : nil
    }
}
