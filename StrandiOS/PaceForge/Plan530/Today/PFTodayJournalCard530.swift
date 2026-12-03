import SwiftUI
import StrandDesign

/// The My Journal card. On Today (`isCompact`) it is one row for the open window, and one line for a missed one; the questions open in
/// their own sheet. On the Journal chip the same rows sit with the week row and the insights. The card is always on screen (it never
/// disappears), whatever state its document is in. The week row is drawn from the document and the phone's own journal, so it is right
/// while the document is loading, empty or could not be fetched.
/// A tap on a past day of the week row opens the existing journal on that day, to catch up.
struct PFTodayJournalCard530: View {
    var isCompact = false

    @StateObject private var store = PFDocStore529<PFTodayJournal530>(path: PFDocPath529.journal)
    @EnvironmentObject private var repo: Repository
    @Environment(\.scenePhase) private var scenePhase
    /// Days of this week the phone's own journal holds an entry for.
    @State private var ownDays: Set<String> = []
    /// What the phone's journal already holds for today and yesterday, by day.
    @State private var answered: [String: Set<String>] = [:]
    @State private var sheetRoute: Plan529Route?
    @State private var backfillDayOffset = 1
    @State private var showsBackfill = false

    var body: some View {
        // The loaders are their own always-present, zero-size view (see the overview card).
        ZStack {
            Color.clear
                .frame(width: 0, height: 0)
                .task { await store.refreshIfStale() }
            Color.clear
                .frame(width: 0, height: 0)
                .task(id: repo.refreshSeq) {
                    await loadOwnDays()
                    await loadAnswered()
                    await store.refreshIfStale()
                }
            card
        }
        .sheet(item: $sheetRoute, onDismiss: { Task { await loadAnswered() } }) { route in
            NavigationStack {
                PFPlan529Destination(route: route)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { sheetRoute = nil }
                                .accessibilityIdentifier("today-journal-sheet-done")
                        }
                    }
                    .tabRouteDestinations()
            }
        }
        // The last tap's save can land after the sheet has closed.
        .onReceive(NotificationCenter.default.publisher(for: PFJournalSession530.savedNotification)) { _ in
            Task { await loadAnswered() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refreshIfStale() } }
        }
        .sheet(isPresented: $showsBackfill) {
            NavigationStack {
                ScrollView { InsightsView(embedded: true, backfillOnly: true, initialJournalDayOffset: backfillDayOffset) }
                    .navigationTitle("Back-fill journal")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { showsBackfill = false } } }
            }
        }
    }

    private var today: String { PFAPI.todayISO }

    private var card: some View {
        let doc = store.doc
        let rows = PFTodayJournalLogic530.windowRows(doc, today: today, now: Date(), hidden: Set(JournalCatalogStore().hiddenQuestions),
                                                     custom: PFJournalCustom530.askedCustoms(), answered: answered)
        return VStack(alignment: .leading, spacing: isCompact ? 0 : 10) {
            if !isCompact {
                Text("My journal")
                    .pfCaps(12.5)
                    .foregroundStyle(NoopLook.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            if rows.isEmpty {
                journalRow(isCompact ? "My journal" : "Today's questions",
                           route: PFTodayJournalLogic530.target(doc) == .morning ? .journalMorning : .journalEvening,
                           id: "today-journal-fill", isDone: PFTodayJournalLogic530.isAllAnswered(doc))
            }
            ForEach(rows, id: \.window) { row in
                journalRow(row.title, route: Self.route(row.window),
                           id: row.isFolded ? "today-journal-missed-\(row.window)" : "today-journal-fill", isQuiet: row.isFolded)
            }
            if !isCompact { weekStrip(PFTodayJournalLogic530.weekRow(doc, today: today, ownDays: ownDays)) }
            stateLine(doc)
            if !isCompact { insightsRow(doc) }
        }
        .planCard529(padding: isCompact ? 8 : 14)
        .containerIdentifier("today-journal")
    }

    // MARK: The rows

    private func journalRow(_ title: String, route: Plan529Route, id: String, isQuiet: Bool = false, isDone: Bool = false) -> some View {
        Button { sheetRoute = route } label: {
            HStack(spacing: 8) {
                Text(title)
                    .font(PFPlanFont543.text(isQuiet ? 13 : 14.5, weight: isQuiet ? .regular : .semibold))
                    .foregroundStyle(isQuiet ? NoopLook.textSecondary : NoopLook.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if isDone { PFPill529(text: "Done", tone: .grey) }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NoopLook.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, isCompact ? 6 : 0)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private static func route(_ window: String) -> Plan529Route {
        switch window {
        case PFJournalLogic530.morning: return .journalMorning
        case PFJournalLogic530.afternoon: return .journalAfternoon
        default: return .journalEvening
        }
    }

    // MARK: The week

    private func weekStrip(_ week: [PFTodayJournalLogic530.WeekDay]) -> some View {
        HStack(spacing: 4) {
            ForEach(week, id: \.date) { day in
                dayCell(day)
            }
        }
        .containerIdentifier("today-journal-week")
    }

    private func dayCell(_ day: PFTodayJournalLogic530.WeekDay) -> some View {
        let offset = PFFormat.daysBetween(day.date, today)
        let cell = VStack(spacing: 4) {
            Text(day.letter)
                .font(PFPlanFont543.text(10.5, weight: .semibold))
                .foregroundStyle(day.isToday ? NoopLook.textPrimary : NoopLook.textSecondary)
            if day.logged {
                Circle()
                    .fill(StrandPalette.accent)
                    .frame(width: 10, height: 10)
            } else if day.isToday {
                Text("now")
                    .font(PFPlanFont543.text(10.5, weight: .semibold))
                    .foregroundStyle(StrandPalette.accent)
            } else {
                Text("\u{00B7}")
                    .font(PFPlanFont543.text(14))
                    .foregroundStyle(NoopLook.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
        return Group {
            if day.isFuture {
                cell
            } else {
                cell.onTapGesture {
                    if day.isToday {
                        sheetRoute = PFTodayJournalLogic530.target(store.doc) == .morning ? .journalMorning : .journalEvening
                    } else {
                        backfillDayOffset = max(1, offset)
                        showsBackfill = true
                    }
                }
                    .accessibilityAddTraits(.isButton)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Self.weekdayName(day.date)), \(day.logged ? "logged" : day.isFuture ? "not yet" : "not logged")"))
        .accessibilityIdentifier("today-journal-day-\(offset)")
    }

    // MARK: The line and the insights

    @ViewBuilder private func stateLine(_ doc: PFTodayJournal530?) -> some View {
        switch store.state {
        case .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading")
                    .font(PFPlanFont543.text(13))
                    .foregroundStyle(NoopLook.textSecondary)
            }
            .accessibilityIdentifier("today-journal-loading")
        case .failed:
            HStack(spacing: 8) {
                Text("PaceForge could not be reached. The row shows what is on this phone.")
                    .font(PFPlanFont543.text(12.5))
                    .foregroundStyle(PFColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button { Task { await store.refresh() } } label: {
                    Text("Try again")
                        .font(PFPlanFont543.text(13, weight: .semibold))
                        .foregroundStyle(StrandPalette.accent)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today-journal-retry")
            }
            .accessibilityIdentifier("today-journal-failed")
        case .empty:
            Text("Questions will appear here once PaceForge has today's journal.")
                .font(PFPlanFont543.text(13))
                .foregroundStyle(NoopLook.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("today-journal-empty")
        case .loaded:
            if !isCompact, let line = PFTodayJournalLogic530.line(doc, today: today) { aboutLine(line) }
            if store.isStale { PFStaleNote529() }
        }
    }

    /// "About Saturday: 4 answered ...": the day in bold, as drawn.
    private func aboutLine(_ line: String) -> some View {
        let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
        let text: Text
        if parts.count == 2 {
            text = Text(parts[0] + ":").fontWeight(.semibold).foregroundStyle(NoopLook.textPrimary)
                + Text(parts[1]).foregroundStyle(NoopLook.textSecondary)
        } else {
            text = Text(line).foregroundStyle(NoopLook.textSecondary)
        }
        return text
            .font(PFPlanFont543.text(13.5))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("today-journal-line")
    }

    private func insightsRow(_ doc: PFTodayJournal530?) -> some View {
        NavigationLink(value: TabRoute.plan529(.journalInsights)) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Behaviour insights")
                        .font(PFPlanFont543.text(14, weight: .semibold))
                        .foregroundStyle(NoopLook.textPrimary)
                    if let sub = PFTodayJournalLogic530.insightsLine(doc) {
                        Text(sub)
                            .font(PFPlanFont543.text(12.5))
                            .foregroundStyle(NoopLook.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NoopLook.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today-journal-insights")
    }

    // MARK: The phone's own journal

    private func loadAnswered() async {
        var out: [String: Set<String>] = [:]
        for day in [today, PFFormat.addDays(today, -1)] {
            out[day] = Set(await repo.nativeJournalAnswers(day: day).keys)
        }
        answered = out
    }

    private func loadOwnDays() async {
        let monday = PFFormat.monday(of: today)
        var days = await repo.nativeJournalDays(from: monday, to: PFFormat.addDays(monday, 6))
        #if DEBUG
        // UI tests: the demo data logs every day up to yesterday; this switch (the old card's) takes yesterday out.
        if ProcessInfo.processInfo.arguments.contains("-JournalYesterdayUnlogged") { days.remove(PFFormat.addDays(today, -1)) }
        #endif
        ownDays = days
    }

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "EEEE"
        return f
    }()

    private static func weekdayName(_ iso: String) -> String { weekdayFormatter.string(from: PFFormat.date(iso)) }
}
