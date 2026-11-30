import Foundation

/// data/workout-report/<report id>.json: one finished workout, every figure and every word written by the server. The phone draws what is
/// there and nothing else: it never computes a figure or rewords a line. Every block is optional.
struct PFWorkoutReportDoc: Codable, Equatable {
    var version: Int?
    var reportId: String?
    /// activity | ride
    var kind: String?
    var header: Header?
    var results: Results?
    var target: Target?
    var pieces: Pieces?
    var heart: Heart?
    var form: Form?
    var recovery: Recovery?
    var load: Load?
    var gaps: [String]?
    var meaning: Meaning?

    struct Header: Codable, Equatable {
        var title: String?
        var dateLabel: String?
        var headline: Headline?
    }

    struct Headline: Codable, Equatable {
        var value: String?
        var label: String?
        var mark: String?
    }

    /// A label and its value, with what the server adds beside it: a change, a note or how the value was made.
    struct Row: Codable, Equatable {
        var label: String?
        var value: String?
        var delta: String?
        var note: String?
        var mark: String?
    }

    struct Table: Codable, Equatable {
        var title: String?
        var columns: [String]?
        var rows: [[String]]?

        /// As it is up to five columns; a wider one with its rows as columns, the first column's cells as the headings.
        var fitted: Table {
            guard let columns, columns.count > 5, let rows, !rows.isEmpty else { return self }
            func cell(_ row: [String], _ index: Int) -> String { index < row.count ? row[index] : "\u{2013}" }
            return Table(title: title, columns: [columns[0]] + rows.map { cell($0, 0) },
                         rows: (1..<columns.count).map { index in [columns[index]] + rows.map { cell($0, index) } })
        }
    }

    struct Results: Codable, Equatable {
        var title: String?
        var parts: [Part]?
        var typed: [Row]?
        /// Values read from the TrueCoach entry, each with its own mark.
        var truecoach: [Row]?
        var calculated: [Row]?
        var checks: [String]?
    }

    struct Part: Codable, Equatable {
        var label: String?
        var name: String?
        var text: String?
        var source: String?
        var planned: String?
    }

    struct Target: Codable, Equatable {
        var title: String?
        var sourceLabel: String?
        var text: String?
        var table: Table?
    }

    struct Pieces: Codable, Equatable {
        var title: String?
        var sourceLabel: String?
        var columns: [String]?
        var rows: [[String]]?

        var table: Table { Table(columns: columns, rows: rows) }
    }

    /// A stretch of the heart-rate chart. `strap` (a disagreement) and `points` (a gap filled from the strap) are `[second, bpm]` pairs.
    struct Stretch: Codable, Equatable {
        var fromS: Double?
        var toS: Double?
        var label: String?
        var strap: [[Double]]?
        var points: [[Double]]?
    }

    struct Zone: Codable, Equatable {
        var zone: Int?
        var minutes: Double?
        var label: String?
        var value: String?
    }

    struct Zones: Codable, Equatable {
        var title: String?
        var rows: [Zone]?
    }

    struct Heart: Codable, Equatable {
        var title: String?
        var rows: [Row]?
        var durationS: Double?
        var bucketS: Double?
        var series: [[Double]]?
        var strapFilled: [Stretch]?
        var disagreements: [Stretch]?
        var marks: [Stretch]?
        var notes: [String]?
        var zones: Zones?
    }

    struct LineChart: Codable, Equatable {
        var key: String?
        var title: String?
        var durationS: Double?
        var points: [[Double]]?
    }

    struct Efficiency: Codable, Equatable {
        var title: String?
        var mark: String?
        var rows: [Row]?
    }

    struct Form: Codable, Equatable {
        var title: String?
        var parts: Table?
        var charts: [LineChart]?
        var recent: Table?
        var efficiency: Efficiency?
        var notes: [String]?
    }

    struct Recovery: Codable, Equatable {
        var title: String?
        var after: [Row]?
        var nights: Table?
        var footer: String?
        var notes: [String]?
    }

    struct Load: Codable, Equatable {
        var title: String?
        var rows: [Row]?
    }

    /// The "What it means" sentence under a block; a block without one has no box.
    struct Meaning: Codable, Equatable {
        var result: String?
        var heart: String?
        var form: String?
        var recovery: String?
    }
}

/// The heart chart's lines as unbroken runs: a gap wider than one bucket breaks the line.
enum PFReportSeries {
    struct Point: Equatable {
        let t: Double
        let v: Double
    }

    static func runs(_ pairs: [[Double]]?, bucket: Double?) -> [[Point]] {
        var out: [[Point]] = []
        for pair in pairs ?? [] where pair.count >= 2 {
            let point = Point(t: pair[0], v: pair[1])
            if let last = out.last?.last, bucket.map({ point.t - last.t <= $0 }) ?? true {
                out[out.count - 1].append(point)
            } else {
                out.append([point])
            }
        }
        return out
    }
}
