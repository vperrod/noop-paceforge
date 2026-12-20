import SwiftUI
import StrandDesign

/// The floating tab bar with the inbox's dots: one on the Plan tab while a plan change, a report or the morning verdict is unread, one on
/// the Coach button while a coach note or a workout review is unread. Its own view, so the shell does not watch the inbox.
struct PFInboxTabBar529: View {
    let items: [LookTabItem]
    @Binding var selection: String
    let onCoach: () -> Void

    let onMore: () -> Void
    let onHealth: (HealthChip) -> Void
    let healthSelection: String
    @ObservedObject private var inbox = PFInboxStore529.shared
    private let entries = [
        ("today","Today","house"),("myday","My Day","waveform.path.ecg"),("sleep","Sleep","moon.stars"),("plan","Plan","calendar"),
        ("train","Train","dumbbell"),("health","Health","heart"),("journal","Journal","book"),("more","More","line.3.horizontal")
    ]
    private var active: String {
        guard selection == "health" else { return selection }
        if healthSelection == "day" { return "myday" }
        return healthSelection == "sleep" ? "sleep" : "health"
    }
    private func choose(_ id: String) {
        switch id {
        case "more": onMore()
        case "myday": onHealth(.day)
        case "sleep": onHealth(.sleep)
        case "health": onHealth(.overview)
        default: selection = id
        }
    }
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 0) {
            ForEach(entries.indices, id: \.self) { i in
                let entry = entries[i]
                let unread = (entry.0 == "plan" && inbox.hasUnreadPlan) || (entry.0 == "more" && inbox.hasUnreadCoach)
                Button { choose(entry.0) } label: {
                    VStack(spacing: 2) {
                        Image(systemName: entry.2).font(.system(size: 17))
                        Text(entry.1).font(.caption2).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(entry.0 == active ? PFColor.actionBlue : NoopLook.textSecondary)
                    .fontWeight(entry.0 == active ? .semibold : .regular)
                    .contentShape(Rectangle())
                    .overlay(alignment: .topTrailing) {
                        if unread {
                            Circle().fill(Color.accentColor).frame(width: 7, height: 7).padding(5)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.1)
                .accessibilityValue(unread ? Text("New") : Text(verbatim: ""))
                .accessibilityIdentifier("look-tab-" + entry.0)
                .accessibilityAddTraits(active == entry.0 ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 21, style: .continuous).fill(NoopLook.tile))
        .overlay(RoundedRectangle(cornerRadius: 21, style: .continuous).stroke(StrandPalette.hairline, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 3)
        .padding(.horizontal, 10)
        .padding(.bottom, 3)
        .task { await inbox.refreshIfStale() }
    }
}
