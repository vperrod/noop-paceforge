import SwiftUI
import Charts
import StrandDesign
import WhoopStore

extension PFResultsSheet {
    /// The `onAskCoach` closure for every place that presents the sheet outside the Coach: hands the session and a question to the
    /// Coach, then opens it on its Ask chip. The results sheet closes itself before calling this; a sheet cannot open over a sheet, so
    /// the Coach opens after the dismissal has finished. `alsoDismiss` closes the sheet or pushed page the caller itself sits in, when it
    /// has to go for the Coach to show. The Coach's chip is set to Ask directly as well: when the Coach is already open, `openCoach()`
    /// changes nothing and the pending prompt alone may not move it (it only reacts to a change).
    @MainActor static func askCoach(_ coach: AICoachEngine, _ router: NavRouter, alsoDismiss: (() -> Void)? = nil) -> (String) -> Void {
        { sessionID in
            coach.pendingSessionID = sessionID
            coach.pendingPrompt = "Explain this workout's review and what it means for my training plan."
            UserDefaults.standard.set("ask", forKey: "noop.coach.chip")
            alsoDismiss?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { router.openCoach() }
        }
    }
}

/// A completed session's results, like the PaceForge web activity detail: summary, heart-rate and pace
/// charts, zones, splits, effort, planned-versus-actual and the coach's review.
struct PFResultsSheet: View {
    let snapshot: PFSnapshot
    var onAskCoach: ((String) -> Void)?
    /// The strap row this was opened from; adds "Strap recording".
    private let strapRow: WorkoutRow?

    private let opened: PFWorkout
    /// What the sheet shows after he changed the recording's match here; nil until then.
    @State private var rematched: PFWorkout?
    private var workout: PFWorkout { rematched ?? opened }

    private let fromPastWeek: Bool
    @State private var assessmentRequested: Bool
    @State private var showingAssessment = false

    init(workout: PFWorkout, snapshot: PFSnapshot, onAskCoach: ((String) -> Void)? = nil,
         strapRow: WorkoutRow? = nil, opensAssessment: Bool = false) {
        fromPastWeek = opensAssessment
        _assessmentRequested = State(initialValue: opensAssessment)
        self.strapRow = strapRow
        opened = workout
        self.snapshot = snapshot
        self.onAskCoach = onAskCoach
    }

    private enum PFWorkoutDetailTab: String, CaseIterable, Identifiable {
        case review, execution, recovery, progress, body
        var id: String { rawValue }
        var title: String {
            switch self {
            case .review: return "Review"
            case .execution: return "Execution"
            case .recovery: return "Recovery"
            case .progress: return "Progress"
            case .body: return "Body Impact"
            }
        }
    }

    @EnvironmentObject private var model: PFModel
    @Environment(\.dismiss) private var dismiss
    @State private var results: PFSessionResults?
    private let reviewHiding = PFHiding()
    @State private var workoutTab: PFWorkoutDetailTab = .review
    @StateObject private var storyLoader = PFWorkoutStoryLoader()
    @AppStorage(SelfHostedPushClient.lastSuccessKey) private var lastDatabaseSync = 0.0
    @StateObject private var chartsLoader = PFWorkoutChartsLoader()
    @State private var selectedActivityID: String?
    @State private var commentDraft = ""
    @State private var commentSending = false
    @State private var commentStatus: String?
    @State private var managesManual = false

    private var reviewID: String? { workout.coachSessionID ?? workout.activityId.map { "activity:\($0)" } }
    private var draftKey: String { "noop.workoutCommentDraft.\(reviewID ?? workout.id)" }
    private var discussion: [PFChatTurn] {
        (model.snapshot?.coach.workoutChat ?? snapshot.coach.workoutChat).filter { $0.sessionID == reviewID }
    }

    private var currentSnapshot: PFSnapshot { model.snapshot ?? snapshot }
    private var activeActivityID: String? { selectedActivityID ?? workout.activityId }
    private var activity: PFActivity? { activeActivityID.flatMap { currentSnapshot.activities[$0] } }
    private var analysis: PFAnalysisRow? { activeActivityID.flatMap { currentSnapshot.analyses[$0] } }
    private var storyRefreshKey: String? {
        activeActivityID.map { id in
            "\(id):\(analysis?.modifiedAt ?? 0):\(currentSnapshot.analysisStatuses[id]?.status ?? "")"
        }
    }
    private var recordingQuestions: [PFNeedsItem] {
        guard let id = activeActivityID, !id.isEmpty else { return [] }
        return currentSnapshot.needsYou.filter {
            $0.activityID == id && ($0.kind == .workoutQuestions || $0.kind == .treadmillPace)
        }
    }

