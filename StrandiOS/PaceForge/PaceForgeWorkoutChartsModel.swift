import Foundation

// The heart-rate-by-device charts of a finished workout: `GET api/workout-charts?activity_id=`. Foundation only, so the logic tests
// compile it; the views and the loader are in PaceForgeWorkoutCharts.swift.

enum PFChartDevice: String {
    case garmin
    case whoop
}

struct PFChartPoint: Equatable {
    /// Seconds from the start of the recording.
    let t: Double
    let v: Double
}

/// One unbroken stretch of a trace. A gap in the recording ends a series and starts the next one.
struct PFChartSeries: Identifiable {
    let id: String
    let device: PFChartDevice?
    let points: [PFChartPoint]
}

/// One plotted point, flattened so a chart needs a single ForEach.
struct PFChartMark: Identifiable {
    let id: Int
    let series: String
    let device: PFChartDevice?
    let t: Double
    let v: Double

    /// Fit a line chart to its recorded metric, retaining small stride changes and negative pace coordinates.
    static func domain(_ values: [Double]) -> ClosedRange<Double> {
        let finite = values.filter { $0.isFinite }
        guard let lo = finite.min(), let hi = finite.max() else { return 0...1 }
        let pad = max(max((hi - lo) * 0.1, abs(lo) * 0.01), 0.01)
        return (lo - pad)...(hi + pad)
    }

    static func flatten(_ series: [PFChartSeries]) -> [PFChartMark] {
        var marks: [PFChartMark] = []
        for line in series {
            for point in line.points {
                marks.append(PFChartMark(id: marks.count, series: line.id, device: line.device, t: point.t, v: point.v))
            }
        }
        return marks
    }
}

struct PFChartSpan: Identifiable {
    var motionRep: Int? = nil
    var windowID: String? = nil
    var rep: Int? = nil
    var tag: String? {
        switch kind {
        case "work":
            if let motionRep { return String(motionRep) }
            return rep.map { "W\($0)" } ?? "Work"
        case "warmup": return "WU"
        case "cooldown": return "CD"
        default: return nil
        }
    }

    var timingLabel: String {
        switch basis {
        case "hr_detected": return "Estimated from heart rate"
        case "estimated": return motionRep == nil ? "Estimated timing" : "Estimated from WHOOP motion"
        case "planned": return "Prescribed timing"
        case "confirmed": return "Athlete-confirmed timing"
        default: return "Recorded timing"
        }
    }

    let id: Int
    let startS: Double
    let endS: Double
    let kind: String?
    let label: String?
    let basis: String?
}

struct PFChartZoneEdge: Identifiable {
    let zone: Int
    let low: Double
    var id: Int { zone }
}

struct PFChartZoneTime: Identifiable {
    let zone: Int
    let seconds: Double
    var id: Int { zone }
}

struct PFChartRunChannel: Identifiable {
    let id: String
    let title: String
    let unit: String?
    let averagedS: Double?
    let series: [PFChartSeries]
    /// The athlete's usual value, only when the server marks it valid.
    let usual: Double?
}

enum PFChartSegments {
    /// `[[t, value]]` pairs as points. A null pair, a null inside a pair or a non-finite number is dropped.
    static func points(_ samples: [[Double?]?]?) -> [PFChartPoint] {
        (samples ?? []).compactMap { pair -> PFChartPoint? in
            guard let pair, pair.count >= 2, let t = pair[0], let v = pair[1], t.isFinite, v.isFinite else { return nil }
            return PFChartPoint(t: t, v: v)
        }
    }

    /// The samples in unbroken stretches: a jump of more than `gap` seconds between neighbours starts a new one, so a line is never
    /// drawn across a stretch where the device recorded nothing. Without a gap the server gave none, and nothing is split.
    static func split(samples: [PFChartPoint], gap: Double?, recordedGaps: [[Double]] = []) -> [[PFChartPoint]] {
        var segments: [[PFChartPoint]] = []
        var current: [PFChartPoint] = []
        for point in samples {
            if let last = current.last, (gap.map { point.t - last.t > $0 } == true
                || recordedGaps.contains(where: { $0.count == 2 && last.t <= $0[0] && point.t >= $0[1] })) {
                segments.append(current)
                current = []
            }
            current.append(point)
        }
        if !current.isEmpty { segments.append(current) }
        return segments
    }

