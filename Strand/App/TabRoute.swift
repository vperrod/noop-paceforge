import SwiftUI

// MARK: - TabRoute
//
// Value-based routes for every push that leaves a primary tab's ROOT (#198, Path A). The iOS tab
// shell binds each tab's `NavigationStack` to a `NavigationPath`, and a path only tracks pushes
// made through it — a closure-destination `NavigationLink` bypasses the path entirely. So the
// root-level links in the tab roots must push a VALUE for "re-tap the active tab" to pop back to
// the root (#135) without the #197 rebuild. Deeper links stay closure-based on purpose: popping a
// route off the path also pops everything pushed above it, so only the first hop needs a value.
//
// Shared with macOS because the tab roots (TodayView / LiquidTodayView / TrendsView) are the SAME
// views the sidebar shell hosts — every `NavigationStack` that hosts one must register
// `tabRouteDestinations()`, and must register it exactly ONCE: the same value type resolving
// against two registrations in one stack double-pushes (see MetricExplorerView, #38).

/// One first-hop destination reachable from a tab root. `Hashable` so it can ride a `NavigationPath`.
enum TabRoute: Hashable {
    /// The whole-day, full-resolution HR timeline (Liquid Today's live-HR card tap, #979).
    case fullDayChart
    /// My Day: one day's events and 24 h strip (the Today entry card, the `noop://myday` link).
    case myDay
    /// Sleep Planner: tonight's need, a goal and a bedtime (the Today and Sleep entry cards).
    case sleepPlanner
    /// Today's timing: the day's cues counted back from the planned bedtime (the Today card). iPhone only; elsewhere the planner.
    case dailyTiming
    /// One metric's detail page by `MetricCatalog` key — the same tap-through Today's cards and
    /// Trends' small-multiples share. Each card opens ITS metric (2026-07-02: not the shared
    /// Health screen).
    case metric(String)
    /// One metric's detail by BOTH key and source. `steps` exists under several sources (my-whoop,
    /// apple-health, xiaomi-band); routing by bare key alone resolves whichever catalog entry is
    /// declared first, so a card's tap-through would silently depend on declaration order. This pins
    /// the exact source, so the catalog's ordering can never decide where a card taps through.
    case metricSourced(key: String, source: String)
    case metricExplorer
    case workouts
    case dataSources
    case stress
    case sleep
    case health
    /// The Phase 4 screens (PaceForge's highlights, healthspan, journal-impact and monthly-report documents), reached from the
    /// Coach's Insights chip, Health's Vitals and Journal chips and the streak chip. iPhone only; elsewhere they fall back to the screen they sit beside.
    case highlights
    case healthspan
    case journalImpact
    case monthlyReport
    /// The expert reports (daily, weekly, monthly), opened on the kind named by the `PFReportKind` raw value. iPhone only; elsewhere
    /// it falls back to the screen it sits beside.
    case reports(String)
    case hydration
    case coupled
    /// The Lift Log, the Strength chip of Train opens it inline (iPhone only; macOS falls back to Workouts).
    case liftLog
    /// Compare, from the Trends chip of Health (iPhone only).
    case compare
    /// One day of the plan on its own page (a changed day the Coach lists after "Change my plan"). iPhone only; elsewhere Workouts.
    case planDay(String)
    /// A destination of the Plan section (build 529): a session, a change, a race, a report, the settings or the inbox. iPhone only; elsewhere Workouts.
    case plan529(Plan529Route)
    /// The weekly plan page (every goal over five weeks), from the Weekly goals card. iPhone only; the Mac card opens the picker instead.
    case weeklyPlan
    /// The current calendar year in review, from Trends. iPhone only; elsewhere Insights.
    case yearReview
}

/// The Plan section's destinations. They ride `TabRoute.plan529` as pushes and `PFPlan529Router` as sheets; `PFPlan529Destination` draws each.
enum Plan529Route: Hashable {
    /// One session of a week (ISO week "2026-W47", session id).
    case session(week: String, id: String)
    /// One proposed change, by change id.
    case change(id: String)
    /// The changes waiting for today.
    case changeToday
    /// A race, by its date ("2026-12-16").
    case race(date: String)
    /// A daily report, by date ("2026-11-15").
    case dailyReport(date: String)
    /// The monthly report, by key ("2026-10").
    case monthReport(key: String)
    case planSettings
    case inbox
    /// A week of the Week chip, by ISO week.
    case week(String)
    /// The Sunday review of a finished week, by ISO week (build 530).
    case review(week: String)
    /// The journal's morning sheet, evening reflection, behaviour insights and question editor (build 530).
    case journalMorning
    case journalAfternoon
    case journalEvening
    case journalInsights
    case journalCustomise
}

