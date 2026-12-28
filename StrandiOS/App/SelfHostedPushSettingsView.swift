#if os(iOS)
import SwiftUI
import StrandDesign

/// Opt-in configuration for the NOOP ↔ PaceForge sync.
struct SelfHostedPushSettingsView: View {
    @EnvironmentObject private var repo: Repository
    @AppStorage(SelfHostedPushClient.enabledKey) private var enabled = false
    @AppStorage(SelfHostedPushClient.endpointKey) private var endpoint = ""
    @AppStorage(SelfHostedPushClient.lastSuccessKey) private var lastSuccess = 0.0
    @AppStorage(SelfHostedPushClient.replicaConflictCountKey) private var conflictCount = 0
    @AppStorage(PFPrefs.morningKey) private var remindMorning = true
    @AppStorage(PFPrefs.eveningKey) private var remindEvening = true
    @AppStorage(PFPrefs.lockKey) private var lockPaceForge = false
    @AppStorage(PFPrefs.alertsKey) private var notifyAlerts = true
    @State private var token = ""
    @State private var status = ""
    @State private var hasToken = SelfHostedPushClient.tokenIsSet
    @State private var busy = false
    @State private var dataSummary = "Checking data stored on this iPhone…"
    @State private var dataRows: [SyncedDataRow] = []

    private struct SyncedDataRow: Identifiable {
        let id: String
        let label: String
        let value: String
    }

