import SwiftUI
import StrandDesign
import WhoopStore

// A finished race or workout on Today opens its results sheet, not the plan or the Workouts list. These helpers find the PaceForge
// recording behind a Today row: the race of a day from the call's week strip (its `activity_id`) or, failing that, the recording that
// day with the race in its name; and the recording of a strap workout by its start time.

enum PFWorkoutMatch {
    /// The recording of the race run on `date` as the results sheet wants it, or nil while no recording is known (a future race, or one
    /// still to sync). Order of trust: the week strip's outcome for that race name, any done race of that day in the strip, then a recording
    /// that started that day and carries "race" or "hyrox" (or the race's own name) in its name.
    static func raceWorkout(info: PFTodayCall, snapshot: PFSnapshot, date: String, name: String?) -> PFWorkout? {
        let strip = info.week.first { $0.date == date }?.items ?? []
        let named = name.flatMap { snapshot.raceOutcome(on: date, name: $0)?.activityID }
        let anyRace = strip.first { $0.kind == "race" && $0.activityID != nil }?.activityID
        guard let id = named ?? anyRace ?? raceRecordingID(snapshot: snapshot, date: date, name: name) else { return nil }
        return PFWorkout(id: id, date: date, status: "done", name: name ?? "Race", kind: "race", activityId: id)
    }

    /// Today's race, when today is a race day.
    static func todayRaceWorkout(info: PFTodayCall, snapshot: PFSnapshot) -> PFWorkout? {
        guard info.today.kind == "race" else { return nil }
        return raceWorkout(info: info, snapshot: snapshot, date: info.today.raceDate ?? snapshot.todayISO, name: info.today.title)
    }

    private static func raceRecordingID(snapshot: PFSnapshot, date: String, name: String?) -> String? {
        let wanted = name?.lowercased()
        return snapshot.activities.values
            .filter { activity in
                guard (activity.startTime ?? "").hasPrefix(date) else { return false }
                let title = (activity.name ?? "").lowercased()
                return title.contains("race") || title.contains("hyrox") || (wanted.map { !$0.isEmpty && title.contains($0) } ?? false)
            }
            .sorted { ($0.startTime ?? "") < ($1.startTime ?? "") }
            .first?.id
    }

    /// The PaceForge recording of a strap workout that started at `startTs` (unix seconds): the one that started closest to it, within a
    /// quarter of an hour; nil when none did.
    static func activity(startTs: Int, in snapshot: PFSnapshot) -> PFActivity? {
        let start = TimeInterval(startTs)
        var best: (activity: PFActivity, gap: TimeInterval)?
        for activity in snapshot.activities.values {
            guard let text = activity.startTime, let when = PFMyDay.parse(text) else { continue }
            let gap = abs(when.timeIntervalSince1970 - start)
            guard gap <= 15 * 60 else { continue }
            if let current = best, current.gap <= gap { continue }
            best = (activity, gap)
        }
        return best?.activity
    }
}

/// Wraps a Today workout tile: a tap opens that workout's results sheet when a PaceForge recording matches its start time, else it goes to
/// the Workouts list as before.
struct PFWorkoutResultsLink<Content: View>: View {
    let startTs: Int
    private let label: () -> Content
    @ObservedObject private var model = PFUnified.model
    @EnvironmentObject private var coach: AICoachEngine
    @EnvironmentObject private var router: NavRouter
    @State private var opened: PFWorkout?

    init(startTs: Int, @ViewBuilder label: @escaping () -> Content) {
        self.startTs = startTs
        self.label = label
    }

    var body: some View {
        Group {
            if let snapshot = model.snapshot, let activity = PFWorkoutMatch.activity(startTs: startTs, in: snapshot) {
                Button { opened = PFRecording.workout(activity, snapshot) } label: { label() }
                    .accessibilityIdentifier("today-workout-results-\(activity.id)")
            } else {
                NavigationLink(value: TabRoute.workouts) { label() }
            }
        }
        .sheet(item: $opened) { workout in
            if let snapshot = model.snapshot {
                PFResultsSheet(workout: workout, snapshot: snapshot, onAskCoach: PFResultsSheet.askCoach(coach, router))
                    .environmentObject(model)
            }
        }
    }
}

/// What a tap on a finished workout opens (My Day, Workouts, Today): the full results of the PaceForge recording that started with it,
/// else the strap detail (PaceForge not set up or not reachable, or no recording of it).
struct PFWorkoutOpenView: View {
    let row: WorkoutRow
    @ObservedObject private var model = PFUnified.model
    @EnvironmentObject private var coach: AICoachEngine
    @EnvironmentObject private var router: NavRouter
    @Environment(\.dismiss) private var dismiss
    /// Held once shown, so an edit of the recording inside the results cannot swap the screen away.
    @State private var opened: PFWorkout?
    /// A load that ended without a snapshot: the strap detail stays, even if a later retry succeeds.
    @State private var loadFailed = false

    private var canShowResults: Bool { PFAPI.isConfigured && !loadFailed }

    private var match: PFWorkout? {
        guard let snapshot = model.snapshot,
              let activity = PFWorkoutMatch.activity(startTs: row.startTs, in: snapshot) else { return nil }
        return PFRecording.workout(activity, snapshot)
    }

    var body: some View {
        // A ZStack, not a Group: the task belongs to this view, not to whichever branch is on screen.
        ZStack {
            if canShowResults, let snapshot = model.snapshot, let workout = opened ?? match {
                PFResultsSheet(workout: workout, snapshot: snapshot, onAskCoach: PFResultsSheet.askCoach(coach, router), strapRow: row)
                    .environmentObject(model)
                    .onAppear { opened = workout }
            } else if canShowResults, model.snapshot == nil {
                loading
            } else {
                NavigationStack { WorkoutDetailView(row: row) }
            }
        }
        .task {
            guard PFAPI.isConfigured, model.snapshot == nil else { return }
            await model.refreshIfStale()
            loadFailed = model.snapshot == nil
        }
    }

    private var loading: some View {
        NavigationStack {
            PFWeekState529(kind: .loading, message: "Loading the workout")
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(StrandPalette.surfaceBase.ignoresSafeArea())
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

/// "Strap recording" on the results of a workout opened from its strap row: the route map, the strap's heart-rate curve and the share card.
struct PFStrapRecordingRow: View {
    let row: WorkoutRow
    @EnvironmentObject private var repo: Repository
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            Label("Strap recording", systemImage: "waveform.path.ecg")
                .font(StrandFont.subhead.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.bordered)
        .tint(StrandPalette.accent)
        .accessibilityIdentifier("workout-strap-recording")
        .sheet(isPresented: $isOpen) {
            NavigationStack {
                WorkoutDetailView(row: row)
                    .environmentObject(repo)
            }
            .noopSheetPresentation(largeFirst: true)
        }
    }
}
