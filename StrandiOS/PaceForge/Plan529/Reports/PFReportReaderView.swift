import SwiftUI
import StrandDesign

/// Dated inbox links and the Plan shortcut use the same article. Older servers
/// and dates outside the new archive still have their original reader.
struct PFReportDestination: View {
    let kind: PFReportKind
    var key: String?
    @StateObject private var store = PFDocStore529<PFReportsListDoc>(path: PFDocPath529.reportsList)

    var body: some View {
        Group {
            switch store.state {
            case .loading: PFDocPlaceholder529(kind: .loading)
            case .failed: PFDocPlaceholder529(kind: .failed, retry: { Task { await store.refresh() } })
            case .empty: legacy
            case .loaded(let doc):
                if let reader = doc.reader, reader.article(kind.rawValue, key: key) != nil {
                    ScrollView {
                        if store.isStale { PFStaleNote529() }
                        PFReportReaderView(reader: reader, kind: kind, key: key)
                            .padding(.horizontal, NoopLook.Metric.screenInset)
                            .padding(.bottom, NoopMetrics.tabBarClearance)
                    }
                    .refreshable { await store.refresh() }
                    .lookScreenBackground()
                    .navigationTitle("Reports")
                    .navigationBarTitleDisplayMode(.inline)
                } else {
                    legacy
                }
            }
        }
        .lockGate529()
        .task { await store.refreshIfStale() }
    }

    @ViewBuilder private var legacy: some View {
        if let key {
            switch kind {
            case .daily: PFDailyReport529(date: key)
            case .weekly: PFWeekReview530(week: key)
            case .monthly: PFMonthReport529(key: key)
            }
        } else {
            PFReportsScreen(kind: kind)
        }
    }
}

struct PFReportBrief: View {
    @StateObject private var store = PFDocStore529<PFReportsListDoc>(path: PFDocPath529.reportsList, showsSavedFirst: true)
    private let hiding = PFHiding()

    var body: some View {
        Group {
            if case .loaded(let doc) = store.state,
               let day = doc.reader?.article("daily", key: PFAPI.todayISO) {
                NavigationLink(value: TabRoute.plan529(.dailyReport(date: day.key))) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Daily report").font(.caption.bold()).foregroundStyle(PFWeekColor529.teal)
                            Text(hiding.text(day.headline)).font(.headline).foregroundStyle(NoopLook.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                    }
                    .frame(minHeight: 44)
                    .pfWeekCard()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today-report-brief")
            }
        }
        .task { await store.refreshIfStale() }
        .reloadsAfterPull529 { await store.refresh() }
    }
}

struct PFReportReaderView: View {
    let reader: PFReportReader
    @State private var kind: PFReportKind
    @State private var key: String?
    @State private var history = false
    @State private var compare = false
    @State private var results: PFResultsTarget529?
    private let hiding = PFHiding()

    init(reader: PFReportReader, kind: PFReportKind = .daily, key: String? = nil) {
        self.reader = reader
        _kind = State(initialValue: kind)
        _key = State(initialValue: key)
    }

