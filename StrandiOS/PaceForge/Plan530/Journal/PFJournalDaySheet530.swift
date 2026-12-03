import SwiftUI
import StrandDesign

/// The morning sheet (5b) and the evening reflection (5d): one screen per window of the day. The morning one is about last night: what the
/// devices answered, then the questions only the night can answer, pre-filled from the day before. The evening one is about today: the
/// evening card, then the day's questions. Answers are saved to the day the behaviour happened (`PFJournalLogic530.behaviourDay`),
/// through the journal's own store. A tap writes its answer at once; a pre-fill is written only when asked for (the day before's by its
/// button, Apple Health's caffeine by Save answers), so leaving the sheet never confirms one.
struct PFJournalDaySheet530: View {
    typealias Logic = PFJournalLogic530

    let window: String

    @EnvironmentObject private var repo: Repository
    @StateObject private var store = PFDocStore529<PFJournalDoc530>(path: PFDocPath529.journal)
    @StateObject private var cards = PFDocStore529<PFJournalEveningDoc530>(path: PFDocPath529.todayCards)
    @StateObject private var session = PFJournalSession530()

    private var isMorning: Bool { window == Logic.morning }
    private var isEvening: Bool { window == Logic.evening }
    private var today: String { PFAPI.todayISO }
    private var identifier: String { "pf530-journal-\(window)" }

    private var title: String {
        if window == Logic.afternoon { return "Afternoon questions" }
        guard isMorning else { return "Evening reflection" }
        let day = Logic.behaviourDay(about: nil, window: window, today: today)
        return "About \(Logic.dayName(day) ?? "yesterday")"
    }

    var body: some View {
        content
            .planScreen529(title: title, identifier: identifier)
            .task {
                await store.refresh()
                if isEvening { await cards.refresh() }
            }
            .reloadsAfterPull529 { await store.refresh() }
    }

    @ViewBuilder private var content: some View {
        switch store.state {
        case .loading:
            PFDocPlaceholder529(kind: .loading)
        case .empty:
            PFDocPlaceholder529(kind: .empty, emptyTitle: "No questions yet",
                                emptyText: "PaceForge has not published your journal questions. They show here once it has.")
        case .failed:
            PFDocPlaceholder529(kind: .failed, failedText: "PaceForge could not be reached, so the journal questions are not on this phone yet.",
                                retry: { Task { await store.refresh() } })
        case .loaded(let doc):
            loaded(doc)
        }
    }

    // MARK: The loaded sheet

    @ViewBuilder private func loaded(_ doc: PFJournalDoc530) -> some View {
        let prompt = doc.prompts?.first { $0.window == window }
        let isWaiting = prompt?.state == "waiting"
        let isClosed = doc.stale == true || prompt?.state == "closed" || (doc.asOf != nil && doc.asOf != today)
        let hidden = Set(JournalCatalogStore().hiddenQuestions)
        let assignment = doc.prompts?.first { $0.window == window }?.selectedKeys
        let questions = Logic.questions(in: doc.list, window: window, hidden: hidden,
                                        extra: PFJournalCustom530.askedCustoms().map(\.question), selectedKeys: assignment)
        let keys = questions.compactMap(\.key)
        let serverKeys = Set((doc.list ?? []).compactMap(\.key))
        let day = Logic.day(window: window, questions: questions, today: today)
        let autoIDs = (doc.auto ?? []).first { $0.date == day }?.answers?.compactMap(\.id) ?? []
        VStack(alignment: .leading, spacing: 12) {
            if store.isStale { PFStaleNote529() }
            if isMorning {
                autoCard(doc, day: day, keys: keys, autoIDs: autoIDs)
            } else if isEvening {
                eveningCard(doc)
            }
            if isClosed {
                PFDocPlaceholder529(kind: .empty, emptyTitle: "Journal needs refreshing",
                                    emptyText: "These questions are closed or belong to an earlier day. Refresh to get today's selection; earlier answers remain in your journal log.")
            } else if isWaiting {
                PFDocPlaceholder529(kind: .empty, emptyTitle: "Questions open later",
                                    emptyText: "This part of the day has not finished. Your answers open with its alert.")
            } else if questions.isEmpty {
                PFDocPlaceholder529(kind: .empty, emptyTitle: "Nothing to answer",
                                    emptyText: isMorning ? "No question is asked in the morning." : "No question is asked in the evening.")
            } else {
                questionsCard(questions, keys: keys, day: day)
                saveBar(keys: keys, day: day)
                PFJournalTextCapture530(day: today, questions: keys.filter { serverKeys.contains($0) }) {
                    await store.refresh()
                }
            }
            if isEvening { tonightCard }
        }
        .task(id: "\(day)|\(keys.joined(separator: "|"))") {
            session.usePrevious = false
            await session.load(repo: repo, day: day, keys: keys, readsPrevious: isMorning)
            if isEvening && doc.prompts?.first(where: { $0.window == window })?.state == "due" {
                session.prefillCaffeineFromHealthKit(day: day, keys: keys)
            }
        }
    }

