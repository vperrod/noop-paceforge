import SwiftUI
import StrandDesign

/// "Waiting for your answer" (30 Nov drawings): a card per proposal with what is there now and what is proposed, the server's two
/// answers and Why; "Accept all N" and what the athlete already decided.
struct PFWeekChanges529: View {
    let changes: [PFPlanWeekDoc.Change]
    let decided: [String]
    @ObservedObject var decisions: PFWeekDecisions529

    private var ids: [String] { changes.compactMap { $0.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !changes.isEmpty {
                PFWeekOverline529(text: "Waiting for your answer")
                ForEach(changes.indices, id: \.self) { index in
                    row(changes[index])
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: NoopLook.Metric.rowRadius, style: .continuous).fill(NoopLook.row.opacity(0.5)))
                }
                if changes.count > 1 {
                    PFWeekButton529(title: "Accept all \(changes.count)", isProminent: true, isDisabled: decisions.isBusy,
                                    identifier: "plan529-accept-all") {
                        Task { await decisions.acceptAll(ids) }
                    }
                }
                if let failure = decisions.failure {
                    Text(failure)
                        .font(PFPlanFont543.text(12.5, weight: .regular))
                        .foregroundStyle(PFWeekColor529.amber)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("plan529-changes-failed")
                }
            }
            ForEach(decided.indices, id: \.self) { index in
                PFWeekSub529(text: decided[index]).accessibilityIdentifier("plan529-decided-\(index)")
            }
        }
        .pfWeekCard()
        .containerIdentifier("plan529-changes")
    }

    private func row(_ change: PFPlanWeekDoc.Change) -> some View {
        let id = change.id ?? ""
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(change.title ?? "")
                    .font(PFPlanFont543.text(16, weight: .bold))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let line = change.oneLine, !line.isEmpty { PFWeekSub529(text: line) }
            }
            let sides = [("Now", change.before), ("Proposed", change.after)].compactMap { heading, side -> PFWorkoutReportDoc.Row? in
                let words = [side?.label, side?.sub].compactMap { PFPlanRow543.clean($0) }.joined(separator: " \u{00B7} ")
                return words.isEmpty ? nil : PFWorkoutReportDoc.Row(label: heading, value: words)
            }
            if !sides.isEmpty { PFReportRows529(rows: sides) }
            LookFlowLayout(spacing: 6, lineSpacing: 6) {
                PFWeekButton529(title: change.acceptLabel ?? "Accept", isProminent: true, isDisabled: decisions.isBusy,
                                identifier: "plan529-change-accept-\(id)") {
                    Task { await decisions.decide(id, accept: true) }
                }
                PFWeekButton529(title: change.keepLabel ?? "Keep", isDisabled: decisions.isBusy, identifier: "plan529-change-keep-\(id)") {
                    Task { await decisions.decide(id, accept: false) }
                }
                PFWeekButton529(title: "Why", identifier: "plan529-change-why-\(id)") {
                    PFDeepLink529.open(.sheet(.change(id: id)))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plan529-change-row-\(id)")
    }
}
