import SwiftUI
import StrandDesign

/// "After your workout" (30 Nov drawings): one page. It asks only what PaceForge says it lacks (a treadmill run's distance and pace, a
/// benchmark result, and a ski or row pace as a box that may be left empty), then the optional effort and note. Effort shows while
/// PaceForge's effort question is waiting (the server takes the answer only then), the note when the workout has a session.
struct PFAfterWorkout543: View {
    /// The recording the page is about: its Garmin activity id.
    let activityID: String
    /// The report's id, which can differ from the activity id: a question filed under either is this workout's.
    var reportID: String? = nil
    private let onNotNow: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var model = PFUnified.model
    @State private var sessionID: String?
    @State private var title: String
    @State private var date: String?
    @State private var hasCoachResults: Bool
    @State private var questionsItem: PFNeedsItem?
    @State private var effortItem: PFNeedsItem?
    @State private var treadmillItem: PFNeedsItem?
    @State private var flow: PFQuestionFlow543
    @State private var effort: Int?
    @State private var noteText = ""
    @State private var isSending = false
    @State private var result: String?
    @State private var failure: String?
    @State private var isCaptured = false

    init(activityID: String, reportID: String? = nil, sessionID: String? = nil, title: String, date: String? = nil,
         hasCoachResults: Bool = false, questions: PFNeedsItem? = nil, onNotNow: (() -> Void)? = nil) {
        self.activityID = activityID
        self.reportID = reportID
        self.onNotNow = onNotNow
        _sessionID = State(initialValue: sessionID)
        _title = State(initialValue: title)
        _date = State(initialValue: date ?? questions?.workout?.date)
        _hasCoachResults = State(initialValue: hasCoachResults)
        _questionsItem = State(initialValue: questions)
        let ask = questions?.workout ?? PFWorkoutAsk543(activityID: activityID, name: title, date: date, round: 0, questions: [])
        _flow = State(initialValue: PFQuestionFlow543(ask: ask))
    }

    /// The Needs you items about this workout.
    static func items(_ all: [PFNeedsItem], recordings: [String], sessionID: String?) -> [PFNeedsItem] {
        all.filter { item in
            guard [.workoutQuestions, .treadmillPace, .rpe].contains(item.kind) else { return false }
            if let id = item.activityID, recordings.contains(id) { return true }
            return item.sessionID != nil && item.sessionID == sessionID
        }
    }

    private var recordings: [String] { [activityID, reportID].compactMap { $0 } }

