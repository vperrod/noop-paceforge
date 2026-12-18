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

    func load(_ activityID: String?) async {
        requestGeneration += 1
        let generation = requestGeneration
        guard PFAPI.isConfigured else { phase = .notConfigured; return }
        guard let id = activityID?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty,
              let query = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { phase = .idle; return }
        phase = .loading
        let fetched = await PFAPI.fetchDoc("api/workout-charts?activity_id=\(query)")
        // A cancelled fetch belongs to an id that is already stale; the newer one sets the state.
        guard !Task.isCancelled, generation == requestGeneration else { return }
        phase = PFChartsPhase.resolve(fetched.data, failed: fetched.failed, activityID: id)
    }
}

private enum PFChartsLook {
    /// Garmin keeps the colour of the heart-rate trace above it; WHOOP takes the rest blue.
    static func color(_ device: PFChartDevice?) -> Color {
        switch device {
        case .garmin?: return StrandPalette.statusCritical
        case .whoop?: return StrandPalette.restColor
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
    let phase: PFChartsPhase
    var section: PFWorkoutChartsSection = .all

    var body: some View {
        switch phase {
        case .ready(let charts):
            PFWorkoutChartsContent(charts: charts, section: section)
        case .failed:
            // `.unavailable` (strength, manual) draws nothing: no empty rows or notes on a workout with no charts.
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
    var section: PFWorkoutChartsSection = .all
    @State private var source: PFChartSource = .garmin

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if section == .all || section == .primary || section == .execution {
                if !charts.series(.garmin).isEmpty || !charts.series(.whoop).isEmpty { mainCard }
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
        let windows = charts.windowSpans
        PFCard("Heart rate by device", icon: "waveform.path.ecg") {
            VStack(alignment: .leading, spacing: 12) {
                picker
                if source == .both { legend }
                if !lines.isEmpty {
                    PFHRByDeviceChart(series: lines, edges: charts.zoneEdges,
                                      disagreement: source == .both ? charts.disagreementSpans : [], windows: windows, elapsedS: charts.elapsedS)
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
    }

    private var picker: some View {
        SegmentedPillControl([PFChartSource.garmin, .whoop, .both], selection: $source,
                             adaptsToAvailableWidth: true, fillsAvailableWidth: true) { value in
            switch value {
            case .garmin: return charts.deviceName(.garmin)
            case .whoop: return charts.deviceName(.whoop)
            case .both: return "Both"
            }
        }
        .accessibilityIdentifier("pf-charts-source")
    }

    private var legend: some View {
        HStack(spacing: 14) {
            ForEach(PFChartsLook.devices, id: \.rawValue) { device in
                HStack(spacing: 6) {
                    Circle().fill(PFChartsLook.color(device)).frame(width: 8, height: 8)
                    Text(charts.deviceName(device))
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
            }
        }
    }
}

// MARK: Chart

/// One line per unbroken stretch of each device, the zone floors as dashed rules labelled in the right margin, and light bands where
/// the two devices disagree or where the timing of a rep is only estimated.
struct PFHRByDeviceChart: View {
    let series: [PFChartSeries]
    let edges: [PFChartZoneEdge]
    let disagreement: [PFChartSpan]
    let windows: [PFChartSpan]
    var elapsedS: Double? = nil

    private func sectionColor(_ span: PFChartSpan) -> Color {
        switch span.kind {
        case "work", "test": return PFWeekColor529.teal
        case "warmup", "cooldown": return PFWeekColor529.blue
        case "round", "strength_set": return PFWeekColor529.amber
        default: return StrandPalette.textTertiary
        }
    }

    var body: some View {
        let marks = PFChartMark.flatten(series)
        let values = marks.map { $0.v }
        let lo = ((values.min() ?? 60) - 6).rounded(.down)
        let hi = ((values.max() ?? 180) + 8).rounded(.up)
        let floors = edges.filter { $0.low >= lo && $0.low <= hi }
        Chart {
            ForEach(windows) { span in
                RectangleMark(xStart: .value("Start", span.startS / 60), xEnd: .value("End", span.endS / 60),
                              yStart: .value("Low", lo), yEnd: .value("High", hi))
                    .foregroundStyle(sectionColor(span).opacity(span.motionRep != nil ? 0.23 : (["estimated", "planned"].contains(span.basis ?? "") ? 0.1 : 0.2)))
                    .accessibilityLabel(span.label ?? span.kind ?? "Workout section")
                    .accessibilityValue(span.basis == "planned" ? "Planned timing; start unconfirmed" : span.basis == "estimated" ? "Estimated timing" : span.basis == "confirmed" ? "Athlete-confirmed timing" : "Recorded timing")
                    .annotation(position: .overlay, alignment: .top, spacing: 2) {
                        if let number = span.motionRep {
                            Text(String(number))
                                .font(.caption2.weight(.bold)).monospacedDigit()
                                .foregroundStyle(StrandPalette.textPrimary)
                                .lineLimit(1).minimumScaleFactor(0.65)
                        } else if (span.endS - span.startS) / max(max(elapsedS ?? 0, marks.map(\.t).max() ?? 1), 1) >= 0.04,
                           let label = span.label {
                            Text((["estimated", "planned"].contains(span.basis ?? "") ? "≈ " : "") + label)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                if ["estimated", "planned"].contains(span.basis ?? "") {
                    RuleMark(x: .value("Estimated start", span.startS / 60))
                        .foregroundStyle(sectionColor(span).opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 2]))
                }
            }
            ForEach(disagreement) { span in
                RectangleMark(xStart: .value("From", span.startS / 60), xEnd: .value("To", span.endS / 60),
                              yStart: .value("Low", lo), yEnd: .value("High", hi))
                    .foregroundStyle(StrandPalette.statusWarning.opacity(0.16))
            }
            ForEach(marks) { mark in
                LineMark(x: .value("Minutes", mark.t / 60), y: .value("Heart rate", mark.v), series: .value("Stretch", mark.series))
                    .foregroundStyle(PFChartsLook.color(mark.device))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            // A stretch with one reading has no line to draw; show it as a dot so the reading is not lost.
            ForEach(marks.filter { lone in marks.filter { $0.series == lone.series }.count == 1 }) { mark in
                PointMark(x: .value("Minutes", mark.t / 60), y: .value("Heart rate", mark.v))
                    .foregroundStyle(PFChartsLook.color(mark.device))
                    .symbolSize(18)
            }
            ForEach(floors) { edge in
                RuleMark(y: .value("Zone", edge.low))
                    .foregroundStyle(StrandPalette.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartYScale(domain: lo...hi)
        .chartXScale(domain: 0...max(((elapsedS.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }) ?? marks.map(\.t).max() ?? 60) / 60, 1))
        .pfChartMinutesAxis()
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
        .frame(height: 210)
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

struct PFChartsBlocksCard: View {
    let charts: PFWorkoutCharts
    private let hiding = PFHiding()

    /// The longest bar: the highest peak (or average) of any block, so the bars compare across blocks and devices.
    private var scale: Double {
        var highest = 1.0
        for block in charts.blockRows {
            for device in PFChartsLook.devices {
                if let hr = block.heartRate(device) { highest = max(highest, hr.peak ?? hr.avg ?? 0) }
            }
        }
        return highest
    }

    var body: some View {
        let rows = charts.blockRows
        let full = scale
        PFCard("Heart rate in each block", icon: "chart.bar.fill") {
            VStack(alignment: .leading, spacing: 14) {
                PFChartsLook.caption("Solid bar: average. Light bar: peak.")
                ForEach(Array(rows.enumerated()), id: \.offset) { _, block in
                    blockRow(block, full: full)
                }
                if rows.contains(where: { $0.isEstimated }) {
                    PFChartsLook.caption("* Estimated timing, not recorded.")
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

    private func blockRow(_ block: PFWorkoutCharts.Block, full: Double) -> some View {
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
                        PFChartsBar(outer: (hr.peak ?? hr.avg).map { $0 / full }, inner: hr.avg.map { $0 / full },
                                    color: PFChartsLook.color(device))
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
