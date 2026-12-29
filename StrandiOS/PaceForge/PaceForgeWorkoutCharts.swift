import SwiftUI
import Charts
import StrandDesign

// Heart rate by device under the heart-rate chart of a finished workout: Garmin | WHOOP | Both, the time in each zone, the heart rate in
// each block, how far it fell between blocks and what the recording did not carry. Everything comes from `GET api/workout-charts?activity_id=`;
// the document model and the line splitting are in PaceForgeWorkoutChartsModel.swift.

/// Fetches one recording's charts. Every state ends: only `loading` ever shows anything, and it always resolves to one of the others.
@MainActor
final class PFWorkoutChartsLoader: ObservableObject {
    @Published private(set) var phase: PFChartsPhase = .loading
    private var requestGeneration = 0
    @Published private(set) var savingExclusion = false
    @Published private(set) var exclusionError: String?
    @Published private var savedExclusions: [String: Bool] = [:]

    func isExcluded(_ charts: PFWorkoutCharts) -> Bool {
        savedExclusions[charts.activityID ?? ""] ?? charts.excluded?.excluded ?? false
    }

    func toggleExclusion(_ charts: PFWorkoutCharts) async {
        guard let id = charts.activityID, !id.isEmpty, !savingExclusion, !PFAPI.isFixture else { return }
        let next = !isExcluded(charts)
        savingExclusion = true
        exclusionError = nil
        defer { savingExclusion = false }
        do {
            let response = try await SelfHostedPushClient.paceForgePostReturningStatus(
                "api/workout-exclude", body: ["activity_id": id, "excluded": next, "reason": "outlier"])
            guard response.status == 200,
                  let body = try JSONSerialization.jsonObject(with: response.data) as? [String: Any],
                  body["activity_id"] as? String == id, body["excluded"] as? Bool == next else {
                throw URLError(.badServerResponse)
            }
            savedExclusions[id] = next
        } catch {
            if case .ready(let current) = phase, current.activityID == id {
                exclusionError = "Couldn’t update the fitness trend. Try again."
            }
        }
    }

    func load(_ activityID: String?) async {
        requestGeneration += 1
        let generation = requestGeneration
        guard PFAPI.isConfigured else { phase = .notConfigured; return }
        guard let id = activityID?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty,
              let query = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { phase = .idle; return }
        exclusionError = nil
        // Keep the selected device and existing trace visible during a background refresh.
        if !phase.waitingForWhoop(activityID: id) { phase = .loading }
        let fetched = await PFAPI.fetchDoc("api/workout-charts?activity_id=\(query)")
        // A cancelled fetch belongs to an id that is already stale; the newer one sets the state.
        guard !Task.isCancelled, generation == requestGeneration else { return }
        phase = PFChartsPhase.resolve(fetched.data, failed: fetched.failed, activityID: id)
    }
}

private enum PFChartsLook {
    /// Use the same device order and colours as the mobile workout chart.
    static func color(_ device: PFChartDevice?) -> Color {
        switch device {
        case .garmin?: return PFWeekColor529.teal
        case .whoop?: return StrandPalette.textPrimary
        case nil: return StrandPalette.accent
        }
    }

    static func caption(_ text: String) -> some View {
        Text(text)
            .font(StrandFont.caption)
            .foregroundStyle(StrandPalette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    static let devices: [PFChartDevice] = [.garmin, .whoop]
}

private extension View {
    /// Minutes along the bottom, as on the story's heart-rate chart.
    func pfChartMinutesAxis() -> some View {
        chartXAxis {
            AxisMarks { value in
                AxisGridLine().foregroundStyle(StrandPalette.hairline)
                AxisValueLabel {
                    if let m = value.as(Double.self) { Text("\(Safe.int(m, .towardZero)) min") }
                }
                .foregroundStyle(StrandPalette.textTertiary)
            }
        }
    }
}

enum PFChartSource: Hashable {
    case garmin
    case whoop
    case both
}

// MARK: Card

enum PFWorkoutChartsSection: Equatable { case all, primary, details, execution, recovery, progress }

struct PFWorkoutChartsCard: View {
    @ObservedObject var loader: PFWorkoutChartsLoader
    var section: PFWorkoutChartsSection = .all
    var band: PFWhoopSupplement? = nil
    @State private var motionCursor: Double?

    @ViewBuilder private var motionOnly: some View {
        if section == .execution, let points = band?.movement, let end = points.last?.end, end > 0 {
            PFWristTrace(points: points, windows: [], seconds: band?.duration ?? end, cursor: $motionCursor)
        }
    }

    var body: some View {
        switch loader.phase {
        case .ready(let charts):
            PFWorkoutChartsContent(charts: charts, loader: loader, section: section, band: band)
                .id(charts.activityID)
        case .unavailable:
            motionOnly
        case .failed:
            motionOnly
            if section != .details {
                Text("Charts unavailable")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .accessibilityIdentifier("pf-charts-unavailable")
            }
        default:
            EmptyView()
        }
    }
}

struct PFWorkoutChartsContent: View {
    let charts: PFWorkoutCharts
    @ObservedObject var loader: PFWorkoutChartsLoader
    var section: PFWorkoutChartsSection = .all
    var band: PFWhoopSupplement? = nil
    @State private var source: PFChartSource = .garmin

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if section == .all || section == .primary || section == .execution {
                if !charts.series(.garmin).isEmpty || !charts.series(.whoop).isEmpty { mainCard }
                else if let points = band?.movement, let end = points.last?.end, end > 0 {
                    PFWristTrace(points: points, windows: charts.chartBands, seconds: charts.elapsedS ?? band?.duration ?? end, cursor: $cursorMinutes)
                }
                if shownDevices.contains(where: { !charts.zoneTimes($0).isEmpty }) { PFChartsZoneTimeCard(charts: charts, devices: shownDevices) }
            }
            if section == .all || section == .details || section == .execution {
                if !charts.blockRows.isEmpty { PFChartsBlocksCard(charts: charts) }
                if let pace = charts.paceChannel { PFChartsPaceCard(channel: pace) }
                if !charts.efficiencyRows.isEmpty { PFChartsEfficiencyCard(charts: charts) }
                if !charts.runChannels.isEmpty { PFChartsRunCard(charts: charts) }
                if let power = charts.bikePowerChannel { PFChartsBikeCard(charts: charts, channel: power) }
                if let pace = charts.ergPaceChannel { PFChartsPaceCard(channel: pace, per500m: true) }
                if !charts.ergChannels.isEmpty { PFChartsRunCard(charts: charts, erg: true) }
            }
            if section == .all || section == .details || section == .recovery {
                if !charts.dipRows.isEmpty { PFChartsDipsCard(charts: charts) }
                if !charts.missingRows.isEmpty {
                    DisclosureGroup("Recording details") { PFChartsMissingCard(charts: charts) }
                }
            }
            if section == .all || section == .details || section == .progress {
                if !charts.progressRows.isEmpty { PFChartsProgressCard(charts: charts) }
                if !charts.trainingWeekRows.isEmpty { PFChartsTrainingWeeksCard(charts: charts) }
            }
        }
    }

