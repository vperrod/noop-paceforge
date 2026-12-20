#if os(iOS)
import SwiftUI
import StrandDesign

// MARK: - Top-Level Journal Tab Host (M01 + M02)

struct PFJournalTabHostView: View {
    var body: some View {
        ScreenScaffold(title: nil,
                       onRefresh: {
            await PFDynamicJournalStore.shared.refresh()
            await PFUnified.model.refresh()
        }, lazy: true, topBackground: liquidScaffoldSky()) {
            NOOPHeading(kicker: Date().formatted(.dateTime.weekday(.wide).day().month(.abbreviated)), title: "Journal")
            JournalStart()
        }
        .containerIdentifier("journal-tab-host")
    }
}

private struct JournalStart: View {
    @ObservedObject private var store = PFDynamicJournalStore.shared
    private var remaining: Int? {
        guard let habits = store.doc?.whoopHabits, !habits.isEmpty else { return nil }
        return habits.filter { $0.answer != "yes" && $0.answer != "no" }.count
    }

    var body: some View {
        VStack(spacing: 12) {
            NavigationLink {
                ScreenScaffold(title: nil, onRefresh: { await store.refresh() }) {
                    PFDynamicJournalSection()
                }
                .navigationTitle("Review your habits")
                .navigationBarTitleDisplayMode(.inline)
            } label: {
                VStack(alignment: .leading, spacing: 9) {
                    Label("Morning · Daily questions", systemImage: "book").lookCaps(11)
                        .foregroundStyle(PFColor.sky)
                    HStack {
                        Text("Review your habits").font(LookFont.text(21, weight: .bold))
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    if let remaining {
                        Text(remaining == 0 ? "All habits logged" : "\(remaining) unanswered")
                            .font(LookFont.text(14, weight: .medium)).foregroundStyle(NoopLook.textSecondary)
                    }
                }
                .padding(17).frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [PFColor.sky.opacity(0.2), NoopLook.card], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("journal-review-habits")
            VStack(spacing: 0) {
                IndexRow("Morning check-in", "sunrise", TabRoute.plan529(.journalMorning), id: "journal-morning")
                IndexRow("Afternoon check-in", "sun.max", TabRoute.plan529(.journalAfternoon), id: "journal-afternoon")
                IndexRow("Evening check-in", "moon", TabRoute.plan529(.journalEvening), id: "journal-evening")
                IndexRow("Patterns", "chart.xyaxis.line", TabRoute.plan529(.journalInsights), id: "journal-patterns")
                IndexRow("Edit questions", "slider.horizontal.3", TabRoute.plan529(.journalCustomise), id: "journal-customise")
            }
            .background(NoopLook.card, in: RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius))
        }
        .task { if store.doc == nil { await store.refresh() } }
    }
}

private func pfUnescapeHTML(_ s: String) -> String {
    s.replacingOccurrences(of: "&#x27;", with: "'")
     .replacingOccurrences(of: "&#39;", with: "'")
     .replacingOccurrences(of: "&amp;", with: "&")
     .replacingOccurrences(of: "&quot;", with: "\"")
     .replacingOccurrences(of: "&lt;", with: "<")
     .replacingOccurrences(of: "&gt;", with: ">")
}

struct PFStructuredCoachStudyCard: View {
    let markdown: String
    @State private var showFullReport = false

    private struct Section: Identifiable {
        let id: Int
        let heading: String
        let lines: [String]
    }

    private var sections: [Section] {
        var out: [Section] = []
        var curTitle = "Verdict"
        var curLines: [String] = []
        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("## ") || line.hasPrefix("### ") {
                if !curLines.isEmpty {
                    out.append(Section(id: out.count, heading: curTitle, lines: curLines))
                    curLines = []
                }
                curTitle = pfUnescapeHTML(line.replacingOccurrences(of: "### ", with: "").replacingOccurrences(of: "## ", with: ""))
            } else {
                let cleaned = pfUnescapeHTML(line)
                    .replacingOccurrences(of: "The recording-to-prescription link is provisional.", with: "")
                    .replacingOccurrences(of: "The workout link is provisional: it was selected automatically by compatible date/type/volume.", with: "")
                    .replacingOccurrences(of: "Verdict: ", with: "")
                    .replacingOccurrences(of: "**", with: "")
                    .trimmingCharacters(in: .whitespaces)
                if !cleaned.isEmpty { curLines.append(cleaned) }
            }
        }
        if !curLines.isEmpty {
            out.append(Section(id: out.count, heading: curTitle, lines: curLines))
        }
        return out
    }

