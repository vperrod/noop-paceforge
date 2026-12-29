import SwiftUI
import StrandDesign

/// Measured results can appear while coaching is pending. Only accepted coaching can lead the reading.
struct PFSessionReading {
    typealias Section = PFWorkoutStory.ReviewSection
    let story: PFWorkoutStory
    let title: String
    let byline: String
    let verdict: [Section]
    let breakdown: [Section]
    let next: [Section]
    let decision: String?
    var study: PFWorkoutStudy? { story.workoutSummary?.study }

    init?(_ story: PFWorkoutStory) {
        let summary = story.workoutSummary
        guard story.coachingStatus != "awaiting_answers" else { return nil }
        self.story = story
        let coach = story.coachingStatus == "ready" && !story.sourceOnly && story.assessmentKind != "recording_only"
            ? story.readyCoaching : nil
        // Some activities receive a full coach assessment without a separate measured
        // comparison. Preserve the dedicated evidence-only views for pacing and practice.
        let evidenceOnly = ["recorded_pacing", "prescription_only", "athlete_report"].contains(story.assessmentKind ?? "")
        guard !story.reviewAssessment.isEmpty || summary != nil || (coach != nil && !evidenceOnly) else { return nil }
        let fallback = story.reviewAssessment.filter { !$0.heading.lowercased().hasPrefix("next ") }
        let lead = summary?.verdict ?? []
        let evidence = lead.isEmpty ? Array(fallback.prefix(2)) : lead
        var context = summary?.sections ?? []
        var actions = summary?.next ?? []
        if actions.isEmpty {
            actions = story.reviewAssessment.filter { $0.heading.lowercased().hasPrefix("next ") }
        }
        let study = summary?.study
        var headline = evidence.first?.heading ?? summary?.title ?? "Full assessment"
        if study?.sport == "run",
           let stride = study?.comparisons.first(where: { $0.title == "Stride" }),
           let row = stride.rows.first(where: { $0.label.hasPrefix("Stride") }),
           let start = Double(row.first), let end = Double(row.last) {
            headline = abs(start - end) < 0.015 ? "Your step length held steady" :
                end < start ? "Your steps shortened later in the run" : "You covered more ground per step later in the run"
            if let finish = study?.comparisons.first(where: { $0.title == "Finish" }),
               let last = finish.rows.first(where: { $0.label.hasPrefix("Stride") }) {
                context.append(Section(heading: "The last five minutes", text:
                    "You covered \(last.last) metres per step in the finish, compared with \(last.first) earlier. If you eased off to cool down, compare the last steady stretch before drawing conclusions about fatigue. Think back to whether your breathing changed before your stride did."))
            }
        }
        if let trends = study?.trends, let opening = trends.first(where: { $0.measure == "Reps in sets 1 and 2" }),
           let closing = trends.first(where: { $0.name == opening.name && $0.measure == "Reps in sets 3 and 4" }) {
            headline = "How your \(opening.name.lowercased()) sets changed"
            let first = opening.values
            let last = closing.values
            let interpretation = first[2] > first[0] && last[2] <= last[0]
                ? "You gained reps early without carrying that gain into the closing sets. Check how much rest you took before set three."
                : "Compare the closing sets at the same depth and rest. A change in the opening work affects how much you have left at the end."
            context.insert(Section(heading: "What the total hides", text:
                "Across three sessions, your first two sets of \(opening.name.lowercased()) added up to \(first[0]), \(first[1]) and \(first[2]) reps. Your last two came to \(last[0]), \(last[1]) and \(last[2]). \(interpretation)"), at: 0)
        }
        if let race = study?.race {
            let time = PFWorkoutStudy.Race.clock
            let gap = race.plan - race.goal
            headline = race.finish > race.goal ? "Where to look for time in your race" : "How you met your race goal"
            let interpretation = gap > 0
                ? "Matching every target would still have left you \(time(gap)) outside the goal. Rebalance the targets before trying to make up that time at one station."
                : "Compare each station with the run that followed. A faster station only saves time if you can keep that gain on the run out."
            context.insert(Section(heading: "The plan and the finish", text:
                "You finished in \(time(race.finish)). Your goal was \(time(race.goal)) and the splits on your plan added up to \(time(race.plan)). \(interpretation)"), at: 0)
        }
        if study?.sport == "erg", let reported = summary?.reported, let planned = summary?.planned {
            headline = "You reported \(reported) of \(planned) planned efforts"
        }
        title = headline
        var seen = Set<String>()
        func fresh(_ rows: [Section]) -> [Section] {
            rows.filter { seen.insert($0.text.trimmingCharacters(in: .whitespacesAndNewlines)).inserted }
        }
        func relevant(_ text: String) -> Bool {
            !["garmin", "whoop", "timestamp", "data collection", "recording quality", "device", "sensor", "watch-stop"]
                .contains(where: { text.localizedCaseInsensitiveContains($0) })
        }
        var main = evidence.filter { relevant($0.text) }
        if let coach {
            if relevant(coach.summary) {
                main = [Section(heading: "What the session shows", text: coach.summary)]
                context = evidence + context
            }
            for unit in coach.units where relevant(unit.assessment) {
                context.append(Section(heading: unit.name, text: unit.assessment))
            }
            context += [Section(heading: "How I read the effort", text: coach.reasoning),
                        Section(heading: "Compared with previous work", text: coach.comparison)]
            context += coach.wentWell.map { Section(heading: "What worked", text: $0) }
            context += coach.workOn.map { Section(heading: "What to work on", text: $0) }
            actions = coach.nextTime.map { Section(heading: "Next time", text: $0) } + actions
        }
        if story.coachingPending {
            byline = "Session analysis · Coach review pending"
        } else if evidenceOnly || story.sourceOnly || story.assessmentKind == "recording_only" {
            byline = "Workout evidence"
        } else {
            byline = coach == nil ? "Session analysis" : "Coach’s review"
        }
        if main.isEmpty, let row = (context + actions).first(where: { relevant($0.text) }) ?? evidence.first { main = [row] }
        guard !main.isEmpty else { return nil }
        verdict = fresh(main)
        let advice = coach?.improve ?? actions.first?.text
        let recommendation = advice.flatMap { relevant($0) && !seen.contains($0) ? $0 : nil }
        decision = recommendation
        next = fresh(actions.filter { relevant($0.text) })
        if let recommendation { seen.insert(recommendation) }
        breakdown = fresh((context + fallback).filter { relevant($0.text) })
    }
}