    @State private var selectedID: String?
    @State private var cursorMinutes: Double?

    private var selected: PFChartSpan? {
        charts.efforts.first { $0.windowID == selectedID }
    }

    private func effortTitle(_ efforts: [PFChartSpan]) -> String {
        if efforts.contains(where: { $0.motionRep != nil }) { return "\(efforts.count) estimated efforts · WHOOP motion" }
        if efforts.contains(where: { $0.basis == "hr_detected" }) { return "\(efforts.count) estimated efforts · Heart rate" }
        return "Prescribed structure"
    }

    @ViewBuilder private var effortPicker: some View {
        let efforts = charts.efforts
        if efforts.count > 1 {
            PFChartsLook.caption(effortTitle(efforts))
            ViewThatFits(in: .horizontal) {
                effortButtons(efforts)
                ScrollView(.horizontal) { effortButtons(efforts) }
            }
        }
    }

    private func effortButtons(_ efforts: [PFChartSpan]) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(efforts.enumerated()), id: \.element.id) { index, span in
                let duration = PFFormat.clock(span.endS - span.startS)
                let active = span.windowID == selectedID
                Button {
                    selectedID = span.windowID
                    cursorMinutes = (span.startS + span.endS) / 120
                } label: {
                    VStack(spacing: 2) {
                        Text(String(index + 1)).fontWeight(.bold)
                        Text(duration)
                    }
                    .font(StrandFont.caption)
                    .monospacedDigit()
                    .foregroundStyle(StrandPalette.textPrimary)
                    .fixedSize()
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                    .background(StrandPalette.surfaceOverlay, in: RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(active ? PFWeekColor529.teal : PFWeekColor529.blue.opacity(0.55)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Effort \(index + 1), \(duration), \(span.timingLabel)")
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("pf-effort-\(index + 1)")
            }
        }
    }

    private func summary(_ span: PFChartSpan) -> String {
        let values = shownDevices.compactMap { device -> String? in
            guard let average = charts.average(for: span, device: device) else { return nil }
            return "\(charts.deviceName(device)) \(Safe.int(average)) bpm average"
        }
        let time = "\(PFFormat.clock(span.startS))–\(PFFormat.clock(span.endS))"
        return ([span.label ?? span.tag ?? "Effort", time, span.timingLabel] + values).joined(separator: " · ")
    }

    private var halves: String {
        shownDevices.compactMap { device -> String? in
            guard let (first, second) = charts.halfMedians(device) else { return nil }
            return "\(charts.deviceName(device)) · median HR \(Safe.int(first)) → \(Safe.int(second)) bpm, first to second half"
        }.joined(separator: " · ")
    }

    private func cursorReading(_ minutes: Double) -> String {
        let seconds = minutes * 60
        var readings = shownDevices.compactMap { device -> String? in
            guard let value = charts.sample(at: seconds, device: device) else { return nil }
            return "\(charts.deviceName(device)) \(Safe.int(value)) bpm"
        }
        if source == .both, let g = charts.sample(at: seconds, device: .garmin),
           let w = charts.sample(at: seconds, device: .whoop) {
            readings.append("apart \(w > g ? "+" : "")\(Safe.int(w - g))")
        }
        return ([PFFormat.clock(seconds)] + readings).joined(separator: " · ")
    }

    private var shownDevices: [PFChartDevice] {
        switch source {
        case .garmin: return [.garmin]
        case .whoop: return [.whoop]
        case .both: return [.garmin, .whoop]
        }
    }

    @ViewBuilder private var mainCard: some View {
        let devices = shownDevices
        let lines = devices.flatMap { charts.series($0) }
        let notes = devices.compactMap { charts.note($0) }
        let windows = charts.chartBands
        let title = charts.kind == "run" && charts.efforts.count > 1 ? "Your effort, rep by rep" : "The actual cardiovascular response"
        PFCard(title) {
            VStack(alignment: .leading, spacing: 12) {
                if let elapsed = charts.elapsedS { PFChartsLook.caption(PFFormat.clock(elapsed) + " recording") }
                effortPicker
                picker
                if charts.activityID != nil {
                    Button(loader.isExcluded(charts) ? "Excluded from fitness trend" : "Exclude from fitness trend") {
                        Task { await loader.toggleExclusion(charts) }
                    }
                    .buttonStyle(.bordered)
                    .font(StrandFont.caption.weight(.semibold))
                    .disabled(loader.savingExclusion || PFAPI.isFixture)
                    if let message = loader.exclusionError { PFChartsLook.caption(message) }
                }
                let medians = halves
                if !medians.isEmpty { PFChartsLook.caption(medians) }
                PFChartsLook.caption("Heart rate (bpm) · elapsed time (min:sec)")
                if !lines.isEmpty {
                    PFHRByDeviceChart(series: lines, edges: charts.zoneEdges,
                                      disagreement: source == .both ? charts.disagreementPolygons : [], windows: windows,
                                      elapsedS: charts.elapsedS, selectedID: selectedID, cursorMinutes: $cursorMinutes)
                    if let selected {
                        PFChartsLook.caption(summary(selected)).accessibilityIdentifier("pf-effort-reading")
                        if let context = band?.reading(for: selected) {
                            PFChartsLook.caption(context).accessibilityIdentifier("pf-effort-context")
                        }
                    }
                    Text(cursorMinutes.map(cursorReading) ?? "Drag across the chart")
                        .font(StrandFont.subhead).monospacedDigit()
                        .accessibilityIdentifier("pf-effort-cursor")
                }
                if let points = band?.movement, !points.isEmpty, let seconds = charts.elapsedS, seconds > 0 {
                    PFWristTrace(points: points, windows: windows, seconds: seconds, cursor: $cursorMinutes)
                }
                ForEach(notes, id: \.self) { note in PFChartsLook.caption(note) }
                if source == .both {
                    PFChartsLook.caption("A gap between the two is a disagreement, not proof either device is wrong.")
                    if let coverage = charts.disagreement?.comparedPct, coverage.isFinite {
                        PFChartsLook.caption("Both devices have readings for \(Safe.int(coverage))% of the recording.")
                    }
                }
                if let caption = charts.windowBasisCaption {
                    PFChartsLook.caption(caption)
                }
            }
        }
        .containerIdentifier("pf-charts-card")
        .onAppear {
            if charts.series(.garmin).isEmpty && !charts.series(.whoop).isEmpty { source = .whoop }
        }
    }

    private var picker: some View {
        Picker("Heart rate source", selection: $source) {
            Text("Heart rate · Garmin").tag(PFChartSource.garmin)
            Text("Heart rate · WHOOP").tag(PFChartSource.whoop)
            Text("Compare Garmin and WHOOP").tag(PFChartSource.both)
        }
        .pickerStyle(.menu)
        .tint(StrandPalette.textPrimary)
        .frame(minHeight: 44)
        .background(StrandPalette.surfaceOverlay, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityIdentifier("pf-charts-source")
    }
}

// MARK: Chart

/// One line per unbroken stretch of each device, the zone floors as dashed rules labelled in the right margin, and light bands where
/// the two devices disagree or where the timing of a rep is only estimated.
struct PFHRByDeviceChart: View {
    let series: [PFChartSeries]
    let edges: [PFChartZoneEdge]
    let disagreement: [[PFChartPoint]]
    let windows: [PFChartSpan]
    var elapsedS: Double? = nil
    let selectedID: String?
    @Binding var cursorMinutes: Double?

    private func selectTime(atX position: CGFloat, plot: CGRect, proxy: ChartProxy) {
        let x = min(max(position - plot.minX, 0), plot.width)
        if let minutes: Double = proxy.value(atX: x) {
            cursorMinutes = minutes
        }
    }

    private func fill(_ span: PFChartSpan) -> Color {
        if let selectedID, selectedID == span.windowID { return PFWeekColor529.blue.opacity(0.38) }
        let opacity = span.motionRep != nil ? 0.23 : (["estimated", "planned"].contains(span.basis ?? "") ? 0.08 : 0.15)
        return sectionColor(span).opacity(opacity)
    }

    private func sectionColor(_ span: PFChartSpan) -> Color {
        switch span.kind {
        case "work", "test": return PFWeekColor529.blue
        case "warmup", "cooldown": return PFWeekColor529.blue
        case "round", "strength_set": return PFWeekColor529.amber
        default: return StrandPalette.textTertiary
        }
    }

    var body: some View {
        let marks = PFChartMark.flatten(series)
        let values = marks.map { $0.v }
        let lo = (((values.min() ?? 60) - 6) / 10).rounded(.down) * 10
        let hi = max(lo + 30, (((values.max() ?? 180) + 6) / 10).rounded(.up) * 10)
        let counts = Dictionary(grouping: marks, by: \.series).mapValues { $0.count }
        let duration = max(1, elapsedS ?? marks.map(\.t).max() ?? 60)
        let floors = edges.filter { $0.low >= lo && $0.low <= hi }
        Chart {
            ForEach(windows) { span in
                RectangleMark(xStart: .value("Start", span.startS / 60), xEnd: .value("End", span.endS / 60),
                              yStart: .value("Low", lo), yEnd: .value("High", hi))
                    .foregroundStyle(fill(span))
                    .accessibilityLabel(span.label ?? span.kind ?? "Workout section")
                    .accessibilityValue(span.timingLabel)
                    .annotation(position: .top, spacing: 2) {
                        if let tag = span.tag,
                           (span.endS - span.startS) * 308 / duration >= (span.motionRep != nil ? 14 : (span.kind == "work" ? 27 : 32)) {
                            Text(tag).font(.caption2.weight(.semibold))
                                .foregroundStyle(PFWeekColor529.teal)
                                .fixedSize()
                        }
                    }
                if ["estimated", "planned"].contains(span.basis ?? "") {
                    RuleMark(x: .value("Estimated start", span.startS / 60))
                        .foregroundStyle(sectionColor(span).opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 2]))
                }
            }
            ForEach(marks) { mark in
                LineMark(x: .value("Minutes", mark.t / 60), y: .value("Heart rate", mark.v), series: .value("Stretch", mark.series))
                    .foregroundStyle(PFChartsLook.color(mark.device))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            // A stretch with one reading has no line to draw; show it as a dot so the reading is not lost.
            ForEach(marks.filter { counts[$0.series] == 1 }) { mark in
                PointMark(x: .value("Minutes", mark.t / 60), y: .value("Heart rate", mark.v))
                    .foregroundStyle(PFChartsLook.color(mark.device))
                    .symbolSize(18)
            }
            if let cursorMinutes {
                RuleMark(x: .value("Time", cursorMinutes))
                    .foregroundStyle(StrandPalette.textSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(floors) { edge in
                RuleMark(y: .value("Zone", edge.low))
                    .foregroundStyle(StrandPalette.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartYScale(domain: lo...hi)
        .chartXScale(domain: 0...(duration / 60))
        .chartBackground { proxy in
            GeometryReader { geo in
                if let anchor = proxy.plotFrame {
                    let rect = geo[anchor]
                    Path { path in
                        for polygon in disagreement {
                            for (i, point) in polygon.enumerated() {
                                guard let x = proxy.position(forX: point.t / 60),
                                      let y = proxy.position(forY: point.v) else { continue }
                                let position = CGPoint(x: rect.minX + x, y: rect.minY + y)
                                if i == 0 { path.move(to: position) } else { path.addLine(to: position) }
                            }
                            path.closeSubpath()
                        }
                    }
                    .fill(StrandPalette.statusCritical.opacity(0.3))
                    .allowsHitTesting(false)
                }
            }
        }
        // A vertical swipe starting on the plot must keep scrolling the workout.
        // Use My Day’s directional recognizer so vertical gestures can reach the parent on iOS 18+.
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let anchor = proxy.plotFrame {
                    let plot = geo[anchor]
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .modifier(MyDaySidewaysScrub { x in
                            selectTime(atX: x, plot: plot, proxy: proxy)
                        })
                        .simultaneousGesture(
                            SpatialTapGesture().onEnded { tap in
                                selectTime(atX: tap.location.x, plot: plot, proxy: proxy)
                            }
                        )
                        .accessibilityHidden(true)
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: PFWorkoutCharts.timeTicks(duration).map { $0 / 60 }) { value in
                AxisValueLabel {
                    if let minutes = value.as(Double.self) { Text(PFFormat.clock(minutes * 60)) }
                }
                .foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine().foregroundStyle(StrandPalette.hairline)
                AxisValueLabel().foregroundStyle(StrandPalette.textTertiary)
            }
            AxisMarks(position: .trailing, values: floors.map { $0.low }) { value in
                AxisValueLabel {
                    if let y = value.as(Double.self), let edge = floors.first(where: { $0.low == y }) {
                        Text("Z\(edge.zone)").font(.caption2.weight(.semibold))
                    }
                }
                .foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .padding(.top, 16)
        .frame(height: 240)
        .accessibilityIdentifier("pf-charts-hr-chart")
    }
}

// MARK: Bars

/// A light bar for the peak with a solid one for the average on top of it; both are fractions of the full width.
struct PFChartsBar: View {
    let outer: Double?
    let inner: Double?
    let color: Color

    private func width(_ fraction: Double?, _ full: CGFloat) -> CGFloat {
        guard let fraction, fraction.isFinite else { return 0 }
        return full * CGFloat(min(max(fraction, 0), 1))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.28)).frame(width: width(outer, geo.size.width))
                Capsule().fill(color).frame(width: width(inner, geo.size.width))
            }
        }
        .frame(height: 10)
    }
}

/// One bar made of consecutive parts, each a fraction of the full width.
struct PFChartsStackedBar: View {
    struct Part: Identifiable {
        let id: Int
        let fraction: Double
        let color: Color
    }

    let parts: [Part]

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(parts) { part in
                    Rectangle().fill(part.color).frame(width: geo.size.width * CGFloat(part.fraction))
                }
            }
        }
        .frame(height: 14)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

// MARK: Time in each zone

struct PFChartsZoneTimeCard: View {
    let charts: PFWorkoutCharts
    var devices: [PFChartDevice] = PFChartsLook.devices

    var body: some View {
        PFCard("Time in each zone", icon: "chart.bar.fill") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(devices.filter { !charts.zoneTimes($0).isEmpty }, id: \.rawValue) { device in
                    deviceRow(device)
                }
            }
        }
        .containerIdentifier("pf-charts-zones")
    }

    private func zoneColor(_ device: PFChartDevice, _ zone: Int) -> Color {
        return zone == 0 ? StrandPalette.textTertiary : StrandPalette.hrZoneColor(min(max(zone, 1), 5))
    }

    private func zoneName(_ zone: Int) -> String { zone == 0 ? "< Z1" : "Z\(zone)" }

    private func deviceRow(_ device: PFChartDevice) -> some View {
        let times = charts.zoneTimes(device)
        let total = times.reduce(0) { $0 + $1.seconds }
        let zones = (times.contains { $0.zone == 0 && $0.seconds > 0 } ? [0] : []) + Array(1...5)
        let parts = times.map { PFChartsStackedBar.Part(id: $0.zone, fraction: total > 0 ? $0.seconds / total : 0, color: zoneColor(device, $0.zone)) }
        return VStack(alignment: .leading, spacing: 6) {
            Text(charts.deviceName(device))
                .font(StrandFont.caption.weight(.semibold))
                .foregroundStyle(StrandPalette.textSecondary)
            PFChartsStackedBar(parts: parts)
            HStack(alignment: .top, spacing: 4) {
                ForEach(zones, id: \.self) { zone in
                    let seconds = times.first { $0.zone == zone }?.seconds ?? 0
                    VStack(spacing: 2) {
                        Text(zoneName(zone)).foregroundStyle(zoneColor(device, zone))
                        Text(PFFormat.clock(seconds)).fontWeight(.semibold)
                        Text(total > 0 ? "\(Int((seconds / total * 100).rounded()))%" : "0%")
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    .font(StrandFont.caption)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(zoneName(zone)), \(PFFormat.clock(seconds)), \(total > 0 ? Int((seconds / total * 100).rounded()) : 0) percent")
                }
            }
        }
        .accessibilityIdentifier("pf-charts-zones-\(device.rawValue)")
    }
}

