import SwiftUI
import StrandDesign
import StrandAnalytics
import WhoopStore

// MARK: - Weekly goals (Today)
//
// A card under the Charge / Effort / Rest rings: the week's plan (a preset or a custom one) as two or three
// progress rings, counted Monday to Sunday from NOOP's own data. Tapping it opens the plan picker. The rules
// that turn a week into numbers are in WeeklyGoals.swift (pure, unit-tested); this file gathers the week from
// the store and draws it. The plan is kept on this device only.

// MARK: Loader

@MainActor
enum WeeklyGoalsLoader {
    private static var memo: (key: String, weeks: [WeeklyGoalWeek])?

    /// The last `count` weeks, oldest first, ending with the current one, from the sleep sessions, daily rows, workouts and
    /// journal answers already on the phone. Active days count the week's workouts; zone minutes read heart-rate samples per
    /// workout, so they are only worked out when the plan asks for them.
    static func loadWeeks(_ count: Int, repo: Repository, profile: ProfileStore, needsZones: Bool, habits: [WeeklyGoalHabit],
                          now: Date = Date(), calendar: Calendar = .current) async -> [WeeklyGoalWeek] {
        var weeks = await deviceWeeks(count, repo: repo, profile: profile, needsZones: needsZones, now: now, calendar: calendar)
        guard !habits.isEmpty else { return weeks }
        // The journal is read every time: saving an answer does not move the data generation the figures above are kept under.
        let asked = Set(habits.map { JournalCatalogStore.norm($0.question) })
        var answers: [String: [String: Bool]] = [:]
        for entry in await repo.journalEntries(days: count * 7 + 7) {
            let question = JournalCatalogStore.norm(entry.question)
            if asked.contains(question) { answers[entry.day, default: [:]][question] = entry.answeredYes }
        }
        for index in weeks.indices {
            for day in weeks[index].days.indices {
                weeks[index].days[day].journal = answers[weeks[index].days[day].day] ?? [:]
            }
        }
        return weeks
    }

