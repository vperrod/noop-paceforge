#if os(iOS)
import SwiftUI
import Charts
import StrandDesign

// MARK: - Athlete: the last chip of Train
//
// The athlete's profile card, then seven sections that stay closed until tapped: My metrics (the tiles with their change over four weeks),
// Race predictions, Heart-rate zones, Strengths and focus (with the row to the full "Where you stand" scorecard), Fitness, fatigue and
// form, Load and recovery warnings and Personal records. A tile (or a row's link) opens a detail sheet: the history chart, what the
// number is and where its norms are. Everything is made from the PaceForge snapshot (`PFAthleteBuild`), so this screen reads no document of its own.
// NOOP's strap scores are not here; every tile names the system it comes from.
//
// Built small on purpose (builds 465 to 478): the tiles sit in a LazyVGrid, a sparkline is a Canvas (no GeometryReader or ViewThatFits),
// nothing here reads a live strap value, and only this one screen is mounted for the tab.

/// The Athlete chip of Train: the profile card, then the sections. "Your numbers" (the athlete figures and pace bands) is on the Running chip.
struct AthleteHostView: View {
    @EnvironmentObject private var profile: ProfileStore

    var body: some View {
        ScreenScaffold(title: "Athlete", subtitle: "Your profile, your numbers and what to work on.",
                       onRefresh: { await PFUnified.model.refresh() }, lazy: true, topBackground: liquidScaffoldSky()) {
            AthleteColumn(maxHr: profile.hrMaxOverride > 0 ? profile.hrMaxOverride : nil, avatar: profile.avatarImageData)
        }
    }
}

/// The Running chip of Train: the race predictions and heart-rate zones cards of the Athlete screen (each opens its detail page), and a
/// row to Workouts for the runs themselves. Reads the same snapshot as Athlete; nothing new is fetched.
struct TrainRunningChip: View {
    @EnvironmentObject private var profile: ProfileStore

    var body: some View {
        let maxHr: Int? = profile.hrMaxOverride > 0 ? profile.hrMaxOverride : nil
        PFSnapshotHost(content: { snapshot in
            AnyView(TrainRunningContent(athlete: PFAthleteBuild.make(snapshot, maxHr: maxHr), snapshot: snapshot))
        })
        .containerIdentifier("train-chip-content-running")
        // The numbers card draws nothing until the panels store has its document.
        .task { await PFCoachPanelsStore.shared.refreshIfStale() }
    }
}

private struct TrainRunningContent: View {
    let athlete: PFAthlete
    let snapshot: PFSnapshot
    @State private var sheet: AthleteSheet?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if athlete.runTimes.isEmpty && athlete.predictions == nil && athlete.zones == nil && athlete.tile("vo2max") == nil && athlete.tile("lt_pace") == nil {
                PFCard("Nothing here yet", icon: "figure.run") {
                    PFParagraph("Race predictions and heart-rate zones appear here once PaceForge has synced your watch.")
                }
            }
            if !athlete.runTimes.isEmpty {
                AthleteRunTimes(times: athlete.runTimes) { time in
                    if let id = time.standingId { sheet = .standing(id) }
                }
            }
            if let predictions = athlete.predictions {
                AthletePredictionsCard(predictions: predictions) { sheet = .predictions }
            }
            runTiles
            if let zones = athlete.zones {
                AthleteZonesCard(zones: zones) { sheet = .zones }
            }
            PFGearRotationCard()
            // The running goal (the server judges only a road-race goal), moved here from the HYROX chip.
            if let goal = snapshot.insights.goalPrognosis {
                PFRunningGoalCard(goal: goal).accessibilityIdentifier("train-running-goal")
            } else {
                PFCard("Road race goal", icon: "target") {
                    PFParagraph("Choose a road race to compare your goal with a running forecast. HYROX has its own race estimates.")
                }
                .accessibilityIdentifier("train-running-goal")
            }
            PFNumbersCard()
            PFRecentRunsCard(snapshot: snapshot)
            PFTreadmillPacesRow(snapshot: snapshot)
            IndexSection("Runs") {
                IndexRow("Workouts", "figure.run", TabRoute.workouts, id: "train-running-workouts")
            }
        }
        .sheet(item: $sheet) { sheetContent($0) }
    }

    /// VO2 max and the threshold: the same tiles as Athlete, each opening its detail sheet.
    @ViewBuilder private var runTiles: some View {
        let tiles = athlete.tiles.filter { ["vo2max", "lt_pace"].contains($0.id) }
        if !tiles.isEmpty {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(tiles) { tile in
                    Button { sheet = .tile(tile.id) } label: { AthleteTile(tile: tile) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("train-running-tile-\(tile.id)")
                }
            }
            .containerIdentifier("train-running-tiles")
        }
    }

    @ViewBuilder private func sheetContent(_ sheet: AthleteSheet) -> some View {
        switch sheet {
        case .tile(let id):
            if let tile = athlete.tile(id) { AthleteMetricSheet(tile: tile, standing: snapshot.standing) }
        case .predictions:
            if let predictions = athlete.predictions { AthletePredictionsSheet(predictions: predictions) }
        case .zones:
            if let zones = athlete.zones { AthleteZonesSheet(zones: zones) }
        case .standing(let id):
            if let metric = snapshot.standing?.metric(id) {
                PFStandingMetricSheet(metric: metric, plan: snapshot.standing?.plan(metric.planId))
            }
        default:
            EmptyView()
        }
    }
}