    // MARK: Cards

    @ViewBuilder private func autoCard(_ doc: PFJournalDoc530, day: String, keys: [String], autoIDs: [String]) -> some View {
        let rows = Logic.autoRows(doc, date: day, corrections: session.corrections(ids: autoIDs))
        if !rows.isEmpty {
            PFJournalAutoCard530(rows: rows) { row in
                Task { await session.correct(row, repo: repo, day: day, keys: keys, readsPrevious: isMorning) }
            }
        }
    }

    @ViewBuilder private func eveningCard(_ doc: PFJournalDoc530) -> some View {
        let evening = cards.doc?.evening
        let found = ((doc.auto ?? []).first { $0.date == today }?.answers ?? [])
            .filter { $0.answer == true }.compactMap(\.label)
        if evening != nil || !found.isEmpty {
            PFJournalEveningCard530(heading: Logic.dayName(today) ?? "Today", evening: evening, foundFallback: found)
        }
    }

    @ViewBuilder private var tonightCard: some View {
        if let tonight = cards.doc?.evening?.tonight, !tonight.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                PFOver529(text: "Tonight")
                Text(PFHiding().text(tonight))
                    .font(PFPlanFont543.text(14.5))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .planCard529()
            .containerIdentifier("pf530-journal-tonight")
        }
    }

    private func questionsCard(_ questions: [PFJournalDoc530.Question], keys: [String], day: String) -> some View {
        let staged = session.staged(keys: keys, allowsPrevious: false)
        let taps = questions.count == 1 ? "1 tap" : "\(questions.count) taps"
        return VStack(alignment: .leading, spacing: 0) {
            PFOver529(text: isMorning ? "For you · \(taps)" : "Today · \(taps)")
                .padding(.bottom, 4)
            if isMorning && keys.contains(where: { session.previous[$0] != nil }) { usePreviousButton(keys: keys, day: day) }
            ForEach(Array(questions.enumerated()), id: \.offset) { index, question in
                if index > 0 || isMorning { PFDivider529() }
                let key = question.key ?? ""
                PFJournalQuestionRow530(
                    question: question,
                    answer: staged[key],
                    onChoose: { yes in
                        session.choose(key: key, kind: Logic.kind(question), yes: yes, keys: keys, allowsPrevious: false)
                        write([key], day: day)
                    },
                    onNumber: {
                        session.setNumber(key: key, $0, keys: keys, allowsPrevious: false)
                        write([key], day: day)
                    },
                    onNote: {
                        session.setNote(key: key, $0, keys: keys, allowsPrevious: false)
                        write([key], day: day)
                    })
            }
        }
        .planCard529()
        .containerIdentifier("pf530-journal-questions")
    }

    private func write(_ keys: [String], day: String, allowsPrevious: Bool = false) {
        Task { await session.commit(repo: repo, day: day, keys: keys, allowsPrevious: allowsPrevious) }
    }

    private func usePreviousButton(keys: [String], day: String) -> some View {
        let weekday = Logic.dayName(Logic.addDays(day, -1) ?? day)?.split(separator: " ").first.map(String.init) ?? "yesterday"
        return Button("Use \(weekday)'s answers") {
            session.usePrevious = true
            write(keys, day: day, allowsPrevious: true)
        }
        .font(PFPlanFont543.text(14, weight: .semibold))
        .foregroundStyle(StrandPalette.accent)
        .frame(minHeight: 44)
        .accessibilityIdentifier("pf530-journal-same")
    }

    // MARK: Save

    private func saveBar(keys: [String], day: String) -> some View {
        let answered = Logic.answeredCount(keys: keys, saved: session.saved)
        let pending = session.pending(keys: keys, allowsPrevious: false)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("\(answered) of \(keys.count) answered")
                    .font(PFPlanFont543.text(13, weight: .medium))
                    .foregroundStyle(NoopLook.textSecondary)
                    .accessibilityIdentifier("pf530-journal-answered")
                Spacer(minLength: 8)
                if session.didSave && pending.isEmpty {
                    Text("Saved")
                        .pfCaps(11, weight: .semibold)
                        .foregroundStyle(NoopLook.trendUp)
                        .accessibilityIdentifier("pf530-journal-saved")
                }
            }
            // Only what a tap has not written: Apple Health's pre-fill, or a write that failed.
            if !session.isSaving && !pending.isEmpty {
                PFPillButton529(title: session.saveFailed ? "Retry saving" : "Save answers", isMain: true) { write(keys, day: day) }
                    .accessibilityIdentifier("pf530-journal-save")
            }
            if session.saveFailed {
                Text("Answers could not be saved. Try again.")
                    .font(PFPlanFont543.text(12.5))
                    .foregroundStyle(PFColor.warning)
            }
        }
    }
}