    private var highlightHeadings: Set<String> {
        ["Coach assessment", "What went well", "Watch & recovery", "Next time", "Multi-sensor & neuromuscular load"]
    }

    private var primarySections: [Section] {
        let matched = sections.filter { highlightHeadings.contains($0.heading) }
        return matched.isEmpty ? Array(sections.prefix(2)) : matched
    }

    private var detailSections: [Section] {
        let primaryIDs = Set(primarySections.map(\.id))
        return sections.filter { !primaryIDs.contains($0.id) }
    }

    private func style(for heading: String) -> (icon: String, color: Color) {
        switch heading {
        case "What went well": return ("checkmark.circle.fill", PFColor.positive)
        case "Watch & recovery": return ("exclamationmark.triangle.fill", PFColor.warning)
        case "Next time": return ("arrow.right.circle.fill", PFColor.sky)
        case "Multi-sensor & neuromuscular load": return ("waveform.path.ecg", PFColor.sky)
        default: return ("sparkles", StrandPalette.accent)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PFCard("Coach takeaways", icon: "sparkles") {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(primarySections) { sec in
                        let st = style(for: sec.heading)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: st.icon)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(st.color)
                                Text(sec.heading)
                                    .font(StrandFont.caption.weight(.bold))
                                    .foregroundStyle(st.color)
                            }
                            ForEach(Array(sec.lines.enumerated()), id: \.offset) { _, line in
                                let text = line.hasPrefix("- ") ? String(line.dropFirst(2)) : line
                                HStack(alignment: .top, spacing: 6) {
                                    if line.hasPrefix("- ") {
                                        Circle().fill(st.color.opacity(0.8)).frame(width: 5, height: 5).padding(.top, 5)
                                    }
                                    Text(text)
                                        .font(sec.heading == "Coach assessment" ? StrandFont.subhead.weight(.medium) : StrandFont.caption)
                                        .foregroundStyle(sec.heading == "Coach assessment" ? StrandPalette.textPrimary : StrandPalette.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        if sec.id != primarySections.last?.id {
                            Divider().overlay(StrandPalette.hairline)
                        }
                    }
                }
            }
            .accessibilityIdentifier("pf-workout-full-study")

            if !detailSections.isEmpty {
                DisclosureGroup(isExpanded: $showFullReport) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(detailSections) { sec in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(sec.heading)
                                    .font(StrandFont.caption.weight(.bold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                ForEach(Array(sec.lines.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            if sec.id != detailSections.last?.id {
                                Divider().overlay(StrandPalette.hairline)
                            }
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(NoopLook.textSecondary)
                        Text("Full written report & prescription")
                            .font(LookFont.text(13, weight: .semibold))
                            .foregroundStyle(NoopLook.textPrimary)
                        Spacer()
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.card))
            }
        }
    }
}

// MARK: - M04: Sculpted Front + Back 14-Muscle Anatomical Body Figure

struct PFAnatomicalBodyFigureView: View {
    /// Map of canonical muscle id (e.g. "quads", "glutes", "lats", "chest", "shoulders", "biceps", "triceps",
    /// "forearms", "core", "lower_back", "hamstrings", "calves", "hip_flexors", "traps") -> 0...100 intensity.
    let intensities: [String: Double]
    var caption: String = "Front & Back Body Impact"

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                figurePanel(title: "FRONT", isFront: true)
                figurePanel(title: "BACK", isFront: false)
            }
            HStack(spacing: 12) {
                legendDot("Fresh", color: Color(white: 0.25))
                legendDot("Light", color: PFColor.sky)
                legendDot("Moderate", color: PFColor.warning)
                legendDot("High", color: PFColor.critical)
            }
            .font(StrandFont.caption)
            .foregroundStyle(StrandPalette.textTertiary)
        }
    }