struct PFWorkoutDebrief: View {
    let reading: PFSessionReading
    let canDiscuss: Bool
    let discussion: () -> AnyView
    let details: () -> AnyView
    private let hiding = PFHiding()
    private enum Part: String, Hashable {
        case verdict = "Verdict", breakdown = "Breakdown", next = "Next session"
    }
    @State private var part: Part = .verdict
    @State private var comparison: Int?
    @State private var trend = 0
    @State private var savings: [String: Int] = [:]
    @Environment(\.dismiss) private var dismiss

    init(reading: PFSessionReading, canDiscuss: Bool, discussion: @escaping () -> AnyView, details: @escaping () -> AnyView) {
        self.reading = reading
        self.canDiscuss = canDiscuss
        self.discussion = discussion
        self.details = details
    }

    private var parts: [Part] {
        var visible: [Part] = [.verdict]
        if !reading.breakdown.isEmpty { visible.append(.breakdown) }
        if !reading.next.isEmpty { visible.append(.next) }
        return visible
    }

    private var screenTitle: String {
        switch reading.study?.sport {
        case "run": return "Run assessment"
        case "erg": return "Erg assessment"
        case "race": return "Race assessment"
        case "strength": return "Strength assessment"
        default: return "Workout assessment"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if parts.count > 1 {
                ViewThatFits(in: .horizontal) {
                    HStack { options }
                    VStack { options }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(reading.byline).font(StrandFont.caption.weight(.semibold))
                            .foregroundStyle(StrandPalette.accent).id("top")
                        if reading.story.provisionalMatch {
                            Text("The workout match is provisional. Check the linked plan before comparing targets.")
                                .font(StrandFont.subhead)
                        }
                        switch part {
                        case .verdict:
                            Text(hiding.text(reading.title)).font(.title.bold()).accessibilityAddTraits(.isHeader)
                            paragraphs(reading.verdict, omittingHeading: reading.title)
                            if !hiding.hides(.scores), !hiding.hides(.body),
                               reading.story.coachingStatus != "awaiting_answers",
                               let band = reading.story.whoopSupplement {
                                if let insight = band.comparison { PFParagraph(insight) }
                                if let cue = band.nextTime { PFParagraph(cue) }
                            }
                            if let decision = reading.decision {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("What I’d do").lookCaps(11).foregroundStyle(StrandPalette.accent)
                                    Text(hiding.text(decision))
                                        .font(StrandFont.body)
                                        .lineSpacing(4)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.leading, 14)
                                .overlay(alignment: .leading) { Capsule().fill(StrandPalette.accent).frame(width: 3) }
                            }
                            comparisons
                        case .breakdown:
                            Menu("Jump to a section") {
                                ForEach(Array(reading.breakdown.enumerated()), id: \.offset) { index, section in
                                    Button(hiding.text(section.heading)) { reader.scrollTo(index, anchor: .top) }
                                }
                            }.frame(minHeight: 44)
                            paragraphs(reading.breakdown)
                            comparisons
                        case .next:
                            paragraphs(reading.next)
                        }
                        if canDiscuss {
                            DisclosureGroup("Ask about this or add context") { discussion().padding(.top, 12) }
                                .accessibilityIdentifier("pf-assessment-discuss")
                        }
                        DisclosureGroup("Full analysis and evidence") {
                            VStack(alignment: .leading, spacing: 16) {
                                ForEach(Array(reading.story.reviewAssessment.enumerated()), id: \.offset) { _, section in
                                    Text(hiding.text(section.heading)).font(.headline)
                                    Text(hiding.text(section.text)).fixedSize(horizontal: false, vertical: true)
                                }
                                details()
                            }.padding(.top, 12)
                        }
                        .accessibilityIdentifier("pf-review-details")
                        Button("Return to workout") { dismiss() }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityIdentifier("pf-return-workout")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
                .onChange(of: part) { _, _ in reader.scrollTo("top", anchor: .top) }
            }
        }
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
        .navigationTitle(screenTitle)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var options: some View {
        ForEach(parts, id: \.self) { option in
            Button { part = option } label: {
                Text(option.rawValue)
                    .font(StrandFont.subhead.weight(.semibold))
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 9).fill(part == option ? NoopLook.segmentOn : NoopLook.segmentOff))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(part == option ? .isSelected : [])
            .accessibilityIdentifier("pf-review-\(option.rawValue)")
        }
    }

