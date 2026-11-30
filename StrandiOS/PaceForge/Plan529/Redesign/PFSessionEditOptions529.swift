import SwiftUI
import StrandDesign

/// The lower half of the Edit sheet, as the web's Edit box has it (`web/p530/pages/plan-week.js`): how hard and how long for any session,
/// and for one still ahead a swap for another workout and optional against booked.
struct PFSessionEditOptions529: View {
    let week: String
    /// The session's day, `yyyy-MM-dd`.
    let date: String
    let item: PFPlanWeekDoc.Item
    let weekState: String?

    @StateObject private var tracker = PFJobTracker()
    @State private var swap: PFSwapTarget529?
    @State private var note: String?

    private var isBusy: Bool { tracker.phase == .sending || tracker.phase == .working }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let id = item.sessionId {
                PFSessionEffortCard544(item: item, sessionID: id)
                if PFSessionMenu543.canAct(item, weekState: weekState) {
                    PFPlanButton543(title: "Swap for another workout", systemImage: "arrow.triangle.2.circlepath",
                                    identifier: "plan529-edit-swap") {
                        swap = PFSwapTarget529(week: week, date: date, sessionId: id, title: item.title, minutes: item.minutes)
                    }
                }
                if PFSessionMenu543.offersOptional(item, weekState: weekState) {
                    PFPlanButton543(title: PFSessionMenu543.optionalTitle(item), isDisabled: isBusy,
                                    identifier: "plan529-edit-optional") {
                        Task { await setOptional(id) }
                    }
                }
                if case .failed(let message) = tracker.phase { PFWeekSub529(text: message) }
                if let note { PFWeekSub529(text: note).accessibilityIdentifier("plan529-edit-optional-result") }
            }
        }
        .sheet(item: $swap) { target in PFChangeWorkoutSheet529(target: target) }
    }

    /// `session-state`: "optional", or "active" to book an optional one.
    @MainActor private func setOptional(_ id: String) async {
        let books = item.optional == true
        guard let inputs = books ? PFJobInputs.sessionAccept(sessionID: id) : PFJobInputs.sessionOptional(sessionID: id) else { return }
        note = nil
        if case .success = await tracker.run(.sessionState, inputs: inputs) {
            note = books ? "Session booked" : "Session made optional"
            await PFUnified.model.refresh()
            NotificationCenter.default.post(name: .pfPlan529Changed, object: nil)
        }
    }
}
