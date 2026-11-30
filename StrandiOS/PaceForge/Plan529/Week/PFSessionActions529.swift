import SwiftUI
import StrandDesign

/// The session a row of actions applies to.
struct PFSessionTarget529: Equatable {
    let sessionId: String
    let title: String
    /// The day of the session, `yyyy-MM-dd`.
    let date: String
    /// planned | optional | missed | ...
    let status: String
    /// A session from the athlete's coach: removing it and a move out of its week are recorded as such.
    var isMandatory = false
    /// The seven days of the week it is in, for the Move screen to say what each already holds.
    var weekDays: [PFPlanWeekDoc.Day] = []
}

/// A Move or Skip asked for from a session's row in the week list: the session sheet that opens for it runs that same ··· menu action
/// once, so the row and the menu share one code path. Cleared when the sheet goes.
@MainActor
final class PFSessionQuickAction543 {
    static let shared = PFSessionQuickAction543()
    private var pending: (sessionId: String, item: PFMenuItem543)?

    func request(_ item: PFMenuItem543, sessionId: String) { pending = (sessionId, item) }

    /// The pending request when it is for this session; any call clears it, so a request that was not for the sheet that asked never lingers.
    func take(for sessionId: String) -> PFMenuItem543? {
        defer { pending = nil }
        guard let request = pending, request.sessionId == sessionId else { return nil }
        return request.item
    }

    func hasPending(for sessionId: String) -> Bool { pending?.sessionId == sessionId }

    func clear() { pending = nil }
}

/// A session that left the plan from its own screen, for the line that offers Undo. The screen holds it, so it stays when the week is read
/// again without the session.
struct PFRemovedSession529: Equatable {
    let sessionId: String
    let line: String
}

/// The actions of one workout (30 Nov drawings). A planned one: Move and Skip as their own buttons, and Edit, Note and Delete under ···. A
/// finished one: the leading buttons the screen puts in front (Edit, Note) and how it was judged under ···. Move and Delete are
/// `calendar-edit`; Skip is the same job as the web's Remove, and its Undo is `restore`. A coach's session the server refuses to move out of
/// its week or to remove asks first.
struct PFSessionActionBar529<Leading: View>: View {
    let target: PFSessionTarget529
    let isDone: Bool
    let idPrefix: String
    var onEdit: () -> Void = {}
    var onNote: () -> Void = {}
    var onAskCoach: () -> Void = {}
    var onJudged: () -> Void = {}
    var onRemoved: (PFRemovedSession529) -> Void = { _ in }
    let leading: Leading

    @StateObject private var tracker = PFJobTracker()
    @State private var changeSheet: PFPlanChange529?
    @State private var asksToDelete = false
    @State private var note: String?
    /// The confirmation the server asked for and the request it refused, kept apart from the dialog's own state so the confirm button still
    /// has them when the dialog has closed.
    @State private var pendingConfirm: PFMandatoryConfirm?
    @State private var refusedInputs: [String: Any]?
    @State private var refusedDone = ""

    init(target: PFSessionTarget529, isDone: Bool, idPrefix: String,
         onEdit: @escaping () -> Void = {}, onNote: @escaping () -> Void = {}, onAskCoach: @escaping () -> Void = {},
         onJudged: @escaping () -> Void = {}, onRemoved: @escaping (PFRemovedSession529) -> Void = { _ in },
         @ViewBuilder leading: () -> Leading) {
        self.target = target
        self.isDone = isDone
        self.idPrefix = idPrefix
        self.onEdit = onEdit
        self.onNote = onNote
        self.onAskCoach = onAskCoach
        self.onJudged = onJudged
        self.onRemoved = onRemoved
        self.leading = leading()
    }

    private var buttons: [PFMenuItem543] { PFSessionMenu543.buttons(status: target.status, isDone: isDone) }
    private var menu: [PFMenuItem543] { PFSessionMenu543.items(status: target.status, isDone: isDone) }
    private var isBusy: Bool { tracker.phase == .sending || tracker.phase == .working }
    private var asksToConfirm: Binding<Bool> {
        Binding(get: { pendingConfirm != nil }, set: { if !$0 { pendingConfirm = nil } })
    }
    private var canEdit: Bool { PFPlanEdit.applies(status: target.status, sessionID: target.sessionId) }

