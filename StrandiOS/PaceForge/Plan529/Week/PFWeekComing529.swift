import SwiftUI
import StrandDesign

extension EnvironmentValues {
    @Entry var planScrollProxy: ScrollViewProxy? = nil
}

struct PFWeekScrollHost: ViewModifier {
    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content.environment(\.planScrollProxy, proxy)
        }
    }
}

/// W1 (build 543, drawing 3.1): the coming (or current) week. The week's name with the plus button, the strip of what needs you, the progress
/// line with the Week notes bar, then every day with one row per session. Everything that used to sit above Monday is under Week notes.
struct PFWeekComing529: View {
    @Environment(\.planScrollProxy) private var proxy
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let week: String
    let doc: PFPlanWeekDoc
    let header: PFWeekHeader529
    let hooks: PFWeekHooks529
    @ObservedObject var decisions: PFWeekDecisions529
    let reload: () async -> PFPlanWeekDoc?
    @State private var sportFilter: String = "all"

    private var days: [PFPlanWeekDoc.Day] { doc.days ?? [] }

    /// The day the week document marks as today (the server's own clock), when this week holds it.
    private var todayDate: String? { doc.strip?.first(where: { $0.today == true })?.date }

    /// Changes are offered on sessions that are still ahead: all of a coming week, today and later in the current week, nothing in a finished one.
    private func allowsEdits(_ day: PFPlanWeekDoc.Day) -> Bool {
        switch doc.state ?? "" {
        case "finished": return false
        case "current": return (day.date ?? "") >= (todayDate ?? PFAPI.todayISO)
        default: return true
        }
    }

    /// Where the plus button puts a new workout: the first day of a coming week, today in the current one.
    private var addDate: String {
        switch doc.state ?? "" {
        case "finished": return ""
        case "current": return todayDate ?? (PFAPI.todayISO >= (doc.from ?? "") && PFAPI.todayISO <= (doc.to ?? "") ? PFAPI.todayISO : "")
        default: return doc.from ?? ""
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    header
                    PFWeekAddButton543(addDate: addDate)
                }
                if !days.isEmpty {
                    let allSessions = days.flatMap { $0.items ?? [] }.filter { PFPlanRow543.isSession($0) }
                    let doneSessions = allSessions.filter { ($0.status ?? "").lowercased() == "done" || ($0.status ?? "").lowercased() == "completed" }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 3) {
                            ForEach(days, id: \.date) { day in
                                if let date = day.date { dayButton(day, date: date) }
                            }
                        }
                    }
                    let partial = allSessions.filter { $0.status == "partial" }.count
                    if !allSessions.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView(value: Double(doneSessions.count) / Double(max(1, allSessions.count)))
                                .tint(PFColor.positive)
                            Text("\(doneSessions.count)/\(allSessions.count) done" + (partial > 0 ? " · \(partial) partial" : ""))
                                .font(.caption.bold())
                                .foregroundStyle(NoopLook.textSecondary)
                        }
                    }
                }
            }
            .pfWeekCard()
            PFNeedsStripView543(week: week, doc: doc, hooks: hooks, decisions: decisions)
            PFSportFilterBar598(selected: $sportFilter)
            // Keyed by the day's date, not its position: a row keeps its own state when the list around it changes.
            ForEach(days, id: \.date) { day in
                PFWeekDay529(week: week, day: day, isToday: isToday(day), hooks: hooks, allowsEdits: allowsEdits(day), sportFilter: sportFilter)
                    .id(day.date ?? "")
            }
            PFPlanButton543(title: "How are you today?", systemImage: "heart.text.square", identifier: "plan529-how-today") {
                PFDeepLink529.open(.sheet(.changeToday))
            }
        }
    }

    private func dayButton(_ day: PFPlanWeekDoc.Day, date: String) -> some View {
        let sessions = (day.items ?? []).filter { PFPlanRow543.isSession($0) }
        let done = sessions.filter { ["done", "completed"].contains(($0.status ?? "").lowercased()) }.count
        let partial = sessions.contains { $0.status == "partial" } || (done > 0 && done < sessions.count)
        let complete = !sessions.isEmpty && done == sessions.count
        let today = isToday(day)
        let status = sessions.isEmpty ? "Rest" : (partial ? "Partial" : (complete ? "Complete" : "Scheduled"))
        return Button {
            withAnimation(reduceMotion ? nil : .default) { proxy?.scrollTo(date, anchor: .top) }
        } label: {
            VStack(spacing: 4) {
                Text(String((day.dow ?? day.title ?? "").prefix(1)).uppercased()).font(.caption)
                Text(String(date.suffix(2))).font(.subheadline.bold())
                Image(systemName: complete ? "checkmark.circle.fill" : (partial ? "circle.lefthalf.filled" : (sessions.isEmpty ? "minus" : "circle")))
                    .font(.caption).foregroundStyle(complete ? PFColor.positive : NoopLook.textSecondary)
            }
            .foregroundStyle(today ? PFWeekColor529.teal : NoopLook.textPrimary)
            .frame(minWidth: 44, minHeight: 64)
            .background(RoundedRectangle(cornerRadius: 9).fill(today ? PFWeekColor529.teal.opacity(0.14) : Color.clear))
        }
        .buttonStyle(.plain)
        .accessibilityLabel((today ? "Today, " : "") + PFFormat.dayTitle(date))
        .accessibilityValue(status + ", \(done) of \(sessions.count) complete")
        .accessibilityIdentifier("plan-day-" + date)
    }

    private func isToday(_ day: PFPlanWeekDoc.Day) -> Bool {
        doc.strip?.first(where: { $0.date == day.date })?.today == true
    }
}
