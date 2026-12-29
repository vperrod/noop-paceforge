import SwiftUI
import Charts
import StrandDesign

// One full view of a finished workout, on the results sheet: the coach's verdict with the review
// collapsed, what went well and what did not, the heart-rate trace with the planned pieces laid on it, a list of those pieces, the
// readouts and limits, running technique and the strength log. Everything comes from `GET api/workout-story?activity_id=`.

// MARK: Model

struct PFWorkoutStory {
    struct Point {
        let t: Double
        let v: Double
    }

    struct ZoneEdge {
        let zone: Int
        let low: Double
    }

    struct ZoneReach {
        let zone: Int
        let seconds: Double
    }

    struct Block: Identifiable {
        let index: Int
        let kind: String
        let label: String?
        let asked: String?
        let startS: Double?
        let endS: Double?
        let hrStart: Double?
        let hrPeak: Double?
        let hrAvg: Double?
        let hrFirstHalf: Double?
        let hrSecondHalf: Double?
        let timeToZone: [ZoneReach]
        let restFrom: Double?
        let restTo: Double?
        let paceSPerKm: Double?
        let cadence: Double?
        let strideM: Double?
        let gctMs: Double?
        let voCm: Double?
        let vrPct: Double?
        let powerW: Double?
        let verdict: String
        let why: String?
        /// The server laid this piece on the recording approximately.
        let approx: Bool

        var id: Int { index }
    }

    struct ReviewSection {
        let heading: String
        let text: String
    }

    struct ReportedNote {
        let heading: String
        let text: String
        let values: [String]

        init?(_ row: PFJ) {
            guard let heading = row["heading"].text, let text = row["text"].text else { return nil }
            self.heading = heading
            self.text = text
            let raw = row["values"].array
            let values = raw.compactMap { $0.text }
            self.values = values.count == raw.count && values.count <= 8 ? values : []
        }
    }

    struct WorkoutSummary {
        let reportedNotes: [ReportedNote]
        let title: String
        let rows: [ReviewSection]
        let note: String?
        let sections: [ReviewSection]
        let verdict: [ReviewSection]
        let next: [ReviewSection]
        let highlights: [ReviewSection]
        let durations: [Double]
        let study: PFWorkoutStudy
        let reported: Int?
        let planned: Int?

        init?(_ value: PFJ) {
            func entries(_ field: String) -> [ReviewSection] {
                value[field].array.compactMap { row in
                    guard let heading = row["heading"].text, !heading.isEmpty,
                          let text = row["text"].text, !text.isEmpty else { return nil }
                    return ReviewSection(heading: heading, text: text)
                }
            }
            guard let title = value["title"].text, !title.isEmpty else { return nil }
            let rows = entries("rows")
            guard !rows.isEmpty else { return nil }
            self.title = title
            self.rows = rows
            note = value["note"].text
            sections = entries("sections")
            verdict = entries("verdict")
            next = entries("next")
            highlights = entries("highlights")
            let times = value["durations"].array.compactMap(\.double)
            durations = (2...3).contains(times.count) && times.allSatisfy { $0.isFinite && $0 > 0 } ? times : []
            reportedNotes = value["sport"].text == "strength"
                ? value["reported_notes"].array.compactMap { ReportedNote($0) } : []
            study = PFWorkoutStudy(value)
            reported = value["efforts"]["reported"].int
            planned = value["efforts"]["planned"].int
        }
    }

    struct Review {
        let verdict: String?
        let good: String?
        let fix: String?
        let next: String?
        let wentWell: String?
        let didnt: String?
        let sections: [ReviewSection]
    }

    struct Readout {
        let key: String
        let title: String
        let text: String
    }

    struct Technique {
        let cadence: Double?
        let strideM: Double?
        let gctMs: Double?
        let voCm: Double?
        let vrPct: Double?
        let powerW: Double?

        var hasAny: Bool { [cadence, strideM, gctMs, voCm, vrPct, powerW].contains { $0 != nil } }
    }

    struct LogLine {
        let name: String
        let detail: String?
    }

    let kind: String
    let elapsedS: Double?
    let zones: [ZoneEdge]
    let series: [String: [Point]]
    let blocks: [Block]
    let readouts: [Readout]
    let limits: [String]
    let technique: Technique?
    let headline: String?
    let review: Review?
    let strengthLog: [LogLine]
    /// The written reading of the measured pieces, when the server has one.
    let reading: String?
    var whoopSupplement: PFWhoopSupplement? = nil
    var workoutSummary: WorkoutSummary? = nil
    var reviewAssessment: [ReviewSection] = []
    var coaching: PFWorkoutCoachAssessment? = nil
    var coachingStatus: String? = nil
    var hasStructuredCoaching = false
    var assessmentKind: String? = nil
    var sourceOnly = false
    var provisionalMatch = false
    var pendingEvidence: String? = nil
    var racePairs: [String] = []
    let correction: PFWorkoutCorrection?
    let sharedReview: Bool

    var coachingPending: Bool {
        (coachingStatus.map { $0 != "ready" } ?? false)
            || ((hasStructuredCoaching || coachingStatus == "ready") && coaching == nil)
    }
    var readyCoaching: PFWorkoutCoachAssessment? { coachingPending ? nil : coaching }

    var hrPoints: [Point] { series["garmin_hr"] ?? series["hr"] ?? [] }

    /// The workout card is worth drawing when it has a trace to lay the pieces on, or any piece, readout or limit to list.
    var hasWorkoutCard: Bool { hrPoints.count >= 3 || !blocks.isEmpty || !readouts.isEmpty || !limits.isEmpty }