    /// The dialog's title and message: the coach's session asks in the words of drawing 3.13, any other confirmation in the server's.
    private var confirmTitle: String {
        pendingConfirm == .skipMandatory ? PFSkipCoachConfirm543.title : (pendingConfirm?.question ?? "")
    }
    private var confirmMessage: String {
        pendingConfirm == .skipMandatory ? PFSkipCoachConfirm543.message(sessionTitle: target.title) : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                leading
                ForEach(buttons, id: \.self) { item in
                    PFPlanButton543(title: PFSessionMenu543.title(item), isProminent: item == .move, isDisabled: isBusy || !canEdit,
                                    identifier: "\(idPrefix)-\(item.rawValue)") { perform(item) }
                }
                menuButton
            }
            status
        }
        .confirmationDialog("Delete this session? It is removed from your plan.", isPresented: $asksToDelete, titleVisibility: .visible) {
            Button("Delete session", role: .destructive) { Task { await remove(verb: "deleted") } }
        }
        // Its own host view: stacked presentation modifiers on one view can leave only the last one working.
        .background {
            Color.clear.confirmationDialog(confirmTitle, isPresented: asksToConfirm, titleVisibility: .visible) {
                if let confirm = pendingConfirm {
                    Button(confirm == .skipMandatory ? PFSkipCoachConfirm543.confirmTitle : confirm.confirmTitle, role: .destructive) {
                        Task { await resend(confirm) }
                    }
                    Button(PFSkipCoachConfirm543.keepTitle, role: .cancel) {}
                }
            } message: {
                if !confirmMessage.isEmpty { Text(confirmMessage) }
            }
        }
        .background {
            Color.clear.sheet(item: $changeSheet) { change in
                PFPlanChangeSheet529(target: target, opening: change,
                                     onMove: { day in Task { await move(to: day) } },
                                     onSkip: { Task { await skip() } })
            }
        }
        .containerIdentifier("\(idPrefix)-actions")
        // After the sheet has finished sliding in: a sheet presented while it animates can be dropped.
        .task {
            guard PFSessionQuickAction543.shared.hasPending(for: target.sessionId) else { return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled,
                  let item = PFSessionQuickAction543.shared.take(for: target.sessionId), buttons.contains(item), !isBusy, canEdit else { return }
            perform(item)
        }
    }

    // MARK: The three dots

    private var menuButton: some View {
        Menu {
            ForEach(menu, id: \.self) { item in
                Button(role: item == .delete ? .destructive : nil) { perform(item) } label: {
                    Text(PFSessionMenu543.title(item))
                }
                .disabled(item == .delete && (isBusy || !canEdit))
            }
        } label: {
            Text("\u{00B7}\u{00B7}\u{00B7}")
                .font(PFPlanFont543.text(20, weight: .bold))
                .foregroundStyle(NoopLook.textPrimary)
                .padding(.horizontal, 14)
                .frame(minWidth: 44, minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(NoopLook.divider, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .accessibilityLabel("More actions")
        .accessibilityIdentifier("\(idPrefix)-menu")
    }

    private func perform(_ item: PFMenuItem543) {
        switch item {
        case .move: changeSheet = .move
        case .skip: changeSheet = .skip
        case .edit: onEdit()
        case .note: onNote()
        case .delete:
            if target.isMandatory { askAboutCoachSession(done: "deleted") } else { asksToDelete = true }
        case .askCoach: onAskCoach()
        case .judged: onJudged()
        }
    }

    @ViewBuilder private var status: some View {
        switch tracker.phase {
        case .sending, .working:
            Text("Working on it")
                .font(PFPlanFont543.text(15, weight: .regular))
                .foregroundStyle(NoopLook.textSecondary)
        case .failed(let message):
            Text(message)
                .font(PFPlanFont543.text(15, weight: .regular))
                .foregroundStyle(PFWeekColor529.amber)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("\(idPrefix)-failed")
        case .done:
            if let note {
                Text(note)
                    .font(PFPlanFont543.text(15, weight: .regular))
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(idPrefix)-moved")
            }
        case .idle:
            EmptyView()
        }
    }

    // MARK: Jobs

    /// The coach's session: ask the coach's question at once; the delete is sent only with the athlete's confirmation.
    private func askAboutCoachSession(done verb: String) {
        refusedInputs = PFJobInputs.calendarDelete(sessionID: target.sessionId)
        refusedDone = verb
        pendingConfirm = .skipMandatory
    }

    @MainActor private func move(to day: String) async {
        guard let inputs = PFJobInputs.calendarMove(sessionID: target.sessionId, to: day) else { return }
        await edit(inputs, done: "Moved to \(PFFormat.dayTitle(day)).")
    }

    /// The Skip screen is the question: a coach's session goes with the flag that says the athlete confirmed it.
    @MainActor private func skip() async {
        let inputs = PFJobInputs.calendarDelete(sessionID: target.sessionId)
        guard let sent = target.isMandatory ? PFJobInputs.confirmed(inputs, .skipMandatory) : inputs else { return }
        await edit(sent, done: "skipped", removes: true)
    }

    @MainActor private func remove(verb: String) async {
        guard let inputs = PFJobInputs.calendarDelete(sessionID: target.sessionId) else { return }
        await edit(inputs, done: verb, removes: true)
    }

    /// A `calendar-edit` that the server may refuse until the athlete confirms (a coach's session moved out of its week or removed): the
    /// refusal opens the confirmation instead of an error, and the request goes again with the flag only after the confirm tap. For a
    /// removal `done` is the verb of the Undo line.
    @MainActor private func edit(_ inputs: [String: Any], done: String, removes: Bool = false) async {
        note = nil
        switch await tracker.run(.calendarEdit, inputs: inputs) {
        case .success:
            if removes {
                onRemoved(PFRemovedSession529(sessionId: target.sessionId, line: "\u{201C}\(target.title) \(done)\u{201D}"))
            } else {
                note = done
            }
            await changed()
        case .failure(let error):
            guard let confirm = PFMandatoryConfirm.needed(by: error) else { return }
            tracker.reset()
            refusedInputs = inputs
            refusedDone = done
            pendingConfirm = confirm
        }
    }

    @MainActor private func resend(_ confirm: PFMandatoryConfirm) async {
        guard let inputs = PFJobInputs.confirmed(refusedInputs, confirm) else { return }
        await edit(inputs, done: refusedDone, removes: confirm == .skipMandatory)
    }

    @MainActor private func changed() async {
        await PFUnified.model.refresh()
        NotificationCenter.default.post(name: .pfPlan529Changed, object: nil)
    }
}

/// "\u{201C}Coach run skipped\u{201D} \u{00B7} Undo": `calendar-edit` restore.
struct PFRemovedLine529: View {
    let removed: PFRemovedSession529
    let onRestored: () -> Void

    @StateObject private var tracker = PFJobTracker()

    private var isBusy: Bool { tracker.phase == .sending || tracker.phase == .working }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                Text(removed.line)
                    .font(PFPlanFont543.text(16, weight: .medium))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("plan529-sheet-result")
                Spacer(minLength: 4)
                PFWeekButton529(title: "Undo", isDisabled: isBusy, identifier: "plan529-sheet-undo") {
                    Task { await undo() }
                }
            }
            if case .failed(let message) = tracker.phase { PFWeekSub529(text: message) }
        }
        .pfWeekCard()
    }

    @MainActor private func undo() async {
        guard let inputs = PFJobInputs.calendarRestore(sessionID: removed.sessionId) else { return }
        if case .success = await tracker.run(.calendarEdit, inputs: inputs) {
            onRestored()
            await PFUnified.model.refresh()
            NotificationCenter.default.post(name: .pfPlan529Changed, object: nil)
        }
    }
}
