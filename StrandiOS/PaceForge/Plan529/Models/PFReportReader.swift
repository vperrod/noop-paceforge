import Foundation

/// Calendar windows and athlete-facing copy are computed once on the server.
struct PFReportReader: Codable, Equatable {
    let periods: [Article]
    let days: [String: Day]

    struct Article: Codable, Equatable, Identifiable {
        let kind, key, title, headline, lead: String
        let nextWeek: String?
        let coaching: Coaching?
        let stats: [Measure]
        let sections: [Paragraph]
        let dates: [String]
        let comparisons: [Comparison]
        var id: String { key }
    }
    struct Coaching: Codable, Equatable {
        let title, summary: String
        let cards: [Insight]
    }
    struct Insight: Codable, Equatable, Identifiable {
        let id, topic, headline, reason, meaning, action: String
        let charts: [Trend]
    }
    struct Trend: Codable, Equatable {
        let label, current, context, style, top, bottom: String
        let lower, upper: Double
        let reference: Double?
        let score: Bool
        let points: [Reading]
    }
    struct Reading: Codable, Equatable {
        let label, display: String
        let value: Double?
    }
    struct Paragraph: Codable, Equatable {
        let title, body: String
    }
    struct Measure: Codable, Equatable {
        let label, value: String
        let prior: String?
    }
    struct Comparison: Codable, Equatable {
        let label: String
        let dates: [String]
        let rows: [Measure]
    }
    struct Day: Codable, Equatable, Identifiable {
        let date, label, time, sleep: String
        let seconds: Double
        let ready: Int?
        let morning, advice, signals, tonight: String
        let plan: [Plan]
        let sessions: [Session]
        var id: String { date }
    }
    struct Plan: Codable, Equatable {
        let name, state, detail: String
        let optional: Bool
    }
    struct Session: Codable, Equatable {
        let id, sport, name, time: String
        let assessment, reason, next, pace: String?
        let watts, pulse: Int?
    }

    func article(_ kind: String, key: String?) -> Article? {
        periods.first { $0.kind == kind && (key == nil || $0.key == key) }
    }

    func records(_ dates: [String], sport: String? = nil) -> [Day] {
        dates.compactMap { days[$0] }.filter { day in
            guard let sport else { return true }
            return day.sessions.contains { $0.sport == sport }
        }
    }
}