    /// The technique card is worth drawing when any technique tile or over-time channel has data.
    var hasTechnique: Bool {
        technique?.hasAny == true || PFStoryChannel.all.contains { (series[$0.key]?.count ?? 0) >= 3 }
    }

    /// The server answered "available: false", sent nothing readable, or is not the story shape: nil, and the story cards stay hidden.
    static func parse(_ data: Data?) -> PFWorkoutStory? {
        let j = PFJ(data: data)
        guard j.exists, j["available"].bool == true else { return nil }
        var series: [String: [Point]] = [:]
        for (key, value) in j["series"].dict {
            let points = value.array.compactMap { pair -> Point? in
                guard let t = pair[0].double, let v = pair[1].double, t.isFinite, v.isFinite else { return nil }
                return Point(t: t, v: v)
            }
            if !points.isEmpty || key == "garmin_hr" { series[key] = points }
        }
        let techniqueJ = j["technique"]
        let technique = techniqueJ.exists
            ? Technique(cadence: techniqueJ["cadence"].double, strideM: techniqueJ["stride_m"].double, gctMs: techniqueJ["gct_ms"].double,
                        voCm: techniqueJ["vo_cm"].double, vrPct: techniqueJ["vr_pct"].double, powerW: techniqueJ["power_w"].double)
            : nil
        let reviewJ = j["review"]
        let review: Review? = reviewJ.exists
            ? Review(verdict: reviewJ["verdict"].text, good: reviewJ["good"].text, fix: reviewJ["fix"].text, next: reviewJ["next"].text,
                     wentWell: reviewJ["went_well"].text, didnt: reviewJ["didnt"].text,
                     sections: reviewJ["sections"].array.compactMap { section -> ReviewSection? in
                         guard let text = section["text"].text else { return nil }
                         return ReviewSection(heading: section["heading"].text ?? "", text: text)
                     })
            : nil
        var names: [String: String] = [:]
        for unit in j["coaching_units"].array {
            if let id = unit["id"].text, let name = unit["name"].text { names[id] = name }
        }
        if names.isEmpty {
            for (index, line) in j["strength_log"].array.enumerated() {
                if let name = line["name"].text { names[String(index)] = name }
            }
        }
        return PFWorkoutStory(
            kind: j["kind"].text ?? "other",
            elapsedS: j["elapsed_s"].double,
            zones: j["zones"].array.compactMap { row -> ZoneEdge? in
                guard let zone = row["zone"].int, let low = row["low"].double else { return nil }
                return ZoneEdge(zone: zone, low: low)
            },
            series: series,
            blocks: j["blocks"].array.enumerated().map { offset, block in parseBlock(block, fallbackIndex: offset) },
            readouts: j["readouts"].array.compactMap { row -> Readout? in
                guard let text = row["text"].text else { return nil }
                return Readout(key: row["key"].text ?? text, title: row["title"].text ?? "", text: text)
            },
            limits: j["limits"].strings,
            technique: technique,
            headline: j["summary"]["headline"].text,
            review: review,
            strengthLog: j["strength_log"].array.compactMap { row -> LogLine? in
                guard let name = row["name"].text else { return nil }
                return LogLine(name: name, detail: row["detail"].text)
            },
            reading: j["reading"]["text"].text,
            whoopSupplement: PFWhoopSupplement.forStory(j),
            workoutSummary: WorkoutSummary(j["workout_summary"]),
            reviewAssessment: j["review_assessment"].array.compactMap { row -> ReviewSection? in
                guard let heading = row["heading"].text, !heading.isEmpty,
                      let text = row["text"].text, !text.isEmpty else { return nil }
                return ReviewSection(heading: heading, text: text)
            },
            coaching: PFWorkoutCoachAssessment(j["reading"]["structured"], names: names),
            coachingStatus: j["coaching_status"].text,
            hasStructuredCoaching: j["reading"]["structured"].exists,
            assessmentKind: j["reading"]["assessment_kind"].text,
            sourceOnly: j["reading"]["source_review_only"].bool == true,
            provisionalMatch: j["association"]["confidence"].text == "provisional",
            pendingEvidence: j["pending_evidence"].text,
            racePairs: j["race_breakdown"]["pairs"].array.compactMap { $0["assessment"].text },
            correction: PFWorkoutCorrection(j["correction"]),
            sharedReview: j["shared_review"].bool == true)
    }

    private static func parseBlock(_ block: PFJ, fallbackIndex: Int) -> Block {
        Block(index: block["index"].int ?? fallbackIndex, kind: block["kind"].text ?? "other", label: block["label"].text,
              asked: block["asked"].text, startS: block["start_s"].double, endS: block["end_s"].double,
              hrStart: block["hr_start"].double, hrPeak: block["hr_peak"].double, hrAvg: block["hr_avg"].double,
              hrFirstHalf: block["hr_first_half"].double, hrSecondHalf: block["hr_second_half"].double,
              timeToZone: block["time_to_zone"].array.compactMap { row -> ZoneReach? in
                  guard let zone = row["zone"].int, let seconds = row["s"].double else { return nil }
                  return ZoneReach(zone: zone, seconds: seconds)
              },
              restFrom: block["rest_drop"]["from"].double, restTo: block["rest_drop"]["to"].double,
              paceSPerKm: block["pace_s_per_km"].double, cadence: block["cadence"].double, strideM: block["stride_m"].double,
              gctMs: block["gct_ms"].double, voCm: block["vo_cm"].double, vrPct: block["vr_pct"].double,
              powerW: block["power_w"].double, verdict: block["verdict"].text ?? "not_judged", why: block["why"].text, approx: block["approx"].bool == true)
    }
}