    private func legendDot(_ label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
        }
    }

    private func heatColor(_ id: String) -> Color {
        let v: Double
        if id == "core" {
            v = max(intensities["core"] ?? 0, intensities["abs"] ?? 0)
        } else if id == "front_delts" {
            v = max(intensities["front_delts"] ?? 0, intensities["shoulders"] ?? 0)
        } else if id == "rear_delts" {
            v = max(intensities["rear_delts"] ?? 0, intensities["shoulders"] ?? 0)
        } else {
            v = intensities[id] ?? 0
        }
        if v >= 70 { return PFColor.critical.opacity(0.92) }
        if v >= 40 { return PFColor.warning.opacity(0.88) }
        if v >= 15 { return PFColor.sky.opacity(0.82) }
        return Color.white.opacity(0.14)
    }

    private func figurePanel(title: String, isFront: Bool) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(StrandFont.caption.weight(.bold))
                .foregroundStyle(StrandPalette.textTertiary)
            Canvas { ctx, size in
                let w = size.width
                let h = size.height
                let cx = w * 0.5

                func drawOval(_ x: CGFloat, _ y: CGFloat, _ rw: CGFloat, _ rh: CGFloat, _ color: Color) {
                    let rect = CGRect(x: x - rw / 2, y: y - rh / 2, width: rw, height: rh)
                    ctx.fill(Path(ellipseIn: rect), with: .color(color))
                }
                func drawPill(_ x: CGFloat, _ y: CGFloat, _ rw: CGFloat, _ rh: CGFloat, _ color: Color) {
                    let rect = CGRect(x: x - rw / 2, y: y - rh / 2, width: rw, height: rh)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: min(rw, rh) * 0.45), with: .color(color))
                }

                // Base silhouette: head & neck
                let baseCol = Color.white.opacity(0.10)
                drawOval(cx, h * 0.08, w * 0.16, h * 0.10, baseCol)
                drawPill(cx, h * 0.145, w * 0.09, h * 0.04, baseCol)

                if isFront {
                    // Shoulders (front delts)
                    drawOval(cx - w * 0.21, h * 0.21, w * 0.13, h * 0.08, heatColor("front_delts"))
                    drawOval(cx + w * 0.21, h * 0.21, w * 0.13, h * 0.08, heatColor("front_delts"))
                    // Chest (pecs)
                    drawPill(cx - w * 0.09, h * 0.24, w * 0.15, h * 0.09, heatColor("chest"))
                    drawPill(cx + w * 0.09, h * 0.24, w * 0.15, h * 0.09, heatColor("chest"))
                    // Biceps
                    drawPill(cx - w * 0.25, h * 0.31, w * 0.08, h * 0.12, heatColor("biceps"))
                    drawPill(cx + w * 0.25, h * 0.31, w * 0.08, h * 0.12, heatColor("biceps"))
                    // Forearms
                    drawPill(cx - w * 0.28, h * 0.44, w * 0.07, h * 0.13, heatColor("forearms"))
                    drawPill(cx + w * 0.28, h * 0.44, w * 0.07, h * 0.13, heatColor("forearms"))
                    // Core / Abs
                    drawPill(cx, h * 0.36, w * 0.18, h * 0.16, heatColor("core"))
                    // Hip flexors
                    drawPill(cx - w * 0.09, h * 0.48, w * 0.11, h * 0.07, heatColor("hip_flexors"))
                    drawPill(cx + w * 0.09, h * 0.48, w * 0.11, h * 0.07, heatColor("hip_flexors"))
                    // Quads
                    drawPill(cx - w * 0.11, h * 0.62, w * 0.13, h * 0.21, heatColor("quads"))
                    drawPill(cx + w * 0.11, h * 0.62, w * 0.13, h * 0.21, heatColor("quads"))
                    // Calves / shins
                    drawPill(cx - w * 0.11, h * 0.84, w * 0.09, h * 0.19, heatColor("calves"))
                    drawPill(cx + w * 0.11, h * 0.84, w * 0.09, h * 0.19, heatColor("calves"))
                } else {
                    // Traps / Upper back
                    drawPill(cx, h * 0.19, w * 0.22, h * 0.08, heatColor("traps"))
                    // Rear delts / shoulders
                    drawOval(cx - w * 0.21, h * 0.21, w * 0.12, h * 0.08, heatColor("rear_delts"))
                    drawOval(cx + w * 0.21, h * 0.21, w * 0.12, h * 0.08, heatColor("rear_delts"))
                    // Lats
                    drawPill(cx - w * 0.10, h * 0.29, w * 0.14, h * 0.13, heatColor("lats"))
                    drawPill(cx + w * 0.10, h * 0.29, w * 0.14, h * 0.13, heatColor("lats"))
                    // Triceps
                    drawPill(cx - w * 0.25, h * 0.31, w * 0.08, h * 0.12, heatColor("triceps"))
                    drawPill(cx + w * 0.25, h * 0.31, w * 0.08, h * 0.12, heatColor("triceps"))
                    // Forearms
                    drawPill(cx - w * 0.28, h * 0.44, w * 0.07, h * 0.13, heatColor("forearms"))
                    drawPill(cx + w * 0.28, h * 0.44, w * 0.07, h * 0.13, heatColor("forearms"))
                    // Lower back
                    drawPill(cx, h * 0.40, w * 0.17, h * 0.10, heatColor("lower_back"))
                    // Glutes
                    drawOval(cx - w * 0.10, h * 0.51, w * 0.14, h * 0.11, heatColor("glutes"))
                    drawOval(cx + w * 0.10, h * 0.51, w * 0.14, h * 0.11, heatColor("glutes"))
                    // Hamstrings
                    drawPill(cx - w * 0.11, h * 0.65, w * 0.12, h * 0.19, heatColor("hamstrings"))
                    drawPill(cx + w * 0.11, h * 0.65, w * 0.12, h * 0.19, heatColor("hamstrings"))
                    // Calves
                    drawPill(cx - w * 0.11, h * 0.85, w * 0.10, h * 0.18, heatColor("calves"))
                    drawPill(cx + w * 0.11, h * 0.85, w * 0.10, h * 0.18, heatColor("calves"))
                }
            }
            .frame(height: 188)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(StrandPalette.hairline.opacity(0.22)))
        }
    }
}