    private func paragraphs(_ rows: [PFWorkoutStory.ReviewSection], omittingHeading: String? = nil) -> some View {
        ForEach(Array(rows.enumerated()), id: \.offset) { index, section in
            VStack(alignment: .leading, spacing: 7) {
                if section.heading != omittingHeading {
                    Text(hiding.text(section.heading))
                        .font(StrandFont.subhead.weight(.semibold))
                        .foregroundStyle(PFWeekColor529.blue)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(hiding.text(section.text))
                    .font(StrandFont.body)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("pf-review-section-\(index)")
            }.id(index)
        }
    }

    @ViewBuilder private var comparisons: some View {
        if let study = reading.study {
            if !study.trends.isEmpty { history(study.trends) }
            if let race = study.race { forecast(race) }
            if !study.comparisons.isEmpty {
                PFCard("Compare", icon: "arrow.left.arrow.right") {
                    VStack(alignment: .leading, spacing: 12) {
                        let index = comparison ?? study.selected
                        Picker("Compare", selection: Binding(get: { index }, set: { comparison = $0 })) {
                            ForEach(study.comparisons.indices, id: \.self) { i in
                                Text(hiding.text(study.comparisons[i].title)).tag(i)
                            }
                        }
                        .pickerStyle(.menu)
                        .accessibilityIdentifier("pf-compare")
                        if study.comparisons.indices.contains(index) {
                            PFPairedReadings(item: study.comparisons[index])
                        }
                    }
                }
            }
        }
    }

    private func history(_ trends: [PFWorkoutStudy.Trend]) -> some View {
        PFCard("Across three sessions", icon: "chart.bar") {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Exercise and measure", selection: $trend) {
                    ForEach(trends.indices, id: \.self) { i in
                        Text(hiding.text("\(trends[i].name) · \(trends[i].measure)")).tag(i)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("pf-trend")
                if trends.indices.contains(trend) {
                    let entry = trends[trend]
                    Text(hiding.text("\(entry.name) · \(entry.measure)")).font(StrandFont.subhead.weight(.semibold))
                    ForEach(entry.values.indices, id: \.self) { i in
                        HStack {
                            Text(entry.dates[i])
                            ProgressView(value: Double(entry.values[i]), total: Double(max(1, entry.values.max() ?? 1)))
                            Text(String(entry.values[i])).monospacedDigit().bold()
                        }.font(StrandFont.caption).accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func forecast(_ race: PFWorkoutStudy.Race) -> some View {
        PFCard("Compared with your pace plan", icon: "flag.checkered") {
            VStack(alignment: .leading, spacing: 14) {
                if let day = race.reference {
                    Text("Provisional comparison using the saved splits from \(day). The finish times match.")
                        .font(StrandFont.caption)
                }
                deltas(race.deltas)
                if !race.stations.isEmpty {
                    DisclosureGroup("Station times against plan") { deltas(race.stations) }
                }
                if !race.gaps.isEmpty {
                    let finish = race.forecast(savings)
                    let gap = finish - race.goal
                    Text("What if you saved time here?").font(.headline)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Illustrative finish").font(StrandFont.subhead)
                        Text(PFWorkoutStudy.Race.clock(finish))
                            .font(.title.bold()).monospacedDigit().accessibilityIdentifier("pf-forecast")
                    }
                    LabeledContent(gap > 0 ? "Still to goal" : gap < 0 ? "Inside goal" : "On goal",
                                   value: PFWorkoutStudy.Race.clock(abs(gap)))
                    ForEach(race.gaps, id: \.name) { item in
                        VStack {
                            LabeledContent(hiding.text(item.name), value: PFWorkoutStudy.Race.clock(savings[item.name] ?? 0))
                            Slider(value: Binding(get: { Double(savings[item.name] ?? 0) },
                                                  set: { savings[item.name] = Int($0) }),
                                   in: 0...Double(item.seconds), step: 1)
                                .accessibilityLabel("Time saved on \(hiding.text(item.name))")
                                .accessibilityValue("\(savings[item.name] ?? 0) seconds")
                        }
                    }
                    Text("Each slider saves up to the time over plan. All other splits stay the same.")
                        .font(StrandFont.caption)
                    Button("Reset") { savings.removeAll() }.frame(minHeight: 44)
                }
            }
        }
    }

    private func deltas(_ rows: [PFWorkoutStudy.Delta]) -> some View {
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            let difference = PFWorkoutStudy.Race.clock(abs(row.seconds))
            LabeledContent(hiding.text(row.name), value: row.seconds == 0 ? "On plan" : (row.seconds > 0 ? "+" : "−") + difference)
                .monospacedDigit()
        }
    }
}

struct PFPairedReadings: View {
    let item: PFWorkoutStudy.Comparison
    private let hiding = PFHiding()

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                Text("Measure").frame(maxWidth: .infinity, alignment: .leading)
                Text(hiding.text(item.left)).gridColumnAlignment(.trailing)
                Text(hiding.text(item.right)).gridColumnAlignment(.trailing)
            }.foregroundStyle(StrandPalette.textSecondary)
            ForEach(Array(item.rows.enumerated()), id: \.offset) { _, row in
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    Text(hiding.text(row.label))
                    Text(hiding.text(row.first)).monospacedDigit()
                    Text(hiding.text(row.last)).monospacedDigit().foregroundStyle(StrandPalette.accent)
                }.accessibilityElement(children: .combine)
            }
        }
        .font(StrandFont.subhead)
        .fixedSize(horizontal: false, vertical: true)
        if let note = item.note {
            Text(hiding.text(note)).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
        }
    }
}