extension PFWorkoutStory.Block {
    /// The colour of the piece on the chart and beside its row: work teal, rest grey, round orange, warm-up and cool-down blue.
    var color: Color {
        switch kind {
        case "work": return PFWeekColor529.teal
        case "rest": return StrandPalette.textTertiary
        case "round", "strength_set": return PFWeekColor529.amber
        case "warmup", "cooldown": return PFWeekColor529.blue
        default: return PFColor.sky
        }
    }

    var title: String { label ?? asked ?? PFFormat.capitalized(kind) }

    /// "On target" / "Under" / "Over" for a judged piece, nil for one the server did not judge.
    var judgedWord: String? {
        let word = PFSessionExecution543.verdictWord(verdict)
        return ["On target", "Under", "Over"].contains(word) ? word : nil
    }

    var judgedColor: Color { judgedWord == "On target" ? PFWeekColor529.teal : PFWeekColor529.amber }

    /// The numbers of the piece on one wrapped line: what was asked, heart rate, the time to each zone, and the running channels it has.
    var numbersLine: String {
        var parts: [String] = []
        // An approximate piece says when it was; one that could not be placed has no times.
        if approx, let startS, let endS { parts.append("\u{2248} \(PFFormat.clock(startS))\u{2013}\(PFFormat.clock(endS))") }
        if let asked, asked != title { parts.append("Asked " + asked) }
        if let hrAvg { parts.append("avg HR \(Safe.int(hrAvg))") }
        if let hrPeak { parts.append("peak \(Safe.int(hrPeak))") }
        if let hrStart { parts.append("start \(Safe.int(hrStart))") }
        if let hrFirstHalf, let hrSecondHalf { parts.append("HR \(Safe.int(hrFirstHalf)) then \(Safe.int(hrSecondHalf))") }
        if !timeToZone.isEmpty {
            parts.append(timeToZone.map { "Z\($0.zone) after \(PFFormat.clock($0.seconds))" }.joined(separator: ", "))
        }
        if let paceSPerKm { parts.append("pace \(PFFormat.pace(paceSPerKm))/km") }
        if let cadence { parts.append("cadence \(Safe.int(cadence))") }
        if let strideM { parts.append("stride " + String(format: "%.2f m", strideM)) }
        if let gctMs { parts.append("contact \(Safe.int(gctMs)) ms") }
        if let voCm { parts.append("oscillation " + PFFormat.oneDecimal(voCm) + " cm") }
        if let vrPct { parts.append("ratio " + PFFormat.oneDecimal(vrPct) + " %") }
        if let powerW { parts.append("power \(Safe.int(powerW)) W") }
        if kind == "round", let restTo { parts.append("low in rest \(Safe.int(restTo))") }
        return parts.joined(separator: " \u{00B7} ")
    }

    /// "HR 127 \u{2192} 113" for a rest piece: the heart rate at its start and the lowest in it. A round shows its low in the numbers line.
    var restText: String? {
        guard kind != "round", let restFrom, let restTo else { return nil }
        return "HR \(Safe.int(restFrom)) \u{2192} \(Safe.int(restTo))"
    }
}

/// The running channels drawn over time on the technique card, in the order of the tiles.
struct PFStoryChannel {
    let key: String
    let title: String
    let unit: String
    let decimals: Int

    static let all: [PFStoryChannel] = [
        PFStoryChannel(key: "cadence", title: "Cadence", unit: "spm", decimals: 0),
        PFStoryChannel(key: "stride_m", title: "Stride", unit: "m", decimals: 2),
        PFStoryChannel(key: "gct_ms", title: "Ground contact", unit: "ms", decimals: 0),
        PFStoryChannel(key: "vo_cm", title: "Vertical oscillation", unit: "cm", decimals: 1),
        PFStoryChannel(key: "vr_pct", title: "Vertical ratio", unit: "%", decimals: 1),
        PFStoryChannel(key: "power_w", title: "Power", unit: "W", decimals: 0),
    ]
}

enum PFStoryPhase {
    case idle
    case loading
    case notConfigured
    case failed
    case unavailable
    case ready(PFWorkoutStory)
}

/// Fetches one recording's story. Every state ends: only `loading` ever shows a line, and it always resolves to one of the others.
@MainActor
final class PFWorkoutStoryLoader: ObservableObject {
    @Published private(set) var phase: PFStoryPhase = .loading
    private var requestGeneration = 0

    var story: PFWorkoutStory? {
        if case .ready(let story) = phase { return story }
        return nil
    }

    func load(_ activityID: String?) async {
        requestGeneration += 1
        let generation = requestGeneration
        guard PFAPI.isConfigured else { phase = .notConfigured; return }
        // Ids follow /session-execution, so they are not only digits; the query keeps whatever the server named.
        guard let id = activityID?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty,
              let query = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { phase = .idle; return }
        phase = .loading
        let fetched = await PFAPI.fetchDoc("api/workout-story?activity_id=\(query)")
        // A cancelled fetch belongs to an id that is already stale; the newer one sets the state.
        guard !Task.isCancelled, generation == requestGeneration else { return }
        guard !fetched.failed else { phase = .failed; return }
        if let story = PFWorkoutStory.parse(fetched.data) {
            phase = .ready(story)
        } else {
            phase = fetched.failed ? .failed : .unavailable
        }
    }
}

// MARK: Coach verdict