/// The FTP card at the top of Train > Bike: the figure on file (or the estimate from rides) with its date and source, and the 20-minute
/// test: how it works and the FTP detail (estimate, Garmin and in use, the best 20 minutes, the re-test date) behind it.
struct TrainFtpCard: View {
    let snapshot: PFSnapshot
    @Environment(\.pfOpenInsight) private var openInsight
    @State private var showTile = false

    private var tile: PFAthleteMetric? { PFAthleteBuild.make(snapshot, maxHr: nil).tile("ftp") }
    private var power: PFPowerMetric? { snapshot.insightsV2?.item(PFInsightID.powerCurve)?.power }

    var body: some View {
        PFCard("FTP", icon: "bolt.fill") {
            VStack(alignment: .leading, spacing: 12) {
                figure
                Divider().overlay(StrandPalette.hairline)
                test
            }
        }
        .containerIdentifier("train-bike-ftp")
        .sheet(isPresented: $showTile) {
            if let tile { AthleteMetricSheet(tile: tile, standing: snapshot.standing) }
        }
    }

    @ViewBuilder private var figure: some View {
        if let tile {
            Button { showTile = true } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(tile.valueText).font(LookFont.numeral(28)).foregroundStyle(NoopLook.textPrimary)
                    Text(tile.unit).font(LookFont.text(13, weight: .semibold)).foregroundStyle(NoopLook.textTertiary)
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 4) {
                        PFSourceTag(source: tile.source)
                        if let asOf = tile.asOf {
                            Text("since \(PFFormat.shortDate(asOf))").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                        }
                    }
                    Image(systemName: "chevron.right").font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.textTertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("train-bike-ftp-value")
        } else {
            PFParagraph("No FTP on file yet. PaceForge estimates one from a ride with a hard 20-minute effort.")
        }
    }

    @ViewBuilder private var test: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("20-minute test").font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
                if power?.retestDue == true { PFChip(text: "FTP test due", color: PFColor.warning) }
            }
            PFParagraph("After a warm-up, ride 20 minutes as hard as you can hold evenly, on the flat or a steady climb.")
            PFParagraph("PaceForge reads the best 20 minutes from the ride and sets FTP at about 95 % of that power.")
            if snapshot.insightsV2?.item(PFInsightID.powerCurve) != nil {
                Button { openInsight(PFInsightID.powerCurve) } label: {
                    HStack(spacing: 6) {
                        Text("Best 20 minutes and re-test date").font(StrandFont.caption.weight(.semibold))
                        Image(systemName: "chevron.right").font(StrandFont.scaled(12, weight: .semibold))
                    }
                    .foregroundStyle(StrandPalette.accent)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("train-bike-ftp-test")
            }
        }
    }
}

/// The PaceForge snapshot around the screen: the lock, the load states and the offline banner.
private struct AthleteColumn: View {
    let maxHr: Int?
    let avatar: Data?

    var body: some View {
        PFSnapshotHost(content: { snapshot in
            AnyView(UnifiedChipMount(host: "athlete", name: "main", content: AnyView(
                // Fitness, fatigue and form and the load warnings sit between the findings and the records; Coach > Insights > Deep dives
                // keeps them too.
                AthleteScreen(athlete: PFAthleteBuild.make(snapshot, maxHr: maxHr), standing: snapshot.standing, avatar: avatar,
                              load: AnyView(PFInsightsView(snapshot: snapshot, includesOverview: false, loadOnly: true)))
            )))
        })
        .containerIdentifier("athlete-host")
    }
}

/// What a tap on the screen opens.
private enum AthleteSheet: Identifiable {
    case tile(String)
    case standing(String)
    case plan(String)
    case hyrox
    case predictions
    case zones

    var id: String {
        switch self {
        case .tile(let id): return "tile-\(id)"
        case .standing(let id): return "standing-\(id)"
        case .plan(let id): return "plan-\(id)"
        case .hyrox: return "hyrox"
        case .predictions: return "predictions"
        case .zones: return "zones"
        }
    }
}

private enum AthleteLook {
    static func symbol(_ direction: PFAthleteChange.Direction) -> String {
        switch direction {
        case .up: return "arrowtriangle.up.fill"
        case .down: return "arrowtriangle.down.fill"
        case .flat: return "minus"
        }
    }

    /// Green when the move is toward better, amber when away from it, grey when flat or when the metric has no better side.
    static func tone(_ change: PFAthleteChange) -> Color {
        guard let favourable = change.isFavourable else { return NoopLook.textTertiary }
        return favourable ? NoopLook.trendUp : NoopLook.trendDown
    }

    static var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous)
    }
}

// MARK: - The screen

