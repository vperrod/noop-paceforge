#if os(iOS)
import SwiftUI
import StrandDesign

// MARK: - Health: the fourth tab
//
// Chips at the top and ONE chip mounted below them: Day (My Day), Sleep (with rows to Alarms and Rhythm), Recovery (the readiness
// readings and the Charge, Effort and Rest details), Body (the scale screen and the Lab Book), Vitals (Health, Stress and Healthspan),
// Journal (the journal and Journal impact) and Trends (the Trends screen with Compare and the Metric Explorer). Each chip is the content
// of a screen that exists elsewhere, drawn in this screen's scroll view. NOOP's and PaceForge's numbers are never merged.

enum HealthChip: String, CaseIterable, Identifiable {
    case overview, day, sleep, recovery, body, vitals, journal, trends

    /// The chip on show, shared with the shell so a link can land on a chip. Kept between launches.
    static let storageKey = "noop.health.chip.v2"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .day: return "Day"
        case .sleep: return "Sleep"
        case .recovery: return "Recovery"
        case .body: return "Body"
        case .vitals: return "Vitals"
        case .journal: return "Journal"
        case .trends: return "Trends"
        }
    }
    static let visibleChips: [HealthChip] = [.overview, .recovery, .sleep, .body, .vitals, .trends]
}

/// The Health tab's root.
struct HealthHostView: View {
    @AppStorage(HealthChip.storageKey) private var chipRaw = HealthChip.overview.rawValue

    private var chip: HealthChip {
        let parsed = HealthChip(rawValue: chipRaw) ?? .recovery
        return (parsed == .day || HealthChip.visibleChips.contains(parsed)) ? parsed : .recovery
    }

    private var selection: Binding<HealthChip> {
        Binding(
            get: { chip },
            set: { new in
                guard new != chip else { return }
                NoopDiag.crumb("nav.chip health.\(new.rawValue)")
                chipRaw = new.rawValue
            }
        )
    }

    var body: some View {
        if chip == .day {
            MyDayView()
        } else if chip == .sleep {
            SleepView()
        } else {
            ScreenScaffold(title: nil,
                           onRefresh: { await PFUnified.model.refresh() }, lazy: true, topBackground: liquidScaffoldSky()) {
                HealthColumn(selection: selection)
            }
        }
    }
}

/// The chips and the chosen chip's content.
private struct HealthColumn: View {
    @Binding var selection: HealthChip

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if selection == .overview {
                HealthSummary(selection: $selection)
            } else {
                SectionChips(options: HealthChip.visibleChips, selection: $selection, idPrefix: "health-chip",
                             id: { $0.rawValue }, title: { $0.title })
                HealthChipBody(chip: selection)
                    .id(selection)
                    .environment(\.screenScaffoldEmbedded, true)
            }
        }
        .containerIdentifier("health-host")
    }
}

private struct HealthSummary: View {
    @EnvironmentObject private var repo: Repository
    @Binding var selection: HealthChip
    @ObservedObject private var store = PFPhase4Store.shared
    private let hiding = PFHiding()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NOOPHeading(kicker: "Daily readings", title: "Health")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 10)], spacing: 10) {
                Button { selection = .vitals } label: {
                    if let rate = repo.today?.restingHr, rate > 0, !hiding.hides(.scores) {
                        healthTile("Vitals", "\(rate) bpm", "Resting heart rate", StrandPalette.accent)
                    } else {
                        healthTile("Vitals", "Monitor", "Daily readings", StrandPalette.accent)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("health-chip-vitals")
                NavigationLink(value: TabRoute.stress) {
                    healthTile("Stress", "24 hours", "See the day", PFColor.actionBlue)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("health-overview-stress")
            }
            if let report = store.docs.healthspan.value, let age = report.bodyAge,
               !hiding.hides(.scores), !hiding.hides(.body) {
                NavigationLink {
                    PFHealthspanScreen()
                } label: {
                    VStack(spacing: 0) {
                        ZStack {
                            PFBodyAgeBlob(color: Color(light: "#007768", dark: "#43DDB6"), seed: 1)
                                .frame(width: 218, height: 218)
                                .accessibilityHidden(true)
                            VStack(spacing: 4) {
                                Text("Body age estimate").lookCaps(11)
                                Text(hiding.shown(PFHealthspanFormat.rangeText(low: age.low, high: age.high), .body))
                                    .font(LookFont.numeral(52)).lineLimit(1).minimumScaleFactor(0.65)
                                if let years = report.age {
                                    Text("Profile age \(Safe.int(years))")
                                        .font(LookFont.text(14, weight: .semibold))
                                        .accessibilityIdentifier("health-profile-age")
                                }
                            }
                        }
                        VStack(spacing: 5) {
                            if let count = report.inputsAvailable, let total = report.inputsTotal {
                                Text("\(count) of \(total) inputs" + (report.windowDays.map { " · \($0) days" } ?? ""))
                                    .font(StrandFont.subhead)
                            }
                            if let asOf = report.asOf {
                                Text("PaceForge · " + asOf).font(StrandFont.caption)
                                    .foregroundStyle(NoopLook.textSecondary)
                            }
                            Label("See calculation", systemImage: "chevron.right")
                                .font(LookFont.text(12, weight: .semibold)).foregroundStyle(PFColor.actionBlue)
                        }
                    }
                    .foregroundStyle(NoopLook.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 240)
                    .padding(.bottom, 16)
                    .background(NoopLook.card, in: RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("health-age-estimate")
                PFWatchAgeRow(report: report)
            }
            VStack(spacing: 0) {
                detail(.recovery, "Recovery", "heart")
                Divider()
                detail(.body, "Body composition", "figure.stand")
                Divider()
                IndexRow("Lab book", "book.closed", MoreDestination.labBook, id: "health-overview-lab")
                Divider()
                detail(.sleep, "Sleep", "moon.stars")
                Divider()
                detail(.trends, "Trends", "chart.xyaxis.line")
            }
            .background(NoopLook.card, in: RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius))
        }
        .task { await store.refreshIfStale() }
        .containerIdentifier("health-overview")
    }

    private func healthTile(_ title: String, _ value: String, _ caption: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).lookCaps(11)
            Text(value).font(LookFont.text(18, weight: .bold)).foregroundStyle(color)
            Text(caption).font(LookFont.text(12, weight: .medium))
        }
        .foregroundStyle(NoopLook.textSecondary)
        .padding(14).frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .background(NoopLook.card, in: RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius))
        .contentShape(Rectangle())
    }

    private func detail(_ chip: HealthChip, _ title: String, _ symbol: String) -> some View {
        Button { selection = chip } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol).frame(width: 26).foregroundStyle(PFColor.actionBlue)
                Text(title).font(LookFont.text(16, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(NoopLook.textSecondary)
            }
            .padding(.horizontal, 16).frame(minHeight: 54).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("health-chip-" + chip.rawValue)
    }
}

