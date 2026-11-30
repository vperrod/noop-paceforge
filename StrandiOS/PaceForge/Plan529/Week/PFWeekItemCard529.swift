import SwiftUI
import StrandDesign

/// What a row needs from the page around it.
struct PFWeekHooks529 {
    var openResults: (PFResultsTarget529) -> Void
    var openSession: (String) -> Void
    var askCoach: (String) -> Void
}

/// One day of the week (30 Nov drawings): one row per session, the date beside the first; two sessions are two rows and a rest day shows.
struct PFWeekDay529: View {
    let week: String
    let day: PFPlanWeekDoc.Day
    let isToday: Bool
    let hooks: PFWeekHooks529
    /// False in a finished week: its sessions are history, so no change is offered.
    var allowsEdits = true

    @ObservedObject private var model = PFUnified.model

    private var items: [PFPlanWeekDoc.Item] { day.items ?? [] }
    private var keyedItems: [(offset: Int, key: String, item: PFPlanWeekDoc.Item)] {
        items.enumerated().map { offset, item in
            (offset, item.sessionId ?? "\(day.date ?? "")-\(item.kind ?? "")-\(item.raceDate ?? String(offset))", item)
        }
    }
    /// Bike rides of the day from the ride metrics: they are not planned sessions, so they sit beside the rows as before.
    private var rides: [PFRide] { model.snapshot?.rides(on: day.date ?? "") ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Keyed by the session id (a race by its date, else the position): a row keeps its own state when its neighbour changes.
            ForEach(keyedItems, id: \.key) { entry in
                PFWeekItemCard529(week: week, day: day, item: entry.item, showsDate: entry.offset == 0, isToday: isToday, hooks: hooks,
                                  allowsEdits: allowsEdits)
                    .id(entry.key)
            }
            if let snapshot = model.snapshot {
                ForEach(rides) { PFRideRow(ride: $0, snapshot: snapshot) }
            }
            if items.isEmpty && rides.isEmpty {
                PFPlanRowBody529(date: day.date, isToday: isToday, title: "Nothing planned", opens: false)
            }
        }
        .containerIdentifier("plan529-day-\(day.date ?? "")")
    }
}

/// A session, a ride, a race or a rest day as one row: the title, one line and a tick when it is done. Everything else is one tap away.
struct PFWeekItemCard529: View {
    let week: String
    let day: PFPlanWeekDoc.Day
    let item: PFPlanWeekDoc.Item
    var showsDate = true
    let isToday: Bool
    let hooks: PFWeekHooks529
    var allowsEdits = true
    var showsDateColumn = true

    @State private var report: PFReportTarget529?

    private var kind: String { item.kind ?? "session" }
    private var date: String { day.date ?? "" }
    private var key: String { item.sessionId ?? "\(date)-\(kind)" }
    private var isDone: Bool { PFPlanRow543.isDone(item) || (kind == "race" && item.result?.time != nil) }
    private var opensSomething: Bool {
        kind != "rest" && (item.activityId != nil || item.sessionId != nil || item.reportId != nil)
    }

    var body: some View {
        if kind == "rest" {
            rowBody(title: item.title ?? "Rest", line: nil, badges: [])
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("plan529-item-\(key)")
        } else {
            Button(action: open) {
                rowBody(title: item.title ?? "", line: line, badges: PFPlanRow543.rowBadges(item))
            }
            .buttonStyle(.plain)
            .disabled(!opensSomething)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(PFPlanRow543.sentence(withoutOverlap, dow: day.dow))
            .accessibilityHint(opensSomething ? "Opens the session" : "")
            .accessibilityIdentifier(openIdentifier)
            // A long press offers Move and Skip (the rows are not in a List, so there is no swipe): they open the session with the same
            // screen already asked for.
            .contextMenu { quickActions }
            .background { Color.clear.sheet(item: $report) { PFReportSheet529(reportId: $0.id, results: $0.results) } }
        }
    }

    private func rowBody(title: String, line: String?, badges: [PFPlanBadge543]) -> some View {
        PFPlanRowBody529(showsDateColumn: showsDateColumn, date: showsDate ? day.date : nil, isToday: isToday, title: title, line: line,
                         lineIdentifier: "plan529-summary-\(key)", badges: badges, isDone: isDone, opens: opensSomething)
    }

    /// Two sessions on a day are two rows, not a warning: the row says nothing about an overlap.
    private var withoutOverlap: PFPlanWeekDoc.Item {
        var copy = item
        copy.overlap = nil
        return copy
    }

    /// Move and Skip for a session its screen offers them for.
    @ViewBuilder private var quickActions: some View {
        if kind == "session", allowsEdits, let id = item.sessionId, PFPlanEdit.applies(status: item.status ?? "planned", sessionID: id) {
            ForEach(PFSessionMenu543.buttons(status: item.status ?? "planned", isDone: isDone), id: \.self) { action in
                Button(role: action == .skip ? .destructive : nil) { quick(action, sessionId: id) } label: {
                    Label(PFSessionMenu543.title(action), systemImage: action == .move ? "calendar" : "forward.end")
                }
            }
        }
    }

    private func quick(_ action: PFMenuItem543, sessionId: String) {
        PFSessionQuickAction543.shared.request(action, sessionId: sessionId)
        hooks.openSession(sessionId)
    }

    /// A session's one line; a race's result; the coming race's day.
    private var line: String? {
        if kind == "race" {
            if let result = item.result, let time = result.time { return [time, result.delta].compactMap { $0 }.joined(separator: " \u{00B7} ") }
            return item.raceDate.map { "Race on \(PFFormat.dayTitle($0))" }
        }
        return PFPlanRow543.rowLine(item)
    }

    /// A session keeps the identifier its row had (`pf-workout-<id>`), a race too (`pf-week-race-<date>`).
    private var openIdentifier: String {
        if kind == "race" { return "pf-week-race-\(item.raceDate ?? date)" }
        return item.sessionId.map { "pf-workout-\($0)" } ?? "plan529-open-\(item.reportId ?? key)"
    }

    /// A session opens its own screen (planned or finished). A ride or a race without a session opens its report when the server names
    /// one, else the results sheet.
    private func open() {
        let results = item.activityId.map { PFResultsTarget529(id: $0, title: item.title, date: date, isRace: kind == "race") }
        if kind == "session", let id = item.sessionId {
            hooks.openSession(id)
        } else if let reportId = PFPlanRow543.clean(item.reportId) {
            report = PFReportTarget529(id: reportId, results: results)
        } else if let results {
            hooks.openResults(results)
        }
    }
}
