import SwiftUI
import StrandDesign

/// The week opens on its recorded sessions. The full weekly reading follows the list.
struct PFWeekReport529: View {
    let week: String
    let doc: PFPlanWeekDoc
    let header: PFWeekHeader529
    let hooks: PFWeekHooks529
    let goToWeek: (String) -> Void
    @ObservedObject var decisions: PFWeekDecisions529

    private let hiding = PFHiding()
    private var report: PFPlanWeekDoc.Report? { doc.report }

    @StateObject private var reports = PFDocStore529<PFReportsListDoc>(path: PFDocPath529.reportsList, showsSavedFirst: true)

    private var article: PFReportReader.Article? {
        guard case .loaded(let list) = reports.state else { return nil }
        return list.reader?.article("weekly", key: week)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let article {
                if reports.isStale { PFStaleNote529() }
                sessionRows
                VStack(alignment: .leading, spacing: 10) {
                    PFWeekOverline529(text: hiding.text(article.headline))
                    PFWeekSub529(text: hiding.text(article.lead))
                    PFReviewLinkRow530(week: week)
                }.pfWeekCard()
            } else if case .loading = reports.state {
                sessionRows
            } else {
                legacy
            }
        }
        .task { await reports.refreshIfStale() }
        .reloadsAfterPull529 { await reports.refresh() }
    }

    private var legacy: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let verdict = report?.verdict, !verdict.isEmpty {
                Text(hiding.text(verdict))
                    .font(LookFont.text(17, weight: .semibold))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("plan529-verdict")
            }
            sessionRows
            Text("Weekly review").font(LookFont.text(21, weight: .bold)).accessibilityAddTraits(.isHeader)
            top
            if let review = report?.review, !review.isEmpty { PFReviewLinkRow530(week: week) }
            plannedAgainstDone
            wentWell
            whatToChange
            sessionsSection
            PFDisclosure(title: "Expert notes", intro: "What each expert read", startsOpen: false, nested: false, id: "week-experts") {
                links
            }
        }
    }

    // MARK: Went well, what to change, sessions

    @ViewBuilder private var wentWell: some View {
        if let texts = report?.wentWell, !texts.isEmpty {
            PFDisclosure(title: "What went well", intro: nil, startsOpen: true, nested: false, id: "week-well") {
                finding(nil, PFWeekColor529.teal, texts, id: "well")
                    .containerIdentifier("plan529-findings")
            }
        }
    }

    @ViewBuilder private var whatToChange: some View {
        let held = report?.heldBack ?? []
        let notToDo = report?.notToDo ?? ""
        if !held.isEmpty || !notToDo.isEmpty || report?.nextWeek != nil {
            PFDisclosure(title: "What to change", intro: "With accept and reject", startsOpen: false, nested: false, id: "week-change") {
                VStack(alignment: .leading, spacing: 12) {
                    if !held.isEmpty || !notToDo.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            finding("Held you back", PFWeekColor529.amber, held, id: "held")
                            if !notToDo.isEmpty { finding("One thing not to do", PFWeekColor529.red, [notToDo], id: "not") }
                        }
                        .pfWeekCard()
                    }
                    if let next = report?.nextWeek { NextWeekCard529(next: next, decisions: decisions, goToWeek: goToWeek, hooks: hooks) }
                }
            }
        }
    }

    @ViewBuilder private var sessionsSection: some View {
        let races = report?.races ?? []
        let series = report?.nights?.series ?? []
        if !races.isEmpty || !series.isEmpty {
            PFDisclosure(title: "Races and recovery", intro: nil, startsOpen: false, nested: false, id: "week-sessions") {
                VStack(alignment: .leading, spacing: 12) {
                    if !races.isEmpty { racesCard(races) }
                    if let nights = report?.nights, !series.isEmpty { nightsCard(nights, series) }
                }
            }
        }
    }

    // MARK: Verdict

    private var top: some View {
        VStack(alignment: .leading, spacing: 10) {
            PFWeekPills529(pills: pills)
            if let story = report?.story, !story.isEmpty {
                PFWeekBody529(text: story).accessibilityIdentifier("plan529-story")
            }
            ForEach((report?.insights ?? []).indices, id: \.self) { index in
                insight((report?.insights ?? [])[index], index: index)
            }
        }
        .pfWeekCard()
    }

    private func insight(_ item: PFPlanWeekDoc.Insight, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let title = item.title, !title.isEmpty {
                Text(title)
                    .font(PFPlanFont543.text(15, weight: .semibold))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let text = item.text, !text.isEmpty { PFWeekBody529(text: text) }
        }
        .accessibilityIdentifier("plan529-insight-\(index)")
    }

    private var pills: [(text: String, color: Color)] {
        var out: [(text: String, color: Color)] = []
        if let pill = doc.phase?.pill {
            let phase = pill.replacingOccurrences(of: #"\s*·\s*[-−]\d+ days? to .+$"#, with: "", options: .regularExpression)
            out.append((phase, PFWeekPhase529.color(doc.phase?.key)))
        }
        if report?.readyAt != nil { out.append(("Report ready", PFWeekColor529.teal)) }
        return out
    }

    // MARK: Races

    private func racesCard(_ races: [PFPlanWeekDoc.Race]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            PFWeekOverline529(text: "Your races")
            ForEach(races.indices, id: \.self) { index in
                if index > 0 { Divider().overlay(NoopLook.divider) }
                raceRow(races[index])
            }
        }
        .pfWeekCard()
        .containerIdentifier("plan529-races")
    }

    private func raceRow(_ race: PFPlanWeekDoc.Race) -> some View {
        Button {
            if let id = race.activityId {
                hooks.openResults(PFResultsTarget529(id: id, title: race.name, date: race.date, isRace: true))
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(race.day ?? "")
                    .pfCaps(12, weight: .semibold)
                    .foregroundStyle(NoopLook.textSecondary)
                    .frame(minWidth: 54, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(race.name ?? "").font(PFPlanFont543.text(15, weight: .semibold)).foregroundStyle(NoopLook.textPrimary)
                    if let sub = race.sub { PFWeekSub529(text: sub) }
                }
                Spacer(minLength: 6)
                Text(race.time ?? "").font(PFPlanFont543.text(15, weight: .bold)).foregroundStyle(NoopLook.textPrimary)
                if race.activityId != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NoopLook.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(race.activityId == nil)
        .accessibilityIdentifier("plan529-race-\(race.activityId ?? race.date ?? "")")
    }

    // MARK: Planned against done

    private var plannedAgainstDone: some View {
        VStack(alignment: .leading, spacing: 10) {
            PFWeekOverline529(text: "The week, planned against done")
            PFWeekStrip529(days: doc.strip ?? [])
            if let line = report?.plannedDone?.line {
                LookFlowLayout(spacing: 12, lineSpacing: 4) {
                    Text(hiding.text(line)).font(PFPlanFont543.text(12.5, weight: .semibold)).foregroundStyle(NoopLook.textPrimary)
                    ForEach((report?.plannedDone?.facts ?? []).indices, id: \.self) { index in
                        Text(hiding.text((report?.plannedDone?.facts ?? [])[index]))
                            .font(PFPlanFont543.text(12.5, weight: .regular))
                            .foregroundStyle(NoopLook.textSecondary)
                    }
                }
                .accessibilityIdentifier("plan529-planned-done")
            }
            if let versus = report?.plannedDone?.vsPrev { PFWeekSub529(text: versus) }
        }
        .pfWeekCard()
        .containerIdentifier("plan529-planned-against-done")
    }

    private struct Entry {
        let day: PFPlanWeekDoc.Day
        let item: PFPlanWeekDoc.Item
        var title: String { PFPlanRow543.clean(item.title) ?? (item.kind == "race" ? "Race" : "Workout") }
        var recording: String? {
            if item.kind == "race" { return item.activityId }
            return PFPlanRow543.resultsActivityID(item) ?? (item.sessionId == nil ? item.activityId : nil)
        }
        var assessment: Bool {
            recording != nil && (item.review?.state == "ready" || item.stateLabel == "Reviewed")
        }
        var detail: String {
            var label = PFPlanRow543.stateWord(item)
            if label == "To do" { label = "Not done" }
            let date = day.date.map { PFFormat.dayTitle($0) } ?? day.title ?? day.dow
            let time = item.done?.minutes.map { "\($0) min" } ?? item.result?.time
            let state = assessment ? nil : label
            return [date, time, state].compactMap { $0 }.joined(separator: " · ")
        }
    }

    private func open(_ row: Entry, assessment: Bool) {
        if let id = row.recording {
            hooks.openResults(PFResultsTarget529(id: id, title: row.title, date: row.day.date,
                                                isRace: row.item.kind == "race", opensAssessment: assessment))
        } else if let id = row.item.sessionId { hooks.openSession(id) }
    }

    private var sessionRows: some View {
        let rows: [Entry] = (doc.days ?? []).flatMap { day in
            let items = day.items ?? []
            let raced = items.contains { $0.kind == "race" && $0.activityId != nil }
            return items.filter { item in
                let title = PFPlanRow543.clean(item.title)?.lowercased() ?? ""
                if raced && item.activityId == nil && ["race", "race day", "hyrox race"].contains(title) { return false }
                return PFPlanRow543.isSession(item) || item.kind == "race"
            }
                .map { Entry(day: day, item: $0) }
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Workouts").font(LookFont.text(21, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if let time = article?.stats.first?.value ?? doc.hours?.doneLabel {
                    Text(hiding.text(time + " trained")).font(StrandFont.subhead).foregroundStyle(NoopLook.textSecondary)
                }
            }
            if rows.isEmpty { PFWeekSub529(text: "No workouts in this week’s plan.") }
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { PFDivider529() }
                    sessionRow(row, index: index)
                }
            }
            .padding(.horizontal, 14)
            .background(NoopLook.card, in: RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius))
        }
        .containerIdentifier("plan529-report-sessions")
    }

    private func sessionRow(_ row: Entry, index: Int) -> some View {
        let key = row.item.sessionId ?? row.recording ?? String(index)
        let available = row.recording != nil || row.item.sessionId != nil
        return HStack(spacing: 8) {
            Button { open(row, assessment: false) } label: {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(hiding.text(row.title)).font(LookFont.text(16, weight: .semibold))
                            .foregroundStyle(NoopLook.textPrimary)
                        Text(hiding.text(row.detail)).font(LookFont.text(13, weight: .medium))
                            .foregroundStyle(NoopLook.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if available {
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(NoopLook.textSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 11)
                .frame(minHeight: 62)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!available)
            .accessibilityIdentifier("plan529-report-session-" + key)
            if row.assessment {
                Button { open(row, assessment: true) } label: {
                    Text("Assessment").font(LookFont.text(13, weight: .semibold))
                        .foregroundStyle(PFColor.actionBlue)
                        .padding(.horizontal, 10).frame(minHeight: 34)
                        .background(PFColor.actionBlue.opacity(0.10), in: Capsule())
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Assessment for \(hiding.text(row.title)), \(hiding.text(row.detail))")
                .accessibilityIdentifier("plan529-assessment-" + key)
            }
        }
    }

    // MARK: Nights

    private func nightsCard(_ nights: PFPlanWeekDoc.Nights, _ series: [PFPlanWeekDoc.Series]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(series.indices, id: \.self) { index in
                PFWeekNights529(series: series[index], labels: nights.labels ?? [], showsDays: index == series.count - 1)
            }
            if let note = nights.note { PFWeekSub529(text: note) }
        }
        .pfWeekCard()
        .containerIdentifier("plan529-nights")
    }

    // MARK: Findings

    @ViewBuilder private func finding(_ title: String?, _ tint: Color, _ texts: [String], id: String) -> some View {
        if !texts.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                if let title { Text(title).pfCaps(10.5, weight: .semibold).foregroundStyle(tint) }
                ForEach(texts.indices, id: \.self) { index in
                    Text(hiding.text(texts[index]))
                        .font(PFPlanFont543.text(14, weight: .regular))
                        .foregroundStyle(NoopLook.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("plan529-finding-\(id)")
        }
    }

    // MARK: Links and workouts

    private var links: some View {
        VStack(spacing: 0) {
            link(report?.detail?.numbersTitle ?? "The numbers, session by session", id: "plan529-link-numbers")
            Divider().overlay(NoopLook.divider)
            link(report?.detail?.expertsTitle ?? "What each expert read", id: "plan529-link-experts")
        }
        .pfWeekCard()
    }

    private func link(_ title: String, id: String) -> some View {
        NavigationLink(value: TabRoute.reports("\(PFReportKind.weekly.rawValue):\(week)")) {
            HStack {
                Text(title).font(PFPlanFont543.text(15, weight: .medium)).foregroundStyle(NoopLook.textPrimary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NoopLook.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// One device's nights: bars coloured by band, the value under each bar.
struct PFWeekNights529: View {
    let series: PFPlanWeekDoc.Series
    let labels: [String]
    let showsDays: Bool

    private let hiding = PFHiding()
    private var values: [Double?] { series.values ?? [] }
    private var bands: [String] { (series.bands ?? []).map { $0 ?? "" } }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PFWeekOverline529(text: series.title ?? series.source ?? "")
                .accessibilityIdentifier("plan529-nights-title-\((series.source ?? "device").lowercased())")
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(values.indices, id: \.self) { index in
                    bar(index)
                }
            }
            .frame(height: 52, alignment: .bottom)
            row { index in
                Text(valueText(index)).font(PFPlanFont543.text(10, weight: .regular)).foregroundStyle(NoopLook.textSecondary)
            }
            if showsDays && !labels.isEmpty {
                row { index in
                    Text(index < labels.count ? labels[index] : "")
                        .font(PFPlanFont543.text(10, weight: .regular))
                        .foregroundStyle(NoopLook.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plan529-nights-\((series.source ?? "device").lowercased())")
    }

    private func bar(_ index: Int) -> some View {
        let value = values[index]
        let top = series.max ?? 100
        let height = CGFloat(max(0, min(1, (value ?? 0) / max(top, 1)))) * 44
        let band = index < bands.count ? bands[index] : ""
        return RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(value == nil ? NoopLook.track : PFWeekColor529.band(band))
            .frame(maxWidth: .infinity)
            .frame(height: max(4, height))
    }

    private func row<Content: View>(@ViewBuilder _ cell: @escaping (Int) -> Content) -> some View {
        HStack(spacing: 5) {
            ForEach(values.indices, id: \.self) { index in
                cell(index).frame(maxWidth: .infinity)
            }
        }
    }

    private func valueText(_ index: Int) -> String {
        guard let value = values[index] else { return "\u{2013}" }
        return hiding.shown(String(Int(value.rounded())), .scores)
    }
}

/// The decision for next week: its summary and Accept next week (every change of that week), Look at it, Talk to the coach.
struct NextWeekCard529: View {
    let next: PFPlanWeekDoc.NextWeek
    @ObservedObject var decisions: PFWeekDecisions529
    let goToWeek: (String) -> Void
    let hooks: PFWeekHooks529

    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PFWeekOverline529(text: "Next week")
            if let summary = next.summary { PFWeekBody529(text: summary) }
            LookFlowLayout(spacing: 6, lineSpacing: 6) {
                if (next.changes ?? 0) > 0 {
                    PFWeekButton529(title: "Accept next week", isProminent: true, isDisabled: decisions.isBusy,
                                    identifier: "plan529-accept-next") {
                        Task { await acceptNextWeek() }
                    }
                }
                PFWeekButton529(title: "Open the plan", identifier: "plan529-look-next") {
                    if let week = next.week { goToWeek(week) }
                }
                PFWeekButton529(title: "Talk to the coach", identifier: "plan529-talk-next") {
                    hooks.askCoach("About next week (\(next.week ?? "")): \(next.summary ?? "") What do you recommend, and what happens if I change it?")
                }
            }
            if let note { PFWeekSub529(text: note).accessibilityIdentifier("plan529-accept-next-note") }
            if let failure = decisions.failure {
                Text(failure)
                    .font(PFPlanFont543.text(12.5, weight: .regular))
                    .foregroundStyle(PFWeekColor529.amber)
                    .accessibilityIdentifier("plan529-accept-next-failed")
            }
        }
        .pfWeekCard()
        .containerIdentifier("plan529-next-week")
    }

    /// Accepts every change of next week's document, in turn.
    @MainActor private func acceptNextWeek() async {
        guard let week = next.week, let doc = await PFWeekFetch529.week(week) else {
            note = "Next week could not be read. Try again."
            return
        }
        let ids = (doc.changes ?? []).compactMap { $0.id }
        guard !ids.isEmpty else {
            note = "Nothing waits for you in next week."
            return
        }
        await decisions.acceptAll(ids)
        if decisions.failure == nil { note = ids.count == 1 ? "Accepted 1 change." : "Accepted \(ids.count) changes." }
    }
}