private struct AthleteScreen: View {
    let athlete: PFAthlete
    let standing: PFStanding?
    let avatar: Data?
    /// The Fitness, fatigue and form and warnings sections, which need the snapshot and not the athlete.
    let load: AnyView
    @State private var sheet: AthleteSheet?
    @ObservedObject private var hyroxStore = PFHyroxStore.shared
    @Environment(\.pfOpenStanding) private var openStanding

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            AthleteHeader(athlete: athlete, avatar: avatar)
            if athlete.isEmpty {
                PFCard("Nothing here yet", icon: "person.crop.circle") {
                    PFParagraph("Your numbers appear here once PaceForge has synced your watch and your scale.")
                }
                .accessibilityIdentifier("athlete-empty")
            } else {
                metrics
                predictionsSection
                zonesSection
                findings
            }
            load
            if !athlete.isEmpty { recordsCard }
        }
        .sheet(item: $sheet) { sheetContent($0) }
        .task { await hyroxStore.refreshIfStale() }
    }

    // MARK: Metrics

    /// "VO2max 52.9 · LT 4:27/km · FTP 250 W": the three figures the others hang off, when the tiles have them.
    private var metricsIntro: String? {
        var parts: [String] = []
        if let tile = athlete.tile("vo2max"), tile.value != nil { parts.append("VO2max " + tile.valueText) }
        if let tile = athlete.tile("lt_pace"), tile.value != nil { parts.append("LT " + tile.valueText + tile.unit) }
        if let tile = athlete.tile("ftp"), tile.value != nil { parts.append("FTP " + tile.valueText + " " + tile.unit) }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }

    @ViewBuilder private var metrics: some View {
        if !athlete.tiles.isEmpty || !athlete.runTimes.isEmpty || athlete.hasHyrox {
            PFDisclosure(title: "My metrics", intro: metricsIntro, startsOpen: false, nested: false, id: "athlete-metrics") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Spacer(minLength: 8)
                        Text("Change").font(LookFont.text(11, weight: .medium)).foregroundStyle(NoopLook.textTertiary)
                    }
                    if !athlete.tiles.isEmpty {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(athlete.tiles) { tile in
                                Button { sheet = .tile(tile.id) } label: { AthleteTile(tile: tile) }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("athlete-tile-\(tile.id)")
                            }
                        }
                    }
                    if !athlete.runTimes.isEmpty {
                        AthleteRunTimes(times: athlete.runTimes) { time in
                            if let id = time.standingId { sheet = .standing(id) }
                        }
                    }
                    if athlete.hasHyrox {
                        Button { sheet = .hyrox } label: { AthleteHyroxTile(races: athlete.hyroxRaces, best: athlete.hyroxBest) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("athlete-hyrox")
                    }
                }
                .containerIdentifier("athlete-metrics-content")
            }
        }
    }

    // MARK: Predictions and zones

    @ViewBuilder private var predictionsSection: some View {
        if let predictions = athlete.predictions {
            PFDisclosure(title: "Race predictions",
                         intro: predictions.garmin.prefix(2).map { $0.label + " " + $0.text }.joined(separator: " \u{00B7} "),
                         startsOpen: false, nested: false, id: "athlete-predictions-section") {
                AthletePredictionsCard(predictions: predictions, showsTitle: false) { sheet = .predictions }
            }
        }
    }

    /// "Z2 113-131 · Z4 150-168": the two zones the easy and hard work are set by.
    @ViewBuilder private var zonesSection: some View {
        if let zones = athlete.zones {
            PFDisclosure(title: "Heart-rate zones",
                         intro: zones.zones.filter { $0.zone == 2 || $0.zone == 4 }
                             .map { "Z\($0.zone) \($0.low)\u{2013}\($0.high)" }.joined(separator: " \u{00B7} "),
                         startsOpen: false, nested: false, id: "athlete-zones-section") {
                AthleteZonesCard(zones: zones, showsTitle: false) { sheet = .zones }
            }
        }
    }

    // MARK: Records

    @ViewBuilder private var recordsCard: some View {
        if !athlete.records.isEmpty {
            PFDisclosure(title: "Personal records", intro: "Your best efforts", startsOpen: false, nested: false,
                         id: "athlete-records-section") {
                AthleteRecordsCard(records: athlete.records)
            }
        }
    }

    // MARK: Strengths, weaknesses, areas

    private var areaRows: [PFAthleteFinding] {
        athlete.areas + PFAthleteBuild.hyroxAreas(plan: hyroxStore.plan, results: hyroxStore.results)
    }

    /// "Strongest VO2max · focus strength sessions".
    private var findingsIntro: String? {
        var parts: [String] = []
        if let strongest = athlete.strengths.first { parts.append("Strongest " + strongest.title) }
        if let focus = areaRows.first { parts.append("focus " + focus.title) }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }

    @ViewBuilder private var findings: some View {
        if athlete.hasFindings || !areaRows.isEmpty || athlete.scorecardLine != nil {
            PFDisclosure(title: "Strengths and focus", intro: findingsIntro, startsOpen: false, nested: false,
                         id: "athlete-findings-section") {
                VStack(alignment: .leading, spacing: 16) {
                    group("Strengths", rows: athlete.strengths)
                    group("Weaknesses", rows: athlete.weaknesses)
                    group("Areas to work on", rows: areaRows)
                    scorecardRow
                }
            }
        }
    }

    @ViewBuilder private func group(_ title: String, rows: [PFAthleteFinding]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).strandOverline().padding(.bottom, 4)
                ForEach(rows) { row in
                    AthleteFindingRow(finding: row, onOpen: { open($0) }, onPlan: { sheet = .plan($0) })
                    if row.id != rows.last?.id { Divider().overlay(StrandPalette.hairline) }
                }
            }
            .containerIdentifier("athlete-group-\(rows[0].group.rawValue)")
        }
    }

    /// A row's link: the tile of the same metric when there is one, else its Standing sheet.
    private func open(_ finding: PFAthleteFinding) {
        if let id = finding.standingId, let tile = athlete.tiles.first(where: { $0.standingId == id }) {
            sheet = .tile(tile.id)
        } else if let id = finding.standingId {
            sheet = .standing(id)
        } else if let id = finding.tileId {
            sheet = .tile(id)
        }
    }

    // MARK: Scorecard

    @ViewBuilder private var scorecardRow: some View {
        if let line = athlete.scorecardLine {
            Button { openStanding() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(NoopLook.textSecondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Full scorecard").lookCaps(12.5).foregroundStyle(NoopLook.textPrimary)
                        Text(line).font(LookFont.text(12, weight: .medium)).foregroundStyle(NoopLook.textTertiary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NoopLook.textTertiary)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .background(AthleteLook.cardShape.fill(NoopLook.card))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("athlete-scorecard")
        }
    }

    // MARK: Sheets

    @ViewBuilder private func sheetContent(_ sheet: AthleteSheet) -> some View {
        switch sheet {
        case .tile(let id):
            if let tile = athlete.tile(id) {
                AthleteMetricSheet(tile: tile, standing: standing)
            }
        case .standing(let id):
            if let metric = standing?.metric(id) {
                PFStandingMetricSheet(metric: metric, plan: standing?.plan(metric.planId))
            }
        case .plan(let id):
            if let plan = standing?.plan(id) {
                PFStandingPlanSheet(plan: plan)
            }
        case .hyrox:
            PFHyroxSheet()
        case .predictions:
            if let predictions = athlete.predictions {
                AthletePredictionsSheet(predictions: predictions)
            }
        case .zones:
            if let zones = athlete.zones {
                AthleteZonesSheet(zones: zones)
            }
        }
    }
}

// MARK: - Header

private struct AthleteHeader: View {
    let athlete: PFAthlete
    let avatar: Data?
    private let hiding = PFHiding()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ProfileAvatarView(imageData: avatar, size: 56)
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Athlete profile").lookCaps(11).foregroundStyle(NoopLook.textTertiary)
                    if let title = athlete.goalTitle {
                        Text(title)
                            .font(StrandFont.rounded(22))
                            .foregroundStyle(NoopLook.textPrimary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        if let line = athlete.goalLine {
                            Text(line).font(LookFont.text(13, weight: .medium)).foregroundStyle(NoopLook.textSecondary).lineLimit(1)
                        }
                    } else {
                        Text("No event set")
                            .font(StrandFont.rounded(22))
                            .foregroundStyle(NoopLook.textTertiary)
                    }
                }
                Spacer(minLength: 0)
            }
            factRow(profileFacts)
            factRow(figureFacts)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AthleteLook.cardShape.fill(NoopLook.card))
        .containerIdentifier("athlete-header")
    }

    /// Age, height, weight and max HR. Resting HR, FTP, threshold pace and LT heart rate are in My metrics, once.
    private var profileFacts: [PFAthleteFact] {
        athlete.facts.filter { ["Age", "Height", "Weight", "Max HR"].contains($0.label) }
    }

    /// VO2max and the training status, from the same tiles My metrics shows.
    private var figureFacts: [PFAthleteFact] {
        var out: [PFAthleteFact] = []
        if let tile = athlete.tile("vo2max") { out.append(PFAthleteFact(label: "VO2max", text: tile.valueText)) }
        if let tile = athlete.tile("training_status") { out.append(PFAthleteFact(label: "Training status", text: tile.valueText)) }
        return out
    }

    private func factRow(_ facts: [PFAthleteFact]) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(facts) { fact in
                VStack(alignment: .leading, spacing: 2) {
                    Text(fact.hidesWithBody ? hiding.shown(fact.text, .body) : fact.text)
                        .font(LookFont.numeral(18))
                        .foregroundStyle(fact.text == "\u{2014}" ? NoopLook.textTertiary : NoopLook.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(fact.label).lookCaps(10, weight: .semibold).foregroundStyle(NoopLook.textTertiary).lineLimit(1)
                    if let note = fact.note {
                        Text(note).font(LookFont.text(10, weight: .medium)).foregroundStyle(NoopLook.textTertiary).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - Tiles

private struct AthleteTile: View {
    let tile: PFAthleteMetric
    private let hiding = PFHiding()

    private var isHidden: Bool { tile.hidesWithBody && hiding.hides(.body) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tile.label)
                .lookCaps(10.5, weight: .semibold)
                .foregroundStyle(NoopLook.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(isHidden ? PFRedact.placeholder : tile.valueText)
                    .font(LookFont.numeral(24))
                    .foregroundStyle(NoopLook.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !isHidden && !tile.unit.isEmpty {
                    Text(tile.unit)
                        .font(LookFont.text(12, weight: .semibold))
                        .foregroundStyle(NoopLook.textTertiary)
                        .lineLimit(1)
                }
            }
            changeLine
            Spacer(minLength: 0)
            if tile.sparkValues.count >= 2 && !isHidden {
                AthleteSparkline(values: tile.sparkValues, color: PFColor.sky)
            } else if let secondary = tile.secondary, !isHidden {
                Text(secondary)
                    .font(LookFont.text(11, weight: .medium))
                    .foregroundStyle(NoopLook.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 24, alignment: .bottomLeading)
            } else {
                Color.clear.frame(height: 24)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
        .background(AthleteLook.cardShape.fill(NoopLook.card))
        .contentShape(Rectangle())
    }

    @ViewBuilder private var changeLine: some View {
        if let change = tile.change, !isHidden {
            HStack(spacing: 4) {
                Image(systemName: AthleteLook.symbol(change.direction))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(AthleteLook.tone(change))
                Text(tile.changeText ?? "")
                    .font(LookFont.text(11, weight: .medium))
                    .foregroundStyle(NoopLook.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        } else {
            Text(isHidden ? " " : (tile.datedText ?? "no change history yet"))
                .font(LookFont.text(11, weight: .medium))
                .foregroundStyle(NoopLook.textTertiary)
                .lineLimit(1)
        }
    }
}

/// A line over a few values. A Canvas, not the shared Sparkline: that one measures itself with a GeometryReader and a dozen of them
/// in a grid is what the stall notes above warn about.
private struct AthleteSparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard values.count >= 2, let low = values.min(), let high = values.max() else { return }
            let step = size.width / CGFloat(values.count - 1)
            var path = Path()
            for (index, value) in values.enumerated() {
                let fraction: Double = high > low ? (value - low) / (high - low) : 0.5
                let point = CGPoint(x: CGFloat(index) * step, y: size.height - CGFloat(fraction) * size.height)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 24)
        .accessibilityHidden(true)
    }
}

// MARK: - Running times and HYROX

private struct AthleteRunTimes: View {
    let times: [PFAthleteRunTime]
    let onTap: (PFAthleteRunTime) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recorded runs").lookCaps(12, weight: .semibold).foregroundStyle(StrandPalette.accent)
            Text("Fastest efforts near each distance in the last 400 days.")
                .font(StrandFont.subhead).foregroundStyle(NoopLook.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(times) { time in
                Divider().overlay(StrandPalette.hairline)
                Button { onTap(time) } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(time.label).font(StrandFont.body.weight(.semibold))
                            Spacer()
                            Text(time.text).font(LookFont.numeral(21))
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        if let detail = time.effortDetail {
                            Text(detail).font(StrandFont.subhead).foregroundStyle(NoopLook.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(time.standingId == nil)
                .accessibilityIdentifier("athlete-run-\(time.id)")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AthleteLook.cardShape.fill(NoopLook.card))
    }
}

private struct AthleteHyroxTile: View {
    let races: [PFHyroxRaceRow]
    let best: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("HYROX").lookCaps(10.5, weight: .semibold).foregroundStyle(NoopLook.textTertiary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NoopLook.textTertiary)
            }
            Text(best.map { "Best race \($0)" } ?? "\(races.count) races on file")
                .font(LookFont.numeral(20))
                .foregroundStyle(NoopLook.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("Next race, your plan, results and where your time is")
                .font(LookFont.text(11, weight: .medium))
                .foregroundStyle(NoopLook.textTertiary)
                .lineLimit(2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AthleteLook.cardShape.fill(NoopLook.card))
        .contentShape(Rectangle())
    }
}

// MARK: - A strength, weakness or area

private struct AthleteFindingRow: View {
    let finding: PFAthleteFinding
    let onOpen: (PFAthleteFinding) -> Void
    let onPlan: (String) -> Void
    @State private var isOpen = false
    private let hiding = PFHiding()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.easeOut(duration: 0.2)) { isOpen.toggle() } } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(finding.title)
                            .font(LookFont.text(15, weight: .semibold))
                            .foregroundStyle(NoopLook.textPrimary)
                            .lineLimit(1)
                        Text(hiding.text(finding.evidence))
                            .font(LookFont.text(12.5, weight: .medium))
                            .foregroundStyle(NoopLook.textTertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if let tag = finding.tag {
                        PFChip(text: tag, color: NoopLook.textTertiary)
                    } else if finding.band != nil {
                        Circle().fill(PFBandColor.color(for: finding.band)).frame(width: 10, height: 10)
                    }
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NoopLook.textTertiary)
                }
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("athlete-finding-\(finding.id)")
            if isOpen { why }
        }
    }

    @ViewBuilder private var why: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let rule = finding.ruleWhy {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Rule").strandOverline()
                    PFParagraph(rule)
                }
            }
            if let coach = finding.coachWhy {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Coach").strandOverline()
                    PFParagraph(coach)
                }
            }
            HStack(spacing: 10) {
                if finding.standingId != nil || finding.tileId != nil {
                    Button { onOpen(finding) } label: { Label("Open the number", systemImage: "chart.line.uptrend.xyaxis") }
                        .buttonStyle(.bordered)
                        .tint(StrandPalette.accent)
                        .accessibilityIdentifier("athlete-open-\(finding.id)")
                }
                if let plan = finding.planId {
                    Button { onPlan(plan) } label: { Label("See the plan", systemImage: "list.bullet.clipboard") }
                        .buttonStyle(.bordered)
                        .tint(StrandPalette.accent)
                        .accessibilityIdentifier("athlete-plan-\(finding.id)")
                }
            }
        }
        .padding(.bottom, 12)
    }
}