// MARK: - M04: Per-Activity Body Impact Card on Completed Workouts

struct PFWorkoutMusclesDoc: Decodable {
    struct ImpactItem: Decodable, Identifiable {
        var id: String { muscleId ?? label ?? UUID().uuidString }
        let muscleId: String?
        let label: String?
        let side: String?
        let sets: Double?
        let degree: String?
        let intensityPct: Double?
        let sharePct: Double?
        let sets7dAfter: Double?
        let fatiguePctAfter: Double?
        let recoveryPctAfter: Double?

        enum CodingKeys: String, CodingKey {
            case muscleId = "id"
            case label, side, sets, degree
            case intensityPct = "intensity_pct"
            case sharePct = "share_pct"
            case sets7dAfter = "sets_7d_after"
            case fatiguePctAfter = "fatigue_pct_after"
            case recoveryPctAfter = "recovery_pct_after"
        }
    }

    let available: Bool
    let source: String?
    let totalSets: Double?
    let impact: [String: ImpactItem]

    enum CodingKeys: String, CodingKey {
        case available, source, impact
        case totalSets = "total_sets"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        available = (try? c.decode(Bool.self, forKey: .available)) ?? false
        source = try c.decodeIfPresent(String.self, forKey: .source)
        totalSets = try c.decodeIfPresent(Double.self, forKey: .totalSets)
        if let dict = try? c.decode([String: ImpactItem].self, forKey: .impact) {
            impact = dict
        } else if let arr = try? c.decode([ImpactItem].self, forKey: .impact) {
            impact = Dictionary(uniqueKeysWithValues: arr.map { ($0.muscleId ?? $0.id, $0) })
        } else {
            impact = [:]
        }
    }
}