// MARK: Heart rate in each block

/// The phase and device views share the same cursor and never interpolate missing readings.
struct PFIntervalPlot: View {
    let line: PFIntervalTrend
    @State private var cursor: Int?
    @State private var pinned: Int?

    private struct Sample: Identifiable {
        let round: Int
        let key: Int
        let value: Double
        let segment: Int
        var id: String { "\(key)-\(round)" }
    }

    private var samples: [Sample] {
        var result: [Sample] = []
        for key in line.names.indices {
            var segment = 0
            for (index, row) in line.values.enumerated() {
                guard let value = row[key] else { segment += 1; continue }
                result.append(Sample(round: index+1, key: key, value: value, segment: segment))
            }
        }
        return result
    }

    private func color(_ key: Int) -> Color { key == 0 ? StrandPalette.accent : PFColor.sky }

    private func format(_ value: Double?) -> String {
        guard let value else { return "—" }
        return line.time ? PFFormat.clock(value) : "\(Safe.int(value))" + (line.bpm ? " bpm" : "")
    }

    private var current: Int { min(line.values.count, max(1, cursor ?? pinned ?? line.values.count)) }

    private var insight: String? {
        let count = line.values.count
        guard count > 1, let first = line.values.first, let last = line.values.last else { return nil }
        if line.ceiling != nil, let a = first[0], let b = first[1], let c = last[0], let d = last[1] {
            return "High movement differed by \(Safe.int(abs(a-b)))s between work and recovery in round 1 and \(Safe.int(abs(c-d)))s in round \(count)."
        }
        guard line.bpm, line.unit == "Round" else { return nil }
        let k = first[1] != nil && last[1] != nil ? 1 : 0
        guard let start = first[k], let end = last[k] else { return nil }
        let delta = Safe.int(end) - Safe.int(start)
        let unit = line.unit.lowercased()
        if delta == 0 { return "\(line.names[k]) measured \(format(start)) in both the first and last \(unit)." }
        let metric = line.title.hasPrefix("Peak") ? "peak" : "average"
        let change = delta > 0 ? "higher" : "lower"
        return "\(line.names[k]) \(metric) was \(abs(delta)) bpm \(change) in \(unit) \(count) than in \(unit) 1."
    }