// MARK: - Metric detail

private enum AthleteSpan: Int, CaseIterable, Identifiable {
    case month = 28
    case quarter = 84
    case year = 365

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .month: return "4 weeks"
        case .quarter: return "12 weeks"
        case .year: return "1 year"
        }
    }
}

private struct AthleteMetricSheet: View {
    let tile: PFAthleteMetric
    let standing: PFStanding?
    @Environment(\.dismiss) private var dismiss
    @State private var span: AthleteSpan?
    @State private var showStanding = false
    @State private var showPlan = false
    private let hiding = PFHiding()

    private var isHidden: Bool { tile.hidesWithBody && hiding.hides(.body) }

    private var standingMetric: PFStandingMetric? { tile.standingId.flatMap { standing?.metric($0) } }

    private var coverageDays: Int {
        guard let first = tile.series.first, let last = tile.series.last else { return 0 }
        return PFFormat.daysBetween(first.date, last.date)
    }

    /// The ranges the history is long enough to fill: 4 weeks always, 12 weeks and 1 year once it reaches past 4 and 12 weeks.
    private var spans: [AthleteSpan] {
        AthleteSpan.allCases.filter { option in
            switch option {
            case .month: return true
            case .quarter: return coverageDays > AthleteSpan.month.rawValue
            case .year: return coverageDays > AthleteSpan.quarter.rawValue
            }
        }
    }