struct PFWorkoutBodyImpactCard: View {
    let activityID: String
    @State private var doc: PFWorkoutMusclesDoc?
    @State private var loaded = false

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task(id: activityID) {
                loaded = false
                let q = activityID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? activityID
                let res = await PFAPI.fetchDoc("api/workout-muscles?activity_id=\(q)")
                if let data = res.data {
                    doc = try? JSONDecoder().decode(PFWorkoutMusclesDoc.self, from: data)
                }
                loaded = true
            }
            if let doc, doc.available, !doc.impact.isEmpty {
                let items = doc.impact.values.sorted { ($0.intensityPct ?? 0) > ($1.intensityPct ?? 0) }
                let intensities = Dictionary(uniqueKeysWithValues: doc.impact.map { (k, item) -> (String, Double) in
                    let val = item.intensityPct ?? (item.degree == "high" ? 85 : (item.degree == "moderate" ? 55 : 25))
                    return (item.muscleId ?? k, val)
                })
                PFCard("Body impact & muscle load", icon: "figure.stand") {
                    VStack(alignment: .leading, spacing: 12) {
                        PFAnatomicalBodyFigureView(intensities: intensities)
                        if let tot = doc.totalSets {
                            Text(String(format: "Session volume: %.1f effective sets (%@)", tot, (doc.source ?? "modality").replacingOccurrences(of: "_", with: " ")))
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                        Divider().overlay(StrandPalette.hairline)
                        ForEach(items) { item in
                            let lvl = (item.degree ?? "light").uppercased()
                            let col: Color = lvl == "HIGH" ? PFColor.critical : (lvl == "MODERATE" ? PFColor.warning : PFColor.sky)
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.label ?? item.id)
                                        .font(StrandFont.caption.weight(.semibold))
                                        .foregroundStyle(StrandPalette.textPrimary)
                                    if let fat = item.fatiguePctAfter, let s7 = item.sets7dAfter {
                                        Text(String(format: "7d total %.1f sets · %d%% fatigued after", s7, Int(fat.rounded())))
                                            .font(StrandFont.caption)
                                            .foregroundStyle(StrandPalette.textTertiary)
                                    }
                                }
                                Spacer()
                                if let sets = item.sets {
                                    Text(String(format: "%.1f sets", sets))
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                }
                                Text(lvl)
                                    .font(StrandFont.caption.weight(.bold))
                                    .foregroundStyle(col)
                                    .frame(width: 72, alignment: .trailing)
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-workout-body-impact")
            } else if !loaded {
                PFCard("Body impact & muscle load", icon: "figure.stand") {
                    ProgressView("Calculating muscle impact…")
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 12)
                }
            } else {
                PFCard("Body impact & muscle load", icon: "figure.stand") {
                    Text("No muscle impact breakdown available for this activity yet.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
    }
}

struct PFWorkoutRecoveryImpactCard: View {
    let activityID: String
    @State private var doc: PFWorkoutMusclesDoc?

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task(id: activityID) {
                let q = activityID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? activityID
                let res = await PFAPI.fetchDoc("api/workout-muscles?activity_id=\(q)")
                if let data = res.data {
                    doc = try? JSONDecoder().decode(PFWorkoutMusclesDoc.self, from: data)
                }
            }
            if let doc, doc.available, !doc.impact.isEmpty {
                let items = doc.impact.values.sorted { ($0.fatiguePctAfter ?? 0) > ($1.fatiguePctAfter ?? 0) }
                PFCard("Post-session muscle recovery status", icon: "heart.text.square") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(items.prefix(6)) { item in
                            let rec = item.recoveryPctAfter ?? max(0, 100 - (item.fatiguePctAfter ?? 0))
                            let col: Color = rec < 35 ? PFColor.critical : (rec < 70 ? PFColor.warning : PFColor.positive)
                            HStack {
                                Text(item.label ?? item.id)
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Spacer()
                                Text(String(format: "%d%% recovered", Int(rec.rounded())))
                                    .font(StrandFont.caption.weight(.bold))
                                    .foregroundStyle(col)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - M05: Running Analytics (Pa:Hr, GAP, Rep EF, Best Segments) & Exclude Toggle

struct PFWorkoutRunningAnalyticsDoc: Decodable {
    struct SteadyBlock: Decodable {
        let applicable: Bool?
        let reason: String?
        let paHrPct: Double?
        let ef: Double?
        let grade: String?
        let excludedNote: String?

        enum CodingKeys: String, CodingKey {
            case applicable, reason, ef, grade
            case paHrPct = "pa_hr_pct"
            case excludedNote = "excluded_note"
        }
    }
    struct GapSummary: Decodable {
        let available: Bool?
        let ngpSecPerKm: Double?
        let elevationGainM: Double?
        let elevationLossM: Double?

        enum CodingKeys: String, CodingKey {
            case available
            case ngpSecPerKm = "ngp_sec_per_km"
            case elevationGainM = "elevation_gain_m"
            case elevationLossM = "elevation_loss_m"
        }
    }
    struct BestSeg: Decodable, Identifiable {
        var id: String { label }
        let label: String
        let paceSecPerKm: Double?

        enum CodingKeys: String, CodingKey {
            case label
            case paceSecPerKm = "pace_sec_per_km"
        }
    }
    struct MechanicalLoad: Decodable {
        let available: Bool?
        let mechanicalLoad: Double?
        let cardioLoad: Double?
        let dominantLoad: String?
        let highImpactMin: Double?
        let series10s: [[Double]]?

        enum CodingKeys: String, CodingKey {
            case available
            case mechanicalLoad = "mechanical_load"
            case cardioLoad = "cardio_load"
            case dominantLoad = "dominant_load"
            case highImpactMin = "high_impact_min"
            case series10s = "series_10s"
        }
    }
    struct ExecutionVsPlan: Decodable {
        let available: Bool?
        let targetPaceStr: String?
        let actualPaceStr: String?
        let paceDeltaS: Int?
        let totalPrescribedRunKm: Double?

        enum CodingKeys: String, CodingKey {
            case available
            case targetPaceStr = "target_pace_str"
            case actualPaceStr = "actual_pace_str"
            case paceDeltaS = "pace_delta_s"
            case totalPrescribedRunKm = "total_prescribed_run_km"
        }
    }
    struct DriftPair: Decodable {
        let firstHalf: Double?
        let secondHalf: Double?
        let delta: Double?
        let unit: String?

        enum CodingKeys: String, CodingKey {
            case delta, unit
            case firstHalf = "first_half"
            case secondHalf = "second_half"
        }
    }
    struct NeuroDrift: Decodable {
        let available: Bool?
        let gctMs: DriftPair?
        let strideMm: DriftPair?
        let verticalRatioPct: DriftPair?
        let powerW: DriftPair?

        enum CodingKeys: String, CodingKey {
            case available
            case gctMs = "gct_ms"
            case strideMm = "stride_mm"
            case verticalRatioPct = "vertical_ratio_pct"
            case powerW = "power_w"
        }
    }
    struct FitFirstbeat: Decodable {
        let available: Bool?
        let epocLoad: Double?
        let staminaMinPct: Int?
        let neuromuscularDrift: NeuroDrift?

        enum CodingKeys: String, CodingKey {
            case available
            case epocLoad = "epoc_load"
            case staminaMinPct = "stamina_min_pct"
            case neuromuscularDrift = "neuromuscular_drift"
        }
    }
    struct AnalyticsBlock: Decodable {
        let steadyBlock: SteadyBlock?
        let gap: GapSummary?
        let bestSegments: [BestSeg]
        let mechanicalLoad: MechanicalLoad?
        let executionVsPlan: ExecutionVsPlan?
        let fitFirstbeat: FitFirstbeat?
        let garminSpikesRemoved: Int?

        enum CodingKeys: String, CodingKey {
            case gap
            case steadyBlock = "steady_block"
            case bestSegments = "best_segments"
            case mechanicalLoad = "mechanical_load"
            case executionVsPlan = "execution_vs_plan"
            case fitFirstbeat = "fit_firstbeat"
            case garminSpikesRemoved = "garmin_spikes_removed"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            steadyBlock = try c.decodeIfPresent(SteadyBlock.self, forKey: .steadyBlock)
            gap = try c.decodeIfPresent(GapSummary.self, forKey: .gap)
            bestSegments = (try? c.decode([BestSeg].self, forKey: .bestSegments)) ?? []
            mechanicalLoad = try? c.decodeIfPresent(MechanicalLoad.self, forKey: .mechanicalLoad)
            executionVsPlan = try? c.decodeIfPresent(ExecutionVsPlan.self, forKey: .executionVsPlan)
            fitFirstbeat = try? c.decodeIfPresent(FitFirstbeat.self, forKey: .fitFirstbeat)
            garminSpikesRemoved = try? c.decodeIfPresent(Int.self, forKey: .garminSpikesRemoved)
        }
    }
    let analytics: AnalyticsBlock?
}

struct PFWorkoutRunningAnalyticsCard: View {
    let activityID: String
    var compactSummaryOnly: Bool = false
    @State private var doc: PFWorkoutRunningAnalyticsDoc?

    private func loadBarRow(_ label: String, value: Double, maxVal: Double = 100, color: Color, suffix: String = "/100") -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.textSecondary)
                Spacer()
                Text("\(Int(value.rounded()))\(suffix)").font(StrandFont.caption.weight(.bold)).foregroundStyle(color)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(StrandPalette.hairline.opacity(0.4))
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(color)
                        .frame(width: max(6, geo.size.width * CGFloat(min(1.0, max(0.0, value / maxVal)))))
                }
            }
            .frame(height: 8)
        }
    }

    @ViewBuilder
    private func motionSparkline(_ series: [[Double]]) -> some View {
        let pts = series.compactMap { $0.count >= 2 ? ($0[0], $0[1]) : nil }
        if pts.count >= 6 {
            let maxY = max(0.7, pts.map(\.1).max() ?? 1.0)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("WHOOP 3-axis motion intensity (work vs rest)")
                        .font(StrandFont.caption.weight(.semibold))
                        .foregroundStyle(StrandPalette.textSecondary)
                    Spacer()
                    Text("1-Hz jerk")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
                Canvas { ctx, size in
                    let w = size.width
                    let h = size.height
                    let barW = max(1.5, w / CGFloat(pts.count))
                    for (idx, p) in pts.enumerated() {
                        let norm = CGFloat(min(1.0, p.1 / maxY))
                        let bh = max(2, norm * (h - 4))
                        let x = CGFloat(idx) * barW
                        let col: Color = p.1 >= 0.50 ? PFColor.critical : (p.1 >= 0.22 ? PFColor.sky : PFColor.positive.opacity(0.55))
                        let rect = CGRect(x: x, y: h - bh, width: max(1.0, barW - 0.8), height: bh)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(col))
                    }
                }
                .frame(height: 68)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
        }
    }

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task(id: activityID) {
                let q = activityID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? activityID
                let res = await PFAPI.fetchDoc("api/workout-charts?activity_id=\(q)")
                if let data = res.data, let parsed = try? JSONDecoder().decode(PFWorkoutRunningAnalyticsDoc.self, from: data) {
                    doc = parsed
                }
            }
            if let a = doc?.analytics, (a.steadyBlock != nil || a.gap != nil || !a.bestSegments.isEmpty || a.mechanicalLoad?.available == true || a.fitFirstbeat?.available == true || a.executionVsPlan?.available == true) {
                PFCard(compactSummaryOnly ? "Workout load & execution" : "Multi-sensor analytics & load", icon: "waveform.path.ecg") {
                    VStack(alignment: .leading, spacing: 10) {
                        if let mech = a.mechanicalLoad, mech.available == true {
                            VStack(alignment: .leading, spacing: 8) {
                                if let ml = mech.mechanicalLoad {
                                    loadBarRow("Mechanical / Muscular Load (WHOOP 3-axis)", value: ml, color: PFColor.warning)
                                }
                                if let cl = mech.cardioLoad {
                                    loadBarRow("Cardiovascular Load", value: cl, color: PFColor.sky)
                                }
                            }
                            HStack(spacing: 8) {
                                if let epoc = a.fitFirstbeat?.epocLoad {
                                    metricPill("Firstbeat EPOC", value: String(format: "%.0f", epoc), color: PFColor.positive)
                                }
                                if let hi = mech.highImpactMin, hi > 0 {
                                    metricPill("High Impact", value: String(format: "%.0f min", hi), color: PFColor.warning)
                                }
                                if let stam = a.fitFirstbeat?.staminaMinPct {
                                    metricPill("Min Stamina", value: "\(stam)%", color: PFColor.sky)
                                }
                            }
                            if !compactSummaryOnly, let s10 = mech.series10s {
                                motionSparkline(s10)
                            }
                        } else if let epoc = a.fitFirstbeat?.epocLoad {
                            HStack(spacing: 8) {
                                metricPill("Firstbeat EPOC", value: String(format: "%.0f", epoc), color: PFColor.positive)
                                if let stam = a.fitFirstbeat?.staminaMinPct {
                                    metricPill("Min Stamina", value: "\(stam)%", color: PFColor.sky)
                                }
                            }
                        }

                        if let ex = a.executionVsPlan, let act = ex.actualPaceStr, let tgt = ex.targetPaceStr {
                            let d = ex.paceDeltaS ?? 0
                            let tag = d < 0 ? "\(abs(d))s/km faster" : (d == 0 ? "On target" : "+\(d)s/km")
                            HStack {
                                Text("Pace vs plan").font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.textSecondary)
                                Spacer()
                                Text("\(act) vs \(tgt) · \(tag)")
                                    .font(StrandFont.caption.weight(.bold))
                                    .foregroundStyle(d <= 0 ? PFColor.positive : PFColor.warning)
                            }
                        }

                        if !compactSummaryOnly, let drift = a.fitFirstbeat?.neuromuscularDrift, drift.available == true {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Neuromuscular fatigue drift (1st → 2nd half)")
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textSecondary)
                                HStack(spacing: 8) {
                                    if let g = drift.gctMs, let f = g.firstHalf, let s = g.secondHalf {
                                        metricPill("GCT", value: "\(Int(f))→\(Int(s))ms", color: (g.delta ?? 0) <= 3 ? PFColor.positive : PFColor.warning)
                                    }
                                    if let st = drift.strideMm, let f = st.firstHalf, let s = st.secondHalf {
                                        metricPill("Stride", value: String(format: "%.2f→%.2fm", f / 1000, s / 1000), color: (st.delta ?? 0) >= -20 ? PFColor.positive : PFColor.warning)
                                    }
                                    if let pw = drift.powerW, let f = pw.firstHalf, let s = pw.secondHalf {
                                        metricPill("Power", value: "\(Int(f))→\(Int(s))W", color: PFColor.sky)
                                    }
                                }
                            }
                        }

                        if !compactSummaryOnly, let spikes = a.garminSpikesRemoved, spikes > 0 {
                            Text("Cleaned \(spikes) Garmin optical wrist-HR spikes via WHOOP cross-check.")
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }

                        if !compactSummaryOnly, let sb = a.steadyBlock {
                            HStack(spacing: 12) {
                                if let pahr = sb.paHrPct {
                                    metricPill("Steady Pa:Hr", value: String(format: "%.1f%%", pahr), color: pahr <= 5 ? PFColor.positive : PFColor.warning)
                                }
                                if let ef = sb.ef {
                                    metricPill("Efficiency (EF)", value: String(format: "%.2f", ef), color: PFColor.sky)
                                }
                            }
                            if let note = sb.excludedNote, !note.isEmpty {
                                Text(note).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                            } else if sb.applicable == false, let reason = sb.reason, !reason.isEmpty {
                                Text(reason).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        if !compactSummaryOnly {
                            if let gap = a.gap, let gSec = gap.ngpSecPerKm {
                                HStack {
                                    Text("Grade-Adjusted Pace (NGP)").font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                                    Spacer()
                                    Text(fmtPaceSec(gSec)).font(StrandFont.caption.weight(.bold)).foregroundStyle(PFColor.positive)
                                }
                            }

                            if !a.bestSegments.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(a.bestSegments) { seg in
                                            if let p = seg.paceSecPerKm {
                                                VStack(spacing: 2) {
                                                    Text(seg.label).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                                                    Text(fmtPaceSec(p)).font(StrandFont.caption.weight(.bold)).foregroundStyle(StrandPalette.textPrimary)
                                                }
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.35)))
                                            }
                                        }
                                    }
                                }
                            }

                        }
                    }
                }
                .accessibilityIdentifier("pf-workout-running-analytics")
            }
        }
    }

    private func fmtPaceSec(_ sec: Double) -> String {
        let s = max(0, Int(sec.rounded()))
        return String(format: "%d:%02d/km", s / 60, s % 60)
    }

    private func metricPill(_ title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            Text(value).font(StrandFont.headline).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.35)))
    }
}