private struct HealthChipBody: View {
    let chip: HealthChip

    var body: some View {
        UnifiedChipMount(host: "health", name: chip.rawValue, content: content)
    }

    private var content: AnyView {
        switch chip {
        case .overview: return AnyView(EmptyView())
        case .day: return AnyView(HealthDayChip())
        case .sleep: return AnyView(HealthSleepChip())
        case .recovery: return AnyView(HealthRecoveryChip())
        case .body: return AnyView(HealthBodyChip())
        case .vitals: return AnyView(HealthVitalsChip())
        case .journal: return AnyView(HealthJournalChip())
        case .trends: return AnyView(HealthTrendsChip())
        }
    }
}

// MARK: - Chips

/// My Day with the My Journal row right under its day stepper, and the Effort target under it.
private struct HealthDayChip: View {
    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
            MyDayView(underStepper: AnyView(PFTodayJournalCard530(isCompact: true)))
            EffortTargetCard()
        }
        .containerIdentifier("health-chip-content-day")
    }
}

/// Sleep, with Alarms and Rhythm one tap away at the very bottom.
private struct HealthSleepChip: View {
    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
            // The Sleep screen pulls its first card up by the scaffold's own 24 pt top inset; this restores it so the card starts below
            // the chips instead of under them.
            SleepView()
                .padding(.top, 24)
            IndexSection("Around sleep") {
                IndexRow("Alarms", "alarm.fill", MoreDestination.alarms, id: "health-sleep-alarms")
                IndexRow("Rhythm", "waveform.path", MoreDestination.rhythm, id: "health-sleep-rhythm")
            }
        }
        .containerIdentifier("health-chip-content-sleep")
    }
}

/// Recovery: the three readings (NOOP, PaceForge and Garmin, never merged), the readiness panel with the coach's decision, and the
/// Charge, Effort and Rest details the rings on Today open. The details are rows, not mounted: a metric detail owns its own scroll view.
private struct HealthRecoveryChip: View {
    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
            PFDualReadinessHost()
            PFWhoopAutonomicAndLoadFocusCard()
            PFMuscleFatigueOverviewCard()
            IndexSection("Open the detail") {
                IndexRow("Charge", "bolt.heart.fill", TabRoute.metric(HeroRingMetric.charge), id: "health-recovery-charge")
                IndexRow("Effort", "flame.fill", TabRoute.metric(HeroRingMetric.effort), id: "health-recovery-effort")
                IndexRow("Rest", "moon.zzz.fill", TabRoute.metric(HeroRingMetric.rest), id: "health-recovery-rest")
            }
        }
        .containerIdentifier("health-chip-content-recovery")
    }
}

/// Vitals: the Health Monitor (a status card and closed sections, the step goal among them), then Stress and Healthspan one tap away.
private struct HealthVitalsChip: View {
    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
            HealthView()
            PFHealthspanAndPRsCard()
            PFHumeSymmetryCard()
            PFProSportAnalyticsCard()
            IndexSection("Open") {
                IndexRow("Stress", "bolt.heart.fill", TabRoute.stress, id: "health-vitals-stress")
                IndexRow("Healthspan", "hourglass", TabRoute.healthspan, id: "health-vitals-healthspan")
            }
        }
        .containerIdentifier("health-chip-content-vitals")
    }
}

/// Dynamic AI Journal (also used by quick-action and legacy journal links so every entry point opens the live dynamic journal).
struct HealthJournalChip: View {
    var body: some View {
        PFDynamicJournalSection()
            .containerIdentifier("health-chip-content-journal")
    }
}

/// The Trends screen (a week card and closed sections), then Compare and the Metric Explorer.
private struct HealthTrendsChip: View {
    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
            TrendsView()
            IndexSection("Look closer") {
                IndexRow("Compare", "rectangle.split.2x1.fill", TabRoute.compare, id: "health-trends-compare")
                IndexRow("Metric Explorer", "square.grid.2x2.fill", TabRoute.metricExplorer, id: "health-trends-explorer")
            }
        }
        .containerIdentifier("health-chip-content-trends")
    }
}
#endif
