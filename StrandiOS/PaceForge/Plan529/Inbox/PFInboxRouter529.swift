import SwiftUI
import StrandDesign

/// Opens what an inbox row or an inbox notification is about. A Plan route goes through `PFDeepLink529`, a workout or a Needs you item
/// through the earlier alert link (`PFAlertLink`), and the three screens that are not on a tab (stress, heart rate, effort) as a sheet
/// over Today (`PFInboxLanding529`).
@MainActor
enum PFInboxRouter529 {
    static func open(_ row: PFInboxRow529) {
        if let legacy = row.legacy {
            PFAlertLink.open(userInfo: legacy.userInfo)
        } else {
            open(link: row.link)
        }
    }

    static func open(link: PFInboxDoc.Link?) {
        switch PFInboxRoute529(link: link) {
        case .week(let week):
            PFPlan529Router.shared.changesWeek = link?.route == "changes" ? week : nil
            if let week { PFDeepLink529.open(.week(week)) } else { PFDeepLink529.open(.chip(.week)) }
        case .dailyReport(let date):
            PFDeepLink529.open(.sheet(.dailyReport(date: date ?? PFAPI.todayISO)))
        case .monthReport(let key):
            if let key { PFDeepLink529.open(.sheet(.monthReport(key: key))) } else { PFDeepLink529.open(.chip(.reports)) }
        case .race(let date):
            if let date { PFDeepLink529.open(.sheet(.race(date: date))) } else { PFDeepLink529.open(.chip(.season)) }
        case .workout(let activityID, _):
            // The workout's results, with the coach's review: the sheet a tap on an alert about that activity opens.
            if let activityID {
                PFAlertLink.open(userInfo: PFAlertRoute.userInfo(kind: PFAlertRoute.alertKind, id: activityID, activityID: activityID))
            } else {
                PFDeepLink529.open(.sheet(.inbox))
            }
        case .inbox:
            PFDeepLink529.open(.sheet(.inbox))
        case .review(let week):
            PFDeepLink529.open(.sheet(.review(week: week ?? PFISOWeek529.previous(PFAPI.todayISO))))
        case .journalMorning: PFDeepLink529.open(.sheet(.journalMorning))
        case .journalAfternoon: PFDeepLink529.open(.sheet(.journalAfternoon))
        case .journalEvening: PFDeepLink529.open(.sheet(.journalEvening))
        case .today:
            PFDeepLink.openToday()
        case .coachNoticed(let id):
            guard let id, !id.isEmpty else { PFDeepLink529.open(.sheet(.inbox)); return }
            PFInboxLanding529.shared.noteID = id
            land(.coachNote)
        case .stress:
            land(.stress)
        case .heartRate:
            land(.heartRate)
        case .effort:
            land(.effort)
        case .needsYou:
            PFAlertLink.open(userInfo: PFAlertRoute.userInfo(kind: PFAlertRoute.needsYouKind, id: link?.id ?? "", activityID: link?.activityId))
        }
    }

    static func openStoredBrief(on date: Date) {
        PFInboxLanding529.shared.briefDate = date
        land(.storedBrief)
    }

    private static func land(_ destination: PFInboxLanding529.Destination) {
        PFDeepLink.openToday()
        PFInboxLanding529.shared.destination = destination
    }
}

/// The screens an inbox link opens as a sheet over Today. `LiquidTodayView`'s bell presents it, so it shows wherever the link came from.
@MainActor
final class PFInboxLanding529: ObservableObject {
    static let shared = PFInboxLanding529()

    enum Destination: String, Identifiable {
        case stress, heartRate, effort, question, coachNote, storedBrief
        var id: String { rawValue }
    }

    @Published var briefDate = Date()
    @Published var noteID = ""
    @Published var questionID = ""
    @Published var destination: Destination?

    func openQuestion(_ id: String) {
        questionID = id
        destination = .question
    }
}

