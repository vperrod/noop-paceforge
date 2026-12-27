import Foundation

/// data/plan-week/<ISO week>.json: one week, every workout written out, the coach's changes, and (finished weeks) the report.
struct PFPlanWeekDoc: Codable, Equatable {
    var version: Int?
    var week: String?
    var from: String?
    var to: String?
    var label: String?
    var generatedAt: String?
    /// finished | current | coming
    var state: String?
    var phase: Phase?
    var nextRace: NextRace?
    var why: String?
    var hours: Hours?
    var strip: [StripDay]?
    var changes: [Change]?
    var decided: [String]?
    var deleted: [DeletedSession]?
    var days: [Day]?
    var report: Report?
    /// Build 543: the one strip above Monday and the collapsed "Week notes". Both are optional; the phone derives what it can from the items
    /// when the server does not send them yet.
    var needsYou: NeedsYou?
    var notes: Notes?

    struct NeedsYou: Codable, Equatable {
        var count: Int?
        var items: [NeedsYouItem]?
    }

    struct NeedsYouItem: Codable, Equatable {
        /// question | overlap | change | ... (read leniently)
        var kind: String?
        var title: String?
        var sessionId: String?
        var activityId: String?
    }

    struct Notes: Codable, Equatable {
        var coachWeek: CoachWeek?
        var changes: Counted?
        var hours: NotesHours?
        var rhythm: String?
        var deleted: Counted?
    }

    struct CoachWeek: Codable, Equatable {
        var lastSync: String?
        var count: Int?
        var error: String?
    }

    struct Counted: Codable, Equatable {
        var count: Int?
    }

    struct NotesHours: Codable, Equatable {
        var plannedH: Double?
        var estimated: Bool?
    }

    struct DeletedSession: Codable, Equatable {
        var sessionId: String?
        var title: String?
        var dow: String?
        var date: String?
    }

    struct Phase: Codable, Equatable {
        var key: String?
        var label: String?
        var pill: String?
    }

    struct NextRace: Codable, Equatable {
        var name: String?
        var short: String?
        var date: String?
        var daysOut: Int?
        var pill: String?
    }

    struct Hours: Codable, Equatable {
        var firm: Double?
        var optional: Double?
        var planned: Double?
        var aim: Double?
        var target: Double?
        var typical: Double?
        var done: Double?
        var firmLabel: String?
        var optionalLabel: String?
        var aimLabel: String?
        var targetLabel: String?
        var doneLabel: String?
        var note: String?
    }

    struct StripDay: Codable, Equatable {
        var date: String?
        var dow: String?
        var today: Bool?
        var label: String?
        var bars: [Bar]?
    }

    struct Bar: Codable, Equatable {
        var minutes: Int?
        /// easy | moderate | hard | race
        var effort: String?
        /// planned | optional | done | missed
        var state: String?
    }

    struct Change: Codable, Equatable {
        var id: String?
        var day: String?
        var sessionIds: [String]?
        var title: String?
        var sheetTitle: String?
        var oneLine: String?
        var before: Side?
        var after: Side?
        var dataSays: String?
        var why: String?
        var ifKeep: String?
        var acceptLabel: String?
        var keepLabel: String?
        var footnote: String?
        /// Change workout (build 529 addition): the athlete asked for it by type; the built workout, warnings and the "Try another" label.
        var requested: Bool?
        var afterDetail: AfterDetail?
        var warnings: [String]?
        var againLabel: String?
    }

    /// The workout a requested change would put in place: title, effort pill and the written-out lines.
    struct AfterDetail: Codable, Equatable {
        var title: String?
        var effortLabel: String?
        var why: String?
        var howHard: String?
        var `do`: String?
    }

    /// The previous matching activity of a session, when the server names it (the session sheet falls back to a match on the phone).
    struct LastTime: Codable, Equatable {
        var activityId: String?
        var date: String?
        var title: String?
    }

    /// One side of a change: a big label with a line under it.
    struct Side: Codable, Equatable {
        var label: String?
        var sub: String?
    }