    private static func deviceWeeks(_ count: Int, repo: Repository, profile: ProfileStore, needsZones: Bool, now: Date,
                                    calendar: Calendar) async -> [WeeklyGoalWeek] {
        let todayKey = Repository.localDayKey(now)
        let starts = WeeklyGoalEngine.weekStarts(count: count, endingWith: todayKey)
        let key = "\(count)|\(repo.refreshSeq)|\(repo.days.count)|\(repo.days.last?.day ?? "")|\(starts.last ?? "")|\(needsZones)|\(WindDownNudge.isEnabled)|\(Int(now.timeIntervalSince1970 / 900))"
        if let memo, memo.key == key { return memo.weeks }

        let metrics = Dictionary(repo.strapDays.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        let sessions = await repo.allSleepSessions(days: count * 7 + 33)
        let rows = await repo.workoutRows(days: count * 7 + 7)
        var weeks: [WeeklyGoalWeek] = []
        for start in starts {
            let keys = WeeklyGoalEngine.weekDays(startingAt: start)
            let startDate = localDate(start, calendar: calendar) ?? calendar.startOfDay(for: now)
            let endDate = calendar.date(byAdding: .day, value: 7, to: startDate) ?? startDate.addingTimeInterval(7 * 86_400)
            let usualFrom = startDate.addingTimeInterval(-14 * 86_400)

            // Main sleeps (long enough not to be a nap), by the day they ended. Of several in one day the longest wins.
            var longest: [String: (length: Int, bedtime: Int)] = [:]
            var prior: [Int] = []
            for session in sessions {
                let length = session.endTs - session.effectiveStartTs
                guard length >= 3 * 3_600 else { continue }
                let bedtime = minuteOfDay(Date(timeIntervalSince1970: TimeInterval(session.effectiveStartTs)), calendar: calendar)
                let wakeKey = Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(session.endTs)))
                if keys.contains(wakeKey) {
                    if (longest[wakeKey]?.length ?? 0) < length { longest[wakeKey] = (length, bedtime) }
                } else if Date(timeIntervalSince1970: TimeInterval(session.endTs)) >= usualFrom,
                          Date(timeIntervalSince1970: TimeInterval(session.endTs)) < startDate {
                    prior.append(bedtime)
                }
            }

            // Every workout of the week gives the day its longest session (an active day); zone minutes are only worked out when
            // the plan asks for them, because they read heart-rate samples per workout.
            var zoneByDay: [String: Double] = [:]
            var longestWorkout: [String: Double] = [:]
            for row in rows {
                let began = Date(timeIntervalSince1970: TimeInterval(row.startTs))
                guard began >= startDate, began < endDate else { continue }
                let day = Repository.localDayKey(began)
                longestWorkout[day] = max(longestWorkout[day] ?? 0, (row.durationS ?? Double(row.endTs - row.startTs)) / 60.0)
                if needsZones { zoneByDay[day, default: 0] += await zone45Minutes(row, repo: repo, profile: profile) }
            }

            let days = keys.map { day -> WeeklyGoalDay in
                var out = WeeklyGoalDay(day: day)
                out.sleepMinutes = metrics[day]?.totalSleepMin
                out.bedtimeMinute = longest[day]?.bedtime
                out.activeMinutes = longestWorkout[day] ?? 0
                out.zone45Minutes = zoneByDay[day]
                if WindDownNudge.isEnabled, let weekday = WeeklyGoalEngine.weekday(of: day) {
                    out.plannedBedtimeMinute = ((WindDownNudge.wakeMinutes(forWeekday: weekday) - WindDownNudge.sleepSpanMinutes) % 1_440 + 1_440) % 1_440
                }
                return out
            }
            // The usual bedtime comes from the fortnight before the week; a new user falls back on this week's nights.
            let usual = WeeklyGoalEngine.usualBedtime(prior.count >= 3 ? prior : days.compactMap(\.bedtimeMinute))
            weeks.append(WeeklyGoalWeek(start: start, days: days, usualBedtime: usual))
        }
        memo = (key, weeks)
        return weeks
    }

    /// Minutes in zones 4 and 5 for one workout: the imported split when the row has one, else the strap's own
    /// heart rate when it covered the session, else the source's own series (Garmin's under-reads on a treadmill).
    private static func zone45Minutes(_ row: WorkoutRow, repo: Repository, profile: ProfileStore) async -> Double {
        let duration = (row.durationS ?? Double(row.endTs - row.startTs)) / 60.0
        if let percents = WorkoutZones.percents(row.zonesJSON), duration > 0 {
            return duration * (percents[3] + percents[4]) / 100.0
        }
        if let minutes = await repo.strapZoneMinutes(from: row.startTs, to: row.endTs, zoneSet: profile.hrZoneSet, source: row.source),
           minutes.count >= 5 {
            return minutes[3] + minutes[4]
        }
        if let minutes = await repo.workoutZoneMinutes(from: row.startTs, to: row.endTs, zoneSet: profile.hrZoneSet,
                                                       source: row.source), minutes.count >= 5 {
            return minutes[3] + minutes[4]
        }
        // shortcut: whole-session credit from average HR for sources without zone data, replace when PaceForge zones are stored locally
        if let avgHr = row.avgHr, duration > 0,
           let zone4Lower = profile.hrZoneSet.zones.first(where: { $0.number == 4 })?.lower,
           Double(avgHr) >= zone4Lower {
            return duration
        }
        return 0
    }

    private static func minuteOfDay(_ date: Date, calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private static func localDate(_ day: String, calendar: Calendar) -> Date? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

// MARK: The plan on screen

/// The plan and the line about the last ended one, shared by the Today card and the plan page so they cannot disagree.
@MainActor
final class WeeklyPlanModel: ObservableObject {
    static let shared = WeeklyPlanModel()

    @Published private(set) var plan: WeeklyGoalPlan?
    @Published private(set) var ended: WeeklyGoalEnded?

    private init() {
        #if DEBUG
        // UI tests: `-WeeklyPlanReset` starts with no plan, no ended line and the planner's default goal.
        if CommandLine.arguments.contains("-WeeklyPlanReset") {
            WeeklyGoalStore.save(nil)
            UserDefaults.standard.removeObject(forKey: WeeklyGoalStore.endedKey)
            UserDefaults.standard.removeObject(forKey: SleepPlannerStore.presetKey)
        }
        #endif
        plan = WeeklyGoalStore.load()
        ended = WeeklyGoalStore.loadEnded()
    }

    /// Takes the picker's plan; nil clears it. Saving the same plan again keeps its sleep goal.
    func pick(_ newPlan: WeeklyGoalPlan?) {
        var next = newPlan
        if let current = plan, next?.preset == current.preset { next?.sleepGoal = current.sleepGoal }
        WeeklyGoalStore.save(next)
        plan = next
        if next != nil { ended = nil }
        SleepPlannerStore.applyPlanGoal()
    }

    /// The sleep goal of this plan; the planner's stored goal follows it at once, so every screen reads the same one.
    func setSleepGoal(_ goal: SleepPlanner.Preset?) {
        guard var next = plan else { return }
        next.sleepGoal = goal?.rawValue
        WeeklyGoalStore.save(next)
        plan = next
        SleepPlannerStore.applyPlanGoal()
    }

    func end(_ summary: WeeklyGoalEnded) {
        WeeklyGoalStore.end(summary)
        plan = nil
        ended = summary
    }
}

// MARK: Card

struct WeeklyGoalsCard: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @ObservedObject private var model = WeeklyPlanModel.shared
    @State private var progress: [WeeklyGoalProgress] = []
    @State private var habits: [WeeklyGoalTrend] = []
    @State private var windDownOn = WindDownNudge.isEnabled
    @State private var isShowingPlans = false
    @State private var appearances = 0

    private var plan: WeeklyGoalPlan? { model.plan }

    private var loadKey: String {
        "\(repo.refreshSeq)|\(repo.days.count)|\(repo.days.last?.day ?? "")|\(appearances)|\(plan?.preset.rawValue ?? "-")|"
            + (plan?.targets.map { "\($0.metric.rawValue)\($0.target)" }.joined(separator: ",") ?? "")
            + (plan?.habitList.map { "\($0.id)\($0.mode.rawValue)\($0.days)" }.joined(separator: ",") ?? "")
    }

    /// On the iPhone a card with a plan opens the plan page; without one, and on the Mac, it opens the picker.
    private var opensPlanPage: Bool {
        #if os(iOS)
        return plan != nil
        #else
        return false
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if plan == nil, let ended = model.ended { endedLine(ended) }
            tappableCard
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weekly-goals-card")
        .task(id: loadKey) { await reload() }
        .onAppear { appearances += 1 }
        .sheet(isPresented: $isShowingPlans) {
            WeeklyGoalsSheet(current: plan) { model.pick($0) }
        }
    }

    @ViewBuilder private var tappableCard: some View {
        if opensPlanPage {
            content
                .overlay {
                    NavigationLink(value: TabRoute.weeklyPlan) { Color.clear.contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: "Weekly goals"))
                        .accessibilityHint(Text(verbatim: "Opens the weekly plan"))
                        .accessibilityIdentifier("weekly-goals-open")
                }
        } else {
            content
                .contentShape(Rectangle())
                .onTapGesture { isShowingPlans = true }
        }
    }

    private func endedLine(_ ended: WeeklyGoalEnded) -> some View {
        Text(verbatim: ended.line)
            .font(LookFont.text(13, weight: .medium))
            .foregroundStyle(NoopLook.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.card))
            .accessibilityIdentifier("weekly-goals-ended")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            if opensPlanPage {
                header
            } else {
                Button { isShowingPlans = true } label: { header }
                    .buttonStyle(LiquidPressStyle())
                    .accessibilityLabel(Text(verbatim: "Weekly goals"))
                    .accessibilityHint(Text(verbatim: "Opens the plans for the week"))
                    .accessibilityIdentifier("weekly-goals-open")
            }
            if plan == nil {
                Text(verbatim: "Sleep deeper, Boost fitness, Feel better, or your own two or three targets.")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !progress.isEmpty || !habits.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(progress) { item in
                        WeeklyGoalRing(progress: item, needsReminder: item.metric == .windDown && !windDownOn)
                    }
                    ForEach(habits) { WeeklyHabitRing(goal: $0) }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(NoopPanelSurface(tint: StrandPalette.accent, cornerRadius: 20))
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "target")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(StrandPalette.accent)
                .frame(width: 30, height: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "WEEKLY GOALS").font(StrandFont.overlineScaled(11)).tracking(1.0)
                    .foregroundStyle(StrandPalette.textPrimary)
                Text(verbatim: plan.map { "\($0.preset.title) \u{00B7} resets Monday" } ?? "Pick a plan for the week")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(StrandPalette.textTertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    private func reload() async {
        windDownOn = WindDownNudge.isEnabled
        guard let plan else { progress = []; habits = []; return }
        let weeks = await WeeklyGoalsLoader.loadWeeks(1, repo: repo, profile: profile,
                                                      needsZones: plan.targets.contains { $0.metric == .zone45Minutes },
                                                      habits: plan.habitList)
        guard !Task.isCancelled, let week = weeks.last else { return }
        let today = Repository.localDayKey(Date())
        progress = WeeklyGoalEngine.progress(plan: plan, days: week.days, usualBedtime: week.usualBedtime, today: today)
        habits = WeeklyGoalEngine.trends(plan: plan, weeks: weeks, today: today, isWindDownOn: windDownOn).filter(\.isHabit)
    }
}

