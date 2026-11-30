import SwiftUI
import StrandDesign

/// The planned workout written out (30 Nov drawings): ordered steps, repeats in a box with their count, a coloured edge by kind. Every
/// string is the server's, drawn as sent.
struct PFPlannedSteps529: View {
    let steps: [PFPlanWeekDoc.Step]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { offset, step in
                if step.kind == "repeat" {
                    group(step, position: offset)
                } else {
                    PFStepCard529(step: step, identifier: "plan529-step-\(offset)")
                }
            }
        }
        .containerIdentifier("plan529-steps")
    }

    private func group(_ step: PFPlanWeekDoc.Step, position: Int) -> some View {
        let header = [step.mark, step.label].compactMap { PFPlanRow543.clean($0) }.joined(separator: " \u{00B7} ")
        return VStack(alignment: .leading, spacing: 6) {
            Text([header, PFPlanRow543.clean(step.name)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " \u{00B7} "))
                .font(PFPlanFont543.text(17, weight: .bold))
                .foregroundStyle(NoopLook.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("plan529-repeat-\(position)")
            ForEach(Array((step.steps ?? []).enumerated()), id: \.offset) { offset, child in
                PFStepCard529(step: child, identifier: "plan529-step-\(position)-\(offset)")
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: NoopLook.Metric.rowRadius, style: .continuous).stroke(NoopLook.divider, lineWidth: 1))
    }
}

struct PFStepCard529: View {
    let step: PFPlanWeekDoc.Step
    let identifier: String

    private let hiding = PFHiding()

    private var edge: Color {
        switch step.kind ?? "" {
        case "warmup": return NoopLook.zones[4]
        case "work": return NoopLook.effort
        case "cooldown": return PFWeekColor529.teal
        default: return NoopLook.textTertiary
        }
    }

    /// The coach's letter and the step's heading; the number when it has neither.
    private var heading: String {
        let words = [step.mark, step.label == step.mark ? nil : step.label].compactMap { PFPlanRow543.clean($0) }
        if !words.isEmpty { return words.joined(separator: " \u{00B7} ") }
        return step.n.map(String.init) ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if !heading.isEmpty {
                Text(heading).font(PFPlanFont543.text(15, weight: .regular)).foregroundStyle(NoopLook.textSecondary)
            }
            if let what = PFPlanRow543.clean(step.what) {
                Text(hiding.text(what))
                    .font(PFPlanFont543.text(17, weight: step.verbatim == true ? .regular : .bold))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let note = PFPlanRow543.clean(step.note) {
                Text(hiding.text(note))
                    .font(PFPlanFont543.text(15, weight: .regular))
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NoopLook.card)
        .overlay(alignment: .leading) { Rectangle().fill(edge).frame(width: 4).accessibilityHidden(true) }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}