/// The coach's verdict line and chip, with the written review collapsed behind "Full coach review". Without a verdict or a review it hands
/// over to `PFCoachReviewCard`, which owns the pending / completion-note / none states.
struct PFCoachVerdictCard: View {
    let story: PFWorkoutStory?
    let markdown: String?
    let headline: String?
    let completionAnalysis: String?
    let status: PFAnalysisStatus?

    var band: PFWhoopSupplement? = nil

    @State private var isOpen = false

    private var verdict: String? { story?.review?.verdict ?? headline }
    private var sections: [PFWorkoutStory.ReviewSection] { story?.review?.sections ?? [] }
    private var hasFullReview: Bool { !sections.isEmpty || (story?.sharedReview != true && markdown != nil) }

    var body: some View {
        if story?.coachingPending == true {
            PFCard("AI coach review", icon: "sparkles") {
                VStack(alignment: .leading, spacing: 10) {
                    PFParagraph(pendingText)
                        .accessibilityIdentifier("pf-coach-pending")
                    if let evidence = story?.pendingEvidence {
                        PFParagraph(evidence)
                    }
                    if hasFullReview {
                        toggle
                        if isOpen { fullReview }
                    }
                }
            }
            .containerIdentifier("pf-coach-analysis")
        } else if let coaching = story?.readyCoaching {
            PFCard(reviewTitle, icon: "sparkles") {
                VStack(alignment: .leading, spacing: 12) {
                    PFStructuredCoachAssessment(review: coaching, strength: story?.kind == "strength")
                    if let insight = band?.comparison { PFParagraph(insight) }
                    if let cue = band?.nextTime { PFParagraph(cue) }
                    if hasFullReview {
                        toggle
                        if isOpen { fullReview }
                    }
                }
            }
            .containerIdentifier("pf-coach-analysis")
        } else if verdict == nil, !hasFullReview {
            PFCoachReviewCard(markdown: nil, headline: nil, completionAnalysis: completionAnalysis, status: status)
        } else {
            PFCard("Coach analysis", icon: "sparkles") {
                VStack(alignment: .leading, spacing: 10) {
                    if let verdict {
                        Text(verdict)
                            .font(StrandFont.body.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("pf-story-verdict")
                    }
                    if let chip = story?.headline {
                        PFWrapPill543(text: chip, color: PFWeekColor529.blue)
                            .accessibilityIdentifier("pf-story-chip")
                    }
                    if let insight = band?.comparison { PFParagraph(insight) }
                    if let cue = band?.nextTime { PFParagraph(cue) }
                    if hasFullReview {
                        toggle
                        if isOpen { fullReview }
                    }
                }
            }
            .containerIdentifier("pf-coach-analysis")
        }
    }

    private var reviewTitle: String {
        switch story?.assessmentKind {
        case "prescription_only": return "Workout practice"
        case "recording_only": return "Workout record"
        case "recorded_pacing": return "Workout pacing"
        case "athlete_report": return "Reported workout"
        default: return "AI coach review"
        }
    }

    private var pendingText: String {
        switch story?.coachingStatus {
        case "reviewing": return "Coach is reviewing this workout."
        case "accepted": return "Your coach review is being published."
        case "rejected": return "Coach review needs reassessment."
        default: return "Coach review is pending."
        }
    }

    private var toggle: some View {
        Button {
            isOpen.toggle()
        } label: {
            HStack {
                Text(story?.coaching != nil || story?.coachingPending == true ? "Workout evidence" : "Full coach review")
                    .font(StrandFont.subhead.weight(.semibold))
                Spacer(minLength: 8)
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(StrandFont.scaled(13, weight: .semibold))
            }
            .foregroundStyle(StrandPalette.accent)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pf-story-review-toggle")
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }

    @ViewBuilder private var fullReview: some View {
        VStack(alignment: .leading, spacing: 12) {
            if sections.isEmpty, let markdown {
                PFMarkdown(text: markdown)
            } else {
                ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 4) {
                        if !section.heading.isEmpty {
                            Text(section.heading)
                                .font(StrandFont.subhead.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                                .accessibilityAddTraits(.isHeader)
                        }
                        PFMarkdown(text: section.text)
                    }
                }
            }
        }
        .accessibilityIdentifier("pf-story-review-full")
    }
}

// MARK: Workout correction

struct PFWorkoutCorrection {
    struct Piece: Identifiable {
        let id: String
        let label: String
        var start: String
        var end: String
    }

    let activityID: String
    let revision: String
    let pieces: [Piece]
    let observations: String
    let minutesBeforeRecording: Int
    let prescription: PFDescribeTarget529?

    init?(_ json: PFJ) {
        guard let activityID = json["activity_id"].text, let revision = json["revision"].text else { return nil }
        self.activityID = activityID
        self.revision = revision
        self.pieces = json["pieces"].array.compactMap { row in
            guard let id = row["id"].text, let label = row["label"].text else { return nil }
            let start = row["window"][0].int.map { String($0) } ?? ""
            let end = row["window"][1].int.map { String($0) } ?? ""
            return Piece(id: id, label: label, start: start, end: end)
        }
        self.observations = json["observations"].text ?? ""
        self.minutesBeforeRecording = json["minutes_before_recording"].int ?? 0
        let edit = json["prescription"]
        if let sessionID = edit["session_id"].text, let text = edit["text"].text {
            self.prescription = PFDescribeTarget529(sessionID: sessionID, title: edit["name"].text ?? "",
                                                     description: text, isEdited: edit["edited"].bool == true)
        } else {
            self.prescription = nil
        }
    }
}

private struct PFWorkoutCorrectionSheet: View {
    let correction: PFWorkoutCorrection
    let onSave: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pieces: [PFWorkoutCorrection.Piece]
    @State private var observations: String
    @State private var minutesBeforeRecording: String
    @State private var saving = false
    @State private var message: String?