/// A journal habit as a progress ring: the days answered yes this week, towards the target or against the limit.
struct WeeklyHabitRing: View {
    let goal: WeeklyGoalTrend

    private var color: Color { goal.isOverLimit ? NoopLook.trendDown : StrandPalette.accent }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(color.opacity(0.18), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(goal.fraction))
                    .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if goal.isMet {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(color)
                } else {
                    Text(verbatim: goal.current.map(String.init) ?? "\u{2013}")
                        .font(StrandFont.rounded(15))
                        .foregroundStyle(StrandPalette.textPrimary)
                }
            }
            .frame(width: 44, height: 44)
            Text(verbatim: goal.title)
                .font(StrandFont.caption.weight(.semibold))
                .foregroundStyle(StrandPalette.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(verbatim: goal.valueText)
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            PFSourceTag(source: goal.source)
            Text(verbatim: goal.todayAnswer.map { "Today: \($0 ? "yes" : "no")" } ?? "Today not answered")
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.accent)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(goal.title): \(goal.valueText)"))
        .accessibilityIdentifier("weekly-goal-ring-habit")
    }
}

/// One target as a progress ring with its figure underneath.
struct WeeklyGoalRing: View {
    let progress: WeeklyGoalProgress
    var needsReminder = false

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(StrandPalette.accent.opacity(0.18), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(progress.fraction))
                    .stroke(StrandPalette.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if progress.isMet {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(StrandPalette.accent)
                } else {
                    Text(verbatim: String(Int(progress.value.rounded())))
                        .font(StrandFont.rounded(15))
                        .foregroundStyle(StrandPalette.textPrimary)
                }
            }
            .frame(width: 44, height: 44)
            Text(verbatim: progress.metric.title)
                .font(StrandFont.caption.weight(.semibold))
                .foregroundStyle(StrandPalette.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(verbatim: needsReminder ? "Reminder is off" : progress.valueText)
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            PFSourceTag(source: progress.metric.sourceLabel)
            if let soFar = progress.soFar, !needsReminder {
                Text(verbatim: soFar)
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.accent)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: needsReminder ? "\(progress.metric.title): the wind-down reminder is off" : progress.accessibilityText))
        .accessibilityIdentifier("weekly-goal-ring-\(progress.metric.rawValue)")
    }
}