    private func select(_ newKind: PFReportKind, _ newKey: String?) {
        kind = newKind
        key = newKey
        history = false
        compare = false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 4) {
                ForEach(PFReportKind.allCases) { tab in
                    Button { select(tab, nil) } label: {
                        Text(tab.rawValue.capitalized)
                            .font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(tab == kind ? PFWeekColor529.teal : NoopLook.textPrimary)
                            .background(NoopLook.card.opacity(tab == kind ? 1 : 0.45), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == kind ? .isSelected : [])
                    .accessibilityIdentifier("reports-\(tab.rawValue)")
                }
            }
            if let article = reader.article(kind.rawValue, key: key) {
                controls(article)
                if history { archive(article) }
                if compare { comparison(article) }
                content(article).id(article.key)
            } else {
                PFWeekSub529(text: "There’s no completed report for this period yet.")
            }
        }
        .foregroundStyle(NoopLook.textPrimary)
        .pfResultsSheet529($results)
    }

    private func controls(_ article: PFReportReader.Article) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(article.title).font(.headline).fixedSize()
                Spacer()
                switches(article)
            }
            VStack(alignment: .leading) {
                Text(article.title).font(.headline)
                switches(article)
            }
        }
    }

    private func switches(_ article: PFReportReader.Article) -> some View {
        HStack(spacing: 16) {
            Button { compare = false; history.toggle() } label: {
                Text("History").frame(minHeight: 44)
            }.accessibilityIdentifier("report-history")
            if !article.comparisons.isEmpty {
                Button { history = false; compare.toggle() } label: {
                    Text("Compare").frame(minHeight: 44)
                }.accessibilityIdentifier("report-compare")
            }
        }
        .font(.subheadline.bold())
        .foregroundStyle(PFWeekColor529.blue)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func archive(_ article: PFReportReader.Article) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: TabRoute.reports("race")) {
                Label("Race reports", systemImage: "flag").frame(minHeight: 44)
            }
            DisclosureGroup("Workouts") {
                PFReportDays(reader: reader, dates: reader.days.keys.sorted(by: >).filter {
                    reader.days[$0]?.sessions.isEmpty == false
                }, results: $results)
            }
            ForEach(reader.periods.filter { $0.kind == article.kind }) { row in
                Divider()
                Button { select(kind, row.key) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.title).font(.subheadline.bold())
                        PFWeekSub529(text: hiding.text(row.headline))
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain)
            }
        }.pfWeekCard()
    }

    private func comparison(_ article: PFReportReader.Article) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(article.comparisons, id: \.label) { comparison in
                PFWeekOverline529(text: comparison.label)
                PFWeekSub529(text: (comparison.dates.first ?? "") + " – " + (comparison.dates.last ?? ""))
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                    GridRow { Text("Measure"); Text("Selected"); Text("Prior") }.font(.caption)
                    ForEach(comparison.rows, id: \.label) { row in
                        GridRow {
                            Text(row.label)
                            Text(value(row.label, row.value)).foregroundStyle(PFWeekColor529.teal)
                            Text(value(row.label, row.prior ?? "—"))
                        }
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
                PFWeekSub529(text: article.kind == "daily" ? "Missing readings are left blank." :
                    "Sleep and readiness use Garmin history on both sides. Missing nights are excluded. Race time stays separate.")
                DisclosureGroup("Inspect comparison dates") {
                    PFReportDays(reader: reader, dates: comparison.dates, results: $results)
                }
                Divider()
            }
        }.pfWeekCard()
    }

    private func value(_ label: String, _ text: String) -> String {
        label.hasPrefix("Recovery") || label.contains("readiness") || label == "Readiness" ? hiding.shown(text, .scores) : text
    }

    private func content(_ article: PFReportReader.Article) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                Text(hiding.text(article.headline)).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                paragraph(article.lead)
                HStack(alignment: .top, spacing: 6) {
                    ForEach(article.stats, id: \.label) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            PFWeekSub529(text: row.label)
                            Text(value(row.label, row.value)).font(.headline).monospacedDigit()
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(18)
            .background(LinearGradient(colors: [PFWeekColor529.teal.opacity(0.13), NoopLook.card],
                                       startPoint: .topTrailing, endPoint: .bottomLeading),
                        in: RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius))
            if kind == .daily {
                DisclosureGroup("See the day’s training") {
                    PFReportDays(reader: reader, dates: article.dates, results: $results)
                }.pfWeekCard()
            } else {
                PFReportCalendar(reader: reader, dates: article.dates, results: $results)
            }
            ForEach(article.sections.indices, id: \.self) { idx in
                let part = article.sections[idx]
                VStack(alignment: .leading, spacing: 10) {
                    PFWeekOverline529(text: part.title)
                    paragraph(part.body)
                }.pfWeekCard()
            }
            if kind == .weekly {
                NavigationLink(value: TabRoute.plan529(.week(article.key))) {
                    Text("Open this week’s plan").frame(minHeight: 44)
                }
                if let following = article.nextWeek {
                    NavigationLink(value: TabRoute.plan529(.week(following))) {
                        Text("Open the following week").frame(minHeight: 44)
                    }
                }
            }
            if kind != .daily {
                PFReportDays(reader: reader, dates: article.dates, results: $results)
                    .pfWeekCard()
            }
        }
        .accessibilityIdentifier("report-\(article.key)")
    }

    private func paragraph(_ text: String) -> some View {
        Text(hiding.text(text)).font(.body).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
    }
}

private struct PFReportDays: View {
    let reader: PFReportReader
    let dates: [String]
    @Binding var results: PFResultsTarget529?
    @State private var sport: String?
    private let hiding = PFHiding()

