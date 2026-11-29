import SwiftUI
import StrandDesign
import UserNotifications

/// The heart rate alert's settings on the Automations screen.
struct HeartRateAlertCard: View {
    @AppStorage(HeartRateAlertCenter.highKey) private var high = ""
    @AppStorage(HeartRateAlertCenter.lowKey) private var low = ""
    @AppStorage(HeartRateAlertCenter.minutesKey) private var minutes = ""
    @State private var authorization: UNAuthorizationStatus?
    @FocusState private var focusedField: Field?
    @Environment(\.scenePhase) private var scenePhase

    private enum Field { case above, below, minutes }

    private var limits: HeartRateAlertLimits? {
        HeartRateAlertLimits(high: Int(high), low: Int(low), minutes: Int(minutes))
    }

    private var status: String {
        if high.isEmpty || low.isEmpty || minutes.isEmpty {
            return String(localized: "Off until all three are filled in.")
        }
        if limits == nil {
            return String(localized: "Below must be lower than Above, and all three above zero.")
        }
        return String(localized: "On")
    }

    var body: some View {
        Section2(icon: "heart.text.square", title: String(localized: "Heart rate alert"),
                 active: limits != nil) {
            VStack(alignment: .leading, spacing: 14) {
                field(String(localized: "Above (bpm)"), text: $high, focus: .above, id: "heart-alert-above")
                field(String(localized: "Below (bpm)"), text: $low, focus: .below, id: "heart-alert-below")
                field(String(localized: "For (minutes)"), text: $minutes, focus: .minutes, id: "heart-alert-minutes")
                Text(status).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("heart-alert-status")
                if limits != nil { permissionWarning }
                note("The app reads heart rates from 30 to 220 bpm.")
                note("Not a medical or emergency alarm. It can't tell whether you are moving: a walk, or a class recorded only on your watch, can set it off. It can be late or not arrive if your iPhone isn't receiving readings.")
            }
        }
        // Permission is asked once editing ends, not while a number is half typed.
        .onChangeCompat(of: focusedField) { field in
            if field == nil { askIfOn() }
        }
        .onDisappear { askIfOn() }
        .onChangeCompat(of: scenePhase) { phase in
            if phase == .active { Task { await refreshAuthorization() } }
        }
        .task { await refreshAuthorization() }
        #if os(iOS)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if focusedField != nil {
                    Spacer()
                    Button("Done") { focusedField = nil }
                        .accessibilityIdentifier("heart-alert-done")
                }
            }
        }
        #endif
    }

    @ViewBuilder private var permissionWarning: some View {
        switch authorization {
        case .denied:
            note("Allow notifications in iPhone Settings to get this alert.")
        case .notDetermined:
            note("Notifications aren't allowed yet, so this alert can't reach you.")
            Button("Allow notifications") { Task { await askThenRefresh() } }
                .font(StrandFont.body)
                .accessibilityIdentifier("heart-alert-allow")
        default:
            EmptyView()
        }
    }

    private func askIfOn() {
        guard limits != nil else { return }
        Task { await askThenRefresh() }
    }

    private func askThenRefresh() async {
        await HeartRateAlertCenter.requestAuthorization()
        await refreshAuthorization()
    }

    private func refreshAuthorization() async {
        authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func field(_ label: String, text: Binding<String>, focus: Field, id: String) -> some View {
        HStack(spacing: 16) {
            Text(label).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
            Spacer()
            TextField("", text: text)
                .focused($focusedField, equals: focus)
                .textFieldStyle(.roundedBorder)
                .font(StrandFont.body)
                .frame(maxWidth: 100)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .accessibilityLabel(label)
                .accessibilityIdentifier(id)
        }
    }
}
