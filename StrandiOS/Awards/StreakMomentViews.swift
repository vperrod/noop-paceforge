import SwiftUI
import StrandDesign

// Streak moments: the one-time card when a Highlights streak reaches a milestone, and the "What counts?" sheet. The
// streaks are PaceForge's (highlights.json); the milestones are the awards' streak steps; the rules are in
// StreakMilestones.swift.

@MainActor
final class StreakMomentStore: ObservableObject {
    static let shared = StreakMomentStore()
    static let storageKey = "noop.streakMoments"
    static let levels = AwardKind.chargeStreak.steps

    @Published private(set) var ledger: StreakMilestoneLedger

    private init() {
        #if DEBUG
        // UI tests: `-StreakMomentsReset` forgets every streak seen.
        if CommandLine.arguments.contains("-StreakMomentsReset") {
            UserDefaults.standard.removeObject(forKey: Self.storageKey)
        }
        #endif
        ledger = UserDefaults.standard.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode(StreakMilestoneLedger.self, from: $0) } ?? StreakMilestoneLedger()
    }

    /// The card to show now, if any.
    var current: StreakMoment? { presents ? ledger.pending.first : nil }

    func record(_ streaks: [PFStreak]) {
        guard !streaks.isEmpty else { return }
        var updated = ledger
        updated.record(streaks.map {
            MilestoneStreak(id: $0.id, label: $0.label, unit: $0.unit, current: $0.current, best: $0.best, since: $0.since,
                            alive: $0.alive)
        }, levels: Self.levels)
        save(updated)
    }

    func close() {
        var updated = ledger
        updated.closeFirst()
        save(updated)
    }

    private func save(_ updated: StreakMilestoneLedger) {
        guard ledger != updated else { return }
        ledger = updated
        if let data = try? JSONEncoder().encode(updated) { UserDefaults.standard.set(data, forKey: Self.storageKey) }
    }

    private var presents: Bool {
        #if DEBUG
        // Other UI tests run on made-up streaks; only a test that asks for moments may put a card over its screens.
        let arguments = CommandLine.arguments
        if arguments.contains("--demo-seed") || arguments.contains("-PaceForgeFixture") {
            return arguments.contains("-StreakMoments")
        }
        #endif
        return true
    }
}

/// Reads each new highlights document and puts an earned card over whatever is on screen. An award celebration goes first.
struct StreakMomentPresenter: ViewModifier {
    @ObservedObject private var moments = StreakMomentStore.shared
    @ObservedObject private var documents = PFPhase4Store.shared
    @ObservedObject private var awards = AwardsStore.shared

    func body(content: Content) -> some View {
        content
            // On its own view, so this cover and the awards' cover do not compete for one presenter.
            .background {
                Color.clear
                    .fullScreenCover(item: Binding(get: { awards.celebrations.isEmpty ? moments.current : nil }, set: { _ in })) { moment in
                        StreakMomentScreen(moment: moment, streaks: documents.docs.highlights.value?.streaks ?? []) {
                            moments.close()
                        }
                    }
            }
            .onChange(of: documents.docs.highlights, initial: true) { _, state in
                moments.record(state.value?.streaks ?? [])
            }
            .task { await documents.refreshIfStale() }
    }
}

struct StreakMomentScreen: View {
    let moment: StreakMoment
    let streaks: [PFStreak]
    let onDone: () -> Void

    @State private var showsWhatCounts = false
    private let hiding = PFHiding()

    private var color: Color { PFStreakStyle.color(moment.streakID) }

    private var sinceLine: String {
        var line = hiding.text(moment.label)
        if let since = moment.since, let short = PFDocDate.shortDate(since) { line += ", since \(short)" }
        return line + "." + (moment.isBestSoFar ? " Your best so far." : " Your best is \(moment.best).")
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            VStack(spacing: 16) {
                PFBadgeIcon(symbol: PFStreakStyle.symbol(moment.streakID), color: color, size: 132)
                VStack(spacing: 2) {
                    Text("\(moment.current)")
                        .lookNumeral(112)
                        .foregroundStyle(NoopLook.textPrimary)
                    Text(moment.countNoun)
                        .font(LookFont.text(24, weight: .bold))
                        .foregroundStyle(NoopLook.textPrimary)
                }
                Text(sinceLine)
                    .font(LookFont.text(16, weight: .medium))
                    .foregroundStyle(NoopLook.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(moment.step) milestone reached")
                    .lookCaps(12)
                    .foregroundStyle(color)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(color.opacity(0.16)))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("streak-moment-title")
            Spacer(minLength: 0)
            Button(action: onDone) { TimingPrimaryLabel(title: "Done") }
                .buttonStyle(.plain)
                .accessibilityIdentifier("streak-moment-done")
            Button { showsWhatCounts = true } label: {
                Text("What counts?")
                    .lookCaps(13)
                    .foregroundStyle(NoopLook.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Capsule().strokeBorder(NoopLook.divider, lineWidth: 1.5))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("streak-moment-what-counts")
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .lookScreenBackground()
        .interactiveDismissDisabled()
        .sheet(isPresented: $showsWhatCounts) { StreakWhatCountsSheet(streaks: streaks) }
    }
}

struct StreakWhatCountsSheet: View {
    let streaks: [PFStreak]
    @Environment(\.dismiss) private var dismiss
    private let hiding = PFHiding()

    private var levelsText: String {
        let steps = StreakMomentStore.levels.map(String.init)
        return steps.dropLast().joined(separator: ", ") + " or " + (steps.last ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if streaks.isEmpty {
                        Text("PaceForge has not published your streaks yet.")
                            .font(LookFont.text(15, weight: .medium))
                            .foregroundStyle(NoopLook.textSecondary)
                    }
                    ForEach(streaks) { card($0) }
                    Text("A card shows once when a streak reaches \(levelsText) in a row. The first time the app reads a streak it shows no card.")
                        .font(LookFont.text(12.5, weight: .medium))
                        .foregroundStyle(NoopLook.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(NoopLook.Metric.screenInset)
            }
            .lookScreenBackground()
            .navigationTitle("What counts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("streak-what-counts-done")
                }
            }
        }
        .containerIdentifier("streak-what-counts")
    }

    private func card(_ streak: PFStreak) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PFBadgeIcon(symbol: PFStreakStyle.symbol(streak.id), color: PFStreakStyle.color(streak.id), size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(hiding.text(streak.label))
                        .font(LookFont.text(15.5, weight: .semibold))
                        .foregroundStyle(NoopLook.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    PFSourceTag(source: streak.source)
                }
                Spacer(minLength: 0)
            }
            if let rule = streak.rule, rule != streak.label {
                line("The line: \(hiding.text(rule))", color: NoopLook.textPrimary)
            }
            line(StreakRules.counting(unit: streak.unit), color: NoopLook.textSecondary)
            if let inProgress = StreakRules.inProgress(id: streak.id) {
                line(inProgress, color: NoopLook.textSecondary)
            }
        }
        .planCard529(padding: 14)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("streak-what-counts-\(streak.id)")
    }

    private func line(_ text: String, color: Color) -> some View {
        Text(text)
            .font(LookFont.text(14, weight: .medium))
            .foregroundStyle(color)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}