    private var questions: [PFWorkoutQuestion543] { questionsItem == nil ? [] : flow.ask.questions.filter { flow.isVisible($0) } }
    private var note: String { noteText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var answers: [String: Any] { questionsItem == nil ? [:] : flow.answers() }
    private var problem: String? { questions.compactMap { flow.problem($0) }.first }
    /// Sending any answer closes the card, so every required question is answered (or "I don't know") before one goes.
    private var missingRequired: Bool {
        !answers.isEmpty && questions.contains { $0.required == true && !flow.isAnswered($0) }
    }
    private var canSave: Bool {
        !isSending && problem == nil && !missingRequired && (!answers.isEmpty || effort != nil || !note.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PFScreenTitle529(title: "After your workout", sub: [title, date.map { PFFormat.dayTitle($0) }].compactMap { $0 }
                .filter { !$0.isEmpty }.joined(separator: " \u{00B7} "), identifier: "pf-after-title")
            if hasCoachResults {
                Text("Your TrueCoach results are in. Nothing to type again.")
                    .font(PFPlanFont543.text(16, weight: .medium))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(NoopLook.effort.opacity(0.2)))
                    .accessibilityIdentifier("pf-after-truecoach")
            }
            if let treadmillItem, (model.snapshot?.needsYou ?? []).contains(where: { $0.id == treadmillItem.id }) {
                PFNeedsYouCard(items: [treadmillItem]).environmentObject(model)
            }
            ForEach(questions.filter { !$0.optional }) { question in field(question) }
            ForEach(questions.filter { $0.optional }) { question in
                field(question)
                    .padding(10)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(NoopLook.textTertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .containerIdentifier("pf-after-optional-\(question.key)")
            }
            if questionsItem != nil { skipButton }
            if effortItem != nil { effortScale }
            if sessionID != nil { noteField }
            if let problem { warning(problem) } else if missingRequired { warning("Answer the other question, or choose I don't know.") }
            if let failure { warning(failure) }
            if let result {
                Text(result)
                    .font(PFPlanFont543.text(16, weight: .semibold))
                    .foregroundStyle(PFWeekColor529.teal)
                    .accessibilityIdentifier("pf-after-result")
            }
            HStack(spacing: 8) {
                PFPlanButton543(title: isSending ? "Saving\u{2026}" : "Save", isProminent: true, isDisabled: !canSave,
                                identifier: "pf-after-save") { Task { await save() } }
                PFPlanButton543(title: "Not now", identifier: "pf-after-not-now") {
                    if let onNotNow { onNotNow() } else { dismiss() }
                }
            }
        }
        .containerIdentifier("plan529-questions-\(activityID)")
        .onAppear(perform: capture)
        .task { await readWeek() }
    }

    // MARK: Parts

    private func field(_ question: PFWorkoutQuestion543) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(question.text)
                .font(PFPlanFont543.text(16, weight: .semibold))
                .foregroundStyle(NoopLook.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let why = question.why { PFWeekSub529(text: why) }
            if question.kind == .choice {
                LookFlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(question.choices, id: \.self) { choice in
                        PFPlanChoiceChip543(title: PFQuestionFlow543.choiceTitle(choice), isSelected: flow.chosen[question.key] == choice,
                                            identifier: "plan529-q-\(question.key)-\(choice)") { flow.choose(question.key, choice) }
                    }
                }
            } else {
                TextField(PFQuestionFlow543.placeholder(question), text: Binding(
                    get: { flow.typed[question.key] ?? "" }, set: { flow.setText(question.key, $0) }))
                    .textFieldStyle(.plain)
                    .keyboardType(.numbersAndPunctuation)
                    .submitLabel(.done)
                    .font(PFPlanFont543.text(17, weight: .regular))
                    .foregroundStyle(NoopLook.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(NoopLook.row))
                    .accessibilityLabel(question.text)
                    .accessibilityIdentifier("plan529-q-input-\(question.key)")
                if let parsed = flow.parsedSecondsLine(question) { PFWeekSub529(text: parsed) }
            }
            if !question.optional {
                PFPlanChoiceChip543(title: PFQuestionFlow543.unknownTitle, isSelected: flow.unknown.contains(question.key),
                                    identifier: "plan529-q-\(question.key)-unknown") { flow.markUnknown(question.key) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var skipButton: some View {
        Button { Task { await skip() } } label: {
            Text(flow.ask.isOptionalOnly ? "Skip, do not ask again" : PFQuestionFlow543.skipTitle)
                .font(PFPlanFont543.text(16, weight: .semibold))
                .foregroundStyle(NoopLook.textPrimary)
                .underline()
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isSending)
        .accessibilityIdentifier("plan529-q-skip-\(activityID)")
    }

    private var effortScale: some View {
        VStack(alignment: .leading, spacing: 8) {
            PFWeekOverline529(text: "How hard did it feel? (optional)")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 10), spacing: 4) {
                ForEach(1...10, id: \.self) { value in
                    Button { effort = effort == value ? nil : value } label: {
                        Text("\(value)")
                            .font(.system(.callout).weight(.semibold))
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                            .foregroundStyle(NoopLook.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(effort == value ? NoopLook.effort : NoopLook.row))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Effort \(value) of 10")
                    .accessibilityAddTraits(effort == value ? .isSelected : [])
                    .accessibilityIdentifier("pf-after-effort-\(value)")
                }
            }
        }
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: 8) {
            PFWeekOverline529(text: "Anything to add? (optional)")
            TextField("Note\u{2026}", text: $noteText, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(2...6)
                .font(PFPlanFont543.text(16, weight: .regular))
                .foregroundStyle(NoopLook.textPrimary)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(NoopLook.card))
                .accessibilityLabel("Note")
                .accessibilityIdentifier("pf-after-note")
        }
    }

    private func warning(_ text: String) -> some View {
        Text(text)
            .font(PFPlanFont543.text(15, weight: .regular))
            .foregroundStyle(PFWeekColor529.amber)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("pf-after-problem")
    }

    // MARK: What is asked and what is sent

    /// The items are held from the first look: an answered one leaves the live list while the page is still sending the rest.
    private func capture() {
        guard !isCaptured else { return }
        isCaptured = true
        let mine = Self.items(model.snapshot?.needsYou ?? [], recordings: recordings, sessionID: sessionID)
        if questionsItem == nil, let item = mine.first(where: { $0.kind == .workoutQuestions && $0.workout?.isShortCard == true }),
           let ask = item.workout {
            questionsItem = item
            flow = PFQuestionFlow543(ask: ask)
        }
        effortItem = mine.first { $0.kind == .rpe }
        treadmillItem = mine.first { $0.kind == .treadmillPace }
    }

    /// The workout's week says whether TrueCoach results are in and which session a note goes on.
    private func readWeek() async {
        guard let date, PFJobInputs.isDay(date) else { return }
        let fetched = await PFAPI.fetchDoc(PFDocPath529.week(PFFormat.isoWeekKey(date)))
        guard let data = fetched.data, let doc = try? PFPlan529Decoder.make().decode(PFPlanWeekDoc.self, from: data) else { return }
        let all = (doc.days ?? []).flatMap { $0.items ?? [] }
        guard let item = all.first(where: { item in
            [item.activityId, item.reportId].compactMap { $0 }.contains { recordings.contains($0) }
        }) else { return }
        if !(item.coachResults ?? []).isEmpty { hasCoachResults = true }
        if sessionID == nil { sessionID = item.sessionId }
    }

    /// Everything to send is read before the first request: an answered card leaves the Needs you list at once, and a view drawn from
    /// that list goes with it while the effort and the note are still on their way.
    @MainActor private func save() async {
        guard canSave else { return }
        let cardAnswers = answers
        let card = cardAnswers.isEmpty ? nil : questionsItem
        let rating = effort
        let ratingItem = rating == nil ? nil : effortItem
        let words = note
        let session = sessionID
        let activity = activityID
        let cardActivity = card?.workout?.activityID ?? activity
        let model = self.model
        isSending = true
        failure = nil
        defer { isSending = false }
        if let card {
            guard await model.submitAnswer(.workoutAnswers(activityID: cardActivity, answers: cardAnswers), for: card) else {
                failure = model.needsNotes[card.id] ?? "The answers were not sent."
                return
            }
            questionsItem = nil
        }
        if let ratingItem, let rating {
            guard await model.submitAnswer(.rpe(rating, activityID: ratingItem.activityID, sessionID: ratingItem.sessionID),
                                           for: ratingItem) else {
                failure = model.needsNotes[ratingItem.id] ?? "The effort was not sent."
                return
            }
            effortItem = nil
            effort = nil
        }
        if let session, !words.isEmpty {
            guard CoachBriefScheduler.coachMasterEnabled else {
                failure = "Coach is turned off in Settings. The note was not sent."
                return
            }
            let reassess = !activity.isEmpty && activity.allSatisfy { $0.isASCII && $0.isNumber } ? activity : nil
            do {
                let reply = try await PFAPI.postCoachMessage(words, sessionID: session, reassessActivityID: reassess)
                guard (200..<300).contains(reply.status) else {
                    failure = PFJ(data: reply.data)["message"].text ?? "The note was not sent."
                    return
                }
                noteText = ""
            } catch {
                failure = "Could not send the note. \(PFAPI.failureDetail(error))"
                return
            }
        }
        result = "Saved."
        NotificationCenter.default.post(name: .pfPlan529Changed, object: nil)
    }

    @MainActor private func skip() async {
        guard let item = questionsItem, !isSending else { return }
        isSending = true
        defer { isSending = false }
        guard await model.submitAnswer(.workoutSkip(activityID: item.workout?.activityID ?? activityID), for: item) else {
            failure = model.needsNotes[item.id] ?? "That was not sent."
            return
        }
        questionsItem = nil
        result = "Saved."
        NotificationCenter.default.post(name: .pfPlan529Changed, object: nil)
    }
}

/// "After your workout" on a finished workout's screen, shown while PaceForge has something to ask or to take about it.
struct PFAfterWorkoutLink543: View {
    let activityID: String
    var reportID: String? = nil
    var sessionID: String? = nil
    let title: String
    var date: String? = nil
    var hasCoachResults = false

    @ObservedObject private var model = PFUnified.model
    @State private var isOpen = false

    var body: some View {
        let waiting = PFAfterWorkout543.items(model.snapshot?.needsYou ?? [], recordings: [activityID, reportID].compactMap { $0 },
                                              sessionID: sessionID)
        Group {
            if !waiting.isEmpty || isOpen {
                PFPlanButton543(title: "After your workout", isProminent: true, identifier: "pf-after-open") { isOpen = true }
            }
        }
        .sheet(isPresented: $isOpen) {
            NavigationStack {
                ScrollView {
                    PFAfterWorkout543(activityID: activityID, reportID: reportID, sessionID: sessionID, title: title, date: date,
                                      hasCoachResults: hasCoachResults)
                        .padding(.horizontal, NoopLook.Metric.screenInset)
                        .padding(.top, 24)
                        .padding(.bottom, 8)
                }
                .scrollDismissesKeyboard(.interactively)
                .lookScreenBackground()
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}