    init(correction: PFWorkoutCorrection, onSave: @escaping () async -> Void) {
        self.correction = correction
        self.onSave = onSave
        _pieces = State(initialValue: correction.pieces)
        _observations = State(initialValue: correction.observations)
        _minutesBeforeRecording = State(initialValue: String(correction.minutesBeforeRecording))
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(pieces.isEmpty ? "Correct what you did in your notes. No section times are assumed." : "Enter seconds from the start of the Garmin recording. Leave both times blank for any section you can’t place.")
                TextField("Minutes before Garmin started", text: $minutesBeforeRecording)
                    .keyboardType(.numberPad)
                    .accessibilityIdentifier("pf-correction-minutes-before")
                Text("Use this if you started before the watch. Earlier WHOOP samples are shown where available; Garmin’s original recording is preserved. Section times remain relative to Garmin’s start.")
                    .font(StrandFont.caption)
                ForEach($pieces) { $piece in
                    Section(piece.label) {
                        TextField("Start (seconds)", text: $piece.start).keyboardType(.numberPad)
                            .accessibilityIdentifier("pf-correction-start-\(piece.id)")
                        TextField("End (seconds)", text: $piece.end).keyboardType(.numberPad)
                            .accessibilityIdentifier("pf-correction-end-\(piece.id)")
                    }
                }
                Section("What you did") {
                    TextField("Optional notes", text: $observations, axis: .vertical)
                        .accessibilityIdentifier("pf-correction-notes")
                }
                Section("Preview") {
                    ForEach(pieces) { piece in
                        if let start = Int(piece.start), let end = Int(piece.end), end > start {
                            Text("\(piece.label): \(start)–\(end) seconds (\(end - start) seconds).")
                        } else {
                            Text("\(piece.label): timing unknown.")
                        }
                    }
                    if pieces.isEmpty { Text("Your notes will update the assessment; no section times are assumed.") }
                }
                Button("Reset correction") {
                    pieces = pieces.map { .init(id: $0.id, label: $0.label, start: "", end: "") }
                    observations = ""
                    minutesBeforeRecording = "0"
                    message = nil
                }
                .disabled(saving)

            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Correct workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .accessibilityLabel("Save and reassess")
                        .disabled(saving)
                        .accessibilityIdentifier("pf-workout-correction-save")
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if let message {
                    Text(message)
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .background(.regularMaterial)
                }
            }
            .interactiveDismissDisabled(saving)
        }
    }

    private func save() async {
        guard let before = Int(minutesBeforeRecording.isEmpty ? "0" : minutesBeforeRecording), (0...360).contains(before) else {
            message = "Minutes before Garmin must be a whole number from 0 to 360."
            return
        }
        var windows: [String: [Int]] = [:]
        for piece in pieces {
            if piece.start.isEmpty && piece.end.isEmpty { continue }
            guard let start = Int(piece.start), let end = Int(piece.end), start >= 0, end > start else {
                message = "Enter a start and end for the section or leave both blank."
                return
            }
            windows[piece.id] = [start, end]
        }
        saving = true
        defer { saving = false }
        let result = await PFJobClient.submit(.workoutCorrection, inputs: [
            "activity_id": correction.activityID, "revision": correction.revision,
            "windows": windows, "observations": observations, "minutes_before_recording": before
        ])
        switch result {
        case .failure(let error):
            message = error.message
        case .success(let reply):
            guard reply.result["saved"].bool == true else {
                message = "Reopen the workout to check whether the correction was saved."
                return
            }
            if reply.result["queued"].bool == true {
                dismiss()
                await onSave()
            } else {
                message = "Correction saved. Reopen the workout to retry reassessment."
            }
        }
    }
}

struct PFStructuredCoachAssessment: View {
    let review: PFWorkoutCoachAssessment
    let strength: Bool
    private let hiding = PFHiding()
    @State private var showsReasoning = false
    @State private var showsUnits = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(hiding.text(review.summary))
                .font(StrandFont.body.weight(.semibold))
                .foregroundStyle(StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("pf-coach-summary")
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 14) { feedback }
                VStack(alignment: .leading, spacing: 14) { actions }
            } else {
                HStack(alignment: .top, spacing: 14) { feedback }
                HStack(alignment: .top, spacing: 14) { actions }
            }
            DisclosureGroup("Evidence and interpretation", isExpanded: $showsReasoning) {
                VStack(alignment: .leading, spacing: 10) {
                    PFParagraph(review.reasoning)
                    PFParagraph(review.comparison)
                }
            }
            DisclosureGroup(strength ? "Exercise review" : "Interval and section review", isExpanded: $showsUnits) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(review.units) { unit in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(hiding.text(unit.name)).font(StrandFont.subhead.weight(.semibold))
                                Spacer(minLength: 8)
                                Text(verdictLabel(unit.verdict)).font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(verdictColor(unit.verdict))
                            }
                            PFParagraph(unit.assessment)
                        }
                        .accessibilityIdentifier("pf-coach-unit-\(unit.id)")
                    }
                }
            }
        }
        .accessibilityIdentifier("pf-coach-assessment")
    }

    @ViewBuilder private var feedback: some View {
        section("What went well", review.wentWell, color: StrandPalette.statusPositive)
        section("What needs work", review.workOn, color: StrandPalette.statusWarning)
    }

    @ViewBuilder private var actions: some View {
        section("Next time", review.nextTime)
        section("How to improve", [review.improve])
    }

    @ViewBuilder private func section(_ title: String, _ lines: [String], color: Color = StrandPalette.textPrimary) -> some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(StrandFont.subhead.weight(.semibold)).foregroundStyle(color)
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in PFParagraph(line) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func verdictLabel(_ value: String) -> String {
        switch value {
        case "improved": return "Improved"
        case "maintained": return "Maintained"
        case "mixed": return "Mixed"
        default: return "Unclear"
        }
    }

    private func verdictColor(_ value: String) -> Color {
        switch value {
        case "improved": return StrandPalette.statusPositive
        case "mixed": return StrandPalette.statusWarning
        default: return StrandPalette.textSecondary
        }
    }
}

