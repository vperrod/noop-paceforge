import Foundation

/// Read-only comparisons from the session summary. Keep incomplete evidence out of the arithmetic.
struct PFWorkoutStudy {
    struct Row {
        let label: String
        let first: String
        let last: String
    }

    struct Comparison {
        let title: String
        let left: String
        let right: String
        let rows: [Row]
        let note: String?

        init(title: String, left: String, right: String, rows: [Row]) {
            self.title = title
            self.left = left
            self.right = right
            self.rows = rows
            self.note = nil
        }

        init?(_ value: PFJ) {
            guard let title = value["title"].text, let left = value["left"].text,
                  let right = value["right"].text else { return nil }
            let rows = value["rows"].array.compactMap { row -> Row? in
                guard row.array.count == 3, let label = row[0].text,
                      let first = row[1].text ?? row[1].double?.formatted(),
                      let last = row[2].text ?? row[2].double?.formatted() else { return nil }
                return Row(label: label, first: first, last: last)
            }
            guard !rows.isEmpty else { return nil }
            self.title = title
            self.left = left
            self.right = right
            self.rows = rows
            note = value["note"].text
        }
    }

    struct Trend {
        let name: String
        let measure: String
        let dates: [String]
        let values: [Int]

        static func read(_ entry: PFJ) -> [Trend] {
            let dates = entry["dates"].strings
            let sets = entry["sets"].array
            guard let name = entry["name"].text, let unit = entry["unit"].text,
                  dates.count == 3, Set(dates).count == 3, dates == dates.sorted(),
                  sets.count == 3, let count = sets.first?.array.count, count > 0,
                  sets.allSatisfy({ $0.array.count == count }) else { return [] }
            let weights = sets.map { $0.array.compactMap(\.double) }
            guard weights.allSatisfy({ $0.count == count && $0.allSatisfy { $0.isFinite && $0 > 0 } }) else { return [] }
            func trend(_ label: String, _ values: [Int]) -> Trend {
                Trend(name: name, measure: label, dates: dates, values: values)
            }
            if unit == "reps" {
                guard weights.allSatisfy({ $0.allSatisfy { $0.rounded() == $0 } }) else { return [] }
                if count == 4 {
                    let first = weights.compactMap { Int(exactly: $0[0] + $0[1]) }
                    let last = weights.compactMap { Int(exactly: $0[2] + $0[3]) }
                    guard first.count == 3, last.count == 3 else { return [] }
                    return [trend("Reps in sets 1 and 2", first), trend("Reps in sets 3 and 4", last)]
                }
                let totals = weights.compactMap { Int(exactly: $0.reduce(0, +)) }
                return totals.count == 3 ? [trend("Total reps", totals)] : []
            }
            guard let peak = weights[2].max() else { return [] }
            return [trend("Sets at \(peak.formatted()) \(unit)", weights.map { $0.filter { $0 == peak }.count })]
        }
    }

    struct Delta {
        let name: String
        let seconds: Int

        init?(_ row: PFJ) {
            guard let name = row[0].text, let seconds = row[1].int else { return nil }
            self.name = name
            self.seconds = seconds
        }
    }

    struct Race {
        let finish: Int
        let goal: Int
        let plan: Int
        let deltas: [Delta]
        let stations: [Delta]
        let gaps: [Delta]
        let reference: String?

        init?(_ value: PFJ) {
            guard let finish = value["finish"].int, finish > 0, let goal = value["goal"].int, goal > 0,
                  let plan = value["plan"].int, plan > 0 else { return nil }
            self.finish = finish
            self.goal = goal
            self.plan = plan
            deltas = value["deltas"].array.compactMap(Delta.init)
            stations = value["stations"].array.compactMap(Delta.init)
            reference = value["reference_date"].text
            // Only the independent gaps belong in the forecast, never the station total as well.
            var seen = Set<String>()
            let candidates = value["gaps"].array.compactMap(Delta.init)
            gaps = candidates.filter { $0.seconds > 0 && $0.seconds < finish && seen.insert($0.name).inserted }
        }

        func forecast(_ savings: [String: Int]) -> Int {
            gaps.reduce(finish) { time, gap in
                max(0, time - min(gap.seconds, max(0, savings[gap.name] ?? 0)))
            }
        }

        static func clock(_ seconds: Int) -> String {
            let h = seconds / 3600
            let m = seconds / 60 % 60
            let s = seconds % 60
            return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
        }
    }

    let sport: String
    let comparisons: [Comparison]
    let selected: Int
    let trends: [Trend]
    let race: Race?

    init(_ summary: PFJ) {
        sport = summary["sport"].text ?? ""
        let entries = summary["comparisons"].array.map(Comparison.init)
        comparisons = entries.compactMap { $0 }
        let index = summary["comparison_index"].int ?? 0
        if entries.indices.contains(index), entries[index] != nil {
            selected = entries.prefix(index).compactMap { $0 }.count
        } else {
            selected = 0
        }
        trends = sport == "strength" ? summary["set_history"].array.flatMap(Trend.read) : []
        race = sport == "race" ? Race(summary["goal_scenario"]) : nil
    }
}
