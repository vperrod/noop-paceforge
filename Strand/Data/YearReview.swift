import Foundation

// Year in review: counts and averages of one calendar year's Charge, from one score per day. Foundation only and pure
// (no store, no clock), so the counting is unit-tested; the screen reads the strap's daily rows.

struct YearReview: Equatable {
    /// A month with fewer scored days than this is shown as thin data, with no average.
    static let thinMonthDays = 10
    /// The Charge bands, on the rounded score, as the Charge ring draws them.
    static let greenFrom = 67.0
    static let redBelow = 34.0

    struct Month: Equatable, Identifiable {
        /// 1...12.
        var number: Int
        var scoredDays: Int
        /// nil for a month with no scored day or too few.
        var average: Double?
        var id: Int { number }

        var isEmpty: Bool { scoredDays == 0 }
        var isThin: Bool { scoredDays > 0 && scoredDays < YearReview.thinMonthDays }
    }

    var year: Int
    var scoredDays: Int
    /// The newest scored day of the year.
    var lastDay: String?
    var average: Double?
    var greenDays: Int
    var redDays: Int
    var longestGreenRun: Int
    /// January up to today's month for the year in progress, else all twelve.
    var months: [Month]

    /// `days` is one entry per stored row; several rows for one day count once (the first with a score).
    static func make(year: Int, days: [(day: String, charge: Double?)], today: String) -> YearReview {
        let prefix = String(format: "%04d-", year)
        var scores: [String: Double] = [:]
        for row in days where row.day.hasPrefix(prefix) && row.day <= today {
            if scores[row.day] == nil, let charge = row.charge { scores[row.day] = charge }
        }
        let ordered = scores.keys.sorted()
        let lastMonth = today.hasPrefix(prefix) ? Int(today.dropFirst(5).prefix(2)) ?? 12 : 12
        let months = (1...max(1, min(12, lastMonth))).map { number -> Month in
            let monthPrefix = prefix + String(format: "%02d-", number)
            let values = ordered.filter { $0.hasPrefix(monthPrefix) }.compactMap { scores[$0] }
            return Month(number: number, scoredDays: values.count,
                         average: values.count >= thinMonthDays ? mean(values) : nil)
        }
        var run = 0
        var longest = 0
        var previous: Int?
        for day in ordered {
            guard let charge = scores[day], charge.rounded() >= greenFrom, let number = dayNumber(day) else {
                run = 0
                previous = nil
                continue
            }
            // A day with no score between two green days ends the run.
            run = previous == number - 1 ? run + 1 : 1
            previous = number
            longest = max(longest, run)
        }
        let all = ordered.compactMap { scores[$0] }
        return YearReview(year: year, scoredDays: all.count, lastDay: ordered.last, average: mean(all),
                          greenDays: all.filter { $0.rounded() >= greenFrom }.count,
                          redDays: all.filter { $0.rounded() < redBelow }.count,
                          longestGreenRun: longest, months: months)
    }

    private static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private static func dayNumber(_ day: String) -> Int? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        return Int((date.timeIntervalSince1970 / 86_400).rounded(.down))
    }
}
