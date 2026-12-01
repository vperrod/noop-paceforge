import SwiftUI
import StrandDesign
import StrandAnalytics

// The weekly plan page: every goal of the plan over five weeks, the plan's sleep goal, and the end of the plan. The
// figures are `WeeklyGoalEngine.trends`, the same ones the Today card counts.

struct WeeklyPlanScreen: View {
    static let weekCount = 5

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var behavior: BehaviorStore
    @ObservedObject private var model = WeeklyPlanModel.shared
    @Environment(\.dismiss) private var dismiss

    @State private var trends: [WeeklyGoalTrend]?
    @State private var heading = ""
    @State private var isShowingPlans = false
    @State private var ending: WeeklyGoalEnded?
    @State private var confirmed: WeeklyGoalEnded?
    @State private var appearances = 0

    private var loadKey: String {
        let plan = model.plan
        return "\(repo.refreshSeq)|\(appearances)|\(plan?.preset.rawValue ?? "-")|"
            + (plan?.targets.map { "\($0.metric.rawValue)\($0.target)" }.joined(separator: ",") ?? "")
            + (plan?.habitList.map { "\($0.id)\($0.mode.rawValue)\($0.days)" }.joined(separator: ",") ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let trends, let plan = model.plan {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: plan.preset.title)
                            .font(LookFont.text(22, weight: .semibold))
                            .foregroundStyle(NoopLook.textPrimary)
                        Text(verbatim: heading)
                            .font(LookFont.text(13.5, weight: .medium))
                            .foregroundStyle(NoopLook.textSecondary)
                            .accessibilityIdentifier("weekly-plan-week")
                    }
                    ForEach(trends) { WeeklyGoalTile(goal: $0) }
                    Text("Each bar is one week\u{2019}s count, oldest to newest, labelled with its Monday. The dashed line is your target or limit.")
                        .font(LookFont.text(12.5, weight: .medium))
                        .foregroundStyle(NoopLook.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    sleepGoalCard(plan)
                    endButton(trends)
                } else {
                    Text("Counting your weeks")
                        .font(LookFont.text(15, weight: .medium))
                        .foregroundStyle(NoopLook.textTertiary)
                }
            }
            .padding(.horizontal, NoopLook.Metric.screenInset)
            .padding(.top, 8)
            .padding(.bottom, NoopMetrics.tabBarClearance)
        }
        .lookScreenBackground()
        .navigationTitle("Weekly plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Change") { isShowingPlans = true }
                    .accessibilityIdentifier("weekly-plan-change")
            }
        }
        .containerIdentifier("weekly-plan")
        .task(id: loadKey) { await reload() }
        .onAppear { appearances += 1 }
        .onChange(of: model.plan == nil) { _, isCleared in
            if isCleared { dismiss() }
        }
        .sheet(isPresented: $isShowingPlans) {
            WeeklyGoalsSheet(current: model.plan) { model.pick($0) }
        }
        // The plan is ended once the sheet has gone, so the page does not leave from under it.
        .sheet(item: $ending, onDismiss: {
            if let confirmed { model.end(confirmed) }
        }) { summary in
            WeeklyPlanEndSheet(trends: trends ?? []) {
                confirmed = summary
                ending = nil
            }
        }
    }

    private func reload() async {
        guard let plan = model.plan else { return }
        let weeks = await WeeklyGoalsLoader.loadWeeks(Self.weekCount, repo: repo, profile: profile,
                                                      needsZones: plan.targets.contains { $0.metric == .zone45Minutes },
                                                      habits: plan.habitList)
        guard !Task.isCancelled, let week = weeks.last else { return }
        let today = Repository.localDayKey(Date())
        let daysIn = WeeklyGoalEngine.daysIn(weekStarting: week.start, today: today)
        heading = "Week of \(WeeklyGoalEngine.shortDate(week.start)) \u{00B7} \(daysIn) of 7 days in"
        trends = WeeklyGoalEngine.trends(plan: plan, weeks: weeks, today: today, isWindDownOn: WindDownNudge.isEnabled)
    }

    private func sleepGoalCard(_ plan: WeeklyGoalPlan) -> some View {
        let selected = plan.sleepGoal.flatMap(SleepPlanner.Preset.init(rawValue:))
        let options: [SleepPlanner.Preset?] = [nil] + SleepPlanner.Preset.allCases.map { $0 }
        return VStack(alignment: .leading, spacing: 10) {
            PFOver529(text: "Sleep goal for this plan")
            LookSegmented(options: options, selection: Binding(get: { selected }, set: { setSleepGoal($0) }),
                          identifier: "weekly-plan-sleep-goal") { $0?.title ?? "Not set" }
            Text(selected.map { "The sleep planner opens on \($0.title), \($0.percentText) of tonight\u{2019}s need. You can still change it there." }
                 ?? "Not set: the sleep planner keeps the goal you last chose there.")
                .font(LookFont.text(12.5, weight: .medium))
                .foregroundStyle(NoopLook.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .planCard529(padding: 16)
    }

    /// Sets the goal and tells the wind-down reminder at once, as the planner does.
    private func setSleepGoal(_ goal: SleepPlanner.Preset?) {
        model.setSleepGoal(goal)
        Task {
            var data = await SleepPlannerLoader.load(repo: repo, alarmMinutes: behavior.smartAlarmEnabled ? behavior.smartAlarmMinutes : nil)
            let preset = SleepPlannerStore.preset
            if let need = PFDailyIntelStore.shared.current?.sleepNeed {
                data = data.applying(need, preset: preset, userWake: SleepPlannerStore.wakeMinutes)
            }
            SleepPlannerLoader.publish(data, preset: preset)
        }
    }

    private func endButton(_ trends: [WeeklyGoalTrend]) -> some View {
        Button {
            let today = Repository.localDayKey(Date())
            confirmed = nil
            ending = WeeklyGoalEnded(day: today, line: WeeklyGoalEngine.endedLine(day: today, trends: trends))
        } label: {
            Text("End plan")
                .lookCaps(13)
                .foregroundStyle(NoopLook.alert)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Capsule().strokeBorder(NoopLook.alert.opacity(0.7), lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
        .accessibilityIdentifier("weekly-plan-end")
    }
}

extension WeeklyGoalEnded: Identifiable {
    var id: String { day + line }
}

/// One goal: this week against the target, then five weeks as bars with the target as a dashed line.
struct WeeklyGoalTile: View {
    let goal: WeeklyGoalTrend

    private static let plotHeight: CGFloat = 64
    private static let columnSpacing: CGFloat = 10

    /// Each tile has its own axis: the largest week or the target, and never under four so a single day does not fill the bar.
    private var scale: Double {
        Double(max(goal.points.compactMap(\.value).max() ?? 0, goal.target, goal.unit == "min" ? 1 : 4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: goal.title)
                        .font(LookFont.text(15.5, weight: .semibold))
                        .foregroundStyle(NoopLook.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    PFSourceTag(source: goal.source)
                    status
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(verbatim: goal.needsReminder ? "\u{2013}" : goal.current.map(String.init) ?? "\u{2013}")
                        .lookNumeral(40)
                        .foregroundStyle(goal.isOverLimit ? NoopLook.trendDown : NoopLook.textPrimary)
                    Text(verbatim: goal.targetText)
                        .font(LookFont.text(12.5, weight: .medium))
                        .foregroundStyle(NoopLook.textSecondary)
                }
            }
            chart
        }
        .planCard529(padding: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityIdentifier(goal.isHabit ? "weekly-plan-tile-habit" : "weekly-plan-tile-\(goal.id)")
    }

    private var spoken: String {
        let weeks = goal.points.map { point in
            "week of \(WeeklyGoalEngine.shortDate(point.start)) \(point.value.map(String.init) ?? (goal.isHabit ? "not answered" : "no data"))"
        }
        return "\(goal.title): \(goal.valueText). \(weeks.joined(separator: ", "))"
    }

    @ViewBuilder private var status: some View {
        if let text = goal.statusText {
            HStack(spacing: 5) {
                if goal.isOverLimit {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(NoopLook.trendDown)
                } else if goal.isMet {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(NoopLook.trendUp)
                }
                Text(verbatim: text)
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(LookFont.text(12.5, weight: .medium))
        }
    }

    private var chart: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: Self.columnSpacing) {
                    ForEach(goal.points) { point in bar(point) }
                }
                GeometryReader { proxy in
                    let y = proxy.size.height * (1 - CGFloat(min(Double(goal.target) / scale, 1)))
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                    }
                    .stroke(NoopLook.textSecondary, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .frame(height: Self.plotHeight)
            Rectangle().fill(NoopLook.divider).frame(height: 1)
            HStack(alignment: .top, spacing: Self.columnSpacing) {
                ForEach(goal.points) { point in label(point) }
            }
        }
    }

    private func isThisWeek(_ point: WeeklyGoalTrend.Point) -> Bool { point.start == goal.points.last?.start }

    private func bar(_ point: WeeklyGoalTrend.Point) -> some View {
        let share = CGFloat(min(Double(point.value ?? 0) / scale, 1))
        let isOver = goal.isLimit && (point.value ?? 0) > goal.target
        let color = isOver ? NoopLook.trendDown : (isThisWeek(point) ? StrandPalette.accent : NoopLook.rest.opacity(0.55))
        return ZStack(alignment: .bottom) {
            Color.clear
            if point.value != nil {
                UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3, style: .continuous)
                    .fill(color)
                    .frame(width: 30, height: max(2, Self.plotHeight * share))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func label(_ point: WeeklyGoalTrend.Point) -> some View {
        VStack(spacing: 2) {
            if let value = point.value {
                Text("\(value)")
                    .lookNumeral(18)
                    .foregroundStyle(isThisWeek(point) ? NoopLook.textPrimary : NoopLook.textSecondary)
                    .frame(height: 28)
            } else {
                Text(goal.isHabit ? "Not\nanswered" : "No\ndata")
                    .font(LookFont.text(10.5, weight: .medium))
                    .foregroundStyle(NoopLook.textTertiary)
                    .multilineTextAlignment(.center)
                    .frame(height: 28)
            }
            Text(verbatim: isThisWeek(point) ? "This week" : WeeklyGoalEngine.shortDate(point.start))
                .font(LookFont.text(11, weight: isThisWeek(point) ? .bold : .medium))
                .foregroundStyle(isThisWeek(point) ? NoopLook.textPrimary : NoopLook.textTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// "End this plan?": the week so far, asked once.
struct WeeklyPlanEndSheet: View {
    let trends: [WeeklyGoalTrend]
    let onEnd: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PFOver529(text: "This week so far")
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(trends.enumerated()), id: \.element.id) { index, goal in
                            if index > 0 { PFDivider529() }
                            HStack(spacing: 12) {
                                Text(verbatim: goal.title)
                                    .font(LookFont.text(15, weight: .semibold))
                                    .foregroundStyle(NoopLook.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 8)
                                Text(verbatim: goal.valueText)
                                    .font(LookFont.text(14, weight: .medium))
                                    .foregroundStyle(goal.isOverLimit ? NoopLook.trendDown : NoopLook.textSecondary)
                                    .multilineTextAlignment(.trailing)
                            }
                            .padding(.vertical, 8)
                            .frame(minHeight: 48)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .planCard529(padding: 14)
                    Text("Today shows this summary in one line until you pick a new plan.")
                        .font(LookFont.text(12.5, weight: .medium))
                        .foregroundStyle(NoopLook.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: onEnd) {
                        Text("End plan")
                            .lookCaps(13)
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Capsule().fill(NoopLook.alert))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 8)
                    .accessibilityIdentifier("weekly-plan-end-confirm")
                }
                .padding(NoopLook.Metric.screenInset)
            }
            .lookScreenBackground()
            .navigationTitle("End this plan?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("weekly-plan-end-cancel")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .containerIdentifier("weekly-plan-end-sheet")
    }
}