// MARK: Plan picker

struct WeeklyGoalsSheet: View {
    let current: WeeklyGoalPlan?
    let onSave: (WeeklyGoalPlan?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var picks: [WeeklyGoalMetric: Int]
    @State private var habits: [WeeklyGoalHabit]
    @State private var isEditingCustom: Bool
    @State private var path = NavigationPath()

    private var pickCount: Int { picks.count + habits.count }
    private var isFull: Bool { pickCount >= WeeklyGoalPlan.maxCustomTargets }

    init(current: WeeklyGoalPlan?, onSave: @escaping (WeeklyGoalPlan?) -> Void) {
        self.current = current
        self.onSave = onSave
        let custom = current?.preset == .custom ? current?.targets ?? [] : []
        _picks = State(initialValue: Dictionary(custom.map { ($0.metric, $0.target) }, uniquingKeysWith: { first, _ in first }))
        _habits = State(initialValue: current?.preset == .custom ? current?.habitList ?? [] : [])
        _isEditingCustom = State(initialValue: current?.preset == .custom)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: "Pick a plan for the week. Each target is counted from your own data, Monday to Sunday, and starts again every Monday.")
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach([WeeklyGoalPreset.sleepDeeper, .boostFitness, .feelBetter]) { preset in
                        presetCard(preset)
                    }
                    customCard
                    if current != nil {
                        Button(role: .destructive) {
                            onSave(nil)
                            dismiss()
                        } label: {
                            Text(verbatim: "Clear weekly goals").frame(maxWidth: .infinity, minHeight: 36)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("weekly-goals-clear")
                    }
                }
                .padding(16)
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle(Text(verbatim: "Weekly goals"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text(verbatim: "Done") }
                        .accessibilityIdentifier("weekly-goals-done")
                }
            }
            #if os(iOS)
            .navigationDestination(for: WeeklyHabitRoute.self) { route in
                switch route {
                case .choose:
                    WeeklyHabitPickerScreen(added: habits) { path.append(WeeklyHabitRoute.set($0)) }
                case .set(let draft):
                    WeeklyHabitSetupScreen(draft: habits.first { $0.id == draft.id } ?? draft,
                                           isAdded: habits.contains { $0.id == draft.id }) { habit in
                        if let index = habits.firstIndex(where: { $0.id == habit.id }) {
                            habits[index] = habit
                        } else if !isFull {
                            habits.append(habit)
                        }
                        path = NavigationPath()
                    }
                }
            }
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 560)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weekly-goals-sheet")
    }

    private func presetCard(_ preset: WeeklyGoalPreset) -> some View {
        Button {
            onSave(.preset(preset))
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(verbatim: preset.title)
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Spacer()
                    if current?.preset == preset {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(StrandPalette.accent)
                    }
                }
                Text(verbatim: preset.summary)
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(preset.targets) { target in
                    Text(verbatim: "\u{2022} \(target.target) \(target.metric.unit): \(target.metric.title.lowercased())")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(NoopPanelSurface(tint: StrandPalette.accent, cornerRadius: 18))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("weekly-goals-preset-\(preset.rawValue)")
    }

    private var customCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation { isEditingCustom.toggle() } } label: {
                HStack {
                    Text(verbatim: WeeklyGoalPreset.custom.title)
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Spacer()
                    if current?.preset == .custom {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(StrandPalette.accent)
                    }
                    Image(systemName: isEditingCustom ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(StrandPalette.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("weekly-goals-preset-custom")
            Text(verbatim: WeeklyGoalPreset.custom.summary)
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if isEditingCustom {
                ForEach(WeeklyGoalMetric.allCases) { metric in
                    customRow(metric)
                }
                ForEach(habits) { habitRow($0) }
                #if os(iOS)
                addHabitRow
                #endif
                Button {
                    let chosen = WeeklyGoalMetric.allCases.compactMap { metric in
                        picks[metric].map { WeeklyGoalTarget(metric: metric, target: $0) }
                    }
                    onSave(.custom(chosen, habits: habits))
                    dismiss()
                } label: {
                    Text(verbatim: "Use this plan").frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .tint(StrandPalette.accent)
                .disabled(pickCount < WeeklyGoalPlan.minCustomTargets)
                .accessibilityIdentifier("weekly-goals-custom-save")
                if pickCount < WeeklyGoalPlan.minCustomTargets {
                    Text(verbatim: "Pick at least two targets, up to three. A habit counts as one.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
        .padding(14)
        .background(NoopPanelSurface(tint: StrandPalette.accent, cornerRadius: 18))
    }

    /// A habit already in the plan: its switch takes it out, the line under it opens it again.
    private func habitRow(_ habit: WeeklyGoalHabit) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(get: { true }, set: { on in if !on { habits.removeAll { $0.id == habit.id } } })) {
                Text(verbatim: habit.title)
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            .accessibilityIdentifier("weekly-goals-custom-habit")
            Text(verbatim: "From your journal: \(habit.question)")
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            Stepper(value: Binding(get: { habit.days }, set: { days in
                if let index = habits.firstIndex(where: { $0.id == habit.id }) {
                    habits[index].days = WeeklyGoalHabit.clamped(days, habit.mode)
                }
            }), in: WeeklyGoalHabit.range(habit.mode)) {
                Text(verbatim: "\(habit.mode == .avoid ? "At most" : "At least") \(habit.days) \(habit.days == 1 ? "day" : "days") a week")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
        }
    }

    #if os(iOS)
    private var addHabitRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { path.append(WeeklyHabitRoute.choose) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isFull ? NoopLook.textTertiary : StrandPalette.accent)
                        .accessibilityHidden(true)
                    Text(verbatim: "Add a habit from your journal")
                        .font(StrandFont.subhead.weight(.semibold))
                        .foregroundStyle(isFull ? NoopLook.textTertiary : StrandPalette.textPrimary)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NoopLook.textTertiary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.row))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isFull)
            .accessibilityIdentifier("weekly-goals-add-habit")
            if isFull {
                Text(verbatim: "This plan has three targets. Switch one off to add another.")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    #endif

    private func customRow(_ metric: WeeklyGoalMetric) -> some View {
        let isOn = picks[metric] != nil
        return VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(
                get: { picks[metric] != nil },
                set: { on in
                    if on { if !isFull { picks[metric] = metric.defaultTarget } } else { picks[metric] = nil }
                })) {
                Text(verbatim: metric.title)
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            .disabled(!isOn && isFull)
            .accessibilityIdentifier("weekly-goals-custom-\(metric.rawValue)")
            Text(verbatim: metric.detail)
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            if let target = picks[metric] {
                Stepper(value: Binding(get: { target }, set: { picks[metric] = metric.clamped($0) }),
                        in: metric.targetRange, step: metric.targetStep) {
                    Text(verbatim: "\(target) \(metric.unit) a week")
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
            }
        }
    }
}