    struct Day: Codable, Equatable {
        var date: String?
        var dow: String?
        var title: String?
        var tag: String?
        var items: [Item]?
    }

    /// A session, a race or a rest day. Race items carry `raceDate` and `result`; finished sessions carry `done` and `review`.
    struct Item: Codable, Equatable {
        /// session | race | rest
        var kind: String?
        var sessionId: String?
        var title: String?
        var minutes: Int?
        var km: Double?
        var effort: String?
        var effortLabel: String?
        var rpe: Int?
        var fixed: Bool?
        var optional: Bool?
        /// planned | optional | done | partial | missed
        var status: String?
        var pills: [String]?
        var changeIds: [String]?
        var changePill: String?
        var why: String?
        var howHard: String?
        var `do`: String?
        var ifRed: String?
        var after: String?
        var `where`: String?
        /// more | move | skip | easier (as the server sends them today)
        var actions: [String]?
        var done: Done?
        var review: Review?
        var activityId: String?
        var raceDate: String?
        var result: RaceResult?
        var lastTime: LastTime?
        /// Build 530: true when the coach filled the slot and it is not booked.
        var proposed: Bool?
        /// Build 542, a session from the athlete's TrueCoach plan: true, mandatory in its week (`weekStart` is that week's Monday), with the
        /// coach's text verbatim. `skippedMandatory` and `coachRemoved` are read when the server sends them.
        var coachAssigned: Bool?
        var mandatory: Bool?
        var coachDetails: String?
        var weekStart: String?
        var skippedMandatory: Bool?
        var coachRemoved: Bool?
        /// The session's own written description (the athlete's, or the coach's text when he has not changed it), and whether he rewrote it.
        var description: String?
        var athleteEdited: Bool?
        /// Build 543: the workout written out as numbered pieces, the word for its state, who it comes from ("From your coach", "Mine",
        /// "Class", "Draft"), whether it must be done this week, the overlap with another session and whether it waits for an answer.
        var pieces: [Piece]?
        var stateLabel: String?
        var sourceLabel: String?
        var requiredThisWeek: Bool?
        var overlap: Overlap?
        var needsYou: Bool?
        /// The athlete wrote this workout himself (add-session).
        var athleteCreated: Bool?
        /// Build 544: the athlete's own effort (easy | moderate | hard | all_out) and minutes on this session, null until he sets one. `effort`,
        /// `effortLabel` and `minutes` already carry his value when he has; the `...Estimated` flags say the shown value is the app's estimate.
        var effortChoice: String?
        var minutesChoice: Int?
        var effortEstimated: Bool?
        var minutesEstimated: Bool?
        /// Recordings of the session's day that no session has, on a session that is not done (the server leaves the key out otherwise).
        var linkableRecordings: [LinkableRecording]?
        /// Build 598: distinct sport badge key (run | erg | hyrox | strength | bike | other) and Garmin Watch Inspector payload.
        var sportTag: String?
        var garminWatch: GarminWatch?
    }

    struct GarminWatch: Codable, Equatable {
        var eligible: Bool?
        var verdict: String?
        var sportKey: String?
        var garminWorkoutId: Int?
        var scheduledOnGarmin: String?
        var expandedStepCount: Int?
        var lapStepCount: Int?
        var repeatGroupCount: Int?
        var stepsPreview: [GarminStepPreview]?
        var profileBlocks: [GarminProfileBlock]?
        var issues: [String]?
        var warnings: [String]?
        var quickFix: GarminQuickFix?
        var watchStepsOverride: Bool?
    }

    struct GarminStepPreview: Codable, Equatable {
        var order: Int?
        var kind: String?
        var stepType: String?
        var iterations: Int?
        var end: String?
        var isLap: Bool?
        var target: String?
        var description: String?
        var children: [GarminStepPreview]?
    }

    struct GarminProfileBlock: Codable, Equatable {
        var label: String?
        var end: String?
        var target: String?
        var sec: Int?
        var h: Int?
        var col: String?
        var isLap: Bool?
        var round: Int?
        var rounds: Int?
    }