    private var activeSpan: AthleteSpan {
        if let span, spans.contains(span) { return span }
        return spans.contains(.quarter) ? .quarter : .month
    }

    private var shown: [PFAthletePoint] {
        guard let last = tile.series.last else { return [] }
        let cutoff = PFFormat.addDays(last.date, -activeSpan.rawValue)
        return tile.series.filter { $0.date >= cutoff }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PFRevealBar()
                    headerCard
                    if !tile.rows.isEmpty { relatedCard }
                    if tile.hasSeries && !isHidden { historyCard }
                    if standingMetric != nil { standingCard }
                    PFCard("What it is", icon: "questionmark.circle") {
                        VStack(alignment: .leading, spacing: 8) {
                            PFParagraph(tile.what)
                            Text("Source: \(tile.source)")
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle(tile.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(StrandPalette.accent)
                        .accessibilityIdentifier("athlete-metric-done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .sheet(isPresented: $showStanding) {
            if let metric = standingMetric {
                PFStandingMetricSheet(metric: metric, plan: standing?.plan(metric.planId))
            }
        }
        .sheet(isPresented: $showPlan) {
            if let metric = standingMetric, let plan = standing?.plan(metric.planId) {
                PFStandingPlanSheet(plan: plan)
            }
        }
        .containerIdentifier("athlete-metric-sheet")
    }

    private var headerCard: some View {
        PFCard(tile.label, icon: "gauge.with.dots.needle.33percent") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(isHidden ? PFRedact.placeholder : tile.valueText)
                        .font(LookFont.numeral(44))
                        .foregroundStyle(NoopLook.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if !isHidden && !tile.unit.isEmpty {
                        Text(tile.unit).font(LookFont.text(15, weight: .semibold)).foregroundStyle(NoopLook.textTertiary)
                    }
                }
                if let change = tile.change, !isHidden {
                    HStack(spacing: 6) {
                        Image(systemName: AthleteLook.symbol(change.direction))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AthleteLook.tone(change))
                        Text(tile.changeText ?? "").font(LookFont.text(14, weight: .medium)).foregroundStyle(NoopLook.textSecondary)
                    }
                }
                if let dated = tile.datedText {
                    Text(dated.prefix(1).uppercased() + dated.dropFirst()).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
        .accessibilityIdentifier("athlete-metric-header")
    }

    /// The figures of the same family (Garmin's VO2max, the threshold's pace and heart rate), each with its own
    /// source and date.
    private var relatedCard: some View {
        PFCard("Related figures", icon: "list.bullet") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(tile.rows) { row in AthleteFigureRow(label: row.label, value: row.text, note: row.note) }
            }
        }
        .accessibilityIdentifier("athlete-metric-rows")
    }

    private var historyCard: some View {
        PFCard("History", icon: "chart.xyaxis.line") {
            VStack(alignment: .leading, spacing: 12) {
                if spans.count > 1 {
                    Picker("Range", selection: Binding(get: { activeSpan }, set: { span = $0 })) {
                        ForEach(spans) { option in Text(option.title).tag(option) }
                    }
                    .pickerStyle(.segmented)
                }
                Chart {
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, point in
                        LineMark(x: .value("Date", PFFormat.date(point.date)), y: .value(tile.label, point.value))
                            .foregroundStyle(PFColor.sky)
                            .lineStyle(StrokeStyle(lineWidth: 2.2))
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisGridLine().foregroundStyle(StrandPalette.hairline)
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisGridLine().foregroundStyle(StrandPalette.hairline)
                        AxisValueLabel().foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .frame(height: 180)
                .accessibilityIdentifier("athlete-metric-chart")
            }
        }
    }

    @ViewBuilder private var standingCard: some View {
        if let metric = standingMetric {
            PFCard("Where you stand", icon: "chart.bar.xaxis", info: PFExplainerID.standing) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        PFChip(text: metric.bandName, color: PFBandColor.color(for: metric.band))
                        if metric.isLowConfidence { PFChip(text: "low confidence", color: StrandPalette.textTertiary) }
                    }
                    PFBandBar(band: metric.band, height: 10)
                    HStack(spacing: 10) {
                        Button { showStanding = true } label: { Label("Norms and source", systemImage: "tablecells") }
                            .buttonStyle(.bordered)
                            .tint(StrandPalette.accent)
                            .accessibilityIdentifier("athlete-metric-norms")
                        if standing?.plan(metric.planId) != nil {
                            Button { showPlan = true } label: { Label("What moves it", systemImage: "list.bullet.clipboard") }
                                .buttonStyle(.bordered)
                                .tint(StrandPalette.accent)
                                .accessibilityIdentifier("athlete-metric-plan")
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Race predictions, heart-rate zones, records

/// One labelled figure with its source line, as on the detail pages.
private struct AthleteFigureRow: View {
    let label: String
    let value: String
    var note: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                if let note, !note.isEmpty {
                    Text(note).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                }
            }
            Spacer(minLength: 8)
            Text(value)
                .font(LookFont.numeral(18))
                .foregroundStyle(NoopLook.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

private struct AthletePredictionsCard: View {
    let predictions: PFAthletePredictions
    var showsTitle = true
    let onTap: () -> Void

    private var shown: [PFAthletePrediction] { predictions.garmin }

    private var caption: String {
        guard let date = predictions.garminDate else { return "Watch estimates · Date unavailable" }
        return "Watch estimates · " + date
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    if showsTitle {
                        Text("Garmin race forecast").lookCaps(12, weight: .semibold).foregroundStyle(PFColor.actionBlue)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NoopLook.textTertiary)
                }
                HStack(alignment: .top, spacing: 8) {
                    ForEach(shown) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.text)
                                .font(LookFont.numeral(20))
                                .foregroundStyle(NoopLook.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text(item.label).lookCaps(10, weight: .semibold).foregroundStyle(NoopLook.textTertiary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Text(caption)
                    .font(LookFont.text(11, weight: .medium))
                    .foregroundStyle(NoopLook.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AthleteLook.cardShape.fill(NoopLook.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("athlete-predictions")
    }
}

private struct AthleteZonesCard: View {
    let zones: PFAthleteZones
    var showsTitle = true
    let onTap: () -> Void

    private var caption: String {
        var text = "Garmin "
        if let sport = zones.sport { text += sport.lowercased() + " " }
        text += "zones, beats per minute"
        if let date = zones.date { text += " \u{00B7} as of " + PFFormat.shortDate(date) }
        return text
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    if showsTitle {
                        Text("Heart-rate zones").lookCaps(10.5, weight: .semibold).foregroundStyle(NoopLook.textTertiary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NoopLook.textTertiary)
                }
                HStack(alignment: .top, spacing: 6) {
                    ForEach(zones.zones) { zone in
                        VStack(alignment: .leading, spacing: 4) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(PFColor.sky.opacity(0.2 + 0.16 * Double(zone.zone)))
                                .frame(height: 6)
                            Text("\(zone.low)\u{2013}\(zone.high)")
                                .font(LookFont.numeral(13))
                                .foregroundStyle(NoopLook.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text("Z\(zone.zone)").lookCaps(10, weight: .semibold).foregroundStyle(NoopLook.textTertiary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Text(caption)
                    .font(LookFont.text(11, weight: .medium))
                    .foregroundStyle(NoopLook.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AthleteLook.cardShape.fill(NoopLook.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("athlete-zones")
    }
}

private struct AthleteRecordsCard: View {
    let records: [PFAthleteRecord]

    private func line(_ record: PFAthleteRecord) -> String {
        let source = PFFormat.capitalized(record.source)
        guard let date = record.date else { return source }
        return source + ", " + PFFormat.shortDate(date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(records) { record in AthleteFigureRow(label: record.label, value: record.text, note: line(record)) }
        }
        .containerIdentifier("athlete-records")
    }
}

private struct AthletePredictionsSheet: View {
    let predictions: PFAthletePredictions
    @Environment(\.dismiss) private var dismiss

    private func paceNote(_ item: PFAthletePrediction) -> String? {
        item.paceSecPerKm.map { PFFormat.pace($0) + " /km" }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !predictions.garmin.isEmpty { garminCard }
                    PFCard("What it is", icon: "questionmark.circle") {
                        PFParagraph("Garmin estimates these finish times. A timed effort on a treadmill or outdoors can differ from the forecast. Pace is the forecast time divided by the race distance.")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle("Race predictions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(StrandPalette.accent)
                        .accessibilityIdentifier("athlete-predictions-done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .containerIdentifier("athlete-predictions-sheet")
    }

    private var garminCard: some View {
        PFCard("Garmin forecast", icon: "applewatch") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(predictions.garmin) { item in AthleteFigureRow(label: item.label, value: item.text, note: paceNote(item)) }
                if let date = predictions.garminDate {
                    Text("As of " + PFFormat.shortDate(date)).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
    }
}

private struct AthleteZonesSheet: View {
    let zones: PFAthleteZones
    @Environment(\.dismiss) private var dismiss

    private func bpm(_ value: Double) -> String { String(format: "%.0f", value) + " bpm" }

    private var sourceLine: String {
        var text = "Garmin "
        if let sport = zones.sport { text += sport.lowercased() + " " }
        text += "zones"
        if let date = zones.date { text += ", as of " + PFFormat.shortDate(date) }
        return text
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PFCard("Zones", icon: "heart") {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(zones.zones) { zone in
                                AthleteFigureRow(label: "Zone \(zone.zone)", value: "\(zone.low) to \(zone.high) bpm", note: nil)
                            }
                            Text(sourceLine)
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                    }
                    .accessibilityIdentifier("athlete-zones-table")
                    PFSportZonesEntry()
                    if zones.ltHr != nil || zones.maxHr != nil || zones.maxHrSeen != nil || zones.restingHr != nil { referenceCard }
                    ForEach(floorSets, id: \.sport) { set in setCard(set) }
                    PFCard("What it is", icon: "questionmark.circle") {
                        PFParagraph("Five heart-rate bands from your watch, from easy to maximal. The maximum above is the one the watch is set to; the highest heart rate it saw in recent activities is shown apart, because the two differ. PaceForge keeps the last zones it received if a sync fails, so check the date.")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle("Heart-rate zones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(StrandPalette.accent)
                        .accessibilityIdentifier("athlete-zones-done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .containerIdentifier("athlete-zones-sheet")
    }

    /// The sports whose set carries the floors of zones 1 to 5; documents from before the field have none, and nothing extra is drawn.
    private var floorSets: [PFZoneSet] { zones.sets.filter { !$0.floors.isEmpty } }

    private func setCard(_ set: PFZoneSet) -> some View {
        let name = PFFormat.capitalized((set.sport ?? "").lowercased())
        return PFCard(name.isEmpty ? "Zone set" : name + " zones", icon: "heart") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(set.floors.enumerated()), id: \.offset) { index, floor in
                    AthleteFigureRow(label: "Zone \(index + 1)", value: zoneRange(set, index: index, floor: floor), note: nil)
                }
                if let lt = set.ltHr { AthleteFigureRow(label: "Lactate threshold", value: bpm(lt), note: "Garmin watch") }
                if let max = set.maxHr { AthleteFigureRow(label: "Maximum", value: bpm(max), note: "Garmin zone setting") }
                if let resting = set.restingHr { AthleteFigureRow(label: "Resting", value: bpm(resting), note: "Garmin watch, may be out of date") }
            }
        }
        .accessibilityIdentifier("athlete-zones-set-\((set.sport ?? "").lowercased())")
    }

    /// A zone runs from its floor to just under the next floor; the last one to the set's maximum when it has one.
    private func zoneRange(_ set: PFZoneSet, index: Int, floor: Int) -> String {
        if index + 1 < set.floors.count { return "\(floor) to \(set.floors[index + 1] - 1) bpm" }
        if let max = set.maxHr { return "\(floor) to " + String(format: "%.0f", max) + " bpm" }
        return "\(floor) bpm and up"
    }

    private var referenceCard: some View {
        PFCard("Reference points", icon: "scope") {
            VStack(alignment: .leading, spacing: 12) {
                if let ltHr = zones.ltHr { AthleteFigureRow(label: "Lactate threshold", value: bpm(ltHr), note: "Garmin watch") }
                if let maxHr = zones.maxHr { AthleteFigureRow(label: "Maximum, as set", value: bpm(maxHr), note: "Garmin zone setting") }
                if let seen = zones.maxHrSeen { AthleteFigureRow(label: "Highest seen", value: bpm(seen), note: "Garmin, recent activities") }
                if let resting = zones.restingHr { AthleteFigureRow(label: "Resting", value: bpm(resting), note: "Garmin watch") }
            }
        }
    }
}
#endif