    var body: some View {
        let days = reader.records(dates)
        let maximum = max(days.map(\.seconds).max() ?? 1, 1)
        let sports = Set(days.flatMap { $0.sessions.map(\.sport) }).sorted()
        VStack(alignment: .leading, spacing: 12) {
            if dates.count == 1, let day = days.first {
                details(day)
                if !day.morning.isEmpty || !day.signals.isEmpty {
                    DisclosureGroup("Morning readings and advice") {
                        Text(hiding.text([day.morning, day.advice, day.signals, day.tonight]
                            .filter { !$0.isEmpty }.joined(separator: "\n\n")))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                HStack {
                    PFWeekOverline529(text: "Training by day")
                    Spacer()
                    Menu {
                        Button("All sports") { sport = nil }
                        ForEach(sports, id: \.self) { name in
                            Button(name) { sport = name }
                        }
                    } label: {
                        Label(sport ?? "All sports", systemImage: "line.3.horizontal.decrease")
                            .frame(minHeight: 44)
                    }
                }
                PFWeekSub529(text: "Recorded time by day. Open a date for the plan, sleep and sessions.")
                ForEach(reader.records(dates, sport: sport)) { day in
                    Divider()
                    DisclosureGroup {
                        details(day)
                    } label: {
                        HStack(spacing: 10) {
                            Text(day.label)
                            ProgressView(value: day.seconds, total: maximum)
                                .tint(PFWeekColor529.teal).accessibilityHidden(true)
                            Text(day.time).monospacedDigit()
                        }
                        .font(.subheadline)
                        .foregroundStyle(NoopLook.textPrimary)
                        .frame(minHeight: 44)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func details(_ day: PFReportReader.Day) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if dates.count > 1 {
                PFWeekSub529(text: "Sleep \(day.sleep)" + (day.ready.map {
                    " · Morning readiness " + hiding.shown(String($0), .scores)
                } ?? ""))
            }
            ForEach(day.plan.indices, id: \.self) { index in
                let plan = day.plan[index]
                Text(hiding.text(plan.name + " · " + plan.state + (plan.optional ? " · optional" : ""))).font(.headline)
                if !plan.detail.isEmpty {
                    DisclosureGroup("Full prescription") {
                        Text(hiding.text(plan.detail)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            if day.sessions.isEmpty { PFWeekSub529(text: "No recording for this day.") }
            ForEach(day.sessions.indices, id: \.self) { index in
                session(day.sessions[index], date: day.date)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func session(_ s: PFReportReader.Session, date: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(hiding.text(s.name + " · " + s.time)).font(.headline)
            let fields: [String?] = [s.sport, s.pace.map { $0 + " / km" },
                                      s.pulse.map { "\($0) beats/min" }, s.watts.map { "\($0) watts" }]
            PFWeekSub529(text: fields.compactMap { $0 }.joined(separator: " · "))
            if let assessment = s.assessment {
                DisclosureGroup("Assessment") {
                    Text(hiding.text([assessment, s.reason, s.next].compactMap { $0 }.joined(separator: "\n\n")))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if Int64(s.id) != nil {
                Button {
                    results = PFResultsTarget529(id: s.id, title: s.name, date: date, isRace: s.sport == "Race")
                } label: {
                    Label("Open workout", systemImage: "chevron.right").frame(minHeight: 44)
                }
            }
        }
    }
}

private struct PFReportCalendar: View {
    let reader: PFReportReader
    let dates: [String]
    @Binding var results: PFResultsTarget529?
    @State private var selected: String?

    private var offset: Int {
        guard let first = dates.first else { return 0 }
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let parts = first.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return 0 }
        return (calendar.component(.weekday, from: date) + 5) % 7
    }

    var body: some View {
        let days = reader.records(dates)
        let maximum = max(days.map(\.seconds).max() ?? 1, 1)
        DisclosureGroup("Explore the dates") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 1), spacing: 4), count: 7), spacing: 5) {
                ForEach(["Mo","Tu","We","Th","Fr","Sa","Su"], id: \.self) { label in
                    Text(label).font(.caption)
                }
                ForEach(0..<offset, id: \.self) { _ in Color.clear.frame(height: 1) }
                ForEach(days) { day in
                    Button { selected = day.date } label: {
                        VStack(spacing: 5) {
                            Text(String(day.date.suffix(2))).font(.caption.bold())
                            GeometryReader { geo in
                                Capsule().fill(PFWeekColor529.teal)
                                    .frame(width: geo.size.width * CGFloat(day.seconds / maximum))
                            }.frame(height: 4)
                        }
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(day.sessions.contains { $0.sport == "Race" } ? PFWeekColor529.amber.opacity(0.25) : NoopLook.card,
                                    in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected == day.date ? PFWeekColor529.teal : Color.clear))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.label + " · " + day.time)
                }
            }
            PFWeekSub529(text: "Longer lines mean more time. Gold marks a race. Select a day for its sessions.")
            if let selected, let day = reader.days[selected] {
                PFWeekOverline529(text: day.label)
                PFWeekSub529(text: "Sleep " + day.sleep)
                PFReportDays(reader: reader, dates: [selected], results: $results)
            }
        }
        .padding(.vertical, 8)
    }
}