    /// About `limit` points over all stretches. Each stretch keeps its first and last point, so a break never moves.
    static func thinned(_ segments: [[PFChartPoint]], limit: Int = 500) -> [[PFChartPoint]] {
        let total = segments.reduce(0) { $0 + $1.count }
        guard limit > 0, total > limit else { return segments }
        let step = Int((Double(total) / Double(limit)).rounded(.up))
        return segments.map { segment -> [PFChartPoint] in
            var kept = stride(from: 0, to: segment.count, by: step).map { segment[$0] }
            if let last = segment.last, kept.last != last { kept.append(last) }
            return kept
        }
    }

    static func series(prefix: String, device: PFChartDevice?, samples: [[Double?]?]?, gap: Double?, recordedGaps: [[Double]]? = nil, limit: Int = 500) -> [PFChartSeries] {
        let pieces = thinned(split(samples: points(samples), gap: gap, recordedGaps: recordedGaps ?? []), limit: limit)
        return pieces.enumerated().map { index, piece in
            PFChartSeries(id: "\(prefix)-\(index)", device: device, points: piece)
        }
    }
}

/// The document. Every field is optional and unknown keys are ignored, so one odd or missing field never blanks the card.
struct PFWorkoutCharts: Decodable {
    struct Pair<T: Decodable>: Decodable {
        let garmin: T?
        let whoop: T?
    }

    struct Devices: Decodable {
        let garmin: String?
        let whoop: String?
    }

    struct HeartRate: Decodable {
        let samples: [[Double?]?]?
        let averagedS: Double?
        let gapS: Double?
        let gaps: [[Double]]?

        enum CodingKeys: String, CodingKey {
            case samples, gaps
            case averagedS = "averaged_s"
            case gapS = "gap_s"
        }
    }

    struct ZoneLine: Decodable {
        let zone: Int?
        let low: Double?
    }

    struct Zones: Decodable {
        let lines: [ZoneLine?]?
        let timeInZone: Pair<[String: Double]>?

        enum CodingKeys: String, CodingKey {
            case lines
            case timeInZone = "time_in_zone"
        }
    }

    struct Region: Decodable {
        let startS: Double?
        let endS: Double?

        enum CodingKeys: String, CodingKey {
            case startS = "start_s"
            case endS = "end_s"
        }
    }

    struct Disagreement: Decodable {
        let regions: [Region?]?
        let comparedPct: Double?
        enum CodingKeys: String, CodingKey {
            case regions
            case comparedPct = "compared_pct"
        }
    }

    struct Window: Decodable {
        let id: String?
        let label: String?
        let kind: String?
        let startS: Double?
        let endS: Double?
        let basis: String?
        let source: String?
        let rep: Int?

        enum CodingKeys: String, CodingKey {
            case id, label, kind, basis, source, rep
            case startS = "start_s"
            case endS = "end_s"
        }
    }

    struct BlockHeartRate: Decodable {
        let avg: Double?
        let peak: Double?
    }

    struct Block: Decodable {
        let id: String?
        let label: String?
        let kind: String?
        let basis: String?
        let estimated: Bool?
        let garmin: BlockHeartRate?
        let whoop: BlockHeartRate?

        var title: String { label ?? id ?? kind ?? "Block" }
        var isEstimated: Bool { estimated == true || basis == "estimated" || basis == "hr_detected" }

        func heartRate(_ device: PFChartDevice) -> BlockHeartRate? {
            switch device {
            case .garmin: return garmin
            case .whoop: return whoop
            }
        }

        var hasHeartRate: Bool {
            [garmin, whoop].contains { $0?.avg != nil || $0?.peak != nil }
        }
    }

    struct DipHeartRate: Decodable {
        let from: Double?
        let low: Double?
        let dip: Double?
    }

    struct Dip: Decodable {
        let after: String?
        let before: String?
        let basis: String?
        let estimated: Bool?
        let garmin: DipHeartRate?
        let whoop: DipHeartRate?

        var isEstimated: Bool { estimated == true || basis == "estimated" || basis == "hr_detected" }

        func heartRate(_ device: PFChartDevice) -> DipHeartRate? {
            switch device {
            case .garmin: return garmin
            case .whoop: return whoop
            }
        }
    }

    struct Usual: Decodable {
        let value: Double?
        let valid: Bool?
    }

    struct Channel: Decodable {
        let title: String?
        let unit: String?
        let averagedS: Double?
        let gapS: Double?
        let gaps: [[Double]]?
        let samples: [[Double?]?]?
        let usual: Usual?