// MARK: - M05: Shoe & Gear Rotation (GET/POST api/gear)

struct PFGearDoc: Decodable {
    struct Shoe: Decodable, Identifiable {
        let id: String
        let name: String
        let role: String?
        let km: Double?
        let totalKm: Double?
        let maxKm: Double?
        let autoRunKm: Double?

        enum CodingKeys: String, CodingKey {
            case id, name, role, km
            case totalKm = "total_km"
            case maxKm = "max_km"
            case autoRunKm = "auto_run_km"
        }
    }
    let shoes: [Shoe]
}

struct PFGearRotationCard: View {
    @State private var shoes: [PFGearDoc.Shoe] = []
    @State private var newName = ""
    @State private var newKm = ""
    @State private var isSaving = false

    var body: some View {
        PFCard("Shoe & gear rotation", icon: "shoeprints.fill") {
            VStack(alignment: .leading, spacing: 10) {
                if shoes.isEmpty {
                    Text("No shoes tracked yet — add your daily trainer or race shoe below.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                } else {
                    ForEach(shoes) { shoe in
                        let km = shoe.totalKm ?? shoe.km ?? 0
                        let maxKm = shoe.maxKm ?? 600
                        let pct = min(1.0, max(0.0, km / max(1, maxKm)))
                        let col: Color = pct >= 0.85 ? PFColor.critical : (pct >= 0.65 ? PFColor.warning : PFColor.positive)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(shoe.name).font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
                                Spacer()
                                Text("\(Int(km.rounded()))/\(Int(maxKm.rounded())) km")
                                    .font(StrandFont.caption.weight(.bold))
                                    .foregroundStyle(col)
                                Button("+10k") {
                                    Task { await postGear(["action": "add_km", "id": shoe.id, "delta_km": 10]) }
                                }
                                .font(StrandFont.caption.weight(.semibold))
                                .buttonStyle(.bordered)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(StrandPalette.hairline)
                                    Capsule().fill(col).frame(width: max(4, geo.size.width * CGFloat(pct)))
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                }

                HStack(spacing: 8) {
                    TextField("Add shoe (e.g. Alphafly 3)", text: $newName)
                        .textFieldStyle(.roundedBorder)
                    TextField("km", text: $newKm)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 64)
                    Button("Add") {
                        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty else { return }
                        let km = Double(newKm) ?? 0
                        Task {
                            await postGear(["action": "add", "name": name, "km": km])
                            newName = ""
                            newKm = ""
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSaving)
                }
            }
        }
        .accessibilityIdentifier("pf-gear-rotation-card")
        .task { await loadGear() }
    }

    private func loadGear() async {
        let res = await PFAPI.fetchDoc("api/gear")
        if let data = res.data, let parsed = try? JSONDecoder().decode(PFGearDoc.self, from: data) {
            shoes = parsed.shoes
        }
    }

    private func postGear(_ body: [String: Any]) async {
        isSaving = true
        defer { isSaving = false }
        _ = try? await SelfHostedPushClient.paceForgePostReturningStatus("api/gear", body: body)
        await loadGear()
    }
}
#endif
