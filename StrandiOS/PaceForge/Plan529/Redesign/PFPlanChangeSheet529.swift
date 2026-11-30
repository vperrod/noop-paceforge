import SwiftUI
import StrandDesign

/// Which of the two screens the change sheet opens on.
enum PFPlanChange529: String, Identifiable {
    case move, skip

    var id: String { rawValue }
}

/// Move and Skip (30 Nov drawings). Move lists what is already on each day of the week and puts no limit on the choice; Skip says what it
/// means and offers Move instead. The sheet only collects the answer: the action bar sends it.
struct PFPlanChangeSheet529: View {
    let target: PFSessionTarget529
    let onMove: (String) -> Void
    let onSkip: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var mode: PFPlanChange529
    @State private var picked: String?
    @State private var otherDate: Date

    init(target: PFSessionTarget529, opening: PFPlanChange529, onMove: @escaping (String) -> Void, onSkip: @escaping () -> Void) {
        self.target = target
        self.onMove = onMove
        self.onSkip = onSkip
        _mode = State(initialValue: opening)
        _otherDate = State(initialValue: PFFormat.date(target.date))
    }

    private var window: ClosedRange<Date> {
        let day: TimeInterval = 86_400
        let own = PFFormat.date(target.date)
        return min(own, Date(timeIntervalSinceNow: -399 * day))...max(own, Date(timeIntervalSinceNow: 399 * day))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch mode {
                    case .move: moveScreen
                    case .skip: skipScreen
                    }
                }
                .padding(.horizontal, NoopLook.Metric.screenInset)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .lookScreenBackground()
            .navigationTitle(mode == .move ? "Move" : "Skip")
            .navigationBarTitleDisplayMode(.inline)
        }
        .containerIdentifier("plan529-change-sheet-\(mode.rawValue)")
    }

    // MARK: Move

    @ViewBuilder private var moveScreen: some View {
        PFScreenTitle529(title: "Move \(target.title)", sub: "Now on \(PFFormat.dayTitle(target.date))", identifier: "plan529-move-title")
        ForEach(target.weekDays.filter { $0.date != target.date }, id: \.date) { day in
            dayRow(day)
        }
        DatePicker("Another date", selection: Binding(get: { otherDate }, set: { otherDate = $0; picked = PFFormat.isoString($0) }),
                   in: window, displayedComponents: .date)
            .datePickerStyle(.compact)
            .font(PFPlanFont543.text(16, weight: .regular))
            .foregroundStyle(NoopLook.textPrimary)
            .accessibilityIdentifier("plan529-move-other")
        HStack(spacing: 8) {
            PFPlanButton543(title: picked.map { "Move to \(PFPlanDays529.short($0))" } ?? "Move", isProminent: true,
                            isDisabled: picked == nil || picked == target.date, identifier: "plan529-move-go") {
                guard let picked else { return }
                dismiss()
                onMove(picked)
            }
            PFPlanButton543(title: "Cancel", identifier: "plan529-move-cancel") { dismiss() }
        }
        .padding(.top, 4)
    }

    private func dayRow(_ day: PFPlanWeekDoc.Day) -> some View {
        let date = day.date ?? ""
        let isPicked = picked == date
        // As on the web, a skipped session books nothing.
        let titles = (day.items ?? []).filter { ($0.kind ?? "session") != "rest" && !PFSessionMenu543.isSkipped($0) }
            .compactMap { PFPlanRow543.clean($0.title) }
        let what = titles.isEmpty ? "Nothing booked" : titles.joined(separator: " \u{00B7} ")
        return Button { picked = date } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(PFPlanDays529.short(date)).font(PFPlanFont543.text(16, weight: .bold)).foregroundStyle(NoopLook.textPrimary)
                Text(what)
                    .font(PFPlanFont543.text(15, weight: .regular))
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isPicked ? NoopLook.effort.opacity(0.22) : NoopLook.card))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isPicked ? NoopLook.effort : NoopLook.divider, lineWidth: isPicked ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(PFPlanDays529.short(date)). \(what)")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("plan529-move-day-\(date)")
    }

    // MARK: Skip

    @ViewBuilder private var skipScreen: some View {
        PFScreenTitle529(title: "Skip \(target.title)?", sub: PFFormat.dayTitle(target.date), identifier: "plan529-skip-title")
        VStack(alignment: .leading, spacing: 4) {
            Text("\(Text("Skip").bold()) means you will not do it.")
            Text("\(Text("Move").bold()) means you still will.")
        }
        .font(PFPlanFont543.text(17, weight: .regular))
        .foregroundStyle(NoopLook.textPrimary)
        .pfWeekCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plan529-skip-meaning")
        if target.isMandatory { PFWeekSub529(text: PFSkipCoachConfirm543.message(sessionTitle: target.title)) }
        PFPlanButton543(title: "Skip it", isProminent: true, identifier: "plan529-skip-go") {
            dismiss()
            onSkip()
        }
        PFPlanButton543(title: "Move instead", identifier: "plan529-skip-move") { mode = .move }
        PFPlanButton543(title: "Cancel", identifier: "plan529-skip-cancel") { dismiss() }
    }
}