    var body: some View {
        ScreenScaffold(title: "PaceForge sync",
                       subtitle: "Keep NOOP data, Garmin metrics and activities in sync.") {
            StrandCard(padding: 20) {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $enabled) {
                        Text("Enable direct sync")
                            .font(StrandFont.headline)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    .toggleStyle(.switch)
                    .tint(StrandPalette.accent)
                    .disabled(!enabled && !ready)
                    Text(enabled ? "Your iPhone and private PaceForge database sync automatically when NOOP opens and after your strap syncs."
                                 : "Direct sync is off. Your strap data stays on this iPhone.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !hasToken {
                        if Bundle.main.object(forInfoDictionaryKey: "PaceForgeInstanceURL") == nil {
                            TextField("PaceForge site", text: $endpoint)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .textFieldStyle(.roundedBorder)
                        }
                        SecureField("PaceForge connection token", text: $token)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                        Button("Connect") {
                            guard SelfHostedPushClient.saveToken(token) else {
                                status = "Could not save this connection to iPhone Keychain."
                                return
                            }
                            token = ""
                            hasToken = SelfHostedPushClient.tokenIsSet
                            status = ""
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(SelfHostedPushClient.configuredEndpoint == nil || token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if ready {
                        HStack(spacing: 10) {
                            Button("Sync now") { sendNow() }
                                .buttonStyle(.borderedProminent)
                                .disabled(busy || !enabled)
                            Button("Test connection") { runTest() }
                                .buttonStyle(.bordered)
                                .disabled(busy)
                        }
                    }
                    if hasToken {
                        Button("Disconnect", role: .destructive) {
                            SelfHostedPushClient.clearToken()
                            hasToken = SelfHostedPushClient.tokenIsSet
                            enabled = false
                            status = hasToken ? "Could not remove the connection." : "Disconnected."
                        }
                        .disabled(busy)
                    }
                    if PFAPI.isConfigured {
                        PFSyncGarminRow()
                        PFSourceCaptureStatus().id(lastSuccess)
                    }
                    if !status.isEmpty {
                        Text(status)
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    if lastSuccess > 0 {
                        let last = lastSuccess
                        Text("Last successful database sync: \(Date(timeIntervalSince1970: last).formatted(date: .abbreviated, time: .shortened))")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                    if conflictCount > 0 {
                        Text("Sync conflicts to review: \(conflictCount)")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.statusWarning)
                    }
                }
            }
            StrandCard(padding: 20) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("PaceForge reminders and privacy")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Toggle(isOn: $remindMorning) {
                        Text("Morning check at 09:00")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    .tint(StrandPalette.accent)
                    Text("Only when today's complete brief is ready and your feel check-in is unanswered.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                    Toggle(isOn: $remindEvening) {
                        Text("Evening preview at 20:00")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    .tint(StrandPalette.accent)
                    Text("Tomorrow's session and its target.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                    Toggle(isOn: $notifyAlerts) {
                        Text("Alerts")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    .tint(StrandPalette.accent)
                    Text("A notification for each new open PaceForge alert, checked in the background refresh.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                    Toggle(isOn: $lockPaceForge) {
                        Text("Lock the PaceForge screens with Face ID")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    .tint(StrandPalette.accent)
                    Text("Asks again after the app has been in the background. Widgets and notifications are not covered.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                    PFBodyPrivacyToggle()
                }
                .onChange(of: remindMorning) { _, _ in PFReminders.removePending() }
                .onChange(of: remindEvening) { _, _ in PFReminders.removePending() }
            }
            StrandCard(padding: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Data in NOOP")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text("PaceForge data stays separately labeled; it does not replace WHOOP readings.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                    Text(dataSummary)
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                    ForEach(dataRows) { row in
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.label)
                                .font(StrandFont.subhead)
                                .foregroundStyle(StrandPalette.textSecondary)
                            Spacer(minLength: 12)
                            Text(row.value)
                                .font(StrandFont.subhead)
                                .foregroundStyle(StrandPalette.textPrimary)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
            }
        }
        .task { await refreshDataSummary() }
    }

    private func runTest() {
        busy = true
        Task {
            defer { busy = false }
            do {
                let streams = try await SelfHostedPushClient.testConnection()
                status = streams.joined(separator: " · ")
            } catch { status = error.localizedDescription }
        }
    }

    private var ready: Bool {
        hasToken && SelfHostedPushClient.configuredEndpoint != nil
    }

    private func sendNow() {
        busy = true
        Task {
            defer { busy = false }
            var sent: Int?
            var failures: [String] = []
            do { sent = try await SelfHostedPushClient.push(repo: repo) }
            catch { failures.append("NOOP database sync: \(error.localizedDescription)") }
            var outcomes: [String] = []
            if let sent { outcomes.append("Exchanged \(sent) database changes") }
            outcomes += failures
            status = (failures.isEmpty ? "Sync complete. " : "Sync incomplete. ")
                + outcomes.joined(separator: " · ")
            await refreshDataSummary()
        }
    }

    @MainActor
    private func refreshDataSummary() async {
        dataSummary = "Reading the NOOP database on this iPhone…"
        do {
            guard let store = await repo.storeHandle() else {
                dataRows = []
                dataSummary = "NOOP's local database is unavailable."
                return
            }
            let through = Repository.localDayKey(Date())
            let from = "2000-01-01"
            let garmin = try await store.dailyMetrics(deviceId: "paceforge-garmin", from: from, to: through)
            let weight = try await store.metricSeries(deviceId: "paceforge-hume", key: "weight", from: from, to: through)
            let vo2 = try await store.metricSeries(deviceId: "paceforge-garmin", key: "vo2max", from: from, to: through)
            let workouts = try await store.workouts(deviceId: "paceforge", from: 0,
                                                     to: Int(Date().timeIntervalSince1970), limit: 10_000)
            let apple = try await store.appleDaily(deviceId: "apple-health", from: from, to: through)

            func dated(_ value: String?, _ day: String?) -> String {
                guard let value, let day else { return "Not synced to this iPhone yet" }
                return "\(value) · \(day)"
            }
            let latestSteps = garmin.last(where: { $0.steps != nil })
            let latestWeight = weight.last
            let latestVO2 = vo2.last
            let latestSpo2 = garmin.last(where: { $0.spo2Pct != nil })
            dataRows = [
                SyncedDataRow(id: "steps", label: "Garmin steps", value: dated(latestSteps?.steps.map { $0.formatted() }, latestSteps?.day)),
                SyncedDataRow(id: "spo2", label: "Garmin SpO₂", value: dated(latestSpo2?.spo2Pct.map { String(format: "%.1f%%", $0) }, latestSpo2?.day)),
                SyncedDataRow(id: "vo2", label: "Garmin VO₂ max", value: dated(latestVO2.map { String(format: "%.1f", $0.value) }, latestVO2?.day)),
                SyncedDataRow(id: "weight", label: "Hume weight", value: dated(latestWeight.map { String(format: "%.1f kg", $0.value) }, latestWeight?.day)),
                SyncedDataRow(id: "workouts", label: "PaceForge workouts", value: workouts.count.formatted()),
                SyncedDataRow(id: "apple", label: "Apple Health imported days", value: apple.count.formatted()),
            ]
            let hasPaceForgeData = !garmin.isEmpty || !weight.isEmpty || !workouts.isEmpty
            dataSummary = hasPaceForgeData
                ? "These are records currently stored in NOOP on this iPhone."
                : "No PaceForge records have reached NOOP on this iPhone yet. Tap Sync now above."
        } catch {
            dataRows = []
            dataSummary = "Could not read the NOOP database: \(error.localizedDescription)"
        }
    }
}

/// Origin timestamps stay distinct from successful network contact.
private struct PFSourceCaptureStatus: View {
    @State private var clocks = PFJ(nil)
    @State private var loading = false
    @State private var failure: String?

    var body: some View {
        DisclosureGroup("Data capture and arrival") {
            VStack(alignment: .leading, spacing: 10) {
                captureRow("Latest strap HR sample", clocks["strap"]["sample"])
                captureRow("Strap data received by PaceForge", clocks["strap"]["server_received"])
                captureRow("Watch uploaded to Garmin", clocks["garmin"]["watch_upload"])
                captureRow("PaceForge fetched Garmin", clocks["garmin"]["api_success"])
                if clocks["activity_coverage"].exists {
                    let coverage = clocks["activity_coverage"]
                    Text("Garmin history: \(coverage["indexed"].int ?? 0) indexed activities")
                    Text(coverage["window"]["state"].string == "reconciled"
                         ? "Inventory checked from \(coverage["window"]["from"].string ?? "?") to \(coverage["window"]["through"].string ?? "?")."
                         : "Garmin's upstream inventory has not been verified.")
                    ForEach([("detail", "Workout details"), ("series", "Samples"),
                             ("splits", "Splits"), ("original_fit", "Original FIT files")], id: \.0) { key, title in
                        Text("\(title): \(coverage["missing"][key].array.count) missing")
                    }
                    Text(coverage["note"].text ?? "Missing data remains unknown.")
                }
                Text("A successful fetch does not prove the watch or strap supplied new measurements.")
                    .foregroundStyle(StrandPalette.textTertiary)
                if let failure { Text(failure).foregroundStyle(StrandPalette.statusWarning) }
                Button(loading ? "Checking…" : "Check source times") {
                    Task { await load() }
                }.disabled(loading)
            }
            .font(StrandFont.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        }
        .task { await load() }
    }

    private func captureRow(_ title: String, _ point: PFJ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).foregroundStyle(StrandPalette.textSecondary)
            if point["state"].string == "clock_mismatch" {
                Text("Device clock needs checking").foregroundStyle(StrandPalette.statusWarning)
            } else if let stamp = point["at"].text {
                Text(stamp)
                if let minutes = point["age_min"].int {
                    Text("\(minutes) minutes before this check")
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            } else {
                Text("Not recorded").foregroundStyle(StrandPalette.textTertiary)
            }
        }
    }

    @MainActor private func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let fetched = PFJ(data: try await PFAPI.fetch("api/freshness"))["source_clocks"]
            guard fetched.exists else {
                failure = "This PaceForge server does not provide capture times yet."
                return
            }
            clocks = fetched
            failure = nil
        } catch {
            failure = "Could not refresh source times. Previous values may be outdated."
        }
    }
}
#endif