    private func plot(_ points: [Sample]) -> some View {
        let count = line.values.count
        let ticks = Array(stride(from: 1, through: count, by: max(1, (count+8)/9)))
        let values = points.map(\.value)
        let step = line.bpm ? 10.0 : 1.0
        let low = line.ceiling == nil ? max(0, floor(((values.min() ?? 0)-2)/step)*step) : 0
        let high = line.ceiling ?? ceil(((values.max() ?? 1)+2)/step)*step
        return Chart {
            RuleMark(x: .value(line.unit, current)).foregroundStyle(StrandPalette.textSecondary.opacity(0.45))
            ForEach(points) { point in
                LineMark(x: .value(line.unit, point.round), y: .value(line.title, point.value),
                         series: .value("Segment", "\(point.key)-\(point.segment)"))
                    .foregroundStyle(color(point.key))
                    .lineStyle(StrokeStyle(lineWidth: 2.5, dash: point.key == 0 ? [] : [6, 4]))
                PointMark(x: .value(line.unit, point.round), y: .value(line.title, point.value))
                    .symbol(point.key == 0 ? BasicChartSymbolShape.circle : BasicChartSymbolShape.diamond)
                    .symbolSize(point.round == current ? 90 : 42)
                    .foregroundStyle(color(point.key))
                    .accessibilityLabel("\(line.names[point.key]), \(line.unit) \(point.round)")
                    .accessibilityValue(format(point.value))
            }
        }
        .chartXScale(domain: 1...max(2, count))
        .chartYScale(domain: low...high)
        .chartXAxis { AxisMarks(values: ticks) { _ in AxisValueLabel() } }
        .chartYAxis {
            AxisMarks(position: .leading, values: [low, ((low+high)/2).rounded(), high]) { axis in
                AxisGridLine(stroke: StrokeStyle(dash: [3, 4])).foregroundStyle(StrandPalette.hairline)
                AxisValueLabel {
                    if let v = axis.as(Double.self) { Text(line.time ? PFFormat.clock(v) : String(Safe.int(v))) }
                }
            }
        }
        .chartXSelection(value: $cursor)
        .onChange(of: cursor) { _, value in if let value { pinned = value } }
        .frame(height: 164)
    }