    struct GarminQuickFix: Codable, Equatable {
        var kind: String?
        var label: String?
        var groupIdx: Int?
        var stepIdx: Int?
        var durationSeconds: Int?
        var distanceMeters: Int?
    }

    /// One recording the athlete can link to a session that is not done: its id, local start "HH:MM", whole minutes, title and sport.
    struct LinkableRecording: Codable, Equatable {
        var activityId: String?
        var start: String?
        var minutes: Int?
        var name: String?
        var sport: String?

        private enum CodingKeys: String, CodingKey { case activityId, start, minutes, name, sport }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let text = try? c.decode(String.self, forKey: .activityId) {
                activityId = text
            } else if let number = try? c.decode(Int.self, forKey: .activityId) {
                activityId = String(number)
            }
            start = try? c.decode(String.self, forKey: .start)
            if let whole = try? c.decode(Int.self, forKey: .minutes) {
                minutes = whole
            } else if let fraction = try? c.decode(Double.self, forKey: .minutes), fraction.isFinite {
                minutes = Int(fraction.rounded())
            }
            name = try? c.decode(String.self, forKey: .name)
            sport = try? c.decode(String.self, forKey: .sport)
        }
    }

    /// One numbered piece of a workout: "Warm-up 2 km", its detail, its effort word and the band the Coach will judge it against.
    struct Piece: Codable, Equatable {
        var n: Int?
        var label: String?
        var text: String?
        var effort: String?
        var band: String?
        /// The description does not say enough to judge this piece.
        var unknown: Bool?
    }

    /// Two sessions that sit on the same day: the names of the other session(s) and why it matters.
    struct Overlap: Codable, Equatable {
        var with: [String]?
        var reason: String?
    }

    struct Done: Codable, Equatable {
        var line: String?
        var minutes: Int?
        var km: Double?
        var avgHr: Int?
    }

    struct Review: Codable, Equatable {
        /// ready | pending | silent
        var state: String?
        var verdict: String?
        /// One sentence on what the review means for the athlete (optional, build 529 addition).
        var meaning: String?
    }

    struct RaceResult: Codable, Equatable {
        var time: String?
        var goal: String?
        var delta: String?
        var deltaS: Int?
        var source: String?
    }

    /// The finished week's report: verdict, races, planned against done, nights, what went well and what held back, next week.
    struct Report: Codable, Equatable {
        var readyAt: String?
        var verdict: String?
        /// The week told in 4 to 8 sentences, under the verdict (optional, build 529 addition).
        var story: String?
        /// Up to three titled findings under the story (optional, build 529 addition).
        var insights: [Insight]?
        var races: [Race]?
        var plannedDone: PlannedDone?
        var nights: Nights?
        var wentWell: [String]?
        var heldBack: [String]?
        var notToDo: String?
        var nextWeek: NextWeek?
        var detail: Detail?
        /// The Sunday review block (build 530): the week told in charts and one reading line each.
        var review: PFWeekReviewDoc530?
    }

    struct Insight: Codable, Equatable {
        var title: String?
        var text: String?
    }

    struct Race: Codable, Equatable {
        var date: String?
        var day: String?
        var name: String?
        var time: String?
        var sub: String?
        var activityId: String?
    }

    struct PlannedDone: Codable, Equatable {
        var line: String?
        var facts: [String]?
        var vsPrev: String?
    }

    struct Nights: Codable, Equatable {
        var labels: [String]?
        var series: [Series]?
        var note: String?
    }

    /// One device's nights. Garmin and WHOOP are separate series, never merged.
    struct Series: Codable, Equatable {
        var source: String?
        var title: String?
        var max: Double?
        var values: [Double?]?
        /// A night with no reading has a null band; a `[String]` here made the whole week fail to load (W39 to W42).
        var bands: [String?]?
        /// Build 530: the device's own usual for these nights (the dashed line).
        var usual: Double?
    }

    struct NextWeek: Codable, Equatable {
        var week: String?
        var summary: String?
        var changes: Int?
    }

    struct Detail: Codable, Equatable {
        var numbersTitle: String?
        var expertsTitle: String?
        var expertReport: String?
    }
}