        enum CodingKeys: String, CodingKey {
            case title, unit, samples, usual, gaps
            case averagedS = "averaged_s"
            case gapS = "gap_s"
        }
    }

    struct Efficiency: Decodable {
        let startS: Double?
        let endS: Double?
        let metresPerBeat: Double?
        enum CodingKeys: String, CodingKey {
            case startS = "start_s"
            case endS = "end_s"
            case metresPerBeat = "m_per_beat"
        }
    }

    struct Run: Decodable {
        let channels: [String: Channel?]?
        let pace: Channel?
        let efficiency: [Efficiency?]?
        let efficiencyUsual: Usual?
        enum CodingKeys: String, CodingKey {
            case channels, pace, efficiency
            case efficiencyUsual = "efficiency_usual"
        }
    }

    struct Bike: Decodable {
        let power: Channel?
        let ftpW: Double?
        let ftpDate: String?
        let caveat: String?
        enum CodingKeys: String, CodingKey {
            case power, caveat
            case ftpW = "ftp_w"
            case ftpDate = "ftp_date"
        }
    }

    struct Erg: Decodable {
        let channels: [String: Channel?]?
        let note: String?
    }

    struct ProgressMetric: Decodable {
        let id: String?
        let title: String?
        let unit: String?
        let samples: [[Double?]?]?
        let current: Double?
        let scope: String?
        let scopeNote: String?
        let previous: Double?
        let baseline: Double?
        let delta: Double?
        let n: Int?
        let recent: Double?
        let prior: Double?
        let recentN: Int?
        let priorN: Int?
        enum CodingKeys: String, CodingKey {
            case id, title, unit, samples, current, scope, previous, baseline, delta, n, recent, prior
            case scopeNote = "scope_note"
            case recentN = "recent_n"
            case priorN = "prior_n"
        }
        var points: [PFChartPoint] {
            PFChartSegments.points(samples).filter { $0.t >= 0 && $0.t <= 4_102_444_800 }.sorted { $0.t < $1.t }
        }
    }

    struct RecordedWeek: Decodable {
        let from: String?
        let through: String?
        let recordings: Int?
        let recordedMinutes: Double?
        enum CodingKeys: String, CodingKey {
            case from, through, recordings
            case recordedMinutes = "recorded_minutes"
        }
    }

    struct Performance: Decodable {
        let series: [ProgressMetric?]?
        let weeks: [RecordedWeek?]?
    }

    struct Missing: Decodable {
        let what: String?
        let why: String?
    }

