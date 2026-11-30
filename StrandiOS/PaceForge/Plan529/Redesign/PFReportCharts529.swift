import SwiftUI
import Charts
import StrandDesign

/// The heart rate of one workout: one line from Garmin (the bike app for a ride). The strap's line is drawn only inside a shaded stretch
/// where the two disagree, and where it fills a gap in Garmin's, under its label. A gap wider than one bucket breaks the line.
struct PFReportHeartChart529: View {
    let heart: PFWorkoutReportDoc.Heart
    var isRide = false

    private static let main = Color(hex: "#4D9BFF")
    private static let strap = PFWeekColor529.amber

    private struct Line: Identifiable {
        let id: String
        let isStrap: Bool
        let points: [PFReportSeries.Point]
    }

    private var disagreements: [PFWorkoutReportDoc.Stretch] { heart.disagreements ?? [] }
    private var filled: [PFWorkoutReportDoc.Stretch] { heart.strapFilled ?? [] }
    private var marks: [PFWorkoutReportDoc.Stretch] { heart.marks ?? [] }
    private var duration: Double { max(heart.durationS ?? 0, 1) }

    private var lines: [Line] {
        var out = PFReportSeries.runs(heart.series, bucket: heart.bucketS).enumerated().map {
            Line(id: "main-\($0.offset)", isStrap: false, points: $0.element)
        }
        for (index, stretch) in disagreements.enumerated() {
            // The strap's points are drawn only inside their own stretch.
            let inside = (stretch.strap ?? []).filter { pair in
                pair.count >= 2 && pair[0] >= (stretch.fromS ?? 0) && pair[0] <= (stretch.toS ?? duration)
            }
            for (run, points) in PFReportSeries.runs(inside, bucket: heart.bucketS).enumerated() {
                out.append(Line(id: "apart-\(index)-\(run)", isStrap: true, points: points))
            }
        }
        for (index, stretch) in filled.enumerated() {
            for (run, points) in PFReportSeries.runs(stretch.points, bucket: heart.bucketS).enumerated() {
                out.append(Line(id: "filled-\(index)-\(run)", isStrap: true, points: points))
            }
        }
        return out
    }

    var body: some View {
        let drawn = lines
        let domain = PFReportAxis529.domain(drawn.flatMap { $0.points.map { $0.v } })
        VStack(alignment: .leading, spacing: 4) {
            Chart {
                bands
                partStarts
                heartLines(drawn)
            }
            .chartXScale(domain: 0...duration)
            .chartYScale(domain: domain)
            .chartXAxis { PFReportAxis529.time(duration: duration, marks: marks) }
            .frame(height: 160)
            .accessibilityLabel("Heart rate through the workout")
            .accessibilityIdentifier("pf-report-heart-chart")
            legend
        }
    }

    @ChartContentBuilder private var bands: some ChartContent {
        ForEach(Array(disagreements.enumerated()), id: \.offset) { _, stretch in
            RectangleMark(xStart: .value("From", stretch.fromS ?? 0), xEnd: .value("To", stretch.toS ?? 0))
                .foregroundStyle(Self.strap.opacity(0.18))
        }
        ForEach(Array(filled.enumerated()), id: \.offset) { _, stretch in
            RectangleMark(xStart: .value("From", stretch.fromS ?? 0), xEnd: .value("To", stretch.toS ?? 0))
                .foregroundStyle(NoopLook.textTertiary.opacity(0.15))
        }
    }

    @ChartContentBuilder private var partStarts: some ChartContent {
        ForEach(marks.compactMap { $0.fromS }.filter { $0 > 0 }, id: \.self) { from in
            RuleMark(x: .value("Part starts", from))
                .foregroundStyle(NoopLook.textTertiary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
        }
    }

    @ChartContentBuilder private func heartLines(_ drawn: [Line]) -> some ChartContent {
        ForEach(drawn) { line in
            ForEach(Array(line.points.enumerated()), id: \.offset) { _, point in
                LineMark(x: .value("Time", point.t), y: .value("bpm", point.v), series: .value("Line", line.id))
                    .foregroundStyle(line.isStrap ? Self.strap : Self.main)
                    .lineStyle(StrokeStyle(lineWidth: 1.8, dash: line.isStrap ? [4, 3] : []))
            }
        }
        // A run of one point draws no line.
        ForEach(drawn.filter { $0.points.count == 1 }) { line in
            PointMark(x: .value("Time", line.points[0].t), y: .value("bpm", line.points[0].v))
                .symbolSize(10)
                .foregroundStyle(line.isStrap ? Self.strap : Self.main)
        }
    }

    private var legend: some View {
        var words = [Text("\u{2014} " + (isRide ? "Bike app" : "Garmin")).foregroundColor(Self.main)]
        if !disagreements.isEmpty { words.append(Text("shaded: the strap disagrees (- -)").foregroundColor(Self.strap)) }
        words.append(contentsOf: Set(filled.compactMap { $0.label }).sorted().map { Text("grey: \($0) (- -)").foregroundColor(NoopLook.textSecondary) })
        return LookFlowLayout(spacing: 12, lineSpacing: 2) {
            ForEach(Array(words.enumerated()), id: \.offset) { _, word in word.font(.system(.caption)) }
        }
    }
}

/// One small line chart of the running form (cadence, stride).
struct PFReportLineChart529: View {
    let chart: PFWorkoutReportDoc.LineChart

    var body: some View {
        let points = (chart.points ?? []).filter { $0.count >= 2 }.map { PFReportSeries.Point(t: $0[0], v: $0[1]) }
        let duration = max(chart.durationS ?? points.last?.t ?? 0, 1)
        Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                LineMark(x: .value("Time", point.t), y: .value("Value", point.v))
                    .foregroundStyle(chart.key == "stride" ? PFWeekColor529.amber : Color(hex: "#4D9BFF"))
                    .lineStyle(StrokeStyle(lineWidth: 1.8))
            }
        }
        .chartXScale(domain: 0...duration)
        .chartYScale(domain: PFReportAxis529.domain(points.map { $0.v }))
        .chartXAxis { PFReportAxis529.time(duration: duration, marks: []) }
        .frame(height: 100)
        .accessibilityLabel(chart.title ?? "Chart")
        .accessibilityIdentifier("pf-report-chart-\(chart.key ?? "line")")
    }
}

enum PFReportAxis529 {
    /// The values' own range, widened to whole tens so the grid lines read as numbers.
    static func domain(_ values: [Double]) -> ClosedRange<Double> {
        guard let low = values.min(), let high = values.max() else { return 0...10 }
        let bottom = (low / 10).rounded(.down) * 10
        let top = (high / 10).rounded(.up) * 10
        return bottom...max(top, bottom + 10)
    }

    /// The names of the parts under their middles; without parts, the start and the length in minutes.
    @AxisContentBuilder static func time(duration: Double, marks: [PFWorkoutReportDoc.Stretch]) -> some AxisContent {
        let named: [(at: Double, text: String)] = marks.compactMap { mark in
            guard let from = mark.fromS, let to = mark.toS, let label = mark.label else { return nil }
            return ((from + to) / 2, label)
        }
        let ends: [(at: Double, text: String)] = [(0, "0 min"), (duration, "\(Int((duration / 60).rounded())) min")]
        let labels = named.isEmpty ? ends : named
        AxisMarks(values: labels.map { $0.at }) { value in
            AxisValueLabel(anchor: value.index == 0 && named.isEmpty ? .topLeading : (named.isEmpty ? .topTrailing : .top),
                           collisionResolution: .greedy) {
                if labels.indices.contains(value.index) { Text(labels[value.index].text) }
            }
        }
    }
}
