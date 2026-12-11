#if os(iOS)
import SwiftUI
import StrandDesign

// MARK: - Train: the third tab
//
// Chips at the top and ONE chip mounted below them: HYROX (the race plan, results and advisory, with the race reports), Running
// (predictions and heart-rate zones), Strength (the Lift Log), Bike (the recent rides), Workouts (every session) and Athlete (your
// numbers and profile). Each chip is a screen that exists elsewhere, drawn in this screen's scroll view; nothing new is fetched.

enum TrainChip: String, CaseIterable, Identifiable {
    case hyrox, running, strength, bike, workouts, athlete

    /// The chip on show. Kept between launches.
    static let storageKey = "noop.train.chip.v2"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hyrox: return "HYROX"
        case .running: return "Running"
        case .strength: return "Strength"
        case .bike: return "Bike"
        case .workouts: return "Workouts"
        case .athlete: return "Athlete"
        }
    }
    static let visibleChips: [TrainChip] = [.workouts, .hyrox, .running, .strength, .bike]
}

/// The Train tab's root.
struct TrainHostView: View {
    @AppStorage(TrainChip.storageKey) private var chipRaw = TrainChip.workouts.rawValue

    private var chip: TrainChip {
        let parsed = TrainChip(rawValue: chipRaw) ?? .workouts
        return TrainChip.visibleChips.contains(parsed) ? parsed : .workouts
    }

    private var selection: Binding<TrainChip> {
        Binding(
            get: { chip },
            set: { new in
                guard new != chip else { return }
                NoopDiag.crumb("nav.chip train.\(new.rawValue)")
                chipRaw = new.rawValue
            }
        )
    }

    var body: some View {
        ScreenScaffold(title: "Train",
                       onRefresh: {
            await PFUnified.model.refresh()
            if chip == .hyrox { await PFHyroxStore.shared.refresh() }
        }, lazy: true, topBackground: liquidScaffoldSky()) {
            TrainColumn(selection: selection)
        }
    }
}

/// The chips and the chosen chip's content.
private struct TrainColumn: View {
    @Binding var selection: TrainChip

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionChips(options: TrainChip.visibleChips, selection: $selection, idPrefix: "train-chip",
                         id: { $0.rawValue }, title: { $0.title })
            TrainChipBody(chip: selection)
                .id(selection)
                .environment(\.screenScaffoldEmbedded, true)
        }
        .containerIdentifier("train-host")
    }
}

private struct TrainChipBody: View {
    let chip: TrainChip

    var body: some View {
        UnifiedChipMount(host: "train", name: chip.rawValue, content: content)
    }

    private var content: AnyView {
        switch chip {
        case .hyrox: return AnyView(TrainHyroxChip())
        case .running: return AnyView(TrainRunningChip())
        case .strength: return AnyView(TrainStrengthChip())
        case .bike: return AnyView(TrainBikeChip())
        case .workouts: return AnyView(TrainWorkoutsChip())
        case .athlete: return AnyView(AthleteHostView().containerIdentifier("train-chip-content-athlete"))
        }
    }
}

// MARK: - Chips

/// The HYROX screen (a summary card and six closed sections), then a row to the race reports.
private struct TrainHyroxChip: View {
    var body: some View {
        PFSnapshotHost(content: { snapshot in AnyView(TrainHyroxContent(snapshot: snapshot)) })
    }
}

private struct TrainHyroxContent: View {
    let snapshot: PFSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PFHyroxScreen(snapshot: snapshot)
            PFHyroxPacingCard()
            IndexSection("Race reports") {
                IndexRow("Race reports", "flag.checkered", TabRoute.reports("race"), id: "train-hyrox-race-reports")
            }
        }
        .containerIdentifier("train-chip-content-hyrox")
    }
}

/// Strength: the strength programme (web only) one tap away, then the Lift Log, then PaceForge's imports and strength history.
private struct TrainStrengthChip: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            IndexSection("On the web") {
                PFWebPageRow(title: "Strength programme", detail: "Opens the PaceForge website in your browser.",
                             icon: "dumbbell", route: PFWebPage.strength, identifier: "train-strength-programme")
            }
            PFQuickStrengthLoggerCard()
            PFStrengthSection()
        }
        .containerIdentifier("train-chip-content-strength")
    }
}

/// Workouts: PaceForge's latest recordings with their coach-review status on top (each opens the results sheet with the review and "Ask
/// Coach about this workout"), then NOOP's own list. NOOP's rows are not matched to PaceForge recordings, so the two lists stay apart.
private struct TrainWorkoutsChip: View {
    @State private var showRawStrapWorkouts = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PFSnapshotHost(drawsChrome: false, content: { snapshot in AnyView(TrainCoachReviewsCard(snapshot: snapshot)) })
            DisclosureGroup(isExpanded: $showRawStrapWorkouts) {
                WorkoutsView()
                    .padding(.top, 8)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NoopLook.textSecondary)
                    Text("Raw strap recordings")
                        .font(LookFont.text(14, weight: .semibold))
                        .foregroundStyle(NoopLook.textPrimary)
                    Spacer()
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.card))
        }
        .containerIdentifier("train-chip-content-workouts")
    }
}

private struct TrainCoachReviewsCard: View {
    let snapshot: PFSnapshot

    var body: some View {
        let recent = PFRecording.latest(snapshot, runsOnly: false, limit: 30)
        if !recent.isEmpty {
            PFCard("Workouts & AI reviews", icon: "figure.run") {
                VStack(spacing: 0) {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { index, activity in
                        PFRecordingRow(activity: activity, snapshot: snapshot, showsReview: true)
                        if index < recent.count - 1 { Divider().overlay(StrandPalette.hairline) }
                    }
                }
            }
            .containerIdentifier("train-workouts-coach-reviews")
        }
    }
}

/// The recent rides (newest first), each opening the ride screen.
private struct TrainBikeChip: View {
    var body: some View {
        PFSnapshotHost(content: { snapshot in AnyView(TrainBikeContent(snapshot: snapshot)) })
    }
}

private struct TrainBikeContent: View {
    let snapshot: PFSnapshot

    /// The ride list is long once a season has run; the latest ten are shown.
    private static let shown = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TrainFtpCard(snapshot: snapshot)
            PFCyclingZonesCard()
            IndexSection("On the web") {
                PFWebPageRow(title: "Ride library", detail: "Opens the PaceForge website in your browser.",
                             icon: "books.vertical", route: PFWebPage.bike, identifier: "train-bike-ride-library")
            }
            if snapshot.rides.isEmpty {
                PFCard("No rides yet", icon: "bicycle") {
                    PFParagraph("Rides PaceForge has analysed show here, newest first. Planned rides are on the Plan tab.")
                }
            } else {
                ForEach(Array(snapshot.rides.prefix(Self.shown))) { ride in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(PFFormat.dayTitle(ride.date)).strandOverline()
                        PFRideRow(ride: ride, snapshot: snapshot)
                    }
                }
            }
        }
        .containerIdentifier("train-chip-content-bike")
    }
}
#endif