    let available: Bool?
    struct Exclusion: Decodable {
        let excluded: Bool?
        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            struct Entry: Decodable { let excluded: Bool? }
            excluded = (try? value.decode(Bool.self)) ?? (try? value.decode(Entry.self))?.excluded
        }
    }
    let excluded: Exclusion?
    let activityID: String?
    let elapsedS: Double?
    let revision: String?
    let kind: String?
    let devices: Devices?
    let whoopPending: Bool?
    let hr: Pair<HeartRate>?
    let zones: Zones?
    let disagreement: Disagreement?
    let windows: [Window?]?
    let referenceWindows: [Window?]?
    let blocks: [Block?]?
    let dips: [Dip?]?
    let run: Run?
    let bike: Bike?
    let erg: Erg?
    let performance: Performance?
    let missing: [Missing?]?

    enum CodingKeys: String, CodingKey {
        case available, excluded, kind, devices, hr, zones, disagreement, windows, blocks, dips, run, bike, erg, performance, missing, revision
        case activityID = "activity_id"
        case referenceWindows = "reference_windows"
        case elapsedS = "elapsed_s"
        case whoopPending = "whoop_pending"
    }

    /// nil when the server says "available: false", sent nothing readable, or is not this shape: the charts stay hidden.
    static func parse(_ data: Data?) -> PFWorkoutCharts? {
        guard let data, let doc = try? JSONDecoder().decode(PFWorkoutCharts.self, from: data), doc.available == true else { return nil }
        return doc
    }

    // MARK: Heart rate

    /// The device's name as the server gives it.
    func deviceName(_ device: PFChartDevice) -> String {
        switch device {
        case .garmin: return devices?.garmin ?? "Garmin"
        case .whoop: return devices?.whoop ?? "WHOOP"
        }
    }

    func heartRate(_ device: PFChartDevice) -> HeartRate? {
        switch device {
        case .garmin: return hr?.garmin
        case .whoop: return hr?.whoop
        }
    }

    /// The device's trace in unbroken stretches. WHOOP has none while it is still syncing.
    func series(_ device: PFChartDevice) -> [PFChartSeries] {
        if device == .whoop, whoopPending == true { return [] }
        guard let heartRate = heartRate(device) else { return [] }
        return PFChartSegments.series(prefix: device.rawValue, device: device, samples: heartRate.samples, gap: heartRate.gapS, recordedGaps: heartRate.gaps)
    }

    /// The line under the chart for this device: still syncing, no trace, or shown as an average. nil when there is nothing to say.
    func note(_ device: PFChartDevice) -> String? {
        if device == .whoop, whoopPending == true { return "Waiting for \(deviceName(device)) heart rate for this workout." }
        if series(device).isEmpty { return "No \(deviceName(device)) heart rate for this workout." }
        if let averaged = heartRate(device)?.averagedS { return "\(deviceName(device)) is shown as a \(Safe.int(averaged))-second average." }
        return nil
    }

    // MARK: Zones and shading

    var zoneEdges: [PFChartZoneEdge] {
        var edges: [PFChartZoneEdge] = []
        for line in zones?.lines ?? [] {
            if let line, let zone = line.zone, let low = line.low { edges.append(PFChartZoneEdge(zone: zone, low: low)) }
        }
        return edges.sorted { $0.zone < $1.zone }
    }

    /// Seconds in each zone from the device's own samples. Empty when the device has none.
    func zoneTimes(_ device: PFChartDevice) -> [PFChartZoneTime] {
        let seconds: [String: Double]?
        switch device {
        case .garmin: seconds = zones?.timeInZone?.garmin
        case .whoop: seconds = zones?.timeInZone?.whoop
        }
        var times: [PFChartZoneTime] = []
        for entry in seconds ?? [:] {
            if let zone = Int(entry.key), entry.value.isFinite, entry.value >= 0 { times.append(PFChartZoneTime(zone: zone, seconds: entry.value)) }
        }
        times.sort { $0.zone < $1.zone }
        return times.reduce(0) { $0 + $1.seconds } > 0 ? times : []
    }

    var hasZoneTimes: Bool { !zoneTimes(.garmin).isEmpty || !zoneTimes(.whoop).isEmpty }

    /// Where the two devices disagree.
    var disagreementSpans: [PFChartSpan] {
        var spans: [PFChartSpan] = []
        for region in disagreement?.regions ?? [] {
            if let region, let start = region.startS, let end = region.endS, end > start {
                spans.append(PFChartSpan(id: spans.count, startS: start, endS: end, kind: nil, label: nil, basis: nil))
            }
        }
        return spans
    }

    private var displayedWindows: [Window?] {
        if let windows, !windows.isEmpty { return windows }
        return referenceWindows ?? []
    }

    /// Planned reference timing is a fallback, never evidence of performed work.
    var chartBands: [PFChartSpan] {
        displayedWindows.enumerated().compactMap { index, window in
            guard let window, ["confirmed", "recorded", "estimated", "planned", "hr_detected"].contains(window.basis ?? ""),
                  let start = window.startS, let end = window.endS, start.isFinite, end.isFinite, end > start else { return nil }
            let clippedStart = max(0, start)
            let clippedEnd = elapsedS.flatMap { $0.isFinite && $0 > 0 ? min(end, $0) : nil } ?? end
            guard clippedEnd > clippedStart else { return nil }
            let number = window.source == "whoop_motion" && (window.rep ?? 0) > 0 ? window.rep : nil
            return PFChartSpan(motionRep: number, windowID: window.id, rep: window.rep, id: index, startS: clippedStart, endS: clippedEnd, kind: window.kind, label: window.label, basis: window.basis)
        }
    }

    var windowSpans: [PFChartSpan] { chartBands.filter { $0.kind != "rest" } }

    /// The chip and the chart share an ID. A plan-only reference must never get a measured HR.
    var efforts: [PFChartSpan] {
        guard windows?.isEmpty == false else { return [] }
        return windowSpans.filter { $0.kind == "work" && $0.windowID?.isEmpty == false }
    }

    func average(for span: PFChartSpan, device: PFChartDevice) -> Double? {
        guard let id = span.windowID, span.basis != "planned",
              let block = (blocks ?? []).compactMap({ $0 }).first(where: { $0.id == id && $0.kind == "work" })
        else { return nil }
        return block.heartRate(device)?.avg
    }

    static func timeTicks(_ seconds: Double) -> [Double] {
        guard seconds.isFinite, seconds > 0 else { return [0] }
        let steps: [Double] = [5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600]
        let step = steps.first { $0 >= seconds / 4 } ?? ceil(seconds / 3)
        var ticks: [Double] = [0]
        var t = step
        while t < seconds - step / 2 {
            ticks.append(t)
            t += step
        }
        return ticks + [seconds]
    }

    private func nearest(_ seconds: Double, trace: HeartRate) -> Double? {
        guard let pairs = trace.samples, !pairs.isEmpty, let gap = trace.gapS, seconds.isFinite,
              !(trace.gaps ?? []).contains(where: { $0.count >= 2 && $0[0] < seconds && seconds < $0[1] }) else { return nil }
        var lo = 0
        var hi = pairs.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            guard let pair = pairs[mid], !pair.isEmpty, let t = pair[0] else { return nil }
            if t < seconds { lo = mid + 1 } else { hi = mid }
        }
        var best: Double?
        var distance = Double.infinity
        for index in max(0, lo - 1)...lo {
            guard let pair = pairs[index], pair.count >= 2, let t = pair[0], let value = pair[1] else { continue }
            let delta = abs(t - seconds)
            if delta < distance && delta <= gap / 2 { best = value; distance = delta }
        }
        return best
    }

    func sample(at seconds: Double, device: PFChartDevice) -> Double? {
        guard let trace = heartRate(device) else { return nil }
        return nearest(seconds, trace: trace)
    }

    /// Keep disagreement shading between matching samples only. Split at device gaps.
    var disagreementPolygons: [[PFChartPoint]] {
        guard let garmin = hr?.garmin, let whoop = hr?.whoop, whoopPending != true else { return [] }
        let segments = PFChartSegments.split(samples: PFChartSegments.points(whoop.samples),
                                             gap: whoop.gapS, recordedGaps: whoop.gaps ?? [])
        var polygons: [[PFChartPoint]] = []
        for region in disagreementSpans {
            for segment in segments {
                var upper: [PFChartPoint] = []
                var lower: [PFChartPoint] = []
                func finish() {
                    if upper.count > 1 { polygons.append(upper + Array(lower.reversed())) }
                    upper.removeAll()
                    lower.removeAll()
                }
                for point in segment where point.t >= region.startS && point.t <= region.endS {
                    guard let paired = nearest(point.t, trace: garmin) else { finish(); continue }
                    upper.append(point)
                    lower.append(PFChartPoint(t: point.t, v: paired))
                }
                finish()
            }
        }
        return polygons
    }

    func halfMedians(_ device: PFChartDevice) -> (Double, Double)? {
        guard let elapsedS, elapsedS > 0 else { return nil }
        let points = PFChartSegments.points(heartRate(device)?.samples)
        func median(_ values: [Double]) -> Double? {
            guard values.count >= 2 else { return nil }
            let sorted = values.sorted()
            return (sorted[values.count / 2] + sorted[(values.count - 1) / 2]) / 2
        }
        guard let first = median(points.filter { $0.t < elapsedS / 2 }.map(\.v)),
              let second = median(points.filter { $0.t >= elapsedS / 2 }.map(\.v)) else { return nil }
        return (first, second)
    }

    var windowBasisCaption: String? {
        if windowSpans.contains(where: { $0.basis == "hr_detected" }) {
            return "Heart rate changes suggest these effort and rest periods. They cannot confirm completed reps."
        }
        let count = windowSpans.compactMap { $0.motionRep }.count
        if count > 0 {
            return "\(count) numbered efforts estimated from WHOOP wrist movement. Each band may include rest. Movement alone cannot confirm pace or power."
        }
        if windowSpans.contains(where: { $0.basis == "planned" }) {
            return "Dashed bands show prescribed positions from an assumed start, not detected execution."
        }
        let bases = Set(displayedWindows.compactMap { $0?.basis }).intersection(["confirmed", "recorded", "estimated"])
        guard !bases.isEmpty else { return nil }
        return "Shaded work blocks: " + bases.sorted().joined(separator: ", ") + " timing. Estimated timing does not confirm completion."
    }

    var estimatedWindowSpans: [PFChartSpan] {
        windowSpans.filter { span in (windows ?? []).contains { $0?.basis == "estimated" && $0?.startS == span.startS } }
    }

    // MARK: Blocks, dips, missing, run

    var blockRows: [Block] { (blocks ?? []).compactMap { $0 }.filter { $0.hasHeartRate } }

    var dipRows: [Dip] { (dips ?? []).compactMap { $0 }.filter { $0.garmin != nil || $0.whoop != nil } }

    /// The label of the block with this id; nil when the document has no such block.
    func blockTitle(_ id: String?) -> String? {
        guard let id else { return nil }
        return (blocks ?? []).compactMap { $0 }.first { $0.id == id }?.title
    }

    var missingRows: [Missing] { (missing ?? []).compactMap { $0 }.filter { $0.what != nil } }

    private func channel(_ data: Channel?, id: String, title: String, usual: Double? = nil) -> PFChartRunChannel? {
        guard let data else { return nil }
        let lines = PFChartSegments.series(prefix: id, device: nil, samples: data.samples, gap: data.gapS, recordedGaps: data.gaps ?? [])
        guard !lines.isEmpty else { return nil }
        return PFChartRunChannel(id: id, title: title, unit: data.unit, averagedS: data.averagedS, series: lines, usual: usual)
    }

    var paceChannel: PFChartRunChannel? { channel(run?.pace, id: "pace", title: "Recorded pace") }

    var ergPaceChannel: PFChartRunChannel? { channel(erg?.channels?["pace_500m_s"] ?? nil, id: "erg-pace", title: "Erg pace") }

    var ergChannels: [PFChartRunChannel] {
        ["power_w", "speed_m_s", "stroke_rate"].compactMap { key in
            guard key != "power_w" || bikePowerChannel == nil,
                  let slot = erg?.channels?[key], let data = slot else { return nil }
            return channel(data, id: "erg-\(key)", title: data.title ?? key)
        }
    }

    var progressRows: [ProgressMetric] {
        (performance?.series ?? []).compactMap { $0 }.filter {
            guard let id = $0.id, !id.isEmpty, let current = $0.current, current.isFinite else { return false }
            return !$0.points.isEmpty
        }
    }

    var trainingWeekRows: [RecordedWeek] {
        (performance?.weeks ?? []).compactMap { $0 }.filter {
            guard let minutes = $0.recordedMinutes, minutes.isFinite, minutes >= 0 else { return false }
            return ($0.recordings ?? -1) >= 0
        }
    }

    var bikePowerChannel: PFChartRunChannel? {
        let ftp = (bike?.ftpW).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        return channel(bike?.power, id: "bike-power", title: "Power against FTP", usual: ftp)
    }

    var efficiencyRows: [Efficiency] {
        (run?.efficiency ?? []).compactMap { $0 }.filter {
            guard let start = $0.startS, let end = $0.endS, let value = $0.metresPerBeat else { return false }
            return start.isFinite && end.isFinite && end > start && value.isFinite && value > 0
        }
    }

    static let runChannelOrder = ["cadence", "stride_m", "gct_ms", "vo_cm", "vr_pct", "power_w"]

    var runChannels: [PFChartRunChannel] {
        guard let channels = run?.channels else { return [] }
        var rows: [PFChartRunChannel] = []
        for key in Self.runChannelOrder {
            guard let slot = channels[key], let channel = slot else { continue }
            let lines = PFChartSegments.series(prefix: key, device: nil, samples: channel.samples, gap: channel.gapS, recordedGaps: channel.gaps, limit: 300)
            if lines.isEmpty { continue }
            rows.append(PFChartRunChannel(id: key, title: channel.title ?? key, unit: channel.unit, averagedS: channel.averagedS,
                                          series: lines, usual: channel.usual?.valid == true ? channel.usual?.value : nil))
        }
        return rows
    }
}

enum PFChartsPhase {
    case idle
    case loading
    case notConfigured
    case failed
    case unavailable
    case ready(PFWorkoutCharts)

    func waitingForWhoop(activityID: String) -> Bool {
        guard case .ready(let current) = self else { return false }
        return current.activityID == activityID && current.whoopPending == true
    }

    /// What a fetched document shows: the charts, or "unavailable" for a document that is not readable or says it is not available.
    static func resolve(_ data: Data?, failed: Bool, activityID: String? = nil) -> PFChartsPhase {
        guard !failed else { return .failed }
        if let charts = PFWorkoutCharts.parse(data) {
            if let activityID {
                guard charts.activityID == activityID, let revision = charts.revision, !revision.isEmpty else { return .failed }
            }
            return .ready(charts)
        }
        return failed ? .failed : .unavailable
    }
}