// MARK: What went well

struct PFStoryWellCard: View {
    let review: PFWorkoutStory.Review
    @Environment(\.dynamicTypeSize) private var typeSize

    private var hasContent: Bool {
        [review.wentWell, review.didnt, review.good, review.fix].contains { $0 != nil }
    }

    var body: some View {
        if hasContent {
            PFCard("What went well / what didn't", icon: "checklist") {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 16) { columns }
                } else {
                    HStack(alignment: .top, spacing: 14) { columns }
                }
            }
            .containerIdentifier("pf-story-well")
        }
    }

    @ViewBuilder private var columns: some View {
        column(title: "What went well", color: PFWeekColor529.teal, text: review.wentWell, tag: "Good", line: review.good, id: "well")
        column(title: "What didn't", color: PFWeekColor529.amber, text: review.didnt, tag: "Fix", line: review.fix, id: "didnt")
    }

    private func column(title: String, color: Color, text: String?, tag: String, line: String?, id: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(StrandFont.subhead.weight(.semibold))
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
            if let text { PFParagraph(text) }
            if let line {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tag).font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.textTertiary)
                    PFParagraph(line)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("pf-story-\(id)")
    }
}

// MARK: The workout on the heart rate

struct PFStoryWorkoutCard: View {
    let story: PFWorkoutStory
    var showsHeartRate = true
    var band: PFWhoopSupplement?

    private var trend: PFIntervalTrend? {
        guard !hiding.hides(.body), !hiding.hides(.scores) else { return nil }
        let sections = story.blocks.map { block in
            PFIntervalTrend.Section(kind: block.kind, start: block.startS, end: block.endS, approximate: block.approx,
                                    power: block.powerW, pace: block.paceSPerKm, cadence: block.cadence)
        }
        return PFIntervalTrend.sections(sections, motion: band?.motionBlocks ?? [])
    }

    @ViewBuilder private var sectionDetails: some View {
        if !story.blocks.isEmpty { pieces }
        if story.readouts.contains(where: { $0.key != "not_measurable" }) { readouts }
    }

    private let hiding = PFHiding()

    private var detailLines: [String] {
        let lines = story.limits
            + story.blocks.filter { $0.judgedWord == nil }.compactMap(\.why)
            + story.readouts.filter { $0.key == "not_measurable" }.map(\.text)
        return lines.reduce(into: []) { out, line in if !out.contains(line) { out.append(line) } }
    }

    var body: some View {
        if (showsHeartRate && story.hrPoints.count >= 3) || !story.blocks.isEmpty || !story.readouts.isEmpty || !story.limits.isEmpty {
            PFCard(showsHeartRate ? "The workout, on your heart rate" : "Workout sections", icon: "waveform.path.ecg") {
                VStack(alignment: .leading, spacing: 14) {
                    if showsHeartRate, story.hrPoints.count >= 3 {
                        Text("Garmin heart rate · gaps are not filled from another device")
                            .font(.caption).foregroundStyle(StrandPalette.textSecondary)
                        PFStoryHRChart(story: story)
                    }
                    if !showsHeartRate, story.blocks.count > 1 {
                        if let trend { PFIntervalPlot(line: trend) }
                        DisclosureGroup("Targets and section details") {
                            VStack(alignment: .leading, spacing: 14) { sectionDetails }
                        }
                        .accessibilityIdentifier("pf-story-details")
                    } else {
                        sectionDetails
                    }
                    if !detailLines.isEmpty { DisclosureGroup("Recording details") { limits } }
                }
            }
            .containerIdentifier("pf-story")
        }
    }

    private var pieces: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(story.blocks.enumerated()), id: \.offset) { offset, block in
                if offset > 0 { Divider().padding(.vertical, 9) }
                PFStoryBlockRow(block: block)
            }
        }
    }

    private var readouts: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(story.readouts.filter { $0.key != "not_measurable" }.enumerated()), id: \.offset) { _, readout in
                VStack(alignment: .leading, spacing: 2) {
                    if !readout.title.isEmpty {
                        Text(hiding.text(readout.title))
                            .font(StrandFont.subhead.weight(.bold))
                            .foregroundStyle(StrandPalette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    PFParagraph(readout.text)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("pf-story-readout-\(readout.key)")
            }
        }
    }

    private var limits: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Limits").font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.textTertiary)
            ForEach(Array(detailLines.enumerated()), id: \.offset) { _, line in
                Text(hiding.text(line))
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pf-story-limits")
    }
}