    var body: some View {
        if line.hasValues {
            let points = samples
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    PFChartsLook.caption(line.title)
                    Spacer(minLength: 4)
                    Text("\(line.unit) \(current)").font(StrandFont.subhead.weight(.semibold))
                }
                if line.values.count > 1 { plot(points) }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { readings.fixedSize() }
                    VStack(alignment: .leading, spacing: 6) { readings }
                }
                if let insight { PFChartsLook.caption(insight) }
                if line.estimated { PFChartsLook.caption("Includes estimated timing.") }
            }
        }
    }

    private var readings: some View {
        ForEach(line.names.indices, id: \.self) { key in
            if line.values.contains(where: { $0[key] != nil }) {
                HStack(spacing: 5) {
                    Image(systemName: key == 0 ? "circle.fill" : "diamond.fill").font(.caption2).foregroundStyle(color(key))
                    Text("\(line.names[key]) \(format(line.values[current-1][key]))").font(StrandFont.subhead.weight(.semibold))
                }
            }
        }
    }
}

struct PFChartsBlocksCard: View {
    let charts: PFWorkoutCharts
    private let hiding = PFHiding()
    @State private var phase = "work"
    @State private var peak = false

    private func trend(_ phase: String, _ peak: Bool) -> PFIntervalTrend {
        PFIntervalTrend.heart(charts.blocks ?? [], phase: phase, peak: peak)
    }