struct PFInboxLandingSheet529: View {
    let destination: PFInboxLanding529.Destination
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                            .accessibilityIdentifier("plan529-landing-done")
                    }
                }
                .tabRouteDestinations()
        }
        .containerIdentifier("plan529-landing-\(destination.rawValue)")
    }

    @ViewBuilder private var content: some View {
        switch destination {
        case .storedBrief: PFStoredBrief529()
        case .coachNote: PFInboxCoachNote529()
        case .question: PFInboxQuestion529()
        case .stress: StressView()
        case .heartRate: FullDayChartView()
        case .effort:
            if let metric = MetricCatalog.all.first(where: { $0.key == HeroRingMetric.effort }) {
                MetricDetailView(metric: metric)
            } else {
                HealthView()
            }
        }
    }
}

private struct PFStoredBrief529: View {
    @ObservedObject private var landing = PFInboxLanding529.shared
    private let hiding = PFHiding()

    var body: some View {
        let date = landing.briefDate
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(date, style: .date).font(.headline)
                if let written = CoachBriefScheduler.lastSuccessAt,
                   Calendar.current.isDate(written, inSameDayAs: date),
                   let text = CoachBriefScheduler.storedBrief, !text.isEmpty {
                    Text(hiding.text(text))
                        .accessibilityIdentifier("pf-stored-brief-body")
                } else {
                    Text("There’s no saved coaching brief for this date.")
                    Button("Open the daily report") {
                        landing.destination = nil
                        PFDeepLink529.open(.sheet(.dailyReport(date: PFFormat.isoString(date))))
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .navigationTitle("Coaching brief")
    }
}

private struct PFInboxCoachNote529: View {
    @ObservedObject private var store = PFInboxStore529.shared
    @ObservedObject private var landing = PFInboxLanding529.shared
    private let hiding = PFHiding()
    @State private var checked: String?

    var body: some View {
        let id = landing.noteID
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let item = store.items.first(where: { $0.id == id || ($0.link?.route == "coach_noticed" && $0.link?.id == id) }) {
                    Text(hiding.text(item.title ?? item.listTitle ?? "Coach noticed")).font(.headline)
                    if let body = item.body {
                        Text(hiding.text(body)).accessibilityIdentifier("pf-coach-note-body")
                    }
                    if store.isStale { Text("Saved copy. Pull down to retry.").font(.caption) }
                } else if let saved = store.rows().first(where: { $0.id == id }) {
                    Text(hiding.text(saved.title)).font(.headline)
                    if let detail = saved.subtitle { Text(hiding.text(detail)) }
                } else if checked != id {
                    ProgressView("Opening coach note…")
                } else if store.isStale || store.load == .failed {
                    Text("Couldn’t load the note. Pull down to retry.")
                } else {
                    Text("This note is no longer in the inbox.")
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .navigationTitle("Coach noticed")
        .task(id: id) { await store.refreshIfStale(); if !Task.isCancelled { checked = id } }
        .refreshable { await store.refresh() }
    }
}

/// Keep a tapped question bound to its exact id, including the round of a workout.
private struct PFInboxQuestion529: View {
    @ObservedObject private var model = PFUnified.model
    @ObservedObject private var landing = PFInboxLanding529.shared
    @State private var checkedID: String?

    var body: some View {
        let id = landing.questionID
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let message = model.savedQuestionNotes[id] {
                    Label(message, systemImage: "checkmark.circle")
                        .accessibilityIdentifier("pf-answer-receipt")
                } else if checkedID != id {
                    ProgressView("Checking the question…")
                } else if let item = model.snapshot?.needsYou.first(where: { $0.id == id }) {
                    if item.kind == .workoutQuestions {
                        PFWorkoutQuestionFlow543(item: item).id(item.id)
                    } else {
                        PFNeedsYouCard(items: [item]).environmentObject(model)
                    }
                } else if model.snapshot == nil || model.staleDocs.contains(PFDocs.needsYou) {
                    Text("Couldn’t check this question. Pull down to retry.")
                } else {
                    Text(id.hasPrefix("proposal:") ? "This change is no longer pending." : "This question is no longer pending.")
                }
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(landing.questionID.hasPrefix("proposal:") ? "Plan change" : "Questions")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.refresh() }
        .task(id: id) {
            if !PFAPI.isFixture { await model.refresh() }
            guard !Task.isCancelled else { return }
            checkedID = id
        }
    }
}