/// One planned piece: its title and result on the first line, its numbers on the second, the server's reason under them.
struct PFStoryBlockRow: View {
    let block: PFWorkoutStory.Block
    private let hiding = PFHiding()

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(block.color).frame(width: 8, height: 8)
                Text(hiding.text(block.title))
                    .font(PFPlanFont543.text(16, weight: .semibold))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if let word = block.judgedWord {
                    Text(word)
                        .font(PFPlanFont543.text(15, weight: .semibold))
                        .foregroundStyle(block.judgedColor)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !block.approx, let rest = block.restText {
                    Text(hiding.text(rest))
                        .font(PFPlanFont543.text(15, weight: .semibold))
                        .foregroundStyle(NoopLook.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !block.numbersLine.isEmpty {
                Text(hiding.text(block.numbersLine))
                    .font(PFPlanFont543.text(15, weight: .regular))
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if block.judgedWord != nil, let why = block.why {
                Text(hiding.text(why))
                    .font(PFPlanFont543.text(15, weight: .regular))
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pf-story-row-\(block.index)")
    }
}

/// The heart-rate line with every placed piece shaded behind it (work teal, rest grey, round orange, warm-up and cool-down blue, each
/// tagged W1.. / R1.. / Rd1..) and rule marks at the athlete's Z3 and Z4 floors.
struct PFStoryHRChart: View {
    let story: PFWorkoutStory

    private struct Band: Identifiable {
        let id: Int
        let tag: String?
        let color: Color
        let startMin: Double
        let endMin: Double
    }

    /// The trace in runs: a stretch where the watch recorded nothing starts a new run, so the line breaks there instead of crossing it.
    private var runs: [(run: Int, t: Double, v: Double)] {
        var run = 0
        var previous: Double?
        return Self.thinned(story.hrPoints).map { p -> (run: Int, t: Double, v: Double) in
            if let previous, p.t - previous > 20 { run += 1 }
            previous = p.t
            return (run: run, t: p.t, v: p.v)
        }
    }
    private var floors: [PFWorkoutStory.ZoneEdge] { story.zones.filter { $0.zone == 3 || $0.zone == 4 } }

    private var total: Double {
        story.elapsedS ?? story.hrPoints.last?.t ?? 1
    }

    private var bands: [Band] {
        var counts: [String: Int] = [:]
        return story.blocks.compactMap { block -> Band? in
            let tag = Self.tag(block, counts: &counts)
            guard let start = block.startS, let end = block.endS, end > start else { return nil }
            let wide = (end - start) / max(total, 1) >= 0.04
            let mark = block.approx ? "\u{2248}" : ""
            // A narrow approximate piece has no room for its tag but still says it is approximate.
            return Band(id: block.index, tag: wide ? mark + tag : (block.approx ? mark : nil), color: block.color, startMin: start / 60, endMin: end / 60)
        }
    }

    var body: some View {
        let trace = runs
        let values = trace.map(\.v)
        let lo = ((values.min() ?? 60) - 6).rounded(.down)
        let hi = (max(values.max() ?? 180, floors.map(\.low).max() ?? 0) + 8).rounded(.up)
        Chart {
            ForEach(bands) { band in
                RectangleMark(xStart: .value("Start", band.startMin), xEnd: .value("End", band.endMin),
                              yStart: .value("Low", lo), yEnd: .value("High", hi))
                    .foregroundStyle(band.color.opacity(0.22))
                    .annotation(position: .overlay, alignment: .top, spacing: 2) {
                        if let tag = band.tag {
                            Text(tag)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                                .lineLimit(1)
                        }
                    }
            }
            ForEach(Array(trace.enumerated()), id: \.offset) { _, p in
                LineMark(x: .value("Minutes", p.t / 60), y: .value("Heart rate", p.v), series: .value("Run", p.run))
                    .foregroundStyle(PFColor.critical)
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            ForEach(floors, id: \.zone) { edge in
                RuleMark(y: .value("Zone", edge.low))
                    .foregroundStyle(StrandPalette.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .trailing, spacing: 0) {
                        Text("Z\(edge.zone)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
            }
        }
        .chartYScale(domain: lo...hi)
        .chartXAxis {
            AxisMarks { value in
                AxisGridLine().foregroundStyle(StrandPalette.hairline)
                AxisValueLabel {
                    if let m = value.as(Double.self) { Text("\(Safe.int(m, .towardZero)) min") }
                }
                .foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .chartYAxis {
            AxisMarks { _ in
                AxisGridLine().foregroundStyle(StrandPalette.hairline)
                AxisValueLabel().foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .frame(height: 210)
        .accessibilityIdentifier("pf-story-hr-chart")
    }

    /// W1.. for work, R1.. for rest, Rd1.. for rounds, S1.. for strength sets, WU / CD for warm-up and cool-down, else the label's first word.
    private static func tag(_ block: PFWorkoutStory.Block, counts: inout [String: Int]) -> String {
        func next(_ prefix: String) -> String {
            counts[prefix, default: 0] += 1
            return "\(prefix)\(counts[prefix] ?? 1)"
        }
        switch block.kind {
        case "work": return next("W")
        case "rest": return next("R")
        case "round": return next("Rd")
        case "strength_set": return next("S")
        case "warmup": return "WU"
        case "cooldown": return "CD"
        default: return String((block.label ?? block.title).split(separator: " ").first?.prefix(5) ?? "")
        }
    }

    static func thinned(_ points: [PFWorkoutStory.Point], limit: Int = 400) -> [PFWorkoutStory.Point] {
        guard points.count > limit else { return points }
        let step = Int((Double(points.count) / Double(limit)).rounded(.up))
        return stride(from: 0, to: points.count, by: step).map { points[$0] }
    }
}

// MARK: Running technique

struct PFStoryTechniqueCard: View {
    let story: PFWorkoutStory
    var showsCharts = true

    private struct Tile: Identifiable {
        let label: String
        let value: String
        let unit: String
        var id: String { label }
    }

    private var tiles: [Tile] {
        guard let t = story.technique else { return [] }
        var out: [Tile] = []
        if let v = t.cadence { out.append(Tile(label: "Cadence", value: String(Safe.int(v)), unit: "spm")) }
        if let v = t.strideM { out.append(Tile(label: "Stride", value: String(format: "%.2f", v), unit: "m")) }
        if let v = t.gctMs { out.append(Tile(label: "Ground contact", value: String(Safe.int(v)), unit: "ms")) }
        if let v = t.voCm { out.append(Tile(label: "Vertical oscillation", value: PFFormat.oneDecimal(v), unit: "cm")) }
        if let v = t.vrPct { out.append(Tile(label: "Vertical ratio", value: PFFormat.oneDecimal(v), unit: "%")) }
        if let v = t.powerW { out.append(Tile(label: "Power", value: String(Safe.int(v)), unit: "W")) }
        return out
    }

    private var channels: [PFStoryChannel] {
        guard showsCharts else { return [] }
        return PFStoryChannel.all.filter { (story.series[$0.key]?.count ?? 0) >= 3 }
    }

    var body: some View {
        if !tiles.isEmpty || !channels.isEmpty {
            PFCard("Running technique", icon: "figure.run") {
                VStack(alignment: .leading, spacing: 14) {
                    if !tiles.isEmpty {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3),
                                  alignment: .leading, spacing: 16) {
                            ForEach(tiles) { tile in PFFigure(value: tile.value, unit: tile.unit, label: tile.label) }
                        }
                    }
                    ForEach(channels, id: \.key) { channel in
                        PFStorySparkline(channel: channel, points: PFStoryHRChart.thinned(story.series[channel.key] ?? [], limit: 200))
                    }
                }
            }
            .containerIdentifier("pf-story-technique")
        }
    }
}

private struct PFStorySparkline: View {
    let channel: PFStoryChannel
    let points: [PFWorkoutStory.Point]

    var body: some View {
        let values = points.map(\.v)
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let pad = max((high - low) * 0.15, 0.5)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(channel.title).font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.textSecondary)
                Spacer(minLength: 8)
                Text(range(low, high))
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
            Chart {
                ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                    LineMark(x: .value("Minutes", p.t / 60), y: .value(channel.title, p.v))
                        .foregroundStyle(PFWeekColor529.blue)
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                }
            }
            .chartYScale(domain: (low - pad)...(high + pad))
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 56)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pf-story-technique-\(channel.key)")
    }

    private func range(_ low: Double, _ high: Double) -> String {
        let format = "%.\(channel.decimals)f"
        return String(format: format, low) + " to " + String(format: format, high) + " " + channel.unit
    }
}

// MARK: Strength log

struct PFStoryLogCard: View {
    let lines: [PFWorkoutStory.LogLine]
    private let hiding = PFHiding()

    var body: some View {
        if !lines.isEmpty {
            PFCard("What you logged", icon: "dumbbell") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hiding.text(line.name))
                                .font(PFPlanFont543.text(16, weight: .semibold))
                                .foregroundStyle(NoopLook.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            if let detail = line.detail {
                                Text(hiding.text(detail))
                                    .font(PFPlanFont543.text(15, weight: .regular))
                                    .foregroundStyle(NoopLook.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .containerIdentifier("pf-story-log")
        }
    }
}

// MARK: Placing the cards

/// Items 3 and 4 of the results: what went well, then the reading and the workout on the heart rate. One line while the story loads and
/// one when it could not be fetched; nothing for any other state without a story (not set up, not available, no recording).
struct PFStoryMainCards: View {
    let phase: PFStoryPhase
    let onCorrection: (String) async -> Void
    @State private var showingCorrection = false
    @State private var showingPrescription = false

    var body: some View {
        switch phase {
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Loading the workout story.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("pf-story-loading")
        case .ready(let story):
            if story.workoutSummary == nil, story.coaching == nil, !story.coachingPending, let review = story.review { PFStoryWellCard(review: review) }
            if story.workoutSummary == nil, story.coaching == nil, !story.coachingPending, let reading = story.reading {
                PFCard("Workout reading", icon: "text.alignleft") { PFParagraph(reading) }
                    .containerIdentifier("pf-story-reading")
            }
            if let correction = story.correction {
                Button { showingCorrection = true } label: { Label("Correct workout", systemImage: "square.and.pencil") }
                    .accessibilityIdentifier("pf-workout-correction")
                    .sheet(isPresented: $showingCorrection) {
                        PFWorkoutCorrectionSheet(correction: correction) { await onCorrection(correction.activityID) }
                    }
                if let target = correction.prescription {
                    Button("Edit prescribed workout") { showingPrescription = true }
                        .sheet(isPresented: $showingPrescription) {
                            PFSessionDescriptionSheet529(target: target) { _ in
                                Task { await onCorrection(correction.activityID) }
                            }
                        }
                }
            }
        case .failed:
            Text("The workout analysis could not be loaded.")
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("pf-story-failed")
        default:
            EmptyView()
        }
    }
}

/// Items 6 and 7: running technique and the strength log, only with a story that has them.
struct PFStoryExtraCards: View {
    let phase: PFStoryPhase
    var showsTechniqueCharts = true

    var body: some View {
        if case .ready(let story) = phase {
            PFStoryTechniqueCard(story: story, showsCharts: showsTechniqueCharts)
            PFStoryLogCard(lines: story.strengthLog)
        }
    }
}
