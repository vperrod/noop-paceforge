import SwiftUI
import StrandDesign

/// "Link a recording" on a session that is not done: the Garmin recordings of its day that no session has (the week item's
/// `linkable_recordings`), one row each with "Link to this session". It sends the same `match-edit` link job as the web; after it the week
/// is read again, and the session says done.
struct PFLinkRecordingCard545: View {
    let sessionID: String
    let sessionTitle: String
    let recordings: [PFPlanWeekDoc.LinkableRecording]
    /// Reads the week (and the plan) again after a link.
    let onLinked: () async -> Void

    @StateObject private var runner = PFEditJobRunner()
    @State private var note: String?
    /// Stays on until the week has been read again, so a second tap cannot link another recording meanwhile.
    @State private var isLinking = false
    private let hiding = PFHiding()

    var body: some View {
        if !recordings.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                PFWeekOverline529(text: "Link a recording")
                Text("Recorded on this day and not counted for any session. Linking one makes this session done.")
                    .font(PFPlanFont543.text(15, weight: .regular))
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(Array(recordings.enumerated()), id: \.offset) { offset, recording in
                    if offset > 0 { Divider() }
                    row(recording)
                }
                PFEditJobMessage(runner: runner)
                if let note {
                    Text(note)
                        .font(PFPlanFont543.text(15, weight: .semibold))
                        .foregroundStyle(NoopLook.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("plan529-link-note")
                }
            }
            .pfWeekCard()
            .containerIdentifier("plan529-link-recording")
        }
    }

    private func row(_ recording: PFPlanWeekDoc.LinkableRecording) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(hiding.text(line(recording)))
                .font(PFPlanFont543.text(16, weight: .semibold))
                .foregroundStyle(NoopLook.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            PFWeekButton529(title: "Link to this session", isDisabled: isLinking || runner.isBusy,
                            identifier: "plan529-link-\(recording.activityId ?? "")") {
                Task { await link(recording) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "12:00 \u{00B7} Morning run \u{00B7} 45 min".
    private func line(_ recording: PFPlanWeekDoc.LinkableRecording) -> String {
        var parts: [String] = []
        if let start = recording.start, !start.isEmpty { parts.append(start) }
        if let name = recording.name, !name.isEmpty { parts.append(name) }
        if let minutes = recording.minutes, minutes > 0 { parts.append("\(minutes) min") }
        return parts.joined(separator: " \u{00B7} ")
    }

    @MainActor private func link(_ recording: PFPlanWeekDoc.LinkableRecording) async {
        guard !isLinking, !runner.isBusy else { return }
        isLinking = true
        defer { isLinking = false }
        note = nil
        let inputs = PFJobInputs.matchEdit(activityID: recording.activityId, sessionID: sessionID)
        let isLinked = await runner.run(.matchEdit, inputs: inputs) != nil
        // Read again after a failure too: a write with no answer may still have landed.
        await onLinked()
        if isLinked { note = "Linked. \(sessionTitle) is done." }
    }
}