    var body: some View {
        let rows = charts.blockRows
        let phases = ["work", "rest", "all"].filter { trend($0, false).hasValues || trend($0, true).hasValues }
        let active = phases.contains(phase) ? phase : (phases.first ?? "all")
        let average = trend(active, false)
        let maximum = trend(active, true)
        let showPeak = !average.hasValues || (peak && maximum.hasValues)
        PFCard("Heart rate in each block", icon: "chart.xyaxis.line") {
            VStack(alignment: .leading, spacing: 12) {
                if !hiding.hides(.scores), !hiding.hides(.body), !phases.isEmpty {
                    HStack {
                        if phases.count > 1 {
                            Picker("Blocks", selection: Binding(get: { active }, set: { phase = $0 })) {
                                ForEach(phases, id: \.self) { key in
                                    Text(key == "work" ? "Work" : key == "rest" ? "Recovery" : "All blocks").tag(key)
                                }
                            }.pickerStyle(.menu)
                        }
                        Spacer(minLength: 4)
                        if average.hasValues && maximum.hasValues {
                            Picker("Heart rate", selection: $peak) {
                                Text("Average").tag(false)
                                Text("Peak").tag(true)
                            }.pickerStyle(.segmented).frame(maxWidth: 176)
                        }
                    }
                    PFIntervalPlot(line: showPeak ? maximum : average)
                }
                DisclosureGroup("All block readings") {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, block in blockRow(block) }
                        if rows.contains(where: { $0.isEstimated }) { PFChartsLook.caption("* Estimated timing.") }
                    }
                }
            }
        }
        .containerIdentifier("pf-charts-blocks")
    }

    private func numbers(_ hr: PFWorkoutCharts.BlockHeartRate) -> String {
        var parts: [String] = []
        if let avg = hr.avg { parts.append("avg \(Safe.int(avg))") }
        if let peak = hr.peak { parts.append("peak \(Safe.int(peak))") }
        return parts.joined(separator: " \u{00B7} ")
    }

    private func blockRow(_ block: PFWorkoutCharts.Block) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(block.title + (block.isEstimated ? " *" : ""))
                .font(StrandFont.subhead.weight(.semibold))
                .foregroundStyle(StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(PFChartsLook.devices, id: \.rawValue) { device in
                if let hr = block.heartRate(device), hr.avg != nil || hr.peak != nil {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(charts.deviceName(device))
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                            Spacer(minLength: 8)
                            Text(hiding.text(numbers(hr)))
                                .font(StrandFont.caption.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Heart rate between blocks

struct PFChartsDipsCard: View {
    let charts: PFWorkoutCharts
    private let hiding = PFHiding()

    var body: some View {
        let rows = charts.dipRows
        PFCard("How far heart rate fell between blocks", icon: "arrow.down.right") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, dip in
                    dipRow(dip)
                }
                if rows.contains(where: { $0.isEstimated }) {
                    PFChartsLook.caption("* Estimated timing, not recorded.")
                }
            }
        }
        .containerIdentifier("pf-charts-dips")
    }

    private func title(_ dip: PFWorkoutCharts.Dip) -> String {
        var text = "Between blocks"
        if let after = charts.blockTitle(dip.after), let before = charts.blockTitle(dip.before) {
            text = "Between \(after) and \(before)"
        }
        return dip.isEstimated ? text + " *" : text
    }

    private func line(_ device: PFChartDevice, _ hr: PFWorkoutCharts.DipHeartRate) -> String? {
        var parts: [String] = []
        if let from = hr.from, let low = hr.low { parts.append("\(Safe.int(from)) to \(Safe.int(low)) bpm") }
        if let dip = hr.dip { parts.append("down \(Safe.int(dip))") }
        if parts.isEmpty { return nil }
        return "\(charts.deviceName(device)): " + parts.joined(separator: ", ")
    }

    private func dipRow(_ dip: PFWorkoutCharts.Dip) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title(dip))
                .font(StrandFont.subhead.weight(.semibold))
                .foregroundStyle(StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(PFChartsLook.devices, id: \.rawValue) { device in
                if let hr = dip.heartRate(device), let text = line(device, hr) {
                    Text(hiding.text(text))
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Running form

struct PFChartsRunCard: View {
    let charts: PFWorkoutCharts
    var erg = false

    var body: some View {
        PFCard(erg ? "Erg power and speed" : "Running form", icon: erg ? "figure.rower" : "figure.run") {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(erg ? charts.ergChannels : charts.runChannels) { channel in
                    channelRow(channel)
                }
            }
        }
        .containerIdentifier(erg ? "pf-charts-erg" : "pf-charts-run")
    }

    private func valueText(_ value: Double) -> String {
        String(format: value >= 100 ? "%.0f" : "%.1f", value)
    }

    private func channelRow(_ channel: PFChartRunChannel) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(channel.unit.map { "\(channel.title) (\($0))" } ?? channel.title)
                .font(StrandFont.subhead.weight(.semibold))
                .foregroundStyle(StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            PFChartsChannelChart(channel: channel)
            if let averaged = channel.averagedS {
                PFChartsLook.caption("\(channel.title) is shown as a \(Safe.int(averaged))-second average.")
            }
            if let usual = channel.usual {
                PFChartsLook.caption("Dashed line: your usual, \(valueText(usual)).")
            }
        }
        .accessibilityIdentifier("pf-charts-\(erg ? "erg" : "run")-\(channel.id)")
    }
}

struct PFChartsChannelChart: View {
    let channel: PFChartRunChannel
    var referenceLabel: String = "Usual"

    private var domain: ClosedRange<Double> {
        var values = PFChartMark.flatten(channel.series).map { $0.v }
        if let usual = channel.usual { values.append(usual) }
        return PFChartMark.domain(values)
    }

    var body: some View {
        let marks = PFChartMark.flatten(channel.series)
        Chart {
            ForEach(marks) { mark in
                LineMark(x: .value("Minutes", mark.t / 60), y: .value("Value", mark.v), series: .value("Stretch", mark.series))
                    .foregroundStyle(StrandPalette.accent)
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            if let usual = channel.usual {
                RuleMark(y: .value(referenceLabel, usual))
                    .foregroundStyle(StrandPalette.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartYScale(domain: domain)
        .pfChartMinutesAxis()
        .chartYAxis {
            AxisMarks { _ in
                AxisGridLine().foregroundStyle(StrandPalette.hairline)
                AxisValueLabel().foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .frame(height: 100)
    }
}

// MARK: Pace, running efficiency and cycling power

struct PFChartsPaceCard: View {
    let channel: PFChartRunChannel
    var per500m = false

    var body: some View {
        PFCard(per500m ? "Erg pace" : "Recorded pace", icon: per500m ? "figure.rower" : "figure.run") {
            Chart {
                ForEach(PFChartMark.flatten(channel.series)) { mark in
                    LineMark(x: .value("Minutes", mark.t / 60), y: .value("Pace", -mark.v), series: .value("Stretch", mark.series))
                        .foregroundStyle(StrandPalette.accent)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
            }
            .chartYScale(domain: PFChartMark.domain(PFChartMark.flatten(channel.series).map { -$0.v }))
            .pfChartMinutesAxis()
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine().foregroundStyle(StrandPalette.hairline)
                    AxisValueLabel {
                        if let seconds = value.as(Double.self) {
                            let rounded = Safe.int(abs(seconds))
                            Text("\(rounded / 60):\(String(format: "%02d", rounded % 60))\(per500m ? "/500m" : "/km")")
                        }
                    }
                }
            }
            .frame(height: 140)
            PFChartsLook.caption("Faster pace is higher. Lines break where samples are missing.")
            if let averaged = channel.averagedS {
                PFChartsLook.caption("Shown as \(Safe.int(averaged))-second averages.")
            }
        }
        .containerIdentifier(per500m ? "pf-charts-erg-pace" : "pf-charts-pace")
    }
}

struct PFChartsEfficiencyCard: View {
    let charts: PFWorkoutCharts

    var body: some View {
        PFCard("Efficiency: metres per heartbeat", icon: "heart.text.clipboard") {
            Chart {
                ForEach(Array(charts.efficiencyRows.enumerated()), id: \.offset) { _, row in
                    if let start = row.startS, let end = row.endS, let value = row.metresPerBeat {
                        BarMark(xStart: .value("Start", start / 60), xEnd: .value("End", end / 60), y: .value("Metres per heartbeat", value))
                            .foregroundStyle(StrandPalette.accent)
                    }
                }
                if charts.run?.efficiencyUsual?.valid == true,
                   let usual = charts.run?.efficiencyUsual?.value, usual.isFinite {
                    RuleMark(y: .value("Usual", usual))
                        .foregroundStyle(StrandPalette.textTertiary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .pfChartMinutesAxis()
            .frame(height: 140)
            PFChartsLook.caption("Each five minutes: recorded speed divided by Garmin heart rate. Higher means more distance per beat.")
        }
        .containerIdentifier("pf-charts-efficiency")
    }
}

struct PFChartsBikeCard: View {
    let charts: PFWorkoutCharts
    let channel: PFChartRunChannel

    var body: some View {
        PFCard("Power against FTP", icon: "bolt.heart") {
            PFChartsChannelChart(channel: channel, referenceLabel: "FTP")
            if let ftp = channel.usual {
                PFChartsLook.caption("Dashed line: FTP \(Safe.int(ftp)) W" + (charts.bike?.ftpDate.map { " (\($0))." } ?? "."))
            }
            if let averaged = channel.averagedS {
                PFChartsLook.caption("Power is shown as \(Safe.int(averaged))-second averages.")
            }
            if let caveat = charts.bike?.caveat { PFChartsLook.caption(caveat) }
        }
        .containerIdentifier("pf-charts-bike-power")
    }
}

struct PFChartsProgressCard: View {
    let charts: PFWorkoutCharts
    @State private var selectedID = ""

    private var metric: PFWorkoutCharts.ProgressMetric? {
        charts.progressRows.first { $0.id == selectedID } ?? charts.progressRows.first
    }

    private func value(_ number: Double, unit: String) -> String {
        if unit.hasPrefix("s/") {
            let seconds = Safe.int(number.rounded())
            return "\(seconds / 60):\(String(format: "%02d", seconds % 60))\(unit.dropFirst())"
        }
        return "\(number.formatted(.number.precision(.fractionLength(0...2)))) \(unit)"
    }

    var body: some View {
        PFCard("Workout history and progress", icon: "chart.xyaxis.line") {
            if let metric {
                Picker("Performance metric", selection: Binding(get: { metric.id ?? "" }, set: { selectedID = $0 })) {
                    ForEach(charts.progressRows, id: \.id) { row in
                        Text(row.title ?? row.id ?? "Metric").tag(row.id ?? "")
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("pf-charts-progress-selector")
                if let current = metric.current {
                    Text(value(current, unit: metric.unit ?? ""))
                        .font(StrandFont.subhead.weight(.semibold))
                }
                if let previous = metric.previous, previous.isFinite {
                    PFChartsLook.caption("Previous reading: \(value(previous, unit: metric.unit ?? "")). A single comparison is not a trend.")
                }
                progressChart(metric)
                if metric.scope == "device_estimate" {
                    EmptyView()
                } else if metric.scope == "modality" {
                    PFChartsLook.caption("\(metric.n ?? 0) earlier same-modality readings; varied workouts are not used as a like-for-like baseline.")
                } else if let baseline = metric.baseline, baseline.isFinite, (metric.n ?? 0) >= 3 {
                    PFChartsLook.caption("Previous median: \(value(baseline, unit: metric.unit ?? "")) from \(metric.n ?? 0) matching readings.")
                } else {
                    PFChartsLook.caption("\(metric.n ?? 0) earlier readings; at least 3 are needed for a baseline.")
                }
                if let recent = metric.recent, recent.isFinite, let prior = metric.prior, prior.isFinite,
                   (metric.recentN ?? 0) >= 3, (metric.priorN ?? 0) >= 3 {
                    PFChartsLook.caption("Last 28 days: \(value(recent, unit: metric.unit ?? "")); previous 28: \(value(prior, unit: metric.unit ?? "")) (\(metric.recentN ?? 0) and \(metric.priorN ?? 0) readings).")
                } else if metric.scope != "device_estimate" {
                    PFChartsLook.caption("Not enough matching readings for a four-week performance trend.")
                }
                PFChartsLook.caption(metric.scopeNote ?? "Matching written protocols and surface/incline only. These are differences, not proof of improvement: effort, conditions and recovery method still matter.")
            } else {
                PFChartsLook.caption("No matching performance series can be drawn from the available evidence. Recovery values and their method are listed in the review.")
            }
        }
        .containerIdentifier("pf-charts-progress")
    }

    private func progressChart(_ metric: PFWorkoutCharts.ProgressMetric) -> some View {
        Chart {
            ForEach(Array(metric.points.enumerated()), id: \.offset) { _, point in
                LineMark(x: .value(metric.scope == "device_estimate" ? "Measurement date" : "Workout date", Date(timeIntervalSince1970: point.t)), y: .value("Reading", point.v))
                    .foregroundStyle(StrandPalette.accent)
                PointMark(x: .value(metric.scope == "device_estimate" ? "Measurement date" : "Workout date", Date(timeIntervalSince1970: point.t)), y: .value("Reading", point.v))
                    .foregroundStyle(StrandPalette.accent)
            }
            if let baseline = metric.baseline, baseline.isFinite, (metric.n ?? 0) >= 3 {
                RuleMark(y: .value("Previous median", baseline))
                    .foregroundStyle(StrandPalette.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartYScale(domain: PFChartMark.domain(metric.points.map { $0.v } + (metric.baseline.map { [$0] } ?? [])))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .chartYAxis {
            AxisMarks { tick in
                AxisGridLine()
                AxisValueLabel {
                    if let number = tick.as(Double.self) { Text(value(number, unit: metric.unit ?? "")) }
                }
            }
        }
        .frame(height: 150)
    }
}

struct PFChartsTrainingWeeksCard: View {
    let charts: PFWorkoutCharts

    var body: some View {
        PFCard("Recorded training time", icon: "calendar") {
            ForEach(Array(charts.trainingWeekRows.enumerated()), id: \.offset) { index, week in
                VStack(alignment: .leading, spacing: 4) {
                    Text(index == 0 ? "Last 7 days" : "Previous 7 days")
                        .font(StrandFont.subhead.weight(.semibold))
                    Text("\((week.recordedMinutes ?? 0).formatted(.number.precision(.fractionLength(0...1)))) minutes · \(week.recordings ?? 0) recordings")
                        .font(StrandFont.subhead)
                    PFChartsLook.caption("\(week.from ?? "") – \(week.through ?? "")")
                }
            }
            PFChartsLook.caption("Equal rolling 7-day windows ending with this activity record. Recorded or reported time may omit earlier work. More training time alone is not performance improvement.")
        }
        .containerIdentifier("pf-charts-training-weeks")
    }
}

// MARK: Not in this recording

struct PFChartsMissingCard: View {
    let charts: PFWorkoutCharts

    var body: some View {
        PFCard("Not in this recording", icon: "info.circle") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(charts.missingRows.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 2) {
                        if let what = item.what {
                            Text(what)
                                .font(StrandFont.subhead.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let why = item.why { PFChartsLook.caption(why) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .containerIdentifier("pf-charts-missing")
    }
}

/// Uses the same cursor as the heart-rate chart. No interpolation across gaps.
private struct PFWristTrace: View {
    let points: [PFWhoopSupplement.Movement]
    let windows: [PFChartSpan]
    let seconds: Double
    @Binding var cursor: Double?

    private var work: [PFChartSpan] {
        windows.filter { $0.kind == "work" && ($0.basis == "confirmed" || $0.basis == "recorded") }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("WHOOP · High wrist movement").font(StrandFont.subhead.weight(.semibold))
            Chart {
                ForEach(work) { block in
                    RectangleMark(xStart: .value("Start", block.startS / 60), xEnd: .value("End", block.endS / 60))
                        .foregroundStyle(PFColor.sky.opacity(0.15))
                }
                ForEach(Array(points.enumerated()), id: \.element.id) { index, point in
                    let mid = (point.start + point.end) / 120
                    LineMark(x: .value("Minute", mid), y: .value("High motion %", point.high),
                             series: .value("Segment", point.segment))
                        .foregroundStyle(StrandPalette.accent)
                        .accessibilityLabel(PFFormat.clock(point.start))
                        .accessibilityValue("\(Safe.int(point.high)) percent")
                    if (index == 0 || points[index-1].segment != point.segment)
                        && (index+1 == points.count || points[index+1].segment != point.segment) {
                        PointMark(x: .value("Minute", mid), y: .value("High motion %", point.high))
                            .foregroundStyle(StrandPalette.accent)
                    }
                }
                if let cursor {
                    RuleMark(x: .value("Time", cursor)).foregroundStyle(StrandPalette.textSecondary)
                }
            }
            .chartXScale(domain: 0...(seconds / 60))
            .chartYScale(domain: 0...100)
            .chartYAxis { AxisMarks(position: .leading, values: [0, 50, 100]) }
            .pfChartMinutesAxis()
            .chartXSelection(value: $cursor)
            .frame(height: 108)
            if let cursor {
                if let p = points.first(where: { $0.start <= cursor * 60 && $0.end > cursor * 60 }) {
                    PFChartsLook.caption("\(PFFormat.clock(p.start))–\(PFFormat.clock(p.end)) · High motion for \(Safe.int(p.high))% of measured seconds")
                } else {
                    PFChartsLook.caption("No movement reading here")
                }
            } else {
                PFChartsLook.caption("Share of measured seconds (%)" + (work.isEmpty ? "" : " · Shading marks work"))
            }
        }
    }
}