    private var trimp: Double? { activeActivityID.flatMap { currentSnapshot.trimp[$0] } }
    private var rpe: Double? { activeActivityID.flatMap { currentSnapshot.rpe[$0] } ?? workout.userRpe }
    private var activeWorkout: PFWorkout {
        var selected = workout
        selected.activityId = activeActivityID
        return selected
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if workout.matchedActivityIds.count > 1 { recordingSelector }
                        // A race has its own result card; the recording's own name and sport would only contradict it.
                        if results?.detail?.race == nil {
                            PFResultsHeader(workout: workout, activity: activity, weather: results?.detail?.weather)
                        }
                        if let results {
                            content(results)
                        } else {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Loading session results")
                                    .font(StrandFont.subhead)
                                    .foregroundStyle(StrandPalette.textSecondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 80)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .containerIdentifier("pf-results-sheet")
                }
                .refreshable {
                    await model.refresh()
                    if let id = activeActivityID { await reloadWorkoutEvidence(id) }
                }
                .onChange(of: workoutTab) { _, _ in
                    reader.scrollTo("workout-tabs", anchor: .top)
                }
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle("Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(StrandPalette.accent)
                }
            }
        }
        .sheet(isPresented: $managesManual, onDismiss: {
            Task {
                await model.refresh()
                if let id = activeActivityID { await reloadWorkoutEvidence(id) }
            }
        }) {
            if let id = activeActivityID {
                PFLogWorkoutSheet529(focusID: id) { NotificationCenter.default.post(name: .pfPlan529Changed, object: nil) }
            }
        }
        .task {
            commentDraft = UserDefaults.standard.string(forKey: draftKey) ?? ""
            await model.refresh()
        }
        .task(id: storyRefreshKey) { await storyLoader.load(activeActivityID) }
        .task(id: "\(activeActivityID ?? "")-\(lastDatabaseSync)") {
            if case .ready(let current) = chartsLoader.phase, current.activityID == activeActivityID,
               current.whoopPending != true { return }
            await chartsLoader.load(activeActivityID)
        }
        .task(id: activeActivityID) {
            results = nil
            if let id = activeActivityID {
                let fetched = await model.results(for: id)
                if id == activeActivityID { results = fetched }
            }
            else { results = PFSessionResults() }
        }
        .onChange(of: commentDraft) { _, value in
            if value.isEmpty { UserDefaults.standard.removeObject(forKey: draftKey) }
            else { UserDefaults.standard.set(value, forKey: draftKey) }
        }
    }

    private var hasRunningDeviceChannels: Bool {
        if case .ready(let charts) = chartsLoader.phase { return !charts.runChannels.isEmpty }
        return false
    }

    private var hasGarminDeviceZones: Bool {
        if case .ready(let charts) = chartsLoader.phase { return !charts.zoneTimes(.garmin).isEmpty }
        return false
    }

    private var hasDeviceCharts: Bool {
        if case .ready(let charts) = chartsLoader.phase { return !charts.series(.garmin).isEmpty || !charts.series(.whoop).isEmpty }
        return false
    }

    private var recordingSelector: some View {
        PFCard("Garmin recordings", icon: "list.bullet") {
            VStack(alignment: .leading, spacing: 8) {
                Text("All recordings count toward the plan comparison. Select one for its detailed charts and Coach review.")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                ForEach(workout.matchedActivityIds, id: \.self) { id in
                    Button {
                        selectedActivityID = id
                    } label: {
                        HStack {
                            Text(currentSnapshot.activities[id]?.name ?? "Garmin recording \(id)")
                            Spacer()
                            if activeActivityID == id { Image(systemName: "checkmark.circle.fill") }
                        }
                        .font(StrandFont.subhead)
                        .foregroundStyle(activeActivityID == id ? StrandPalette.accent : StrandPalette.textPrimary)
                    }
                    .buttonStyle(.plain)
                    .disabled(commentSending)
                    .accessibilityIdentifier("garmin-recording-\(id)")
                }
            }
        }
    }

    private var workoutTabs: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(PFWorkoutDetailTab.allCases) { tab in
                        let selected = workoutTab == tab
                        Button { workoutTab = tab } label: {
                            Text(tab.title)
                                .font(LookFont.text(14, weight: selected ? .bold : .medium))
                                .foregroundStyle(selected ? StrandPalette.textPrimary : StrandPalette.textSecondary)
                                .frame(minHeight: 44)
                                .overlay(alignment: .bottom) {
                                    if selected { Capsule().fill(StrandPalette.accent).frame(height: 2) }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("workout-tab-\(tab.rawValue)")
                        .id(tab)
                    }
                }
            }
            .onChange(of: workoutTab) { _, selected in reader.scrollTo(selected, anchor: .center) }
        }
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder private func content(_ results: PFSessionResults) -> some View {
        let detail = results.detail
        let race = detail?.race
        workoutTabs.id("workout-tabs")
        switch workoutTab {
        case .review:
            if let race { PFRaceResultCard(race: race, weather: detail?.weather) }
            let waiting = !recordingQuestions.isEmpty || storyLoader.story?.coachingStatus == "awaiting_answers"
                || model.savingWorkoutQuestions.contains(activeActivityID ?? "")
            let outcome = waiting ? nil : storyLoader.story?.workoutSummary
            if let activity {
                PFStatTiles(activity: activity, hidesHeartRate: race != nil, race: race, highlights: outcome?.highlights ?? [], band: bandEvidence?.figures)
            }
            if let outcome { PFWorkoutOutcome(summary: outcome) }
            if !recordingQuestions.isEmpty {
                PFNeedsYouCard(items: recordingQuestions)
                    .accessibilityIdentifier("pf-review-questions")
            } else if let id = activeActivityID, let saved = model.lastWorkoutAnswer[id] {
                Label(saved, systemImage: "checkmark.circle")
                    .accessibilityIdentifier("pf-review-answer-confirmed")
            }
            if waiting {
                Text("The coach is waiting for your input. You can still explore the recorded session.")
                    .fixedSize(horizontal: false, vertical: true)
            } else if let story = storyLoader.story, let reading = PFSessionReading(story) {
                Button { showingAssessment = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "waveform").font(.title2).foregroundStyle(NoopLook.coachButtonRing)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(reading.byline + " · Full assessment")
                                .lookCaps(10).foregroundStyle(NoopLook.textSecondary)
                            Text(reviewHiding.text(reading.title)).font(StrandFont.body.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(StrandPalette.textSecondary)
                    }
                    .padding(16)
                    .background(LinearGradient(colors: [NoopLook.coachButtonRing.opacity(0.24), NoopLook.card],
                                               startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 16))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Open full assessment")
                .accessibilityIdentifier("pf-open-assessment")
                .navigationDestination(isPresented: $showingAssessment) {
                    PFWorkoutDebrief(reading: reading, canDiscuss: reviewID != nil,
                                     discussion: { AnyView(workoutDiscussion) },
                                     details: { AnyView(reviewDetails(results)) })
                        .toolbar {
                            if fromPastWeek {
                                ToolbarItem(placement: .topBarTrailing) {
                                    Button("Week") { dismiss() }
                                        .accessibilityLabel("Back to week")
                                        .accessibilityIdentifier("assessment-back-to-week")
                                }
                            }
                        }
                }
                .onAppear {
                    guard assessmentRequested else { return }
                    assessmentRequested = false
                    showingAssessment = true
                }
                .id(activeActivityID)
            } else {
                reviewDetails(results)
            }
            Button { workoutTab = .execution } label: {
                Label("Inspect execution", systemImage: "chart.xyaxis.line")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("pf-inspect-execution")
            if race == nil {
                PFStoryMainCards(phase: storyLoader.phase) { id in
                    await model.refresh()
                    await reloadWorkoutEvidence(id)
                }
                PFPlanVersusActual(workout: workout, analysis: analysis)
            }
            if let id = activeActivityID, PFManualWorkoutComments.isManualID(id) {
                Button { managesManual = true } label: {
                    Label("Edit this workout or add details", systemImage: "square.and.pencil")
                        .font(StrandFont.subhead.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.bordered)
                .tint(StrandPalette.accent)
                .accessibilityIdentifier("pf-manual-workout-manage")
            }
            if reviewID != nil { workoutDiscussion }
            if let onAskCoach, let sessionID = reviewID {
                Button {
                    dismiss()
                    onAskCoach(sessionID)
                } label: {
                    Label("Ask Coach about this workout", systemImage: "bubble.left.and.bubble.right")
                        .font(StrandFont.subhead.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(StrandPalette.accent)
                .accessibilityIdentifier("pf-ask-coach-workout")
            }
            PFResultsRating(workout: activeWorkout, rpe: rpe, photoSummary: activeActivityID.flatMap { currentSnapshot.photoSummaries[$0] })
            if race == nil, let activity, PFActivityEditRules.recordingID(activity.id) != nil {
                PFActivityEditEntry(activityID: activity.id, name: activity.name ?? workout.name ?? "Recording", type: activity.type,
                                    durationS: activity.durationS, others: PFEditCandidate.others(for: activity, in: currentSnapshot)) {
                    await model.refresh()
                    await reloadWorkoutEvidence(activity.id)
                }
            }
            if let activity, PFActivityEditRules.recordingID(activity.id) != nil {
                PFMatchControl(activity: activity, sessions: currentSnapshot.sessions) { showMatch($0, of: activity) }
            }
            if race == nil, let notes = outcome?.reportedNotes, !notes.isEmpty {
                PFReportedNotesCard(notes: notes)
            }
        case .execution:
            if let race { PFRaceSegmentsCard(race: race) }
            if let pairs = storyLoader.story?.racePairs, pairs.count == 8,
               recordingQuestions.isEmpty {
                PFCard("Eight runs and stations", icon: "flag.checkered") {
                    DisclosureGroup("Run-by-run comparison") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("These are lap times. Course layout can affect the comparison.")
                            ForEach(Array(pairs.enumerated()), id: \.offset) { _, line in
                                Text(reviewHiding.text(line)).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            if !workout.exercises.isEmpty {
                PFCard("Strength movements", icon: "dumbbell") {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(workout.exercises.enumerated()), id: \.offset) { _, e in PFExerciseRow(exercise: e) }
                    }
                }
            }
            let useStoryTrace = !hasDeviceCharts && (storyLoader.story?.hrPoints.count ?? 0) >= 3
                && (detail?.samples.compactMap(\.hr).count ?? 0) < 3
            if race == nil { PFWorkoutChartsCard(loader: chartsLoader, section: .execution, band: bandEvidence) }
            if race == nil, let story = storyLoader.story {
                PFStoryWorkoutCard(story: story, showsHeartRate: useStoryTrace, band: bandEvidence)
            }
            if let id = activeActivityID, race == nil {
                PFWorkoutRunningAnalyticsCard(activityID: id)
            }
            if let detail {
                if race != nil || (!hasDeviceCharts && !useStoryTrace) {
                    PFHeartRateCard(samples: detail.samples, splits: race == nil ? detail.splits : [], avgHr: activity?.avgHr, hrNote: race?.hrNote, isRace: race != nil)
                }
                if race == nil, !hasGarminDeviceZones, !detail.zones.isEmpty { PFZonesCard(zones: detail.zones) }
                if race == nil, !hasGarminDeviceZones, detail.zones.contains(where: { $0.secs > 0 }) {
                    PFZonesUsedLine(text: "Zones used: the ones Garmin recorded with this activity. A later change to your zone sets does not alter them.")
                }
                if race == nil, let split = detail.ltSplit { PFLtSplitCard(split: split) }
                if race == nil {
                    PFPaceCard(samples: detail.samples, splits: detail.splits)
                    PFSplitsCard(splits: detail.splits)
                }
            } else if !hasDeviceCharts, (storyLoader.story?.hrPoints.count ?? 0) < 3 {
                PFCard("Heart rate", icon: "heart.fill") {
                    PFParagraph("Heart-rate detail for this session is not synced. PaceForge keeps it for recent sessions only.")
                }
            }
            if race == nil, let explainer = detail?.runExplainer, workout.briefing == nil { PFRunExplainerCard(explainer: explainer) }
            if race == nil { PFStoryExtraCards(phase: storyLoader.phase, showsTechniqueCharts: !hasRunningDeviceChannels) }
        case .recovery:
            if race == nil { PFWorkoutChartsCard(loader: chartsLoader, section: .recovery) }
            let hrr = detail?.hrr1 ?? activity?.hrr1
            let garmin = detail?.hrrGarmin ?? activity?.hrrGarmin
            if race == nil, hrr != nil || garmin != nil {
                PFHRR1Card(hrr: hrr ?? PFHRR1(kind: PFHRR1.notMeasurable), garmin: garmin, tipsGarminWait: true, postStop: bandEvidence?.postStop)
            }
            if race == nil {
                PFEffortCard(strain: analysis?.strain, band: analysis?.strainBand, trimp: trimp,
                             recovery: analysis?.recoveryReason, rank: detail?.effortRank,
                             postStop: hrr == nil && garmin == nil ? bandEvidence?.postStop : nil)
            }
            if let id = activeActivityID {
                PFWorkoutRecoveryImpactCard(activityID: id)
            }
            if let strapRow { PFStrapRecordingRow(row: strapRow) }
        case .progress:
            if let race { PFRaceLossesCard(race: race) }
            if race == nil { PFWorkoutChartsCard(loader: chartsLoader, section: .progress) }
            if race == nil, let activity, activity.isRun, PFActivityEditRules.recordingID(activity.id) != nil {
                PFComparableSessionsCard(activityID: activity.id)
                if let sessionID = workout.coachSessionID { PFRepsCard(sessionID: sessionID) }
            }
            PFHealthspanAndPRsCard()
        case .body:
            if let id = activeActivityID {
                PFWorkoutBodyImpactCard(activityID: id)
            }
        }
    }

    private var bandEvidence: PFWhoopSupplement? {
        guard recordingQuestions.isEmpty, !model.savingWorkoutQuestions.contains(activeActivityID ?? ""),
              !reviewHiding.hides(.scores), !reviewHiding.hides(.body),
              let story = storyLoader.story, story.coachingStatus != "awaiting_answers" else { return nil }
        return story.whoopSupplement
    }

    /// Shows the sheet as the recording is matched now: the picked session (its only recording, as the server's link leaves it),
    /// or the recording on its own after Unmatch.
    private func showMatch(_ sessionID: String?, of activity: PFActivity) {
        let oldDraftKey = draftKey
        selectedActivityID = activity.id
        if let sessionID, var session = currentSnapshot.sessions.first(where: { $0.id == sessionID }) {
            session.activityId = activity.id
            session.matchedActivityIds = [activity.id]
            rematched = session
        } else {
            var alone = PFRecording.workout(activity, currentSnapshot)
            alone.coachSessionID = nil
            rematched = alone
        }
        // The unsent comment's saved draft follows the sheet to its new key.
        if draftKey != oldDraftKey, let draft = UserDefaults.standard.string(forKey: oldDraftKey) {
            UserDefaults.standard.set(draft, forKey: draftKey)
            UserDefaults.standard.removeObject(forKey: oldDraftKey)
        }
    }

    @MainActor private func reloadWorkoutEvidence(_ id: String) async {
        guard id == activeActivityID else { return }
        async let story: Void = storyLoader.load(id)
        async let charts: Void = chartsLoader.load(id)
        async let fetched = model.results(for: id)
        let (_, _, updated) = await (story, charts, fetched)
        guard id == activeActivityID else { return }
        results = updated
    }

    private var workoutDiscussion: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Review this workout with Coach").font(StrandFont.subhead.weight(.semibold))
            ForEach(discussion) { PFChatBubble(turn: $0) }
            TextField("Add context or ask Coach to reassess", text: $commentDraft, axis: .vertical)
                .lineLimit(3...6)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("pf-workout-comment")
            Button {
                Task { await sendWorkoutComment() }
            } label: {
                Label(commentSending ? "Sending…" : "Send to Coach", systemImage: "paperplane")
            }
            .buttonStyle(.borderedProminent)
            .tint(StrandPalette.accent)
            .disabled(commentSending || commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("pf-workout-comment-send")
            if let commentStatus {
                Text(commentStatus).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .padding(16)
        .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: 16))
    }

    @MainActor private func sendWorkoutComment() async {
        guard let reviewID, !commentSending else { return }
        guard CoachBriefScheduler.coachMasterEnabled else {
            commentStatus = "Coach is turned off in Settings. Your comment is saved here."
            return
        }
        let typed = commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        guard typed.count <= 2_000 else {
            commentStatus = "Use 2,000 characters or fewer. Your draft is kept."
            return
        }
        let previousAnalysis = results?.analysis
        let previousReplies = Set(discussion.filter { $0.role == "coach" }.map(\.id))
        commentSending = true
        defer { commentSending = false }
        do {
            let recordedID = activeActivityID.flatMap { id in
                !id.isEmpty && id.allSatisfy({ $0.isASCII && $0.isNumber }) ? id : nil
            }
            let response = try await PFAPI.postCoachMessage(typed, sessionID: reviewID, reassessActivityID: recordedID)
            guard (200..<300).contains(response.status) else {
                commentStatus = PFJ(data: response.data)["message"].text ?? "Comment not sent. Your draft is kept."
                return
            }
            let responseBody = PFJ(data: response.data)
            let requestID = responseBody["id"].idString
            let reassessmentID = responseBody["reassessment_id"].idString
            let reassessmentError = responseBody["reassessment_error"].text
            var replied = false
            if commentDraft.trimmingCharacters(in: .whitespacesAndNewlines) == typed { commentDraft = "" }
            commentStatus = "Sent. Coach is reviewing this workout."
            for _ in 0..<20 {
                await model.refresh()
                if discussion.contains(where: { turn in
                    turn.role == "coach" && (requestID == nil
                        ? !previousReplies.contains(turn.id) : turn.requestID == requestID)
                }) {
                    replied = true
                    if reassessmentID == nil {
                        commentStatus = reassessmentError
                        return
                    }
                    commentStatus = "Coach replied. The workout analysis is being reassessed."
                }
                if let reassessmentID, case .success(let job) = await PFJobClient.status(id: reassessmentID) {
                    if job.state == .failed {
                        commentStatus = "Comment sent. " + PFJobError.failed(job.error).message
                        if commentDraft.isEmpty { commentDraft = typed }
                        return
                    }
                    if job.state == .done {
                        await model.refresh()
                        if let id = recordedID { await reloadWorkoutEvidence(id) }
                        commentStatus = results?.analysis != previousAnalysis && results?.analysis != nil
                            ? "Coach reassessed the workout. The analysis above has been refreshed."
                            : "Reassessment finished without a changed analysis being available here. Your comment remains with this workout."
                        return
                    }
                }
                if !replied, let requestID, case .success(let job) = await PFJobClient.status(id: requestID) {
                    if job.state == .failed {
                        commentStatus = PFJobError.failed(job.error).message
                        if commentDraft.isEmpty { commentDraft = typed }
                        return
                    }
                    if job.state == .done {
                        await model.refresh()
                        if reassessmentID == nil {
                            commentStatus = reassessmentError ?? "Coach finished. Refresh this workout to read the response."
                            return
                        }
                    }
                }
                try await Task.sleep(nanoseconds: 3_000_000_000)
            }
            commentStatus = reassessmentID == nil
                ? "Sent. The reply is not available here yet; it will remain with this workout."
                : "Comment sent. Analysis reassessment is still pending; refresh this workout later."
        } catch is CancellationError {
            commentStatus = "Your sent comment remains with this workout."
        } catch {
            commentStatus = "Couldn't send. Your draft is kept. \(PFAPI.failureDetail(error))"
        }
    }

    @ViewBuilder private func reviewDetails(_ results: PFSessionResults) -> some View {
        coachCard(results.analysis)
        if let md = results.analysis, !md.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            PFStructuredCoachStudyCard(markdown: md)
        }
    }

    private func coachCard(_ markdown: String?) -> some View {
        PFCoachVerdictCard(story: storyLoader.story, markdown: markdown, headline: analysis?.headline,
                           completionAnalysis: workout.completionAnalysis,
                           status: activeActivityID.flatMap { currentSnapshot.analysisStatuses[$0] },
                           band: storyLoader.story.flatMap { PFSessionReading($0) } == nil ? bandEvidence : nil)
    }
}

/// The coach's review of one session, in whichever state PaceForge has it: the written analysis (with its verdict line above it),
/// the verdict alone, the plan's own completion note, "pending" while the server is still preparing it, or one line saying none is
/// available.
struct PFCoachReviewCard: View {
    let markdown: String?
    let headline: String?
    let completionAnalysis: String?
    let status: PFAnalysisStatus?

    var body: some View {
        if let markdown {
            PFCard("Coach analysis", icon: "sparkles") {
                VStack(alignment: .leading, spacing: 8) {
                    if let headline {
                        Text(headline)
                            .font(StrandFont.body.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    PFMarkdown(text: markdown)
                }
            }
            .containerIdentifier("pf-coach-analysis")
        } else if let headline {
            PFCard("Coach analysis", icon: "sparkles") {
                Text(headline)
                    .font(StrandFont.body.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if let completionAnalysis {
            PFCard("Coach analysis", icon: "sparkles") { PFParagraph(completionAnalysis) }
        } else if let status {
            PFCard(String(localized: "Coach review"), icon: "sparkles") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Coach review pending")
                        .font(StrandFont.subhead.weight(.semibold))
                        .foregroundStyle(StrandPalette.textPrimary)
                    if let reason = status.reason {
                        Text(reason)
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        } else {
            PFCard(String(localized: "Coach review"), icon: "sparkles") {
                Text("No written Coach review is available for this session yet. The workout data below shows what was recorded.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: Header and summary

private struct PFResultsHeader: View {
    let workout: PFWorkout
    let activity: PFActivity?
    let weather: PFWeather?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(whenLine, systemImage: "calendar")
                .font(LookFont.text(13, weight: .medium))
                .foregroundStyle(NoopLook.textSecondary)
            Text(activity?.name ?? workout.name ?? "Session")
                .font(LookFont.text(26, weight: .bold))
                .foregroundStyle(NoopLook.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Group {
                if !noteLine.isEmpty {
                    Text(noteLine)
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
                if let heat = activity?.heat { heatRow(heat) }
            }
        }
    }

    /// How warm it was and what it cost the pace, from the server's heat rating.
    private func heatRow(_ heat: PFHeat) -> some View {
        HStack(spacing: 6) {
            Image(systemName: heat.isHot ? "thermometer.sun" : "thermometer.medium")
                .font(StrandFont.scaled(13))
                .foregroundStyle(heat.isHot ? PFColor.warning : PFColor.sky)
            Text(heat.chipText + (heat.humidity.map { " · \(Safe.int($0))% humidity" } ?? ""))
                .font(StrandFont.caption.weight(.medium))
                .foregroundStyle(heat.isHot ? PFColor.warning : NoopLook.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("pf-heat-chip")
            PFInfoButton(id: PFExplainerID.heat)
        }
        .padding(.top, 4)
    }

    private var whenLine: String {
        guard let start = activity?.startTime else { return PFFormat.dayTitle(workout.date) }
        var line = PFFormat.dayTitle(start)
        if start.count >= 16 {
            line += " \u{00B7} " + String(start.dropFirst(11).prefix(5))
        }
        return line
    }

    private var noteLine: String {
        var bits: [String] = []
        if let activity { bits.append(PFSport.label(activity.type)) }
        if activity?.heat?.tempC == nil, let temp = weather?.tempC {
            bits.append("\(Safe.int(temp))\u{00B0}" + (weather?.desc.map { " " + $0 } ?? ""))
        }
        return bits.joined(separator: " \u{00B7} ")
    }
}

enum PFSport {
    static func label(_ type: String?) -> String {
        let t = (type ?? "").lowercased()
        switch t {
        case "running": return "Run"
        case "treadmill_running": return "Treadmill run"
        case "trail_running": return "Trail run"
        case "road_biking": return "Road ride"
        case "indoor_cycling": return "Indoor ride"
        case "cycling": return "Ride"
        case "indoor_cardio": return "Cardio / HYROX"
        case "strength_training": return "Strength"
        case "": return "Activity"
        default: return PFFormat.capitalized(PFFormat.words(t))
        }
    }
}

private struct PFStatTile: Identifiable {
    let label: String
    let value: String
    let unit: String?
    var id: String { label }
}

private struct PFStatTiles: View {
    let activity: PFActivity
    /// A race: the watch heart rate is not shown as a plain fact (the heart-rate card carries the server's note).
    var hidesHeartRate = false
    /// A race with an official time: that time leads as "Official", the watch's moving time stays beside it as "Watch".
    var race: PFRaceResult? = nil
    var highlights: [PFWorkoutStory.ReviewSection] = []
    var band: PFBandFigures? = nil

    private var officialTime: String? {
        guard let race, race.official else { return nil }
        return race.timeDisplay ?? race.timeSeconds.map { PFFormat.clock(Double($0)) }
    }

    private var tiles: [PFStatTile] {
        let a = activity
        func whole(_ v: Double?) -> String? { v.map { String(Safe.int($0)) } }
        func positive(_ v: Double?) -> Double? { (v ?? 0) > 0 ? v : nil }

        let km = a.paceStatus == "awaiting_athlete" ? nil : positive(a.distanceM).map { $0 / 1000 }
        var pace = a.paceStatus == "awaiting_athlete" ? nil : a.avgPaceSecPerKm
        if pace == nil, a.isRun, let km, let dur = a.durationS { pace = dur / km }

        var all: [String: PFStatTile] = [:]
        func put(_ key: String, _ label: String, _ value: String?, _ unit: String? = nil) {
            if let value { all[key] = PFStatTile(label: label, value: value, unit: unit) }
        }
        if let officialTime {
            put("time", "Official", officialTime)
            put("watch", "Watch", positive(a.durationS).map { PFFormat.clock($0) })
        } else {
            put("time", "Time", positive(a.durationS).map { PFFormat.clock($0) })
        }
        put("pace", a.paceStatus == "athlete_confirmed" ? "Pace (yours)" : a.paceTrusted == false ? "Pace (est.)" : "Pace", positive(pace).map { PFFormat.pace($0) }, "/km")
        put("avgHr", a.hasCorrectedHr ? String(localized: "Avg HR (corrected)") : "Avg HR", whole(positive(a.avgHr)), "bpm")
        put("maxHr", a.hasCorrectedHr ? String(localized: "Max HR (corrected)") : "Max HR", whole(positive(a.maxHr)), "bpm")
        if a.paceStatus == "unreliable_distance" {
            put("dist", "Distance", "Unreliable")
        } else {
            put("dist", "Distance", km.map { String(format: "%.2f", $0) }, "km")
        }
        put("ate", "Aerobic TE", positive(a.teAerobic).map { PFFormat.oneDecimal($0) })
        put("ane", "Anaerobic TE", positive(a.teAnaerobic).map { PFFormat.oneDecimal($0) })
        put("kcal", race == nil ? "Calories" : "Calories (Garmin)", whole(positive(a.calories)), "kcal")
        put("cad", "Cadence", whole(positive(a.cadence)), a.isBike ? "rpm" : "spm")
        put("stride", "Stride", positive(a.strideCm).map { String(format: "%.2f", $0 / 100) }, "m")
        put("gct", "Ground contact", whole(positive(a.groundContactMs)), "ms")
        put("elev", "Elevation", whole(positive(a.elevationM)), "m")
        put("power", "Avg power", whole(positive(a.avgPower)), "W")

        let order: [String]
        if a.isRun {
            order = ["time", "dist", "pace", "cad", "stride", "power", "avgHr", "maxHr", "ate", "kcal", "gct", "ane", "elev"]
        } else if a.isBike {
            order = ["time", "power", "avgHr", "dist", "kcal", "maxHr", "ate", "elev"]
        } else {
            order = ["time", "avgHr", "maxHr", "kcal", "ate", "ane", "dist", "pace", "elev"]
        }
        let heartRateKeys: Set<String> = ["avgHr", "maxHr", "ate", "ane"]
        return order.flatMap { $0 == "time" ? ["time", "watch"] : [$0] }
            .filter { !hidesHeartRate || !heartRateKeys.contains($0) }.compactMap { all[$0] }
    }

    var body: some View {
        let items = tiles
        let first = highlights.isEmpty ? Array(items.prefix(6)) : highlights.map {
            PFStatTile(label: $0.heading, value: $0.text, unit: nil)
        }
        let cardiac = ["WHOOP Z4–5", "WHOOP Easy load", "WHOOP Cardio load"]
        let additional = (band?.summary ?? []).filter { figure in
            !first.contains { $0.label == figure.label } && (!hidesHeartRate || !cardiac.contains(figure.label))
        }
        let bandDetails = (band?.more ?? []).filter { !hidesHeartRate || !cardiac.contains($0.label) }
        let more = (highlights.isEmpty ? Array(items.dropFirst(6)) : items) + bandDetails.map {
            PFStatTile(label: $0.label, value: $0.value, unit: $0.unit)
        }
        if !first.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3),
                          alignment: .leading, spacing: 16) {
                    ForEach(Array(first.enumerated()), id: \.offset) { _, tile in
                        PFFigure(value: tile.value, unit: tile.unit, label: tile.label)
                    }
                    ForEach(Array(additional.enumerated()), id: \.offset) { _, figure in
                        PFFigure(value: figure.value, unit: figure.unit, label: figure.label)
                            .accessibilityHint("WHOOP · NOOP estimate")
                    }
                }
                if !more.isEmpty || !additional.isEmpty {
                    DisclosureGroup("More stats") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3),
                                  alignment: .leading, spacing: 16) {
                            ForEach(more) { tile in
                                PFFigure(value: tile.value, unit: tile.unit, label: tile.label)
                            }
                        }.padding(.top, 10)
                        if !additional.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("How to read your band data").font(StrandFont.caption.weight(.semibold))
                                ForEach(Array((additional + bandDetails).enumerated()), id: \.offset) { _, figure in
                                    if let text = figure.explanation { PFLabeled(label: figure.label, text: text) }
                                }
                            }.padding(.top, 10)
                        }
                    }
                }
                // The corrected figures lead; what the watch recorded stays beside them, never replaced.
                if !hidesHeartRate, let recorded = activity.recordedHr {
                    Text("Recorded by the watch: avg \(recorded.avg), max \(recorded.peak) bpm")
                        .font(LookFont.text(12, weight: .medium))
                        .foregroundStyle(NoopLook.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("pf-results-recorded-hr")
                }
            }
            .containerIdentifier("pf-results-summary")
        }
    }
}

// MARK: Charts

private struct PFHeartRateCard: View {
    let samples: [PFSample]
    let splits: [PFSplit]
    let avgHr: Double?
    var hrNote: String? = nil
    /// A race: the average is the wrist sensor's, and the label says so.
    var isRace = false

    private var points: [(minutes: Double, hr: Double)] {
        samples.compactMap { s in s.hr.map { (minutes: s.t / 60, hr: $0) } }
    }

    private var splitPoints: [(km: Int, hr: Double)] {
        splits.compactMap { s in s.avgHr.map { (km: s.n, hr: $0) } }
    }

    var body: some View {
        PFCard(title: "Heart rate", icon: "heart.fill", trailing: {
            if let avgHr {
                Text("\(isRace ? "Wrist HR avg" : "avg") \(Safe.int(avgHr))")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
        }) {
            if points.count >= 3 {
                let values = points.map { $0.hr }
                let lo = (values.min() ?? 60) - 6, hi = (values.max() ?? 180) + 6
                Chart {
                    ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                        LineMark(x: .value("Minutes", p.minutes), y: .value("Heart rate", p.hr))
                            .foregroundStyle(PFColor.critical)
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 2))
                    }
                    if let avgHr {
                        RuleMark(y: .value("Average", avgHr))
                            .foregroundStyle(StrandPalette.textTertiary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                }
                .chartYScale(domain: lo...hi)
                .chartXAxis {
                    AxisMarks { value in
                        AxisGridLine().foregroundStyle(StrandPalette.hairline)
                        AxisValueLabel {
                            if let m = value.as(Double.self) { Text("\(Safe.int(m, .towardZero)) min") }
                        }
                        .foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisGridLine().foregroundStyle(StrandPalette.hairline)
                        AxisValueLabel().foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .frame(height: 180)
                .accessibilityIdentifier("pf-hr-chart")
            } else if splitPoints.count >= 2 {
                let values = splitPoints.map { $0.hr }
                Chart {
                    ForEach(Array(splitPoints.enumerated()), id: \.offset) { _, p in
                        BarMark(x: .value("Kilometre", p.km), y: .value("Heart rate", p.hr))
                            .foregroundStyle(PFColor.critical)
                    }
                }
                .chartYScale(domain: ((values.min() ?? 60) - 10)...((values.max() ?? 180) + 6))
                .frame(height: 150)
                .accessibilityIdentifier("pf-hr-chart")
            } else {
                PFParagraph("No heart-rate samples were recorded over this session.")
            }
            if let hrNote { PFParagraph(hrNote) }
        }
    }
}

// MARK: Race layout

/// The race result: finish time, official or Garmin-only, the gap to goal and the field position.
private struct PFRaceResultCard: View {
    let race: PFRaceResult
    let weather: PFWeather?

    private var weatherLine: String? {
        guard let temp = weather?.tempC else { return nil }
        return "\(Safe.int(temp))\u{00B0}" + (weather?.desc.map { " " + $0 } ?? "")
    }

    private var finish: String {
        race.timeDisplay ?? race.timeSeconds.map { PFFormat.clock(Double($0)) } ?? "\u{2013}"
    }

    private var goalLine: String? {
        guard let goal = race.goalSeconds else { return nil }
        var line = "Goal \(PFFormat.clock(Double(goal)))"
        if let delta = race.goalDeltaS {
            line += delta == 0 ? " \u{00B7} on goal" : " \u{00B7} \(delta > 0 ? "+" : "-")\(PFFormat.clock(Double(abs(delta)))) vs goal"
        }
        return line
    }

    private var rankLine: String? {
        var parts: [String] = []
        if let rank = race.rank, let field = race.fieldSize { parts.append("\(rank) of \(field)") }
        if let group = race.rankAgeGroup { parts.append("age group \(group)") }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }

    var body: some View {
        PFCard(race.event ?? "Race", icon: "flag.checkered") {
            VStack(alignment: .leading, spacing: 6) {
                if let date = race.date {
                    Text([PFFormat.dayTitle(date), weatherLine].compactMap { $0 }.joined(separator: " \u{00B7} "))
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                } else if let weatherLine {
                    Text(weatherLine)
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
                Text(finish)
                    .font(StrandFont.rounded(40))
                    .foregroundStyle(StrandPalette.textPrimary)
                Text(race.official ? "Official result" : "Garmin recording, official result pending")
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(race.official ? PFColor.positive : StrandPalette.textSecondary)
                if let goalLine {
                    Text(goalLine)
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
                if let rankLine {
                    Text(rankLine)
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
            }
        }
        .containerIdentifier("pf-race-result")
    }
}

/// Where the time went against the pacing plan (the three biggest losses), and what the next block changes because of it. Either part
/// shows only when the server wrote it (build 529).
private struct PFRaceLossesCard: View {
    let race: PFRaceResult

    var body: some View {
        if !race.losses.isEmpty {
            PFCard("Where the time went", icon: "timer") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(race.losses.enumerated()), id: \.offset) { _, loss in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(loss.segment)
                                    .font(StrandFont.subhead.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                if let note = loss.note {
                                    Text(note)
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textTertiary)
                                }
                            }
                            Spacer(minLength: 8)
                            Text(loss.delta ?? "\u{2013}")
                                .font(StrandFont.subhead.weight(.semibold))
                                .foregroundStyle(PFColor.warning)
                        }
                    }
                }
            }
            .containerIdentifier("pf-race-losses")
        }
        if let next = race.nextBlock {
            PFCard("What the next block changes", icon: "arrow.forward.circle") {
                PFParagraph(next)
            }
            .containerIdentifier("pf-race-next-block")
        }
    }
}

/// One row per race segment in the order the server sent: time, field position and the gap to his best.
private struct PFRaceSegmentsCard: View {
    let race: PFRaceResult

    private func color(_ kind: String?) -> Color {
        switch kind {
        case "run": return PFColor.sky
        case "station": return PFColor.violet
        default: return StrandPalette.textTertiary
        }
    }

    private func detail(_ s: PFRaceResult.Segment) -> String? {
        var parts: [String] = []
        if let rank = s.rank, let field = s.fieldSize, field > 0 {
            parts.append("top \(max(1, Int((Double(rank) * 100 / Double(field)).rounded())))%")
        }
        if let delta = s.deltaS {
            parts.append(delta > 0 ? "+\(PFFormat.clock(Double(delta))) vs best" : "best")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }

    var body: some View {
        if !race.segments.isEmpty {
            PFCard("Segments", icon: "list.number") {
                VStack(spacing: 10) {
                    ForEach(Array(race.segments.enumerated()), id: \.offset) { _, s in
                        HStack(alignment: .center, spacing: 10) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(color(s.kind))
                                .frame(width: 4, height: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.name)
                                    .font(StrandFont.subhead.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                if let line = detail(s) {
                                    Text(line)
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                }
                            }
                            Spacer(minLength: 8)
                            Text(s.seconds.map { PFFormat.clock(Double($0)) } ?? "\u{2013}")
                                .font(StrandFont.subhead.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                        }
                    }
                }
            }
            .containerIdentifier("pf-race-segments")
        }
    }
}

private struct PFPaceCard: View {
    let samples: [PFSample]
    let splits: [PFSplit]

    // Pace is plotted negated so a faster pace draws higher; the axis labels flip it back.
    private var points: [(minutes: Double, pace: Double)] {
        samples.compactMap { s in
            guard let pace = s.pace, pace > 120, pace < 900 else { return nil }
            return (minutes: s.t / 60, pace: -pace)
        }
    }

    private var cadence: [(minutes: Double, cad: Double)] {
        samples.compactMap { s in
            guard let cad = s.cad, cad > 0 else { return nil }
            return (minutes: s.t / 60, cad: cad)
        }
    }

    var body: some View {
        if points.count >= 3 {
            PFCard("Pace over time", icon: "speedometer") {
                Chart {
                    ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                        LineMark(x: .value("Minutes", p.minutes), y: .value("Pace", p.pace))
                            .foregroundStyle(PFColor.sky)
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 2))
                    }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine().foregroundStyle(StrandPalette.hairline)
                        AxisValueLabel {
                            if let v = value.as(Double.self) { Text(PFFormat.pace(-v)) }
                        }
                        .foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .chartXAxis {
                    AxisMarks { value in
                        AxisGridLine().foregroundStyle(StrandPalette.hairline)
                        AxisValueLabel {
                            if let m = value.as(Double.self) { Text("\(Safe.int(m, .towardZero)) min") }
                        }
                        .foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .frame(height: 160)
                .accessibilityIdentifier("pf-pace-chart")
            }
            if cadence.count >= 3 {
                PFCard("Cadence over time", icon: "figure.run") {
                    Chart {
                        ForEach(Array(cadence.enumerated()), id: \.offset) { _, p in
                            LineMark(x: .value("Minutes", p.minutes), y: .value("Cadence", p.cad))
                                .foregroundStyle(PFColor.violet)
                                .interpolationMethod(.monotone)
                                .lineStyle(StrokeStyle(lineWidth: 2))
                        }
                    }
                    .chartYScale(domain: 120...200)
                    .frame(height: 130)
                }
            }
        }
    }
}

private struct PFZonesCard: View {
    let zones: [PFZone]

    private static let colors: [Color] = [
        Color(hex: "#3FB6E0"), Color(hex: "#22C55E"), Color(hex: "#EAB308"), Color(hex: "#F97316"), Color(hex: "#EF4444"),
    ]
    private static let names = ["Recovery", "Easy", "Aerobic", "Threshold", "Max"]

    private var total: Double { zones.reduce(0) { $0 + $1.secs } }

    private func secs(_ zone: Int) -> Double { zones.first { $0.zone == zone }?.secs ?? 0 }

    var body: some View {
        if total > 0 {
            PFCard(title: "Heart-rate zones", icon: "chart.bar.fill", trailing: {
                Text("\(Safe.int((total / 60))) min in zone")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
            }) {
                VStack(alignment: .leading, spacing: 12) {
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            ForEach(1...5, id: \.self) { zone in
                                if secs(zone) > 0 {
                                    Rectangle()
                                        .fill(Self.colors[zone - 1])
                                        .frame(width: max(3, geo.size.width * CGFloat(secs(zone) / total)))
                                }
                            }
                        }
                    }
                    .frame(height: 22)
                    .clipShape(Capsule())

                    HStack(alignment: .top, spacing: 4) {
                        ForEach(1...5, id: \.self) { zone in
                            VStack(spacing: 2) {
                                HStack(spacing: 4) {
                                    Circle().fill(Self.colors[zone - 1]).frame(width: 7, height: 7)
                                    Text("Z\(zone)").font(StrandFont.overline).foregroundStyle(StrandPalette.textTertiary)
                                }
                                Text("\(Safe.int((secs(zone) / total * 100)))%")
                                    .font(StrandFont.subhead.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Text(minutes(secs(zone)))
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textTertiary)
                                Text(Self.names[zone - 1])
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textTertiary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .containerIdentifier("pf-zones")
        }
    }

    private func minutes(_ seconds: Double) -> String {
        if seconds >= 30 { return "\(Safe.int((seconds / 60))) m" }
        return seconds > 0 ? "<1 m" : "0 m"
    }
}

// MARK: Effort, plan, splits

private struct PFEffortCard: View {
    let strain: Double?
    let band: String?
    let trimp: Double?
    let recovery: String?
    /// Where this session's load sits among the athlete's recent ones (2026-10-29); nil on an older document.
    var rank: PFEffortRank?
    var postStop: String? = nil

    var body: some View {
        PFCard("Effort", icon: "flame.fill") {
            VStack(alignment: .leading, spacing: 10) {
                if let strain {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(PFFormat.oneDecimal(strain))
                            .font(StrandFont.rounded(30))
                            .foregroundStyle(StrandPalette.effortColor)
                        Text("of 21").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                        if let word = rank?.chipWord ?? band { PFChip(text: word, color: StrandPalette.effortColor) }
                        PFSourceTag(source: "PaceForge")
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(StrandPalette.surfaceInset)
                            Capsule()
                                .fill(StrandPalette.effortColor)
                                .frame(width: max(8, geo.size.width * CGFloat(min(max(strain / 21, 0), 1))))
                        }
                    }
                    .frame(height: 8)
                } else {
                    PFParagraph("Strain is not scored for this session yet. It appears once the coach has analysed it.")
                }
                if let postStop { PFParagraph(postStop) }
                if let trimp {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("TRIMP").font(StrandFont.overline).foregroundStyle(StrandPalette.textTertiary)
                        Text(String(Safe.int(trimp)))
                            .font(StrandFont.rounded(18))
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text("training impulse from heart rate")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                if let recovery { PFParagraph(PFFormat.capitalized(recovery) + ".") }
                if let rank { rankRow(rank) }
            }
        }
        .containerIdentifier("pf-effort")
    }

    /// What the chip word means, and that morning's recovery as its own figure beside it (never folded into the effort).
    private func rankRow(_ rank: PFEffortRank) -> some View {
        HStack(alignment: .top, spacing: 14) {
            PFParagraph(rankSentence(rank))
            if let score = rank.recovery {
                PFFigure(value: String(Safe.int(score)), unit: nil, label: "PaceForge recovery that morning")
                    .frame(width: 96)
            }
        }
    }

    private func rankSentence(_ rank: PFEffortRank) -> String {
        var line = PFFormat.capitalized(rank.chipWord ?? "")
        if let pct = rank.pct {
            line += ": this session's load beat \(pct) % of your"
            if let n = rank.n { line += " \(n)" }
            line += " earlier sessions"
            if let days = rank.days { line += " in the last \(days) days" }
            line += "."
        }
        if strain != nil, let band { line += " On the 0 to 21 day scale it reads as \(band.lowercased())." }
        return line
    }
}

/// Time against the Garmin lactate threshold, only when the server stamped `lt_split` on the run.
private struct PFLtSplitCard: View {
    let split: PFLtSplit

    var body: some View {
        PFCard("Against your threshold", icon: "waveform.path.ecg") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 18) {
                    if let s = split.belowS { PFFigure(value: PFFormat.clock(s), unit: nil, label: "Below") }
                    if let s = split.atS { PFFigure(value: PFFormat.clock(s), unit: nil, label: "At") }
                    if let s = split.aboveS { PFFigure(value: PFFormat.clock(s), unit: nil, label: "Above") }
                    if let hr = split.ltHr { PFFigure(value: String(Safe.int(hr)), unit: "bpm", label: "Threshold HR") }
                }
                Text("Time spent below, within 5 bpm of, and above your lactate-threshold heart rate. Time above it is the hard part of the run.")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A run no plan session was matched to: the server's best guess at what it was, shown as one.
private struct PFRunExplainerCard: View {
    let explainer: PFRunExplainer

    var body: some View {
        PFCard("What this run looks like", icon: "sparkles") {
            VStack(alignment: .leading, spacing: 10) {
                if let t = explainer.looksLike {
                    PFLabeled(label: "Best guess", text: "This looks like " + t + ". No plan session was matched, so this is inferred from the run itself.")
                }
                if let t = explainer.purpose { PFLabeled(label: "Why this session", text: t) }
                if let t = explainer.body { PFLabeled(label: "What it does", text: t) }
                if let t = explainer.energy { PFLabeled(label: "Lactate and VO2 effect", text: t) }
                if let t = explainer.shape { PFLabeled(label: "Why it is built this way", text: t) }
                if let t = explainer.payoff { PFLabeled(label: "What it buys you", text: t) }
                if let t = explainer.yours { PFLabeled(label: "Your lactate threshold", text: t) }
            }
        }
    }
}

private struct PFPlanVersusActual: View {
    let workout: PFWorkout
    let analysis: PFAnalysisRow?

    var body: some View {
        let hasPlan = workout.compliance != nil || analysis?.plannedKm != nil || analysis?.plannedMin != nil
        let hasTypical = analysis?.vsTypicalPercentile != nil
        if hasPlan || hasTypical {
            PFCard("Planned versus actual", icon: "checklist") {
                VStack(alignment: .leading, spacing: 12) {
                    if let name = workout.name {
                        Text("Planned: \(name)" + (workout.kind.map { " (\(PFFormat.words($0)))" } ?? ""))
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let compliance = workout.compliance { PFComplianceView(compliance: compliance) }
                    if workout.matchedActivityIds.count > 1 {
                        Text("Combined comparison includes \(workout.matchedActivityIds.count) Garmin recordings. Detailed charts show the selected recording.")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    if let analysis, analysis.plannedKm != nil || analysis.plannedMin != nil {
                        Text((workout.matchedActivityIds.count > 1 ? "Selected recording: " : "") + planLine(analysis))
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    if let analysis, let percentile = analysis.vsTypicalPercentile {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(ordinal(Safe.int(percentile)))")
                                .font(StrandFont.rounded(24))
                                .foregroundStyle(PFColor.sky)
                            Text("vs typical " + (analysis.vsTypicalLabel ?? ""))
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let reason = analysis.vsTypicalReason {
                            Text(PFFormat.capitalized(reason))
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                    }
                }
            }
            .containerIdentifier("pf-plan-vs-actual")
        }
    }

    private func planLine(_ a: PFAnalysisRow) -> String {
        let planned = a.plannedKm.map { "\(PFFormat.trimmed($0)) km" } ?? a.plannedMin.map { "\(PFFormat.trimmed($0)) min" } ?? "\u{2014}"
        let actual = a.actualKm.map { "\(PFFormat.trimmed($0)) km" } ?? a.actualMin.map { "\(PFFormat.trimmed($0)) min" } ?? "\u{2014}"
        return "Planned \(planned), did \(actual)"
    }

    private func ordinal(_ n: Int) -> String {
        let tail = n % 100
        if (11...13).contains(tail) { return "\(n)th" }
        switch n % 10 {
        case 1: return "\(n)st"
        case 2: return "\(n)nd"
        case 3: return "\(n)rd"
        default: return "\(n)th"
        }
    }
}

private struct PFSplitsCard: View {
    let splits: [PFSplit]

    private var runSplits: [PFSplit] { splits.filter { $0.paceSec != nil } }

    var body: some View {
        if runSplits.count >= 2 {
            PFCard("Splits", icon: "ruler") {
                VStack(spacing: 8) {
                    row("#", "km", "Pace", "HR", "Elev", header: true)
                    ForEach(Array(splits.enumerated()), id: \.offset) { _, s in
                        row(String(s.n),
                            s.distanceM.map { String(format: "%.2f", $0 / 1000) } ?? "\u{2014}",
                            s.paceSec.map { PFFormat.pace($0) } ?? "\u{2014}",
                            s.avgHr.map { String(Safe.int($0)) } ?? "\u{2014}",
                            s.elevGain.map { "\(Safe.int($0)) m" } ?? "\u{2014}",
                            header: false)
                    }
                }
            }
            .containerIdentifier("pf-splits")
        }
    }

    private func row(_ n: String, _ km: String, _ pace: String, _ hr: String, _ elev: String, header: Bool) -> some View {
        HStack(spacing: 0) {
            cell(n, width: 30, header: header)
            cell(km, width: 56, header: header)
            cell(pace, width: 66, header: header)
            cell(hr, width: 50, header: header)
            cell(elev, width: nil, header: header)
        }
    }

    @ViewBuilder private func cell(_ text: String, width: CGFloat?, header: Bool) -> some View {
        let label = Text(text)
            .font(header ? StrandFont.overline : StrandFont.subhead)
            .monospacedDigit()
            .foregroundStyle(header ? StrandPalette.textTertiary : StrandPalette.textPrimary)
            .lineLimit(1)
        if let width {
            label.frame(width: width, alignment: .leading)
        } else {
            label.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct PFReportedNotesCard: View {
    let notes: [PFWorkoutStory.ReportedNote]
    private let hiding = PFHiding()

    var body: some View {
        PFCard("From your TrueCoach notes", icon: "text.quote") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(notes.enumerated()), id: \.offset) { index, note in
                    if index > 0 { Divider() }
                    Text(hiding.text(note.heading))
                        .font(StrandFont.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if !note.values.isEmpty {
                        Text(hiding.text(note.values.joined(separator: "  ·  ")))
                            .font(StrandFont.body.weight(.bold))
                            .foregroundStyle(StrandPalette.accent)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(hiding.text(note.text))
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .containerIdentifier("pf-reported-notes")
    }
}

private struct PFWorkoutOutcome: View {
    let summary: PFWorkoutStory.WorkoutSummary
    private let hiding = PFHiding()

    var body: some View {
        PFCard(hiding.text(summary.title), icon: "chart.bar.fill") {
            VStack(alignment: .leading, spacing: 10) {
                comparison
                if let pair = runComparison {
                    PFPairedReadings(item: pair)
                } else {
                    outcomeRows
                }
                if let note = summary.note {
                    Text(hiding.text(note))
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .containerIdentifier("pf-workout-outcome")
    }

    // Use the early and late windows together only when they cover every summary row.
    // The final five minutes are a separate comparison inside the full assessment.
    private var runComparison: PFWorkoutStudy.Comparison? {
        let study = summary.study
        guard study.sport == "run" else { return nil }
        let pairs = study.comparisons.filter { $0.title == "Stride" || $0.title == "Effort" }
        guard let first = pairs.first,
              pairs.allSatisfy({ $0.left == first.left && $0.right == first.right }) else { return nil }
        let readings = pairs.flatMap { $0.rows }
        let ordered = summary.rows.compactMap { row in
            readings.first { $0.label == row.heading || $0.label.hasPrefix(row.heading + " · ") }
        }
        guard ordered.count == summary.rows.count else { return nil }
        return PFWorkoutStudy.Comparison(title: summary.title, left: first.left, right: first.right, rows: ordered)
    }

    private var outcomeRows: some View {
        ForEach(Array(summary.rows.enumerated()), id: \.offset) { index, row in
            if index > 0 { Divider() }
            let segment = index - (summary.rows.count - summary.durations.count)
            LabeledContent {
                Text(hiding.text(row.text))
                    .font(StrandFont.body.weight(.semibold))
                    .foregroundStyle(StrandPalette.accent)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
            } label: {
                HStack(spacing: 6) {
                    if summary.durations.indices.contains(segment) {
                        Circle().fill(colors[segment]).frame(width: 8, height: 8).accessibilityHidden(true)
                    }
                    Text(hiding.text(row.heading))
                }
            }
            .font(StrandFont.subhead)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
    }

    private let colors: [Color] = [PFWeekColor529.blue, .mint, .purple]

    @ViewBuilder private var comparison: some View {
        if let reported = summary.reported, let planned = summary.planned,
           (1...24).contains(planned), (1...planned).contains(reported) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 22), spacing: 3)], spacing: 3) {
                ForEach(1...planned, id: \.self) { number in
                    Text(String(number))
                        .font(StrandFont.caption.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .foregroundStyle(number <= reported ? Color.black : StrandPalette.textPrimary)
                        .background(RoundedRectangle(cornerRadius: 4).fill(number <= reported ? Color.mint : NoopLook.segmentOff))
                }
            }
            .accessibilityHidden(true)
        } else if !summary.durations.isEmpty {
            GeometryReader { proxy in
                let total = summary.durations.reduce(0, +)
                HStack(spacing: 0) {
                    ForEach(Array(summary.durations.enumerated()), id: \.offset) { index, duration in
                        colors[index].frame(width: proxy.size.width * CGFloat(duration / total))
                    }
                }
            }
            .frame(height: 14)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .accessibilityHidden(true)
        }
    }
}
