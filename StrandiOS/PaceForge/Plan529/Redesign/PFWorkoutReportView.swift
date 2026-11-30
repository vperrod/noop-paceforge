import SwiftUI
import StrandDesign

/// One finished workout's report (30 Nov drawings): result, pieces, heart rate, running form, recovery, load and what could not be measured,
/// each block with its "What it means" box when the server wrote one. A block the document does not hold is not drawn.
struct PFWorkoutReportView: View {
    let doc: PFWorkoutReportDoc

    private let hiding = PFHiding()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if let results = doc.results { resultsBlock(results) }
            if let target = doc.target { targetBlock(target) }
            if let pieces = doc.pieces {
                section(pieces.title, sub: pieces.sourceLabel, id: "pieces") { PFReportTable529(table: pieces.table) }
            }
            meaning(doc.meaning?.result, id: "result")
            if let heart = doc.heart { heartBlock(heart) }
            meaning(doc.meaning?.heart, id: "heart")
            if let form = doc.form { formBlock(form) }
            meaning(doc.meaning?.form, id: "form")
            if let recovery = doc.recovery { recoveryBlock(recovery) }
            meaning(doc.meaning?.recovery, id: "recovery")
            if let load = doc.load {
                section(load.title, id: "load") { PFReportRows529(rows: load.rows ?? []) }
            }
            if let gaps = doc.gaps, !gaps.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(gaps.enumerated()), id: \.offset) { _, line in secondary(line) }
                }
                .containerIdentifier("pf-report-gaps")
            }
        }
        .containerIdentifier("pf-report")
    }

    // MARK: Blocks

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            PFScreenTitle529(title: doc.header?.title ?? "", sub: doc.header?.dateLabel,
                             identifier: "plan529-session-title", subIdentifier: "plan529-session-date")
            if let headline = doc.header?.headline, let value = headline.value {
                VStack(alignment: .leading, spacing: 2) {
                    Text(hiding.text(value))
                        .font(LookFont.numeral(44))
                        .foregroundStyle(NoopLook.textPrimary)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    secondary([headline.label, headline.mark].compactMap { $0 }.joined(separator: " \u{00B7} "))
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("pf-report-headline")
            }
        }
    }

    private func resultsBlock(_ results: PFWorkoutReportDoc.Results) -> AnyView {
        let parts = results.parts ?? []
        let sources = Set(parts.compactMap { $0.source })
        return section(results.title, sub: sources.count == 1 ? sources.first : nil, id: "results") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(parts.enumerated()), id: \.offset) { offset, part in
                    if offset > 0 { PFDivider529() }
                    partView(part, showsSource: sources.count > 1)
                }
                if let typed = results.typed, !typed.isEmpty { PFReportRows529(rows: typed) }
                if let calculated = results.calculated, !calculated.isEmpty { PFReportRows529(rows: calculated) }
                ForEach(Array((results.checks ?? []).enumerated()), id: \.offset) { offset, line in
                    Text(hiding.text(line))
                        .font(PFPlanFont543.text(15, weight: .regular))
                        .foregroundStyle(PFWeekColor529.amber)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(PFWeekColor529.amber.opacity(0.7), lineWidth: 1))
                        .accessibilityIdentifier("pf-report-check-\(offset)")
                }
            }
        }
    }

    private func partView(_ part: PFWorkoutReportDoc.Part, showsSource: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            let name = [part.label, part.name].compactMap { PFPlanRow543.clean($0) }.joined(separator: " \u{00B7} ")
            if !name.isEmpty {
                Text(name).font(PFPlanFont543.text(15, weight: .semibold)).foregroundStyle(NoopLook.textSecondary)
            }
            if let text = PFPlanRow543.clean(part.text) {
                Text(hiding.text(text))
                    .font(PFPlanFont543.text(16, weight: .regular))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if showsSource, let source = part.source { secondary(source) }
            if let planned = PFPlanRow543.clean(part.planned) {
                secondary(planned)
                    .padding(.leading, 10)
                    .overlay(alignment: .leading) { Rectangle().fill(NoopLook.divider).frame(width: 2) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func targetBlock(_ target: PFWorkoutReportDoc.Target) -> AnyView {
        section(target.title, sub: target.sourceLabel, id: "target") {
            VStack(alignment: .leading, spacing: 8) {
                if let table = target.table { PFReportTable529(table: table) }
                if let text = PFPlanRow543.clean(target.text), let title = target.title {
                    PFTextLink529(title: title, text: text, identifier: "pf-report-asked")
                }
            }
        }
    }

    private func heartBlock(_ heart: PFWorkoutReportDoc.Heart) -> AnyView {
        section(heart.title, id: "heart") {
            VStack(alignment: .leading, spacing: 10) {
                PFReportRows529(rows: heart.rows ?? [])
                if heart.durationS != nil { PFReportHeartChart529(heart: heart, isRide: doc.reportId?.hasPrefix("bike:") == true) }
                notes(heart.notes, title: (heart.disagreements ?? []).isEmpty ? nil : "Strap disagrees", id: "heart")
                if let zones = heart.zones { PFReportZones529(zones: zones) }
            }
        }
    }

    private func formBlock(_ form: PFWorkoutReportDoc.Form) -> AnyView {
        section(form.title, id: "form") {
            VStack(alignment: .leading, spacing: 12) {
                if let parts = form.parts { titled(parts.title) { PFReportTable529(table: parts) } }
                ForEach(Array((form.charts ?? []).enumerated()), id: \.offset) { _, chart in
                    titled(chart.title) { PFReportLineChart529(chart: chart) }
                }
                if let recent = form.recent { titled(recent.title) { PFReportTable529(table: recent) } }
                if let efficiency = form.efficiency {
                    titled([efficiency.title, efficiency.mark].compactMap { $0 }.joined(separator: " \u{00B7} ")) {
                        PFReportRows529(rows: efficiency.rows ?? [])
                    }
                }
                ForEach(Array((form.notes ?? []).enumerated()), id: \.offset) { _, line in secondary(line) }
            }
        }
    }

    private func recoveryBlock(_ recovery: PFWorkoutReportDoc.Recovery) -> AnyView {
        section(recovery.title, id: "recovery") {
            VStack(alignment: .leading, spacing: 10) {
                if let after = recovery.after, !after.isEmpty { PFReportRows529(rows: after) }
                if let nights = recovery.nights { PFReportTable529(table: nights) }
                // Every recovery note is a disagreement between the two devices.
                notes(recovery.notes, title: "Strap disagrees", id: "recovery")
                if let footer = recovery.footer { secondary(footer) }
            }
        }
    }

    // MARK: Parts

    /// One block of the report, type-erased so the page's type does not grow with every block (see `PFCard`).
    private func section<Content: View>(_ title: String?, sub: String? = nil, id: String, @ViewBuilder _ content: () -> Content) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .pfCaps(15, weight: .semibold)
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("pf-report-\(id)-title")
            }
            if let sub { secondary(sub) }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerIdentifier("pf-report-\(id)"))
    }

    private func titled<Content: View>(_ title: String?, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title, !title.isEmpty {
                Text(title).font(PFPlanFont543.text(15, weight: .semibold)).foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content()
        }
    }

    @ViewBuilder private func notes(_ lines: [String]?, title: String?, id: String) -> some View {
        if let lines, !lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                if let title {
                    Text(title).font(PFPlanFont543.text(15, weight: .bold)).foregroundStyle(PFWeekColor529.amber)
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(hiding.text(line))
                        .font(PFPlanFont543.text(15, weight: .regular))
                        .foregroundStyle(NoopLook.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PFWeekColor529.amber.opacity(0.12))
            .overlay(alignment: .leading) { Rectangle().fill(PFWeekColor529.amber).frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("pf-report-\(id)-notes")
        }
    }

    @ViewBuilder private func meaning(_ text: String?, id: String) -> some View {
        if let text = PFPlanRow543.clean(text) {
            VStack(alignment: .leading, spacing: 4) {
                Text("What it means").font(PFPlanFont543.text(15, weight: .bold)).foregroundStyle(NoopLook.coachBlueLink)
                Text(hiding.text(text))
                    .font(PFPlanFont543.text(16, weight: .regular))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NoopLook.coachBlueLink.opacity(0.12))
            .overlay(alignment: .leading) { Rectangle().fill(NoopLook.coachBlueLink).frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("pf-report-meaning-\(id)")
        }
    }

    private func secondary(_ text: String) -> some View {
        Text(hiding.text(text))
            .font(PFPlanFont543.text(15, weight: .regular))
            .foregroundStyle(NoopLook.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Label and value lines, with the change beside the value and the note under it.
struct PFReportRows529: View {
    let rows: [PFWorkoutReportDoc.Row]

    private let hiding = PFHiding()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { offset, row in
                if offset > 0 { PFDivider529() }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(row.label ?? "")
                            .font(PFPlanFont543.text(15, weight: .regular))
                            .foregroundStyle(NoopLook.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(hiding.text([row.value, row.delta, row.mark.map { "(\($0))" }].compactMap { $0 }.joined(separator: "  ")))
                            .font(PFPlanFont543.text(16, weight: .semibold))
                            .foregroundStyle(NoopLook.textPrimary)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let note = row.note {
                        Text(hiding.text(note))
                            .font(PFPlanFont543.text(15, weight: .regular))
                            .foregroundStyle(NoopLook.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// A server table. Up to five columns wrap to the screen's width; a wider one scrolls sideways.
struct PFReportTable529: View {
    let table: PFWorkoutReportDoc.Table

    private let hiding = PFHiding()

    private var columns: [String] { table.columns ?? [] }
    private var rows: [[String]] { table.rows ?? [] }
    private var isWide: Bool { columns.count > 5 }

    var body: some View {
        if isWide {
            ScrollView(.horizontal, showsIndicators: true) { grid.padding(.bottom, 8) }
        } else {
            grid
        }
    }

    private var grid: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 8, verticalSpacing: 6) {
            if columns.contains(where: { !$0.isEmpty }) {
                GridRow {
                    ForEach(Array(columns.enumerated()), id: \.offset) { index, name in cell(name, column: index, isHead: true) }
                }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                Divider().overlay(NoopLook.divider)
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { index, value in cell(value, column: index, isHead: false) }
                }
            }
        }
        .frame(maxWidth: isWide ? nil : .infinity, alignment: .leading)
    }

    private func cell(_ text: String, column: Int, isHead: Bool) -> some View {
        Text(hiding.text(text))
            .font(.system(isHead ? .caption : .footnote).weight(column == 0 && !isHead ? .semibold : .regular))
            .foregroundStyle(isHead ? NoopLook.textSecondary : NoopLook.textPrimary)
            .frame(minWidth: isWide ? (column == 0 ? 120 : 62) : 0, maxWidth: isWide ? (column == 0 ? 160 : 96) : .infinity,
                   alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Garmin's minutes in each zone.
struct PFReportZones529: View {
    let zones: PFWorkoutReportDoc.Zones

    private let hiding = PFHiding()

    var body: some View {
        let rows = zones.rows ?? []
        let top = max(rows.compactMap { $0.minutes }.max() ?? 0, 0.1)
        VStack(alignment: .leading, spacing: 5) {
            if let title = zones.title {
                Text(title).font(PFPlanFont543.text(15, weight: .semibold)).foregroundStyle(NoopLook.textPrimary)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { offset, row in
                HStack(spacing: 8) {
                    Text(hiding.text(row.label ?? ""))
                        .font(.system(.footnote))
                        .foregroundStyle(NoopLook.textSecondary)
                        .frame(width: 72, alignment: .leading)
                    GeometryReader { proxy in
                        let index = max(0, min(NoopLook.zones.count - 1, (row.zone ?? offset + 1) - 1))
                        Capsule().fill(NoopLook.zones[index])
                            .frame(width: max(0, proxy.size.width * CGFloat((row.minutes ?? 0) / top)))
                    }
                    .frame(height: 6)
                    Text(row.value ?? "")
                        .font(.system(.footnote).monospacedDigit())
                        .foregroundStyle(NoopLook.textSecondary)
                        .frame(width: 72, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .containerIdentifier("pf-report-zones")
    }
}

/// Fetches one report. Until the server serves one (no report, or it cannot be asked and no copy is saved) the screen shows `fallback`.
struct PFReportHost529: View {
    let report: (PFWorkoutReportDoc) -> AnyView
    let fallback: () -> AnyView

    @StateObject private var store: PFDocStore529<PFWorkoutReportDoc>

    init(reportId: String, report: @escaping (PFWorkoutReportDoc) -> AnyView, fallback: @escaping () -> AnyView) {
        self.report = report
        self.fallback = fallback
        _store = StateObject(wrappedValue: PFDocStore529<PFWorkoutReportDoc>(path: PFDocPath529.workoutReport(reportId), showsSavedFirst: true))
    }

    var body: some View {
        Group {
            switch store.state {
            case .loading: PFWeekState529(kind: .loading, message: "Loading the workout")
            case .loaded(let doc): report(doc)
            case .empty, .failed: fallback()
            }
        }
        .task { await store.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .pfPlan529Changed)) { _ in
            Task { await store.refresh() }
        }
    }
}

/// The report of a finished ride or race that has no session of its own. Without a report it is the results sheet as before.
struct PFReportSheet529: View {
    let reportId: String
    let results: PFResultsTarget529?

    @Environment(\.dismiss) private var dismiss
    @State private var opened: PFResultsTarget529?

    var body: some View {
        NavigationStack {
            ScrollView {
                PFReportHost529(reportId: reportId, report: { AnyView(found($0)) }, fallback: { AnyView(missing) })
                .padding(.horizontal, NoopLook.Metric.screenInset)
                .padding(.vertical, 8)
            }
            .lookScreenBackground()
            .navigationTitle("Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("pf-report-done")
                }
            }
            .pfResultsSheet529($opened)
        }
    }

    private func found(_ doc: PFWorkoutReportDoc) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PFWorkoutReportView(doc: doc)
            if let results {
                PFLinkButton529(title: "Open the results", identifier: "plan529-session-results") { opened = results }
            }
        }
    }

    private var missing: some View {
        VStack(alignment: .leading, spacing: 12) {
            PFWeekState529(kind: .empty, message: "There is no report for this one yet.")
            if let results {
                PFPlanButton543(title: "Open the results", isProminent: true, identifier: "plan529-session-results") { opened = results }
            }
        }
    }
}

struct PFReportTarget529: Identifiable, Equatable {
    let id: String
    var results: PFResultsTarget529?
}
