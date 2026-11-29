import SwiftUI
import StrandDesign
import UserNotifications

/// The heart rate alert's settings on the Automations screen.
struct HeartRateAlertCard: View {
    @AppStorage(HeartRateAlertCenter.highKey) private var high = ""
    @AppStorage(HeartRateAlertCenter.lowKey) private var low = ""
    @AppStorage(HeartRateAlertCenter.minutesKey) private var minutes = ""
    @State private var notificationsDenied = false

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
                field(String(localized: "Above (bpm)"), text: $high, id: "heart-alert-above")
                field(String(localized: "Below (bpm)"), text: $low, id: "heart-alert-below")
                field(String(localized: "For (minutes)"), text: $minutes, id: "heart-alert-minutes")
                Text(status).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("heart-alert-status")
                if limits != nil && notificationsDenied {
                    note("Allow notifications in iPhone Settings to get this alert.")
                }
                note("Not a medical or emergency alarm. It can't tell whether you are moving: a walk, or a class recorded only on your watch, can set it off. It can be late or not arrive if your iPhone isn't receiving readings.")
            }
        }
        .onChange(of: limits != nil) { isOn in
            if isOn { HeartRateAlertCenter.requestAuthorization() }
        }
        .task(id: limits) {
            guard limits != nil else { return }
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            notificationsDenied = settings.authorizationStatus == .denied
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func field(_ label: String, text: Binding<String>, id: String) -> some View {
        HStack(spacing: 16) {
            Text(label).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
            Spacer()
            TextField("", text: text)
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
