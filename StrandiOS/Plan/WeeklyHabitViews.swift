import SwiftUI
import StrandDesign
import StrandAnalytics
import WhoopStore

// Adding a habit to a custom weekly plan: pick one of the journal's questions, then do it or avoid it a number of days a
// week. Both screens are pushed inside the Weekly goals picker.

enum WeeklyHabitRoute: Hashable {
    case choose
    case set(WeeklyGoalHabit)
}

/// The journal's questions as habits that can be added: what the journal document asks, the questions added on the
/// phone, and the journal's own list (imported, starter and custom). Hidden questions are left out; nothing else is.
@MainActor
enum WeeklyHabitChoices {
    static func make(document: PFJournalDoc530?, imported: [String], catalog: JournalCatalogStore) -> [WeeklyGoalHabit] {
        let hidden = Set(catalog.hiddenQuestions.map(JournalCatalogStore.norm))
        var seen = hidden
        var out: [WeeklyGoalHabit] = []
        func add(_ question: String, label: String?) {
            let key = JournalCatalogStore.norm(question)
            guard !key.isEmpty, seen.insert(key).inserted else { return }
            let name = WeeklyGoalHabit.name(question: question, label: label, rename: catalog.item(for: question)?.displayName)
            out.append(WeeklyGoalHabit(question: question, name: name, mode: .doIt, days: 1))
        }
        for question in (document?.list ?? []) + PFJournalCustom530.questions() {
            if let key = question.key { add(key, label: question.label) }
        }
        for item in catalog.resolvedItems(imported: imported) { add(item.canonical, label: nil) }
        return out
    }
}

struct WeeklyHabitPickerScreen: View {
    let added: [WeeklyGoalHabit]
    let onPick: (WeeklyGoalHabit) -> Void

    @EnvironmentObject private var repo: Repository
    @StateObject private var document = PFDocStore529<PFJournalDoc530>(path: PFDocPath529.journal, showsSavedFirst: true)
    @StateObject private var catalog = JournalCatalogStore()
    @State private var imported: [String]?

    private var choices: [WeeklyGoalHabit] {
        WeeklyHabitChoices.make(document: document.doc, imported: imported ?? [], catalog: catalog)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if imported == nil {
                    Text("Reading your journal")
                        .font(LookFont.text(15, weight: .medium))
                        .foregroundStyle(NoopLook.textTertiary)
                } else if choices.isEmpty {
                    Text("Your journal has no questions yet. Add one in the journal and it shows here.")
                        .font(LookFont.text(15, weight: .medium))
                        .foregroundStyle(NoopLook.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    PFOver529(text: "Your journal questions")
                    ForEach(choices) { row($0) }
                }
            }
            .padding(NoopLook.Metric.screenInset)
        }
        .lookScreenBackground()
        .navigationTitle("Choose a habit")
        .navigationBarTitleDisplayMode(.inline)
        .containerIdentifier("habit-picker")
        .task {
            let rows = await repo.importedJournalEntries()
            var seen = Set<String>()
            imported = rows.map(\.question).filter { seen.insert($0).inserted }.sorted()
            await document.refreshIfStale()
        }
    }

    private func row(_ habit: WeeklyGoalHabit) -> some View {
        let isAdded = added.contains { $0.id == habit.id }
        return Button { onPick(habit) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: catalog.displayName(for: habit.question))
                        .font(LookFont.text(15.5, weight: .semibold))
                        .foregroundStyle(NoopLook.textPrimary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if isAdded {
                        Text("In your plan")
                            .font(LookFont.text(12.5, weight: .medium))
                            .foregroundStyle(StrandPalette.accent)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: isAdded ? "checkmark.circle.fill" : "chevron.right")
                    .font(.system(size: isAdded ? 18 : 12, weight: .semibold))
                    .foregroundStyle(isAdded ? StrandPalette.accent : NoopLook.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("habit-choice-\(habit.question)")
    }
}

struct WeeklyHabitSetupScreen: View {
    let isAdded: Bool
    let onSave: (WeeklyGoalHabit) -> Void
    @State private var draft: WeeklyGoalHabit

    init(draft: WeeklyGoalHabit, isAdded: Bool, onSave: @escaping (WeeklyGoalHabit) -> Void) {
        self.isAdded = isAdded
        self.onSave = onSave
        _draft = State(initialValue: draft)
    }

    private var range: ClosedRange<Int> { WeeklyGoalHabit.range(draft.mode) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: draft.question)
                    .font(LookFont.text(17, weight: .semibold))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                LookSegmented(options: WeeklyGoalHabit.Mode.allCases, selection: Binding(get: { draft.mode }, set: { mode in
                    draft.mode = mode
                    draft.days = WeeklyGoalHabit.clamped(draft.days, mode)
                }), identifier: "habit-mode") { $0 == .doIt ? "Do it" : "Avoid it" }
                daysCard
                Text("Counted from your journal answers, Monday to Sunday. A day you did not answer counts as neither yes nor no.")
                    .font(LookFont.text(12.5, weight: .medium))
                    .foregroundStyle(NoopLook.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { onSave(draft) } label: { TimingPrimaryLabel(title: isAdded ? "Save habit" : "Add to plan") }
                    .buttonStyle(.plain)
                    .padding(.top, 8)
                    .accessibilityIdentifier("habit-save")
            }
            .padding(NoopLook.Metric.screenInset)
        }
        .lookScreenBackground()
        .navigationTitle(draft.name)
        .navigationBarTitleDisplayMode(.inline)
        .containerIdentifier("habit-setup")
    }

    private var daysCard: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(draft.mode == .avoid ? "At most" : "At least")
                    .font(LookFont.text(15.5, weight: .semibold))
                    .foregroundStyle(NoopLook.textPrimary)
                Text("a week")
                    .font(LookFont.text(12.5, weight: .medium))
                    .foregroundStyle(NoopLook.textTertiary)
            }
            Spacer(minLength: 8)
            stepButton("minus", delta: -1)
            VStack(spacing: 0) {
                Text("\(draft.days)")
                    .lookNumeral(36)
                    .foregroundStyle(NoopLook.textPrimary)
                Text(draft.days == 1 ? "day" : "days")
                    .font(LookFont.text(12.5, weight: .medium))
                    .foregroundStyle(NoopLook.textSecondary)
            }
            .frame(minWidth: 48)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("habit-days")
            stepButton("plus", delta: 1)
        }
        .planCard529(padding: 16)
    }

    private func stepButton(_ symbol: String, delta: Int) -> some View {
        let isDisabled = !range.contains(draft.days + delta)
        return Button { draft.days = WeeklyGoalHabit.clamped(draft.days + delta, draft.mode) } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(isDisabled ? NoopLook.textMuted : NoopLook.textPrimary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(NoopLook.row))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(delta > 0 ? "One day more" : "One day less")
        .accessibilityIdentifier("habit-days-\(symbol)")
    }
}