extension View {
    /// Maps every `TabRoute` push to its screen. Apply once to the ROOT content of each
    /// `NavigationStack` that hosts a tab-root view (the iOS tab shell's stacks; the macOS
    /// Today detail pane and TrendsView's own macOS wrap).
    func tabRouteDestinations() -> some View {
        navigationDestination(for: TabRoute.self) { route in
            switch route {
            case .fullDayChart: FullDayChartView()
            case .myDay: MyDayView()
            case .sleepPlanner: SleepPlannerView()
            case .dailyTiming:
                #if os(iOS)
                DailyTimingScreen()
                #else
                SleepPlannerView()
                #endif
            case .metric(let key):
                // Every caller passes a catalog key, so the fallback is theoretical; Health is the
                // catch-all vitals surface. (Pre-#198 Trends fell back to the Explorer instead —
                // unified here rather than carrying two never-taken branches.)
                if let m = MetricCatalog.all.first(where: { $0.key == key }) {
                    MetricDetailView(metric: m)
                } else {
                    HealthView()
                }
            case .metricSourced(let key, let source):
                // Exact (key, source) resolution, order-independent. Fall back to the bare-key entry,
                // then Health, so a stale route can never dead-end.
                if let m = MetricCatalog.metric(key: key, source: source)
                    ?? MetricCatalog.all.first(where: { $0.key == key }) {
                    MetricDetailView(metric: m)
                } else {
                    HealthView()
                }
            case .metricExplorer: MetricExplorerView()
            case .workouts: WorkoutsView()
            case .dataSources: DataSourcesView()
            case .stress: StressView()
            case .sleep: SleepView()
            case .health: HealthView()
            case .highlights:
                #if os(iOS)
                PFHighlightsScreen()
                #else
                InsightsView()
                #endif
            case .healthspan:
                #if os(iOS)
                PFHealthspanScreen()
                #else
                HealthView()
                #endif
            case .journalImpact:
                #if os(iOS)
                PFJournalImpactScreen()
                #else
                InsightsView()
                #endif
            case .monthlyReport:
                #if os(iOS)
                PFReportDestination(kind: .monthly)
                #else
                InsightsView()
                #endif
            case .reports(let kind):
                #if os(iOS)
                switch kind {
                case "index": PFReportDestination(kind: .daily)
                case "week": PFWeekPlanScreen()
                case "race": PFRaceReportsScreen()
                default:
                    if kind.hasPrefix("race:") {
                        PFRaceReportPage(date: String(kind.dropFirst("race:".count)))
                    } else if let colon = kind.firstIndex(of: ":"), let asked = PFReportKind(rawValue: String(kind[..<colon])) {
                        // "weekly:2026-W46", "monthly:2026-10", "daily:2026-11-15": that report of the reading screen.
                        PFReportDestination(kind: asked, key: String(kind[kind.index(after: colon)...]))
                    } else {
                        PFReportDestination(kind: PFReportKind(rawValue: kind) ?? .daily)
                    }
                }
                #else
                InsightsView()
                #endif
            case .weeklyPlan:
                #if os(iOS)
                WeeklyPlanScreen()
                #else
                InsightsView()
                #endif
            case .yearReview:
                #if os(iOS)
                YearReviewScreen()
                #else
                InsightsView()
                #endif
            case .hydration: HydrationView()
            case .coupled: CoupledView()
            case .liftLog:
                #if os(iOS)
                LiftLogView()
                #else
                WorkoutsView()
                #endif
            case .compare: CompareView()
            case .planDay(let day):
                #if os(iOS)
                PFPlanDayScreen(day: day)
                #else
                WorkoutsView()
                #endif
            case .plan529(let route):
                #if os(iOS)
                PFPlan529Destination(route: route)
                #else
                WorkoutsView()
                #endif
            }
        }
    }
}

/// The metric keys the hero rings and their Key-Metrics tiles route to, named rather than repeated as
/// literals.
///
/// Both Apple Today shells render those rings and both used their own copies of the strings, so the
/// pairing lived in three places at once including the test that was meant to guard it.
///
/// Not every ring uses one. A ring opens the RICHEST explanation its shell has, so Charge keeps its
/// breakdown sheet wherever that sheet exists (the classic Today, and Android) and takes a route only on
/// the Liquid Today, which has no breakdown to offer. Effort and Rest have no breakdown anywhere, so a
/// route is the richest thing they have and every surface uses one. `TabRoute.metric`
/// falls back to the Health screen on a key it does not recognise, which is the reason this is worth
/// pinning: a rename leaves the ring tappable, animating, and landing on the wrong screen with nothing
/// logged and nothing to notice.
///
/// Twin of Android's `HERO_CHARGE_METRIC_KEY` and friends, with ONE deliberate difference: Rest routes on
/// `sleep_performance` here and on `rest` there, because the two platforms' detail screens resolve
/// different key spaces. Making them agree would break the Android side, not fix anything here.
///
/// SCOPE, since the same three strings appear elsewhere meaning something else. These are CATALOG keys,
/// resolved through `MetricCatalog`. The Liquid Key-Metrics tiles take them too, because that parameter
/// resolves the tile's destination through the same catalog, which is the pairing the hero-ring test
/// exists to guard. What does NOT belong here is the series key space: `exploreSeries(key:)`,
/// `resolvedSeries(key:)`, `sparks[...]` and the classic hero's `provenanceKey` happen to spell two of
/// these the same way while asking a different question. Android's `rest` against `sleep_performance` is
/// the standing proof that two key spaces looking alike is not the same as being one.
enum HeroRingMetric {
    static let charge = "recovery"
    static let effort = "strain"
    static let rest = "sleep_performance"

    /// Charge, Effort, Rest, in the order the hero row renders them.
    static let all = [charge, effort, rest]
}
