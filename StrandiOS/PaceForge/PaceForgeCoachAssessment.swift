import Foundation

/// The server’s accepted coaching, with complete source-unit coverage preserved.
struct PFWorkoutCoachAssessment {
    struct Unit: Identifiable {
        let id: String
        let name: String
        let assessment: String
        let verdict: String
    }
    let summary: String
    let wentWell: [String]
    let workOn: [String]
    let nextTime: [String]
    let improve: String
    let reasoning: String
    let comparison: String
    let units: [Unit]

    init?(_ value: PFJ, names: [String: String]) {
        guard let summary = value["summary"].text,
              let improve = value["improve"].text, let reasoning = value["reasoning"].text,
              let comparison = value["comparison"].text,
              let wentWell = value["wentWell"].raw as? [String], let workOn = value["workOn"].raw as? [String],
              let nextTime = value["nextTime"].raw as? [String], !nextTime.isEmpty,
              (wentWell + workOn + nextTime).allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return nil }
        let raw = value["exercise_assessments"].array
        let units = raw.compactMap { row -> Unit? in
            guard let id = row["id"].text, let assessment = row["assessment"].text,
                  let verdict = row["verdict"].text,
                  ["improved", "maintained", "mixed", "unclear"].contains(verdict) else { return nil }
            return Unit(id: id, name: names[id] ?? "Workout section", assessment: assessment, verdict: verdict)
        }
        guard !units.isEmpty, units.count == raw.count, Set(units.map(\.id)).count == units.count,
              names.isEmpty || Set(units.map(\.id)) == Set(names.keys) else { return nil }
        self.summary = summary
        self.wentWell = wentWell
        self.workOn = workOn
        self.nextTime = nextTime
        self.improve = improve
        self.reasoning = reasoning
        self.comparison = comparison
        self.units = units
    }
}

