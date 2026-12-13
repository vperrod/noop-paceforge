import SwiftUI
import StrandDesign

/// W1 (build 543, drawing 3.1): the coming (or current) week. The week's name with the plus button, the strip of what needs you, the progress
/// line with the Week notes bar, then every day with one row per session. Everything that used to sit above Monday is under Week notes.
struct PFWeekComing529: View {
    let week: String
    let doc: PFPlanWeekDoc
    let header: PFWeekHeader529
    let hooks: PFWeekHooks529
    @ObservedObject var decisions: PFWeekDecisions529
    let reload: () async -> PFPlanWeekDoc?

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
                    HStack(spacing: 4) {
                        ForEach(days, id: \.date) { d in
                            let today = isToday(d)
                            let dItems = (d.items ?? []).filter { PFPlanRow543.isSession($0) }
                            let dDone = !dItems.isEmpty && dItems.allSatisfy { ($0.status ?? "").lowercased() == "done" || ($0.status ?? "").lowercased() == "completed" }
                            VStack(spacing: 3) {
                                Text(String((d.dow ?? d.title ?? " ").prefix(1)).uppercased())
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(today ? PFWeekColor529.teal : NoopLook.textSecondary)
                                Text(String((d.date ?? "").suffix(2)))
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(NoopLook.textPrimary)
                                Circle()
                                    .fill(dDone ? PFColor.positive : (today ? PFWeekColor529.teal : (!dItems.isEmpty ? PFWeekColor529.amber.opacity(0.8) : NoopLook.textSecondary.opacity(0.25))))
                                    .frame(width: 7, height: 7)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(today ? PFWeekColor529.teal.opacity(0.14) : Color.white.opacity(0.03)))
                        }
                    }
                    if !allSessions.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView(value: Double(doneSessions.count) / Double(max(1, allSessions.count)))
                                .tint(PFColor.positive)
                            Text("\(doneSessions.count)/\(allSessions.count) done")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(NoopLook.textSecondary)
                        }
                    }
                }
            }
            .pfWeekCard()
            PFNeedsStripView543(week: week, doc: doc, hooks: hooks, decisions: decisions)
            // Keyed by the day's date, not its position: a row keeps its own state when the list around it changes.
            ForEach(days, id: \.date) { day in
                PFWeekDay529(week: week, day: day, isToday: isToday(day), hooks: hooks, allowsEdits: allowsEdits(day))
                    .id(day.date ?? "")
            }
            PFPlanButton543(title: "How are you today?", systemImage: "heart.text.square", identifier: "plan529-how-today") {
                PFDeepLink529.open(.sheet(.changeToday))
            }
        }
    }

    private func isToday(_ day: PFPlanWeekDoc.Day) -> Bool {
        doc.strip?.first(where: { $0.date == day.date })?.today == true
    }
}
