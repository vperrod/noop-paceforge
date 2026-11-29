import Foundation
import UserNotifications

/// Runs the heart rate alert on the live readings and posts its notification. The three numbers are the
/// user's own: none has a default, and the alert stays off until all three are filled in.
@MainActor
enum HeartRateAlertCenter {
    // `nonisolated` so the card's `@AppStorage` property wrappers can name them.
    public nonisolated static let highKey = "heartRateAlert.high"
    public nonisolated static let lowKey = "heartRateAlert.low"
    public nonisolated static let minutesKey = "heartRateAlert.minutes"
    private static let alertedKey = "heartRateAlert.alerted"

    static var limits: HeartRateAlertLimits? {
        let d = UserDefaults.standard
        return HeartRateAlertLimits(high: d.string(forKey: highKey).flatMap { Int($0) },
                                    low: d.string(forKey: lowKey).flatMap { Int($0) },
                                    minutes: d.string(forKey: minutesKey).flatMap { Int($0) })
    }

    private static var monitor = HeartRateAlertMonitor(
        alerted: UserDefaults.standard.data(forKey: alertedKey)
            .flatMap { try? JSONDecoder().decode(HeartRateAlertMonitor.Alerted.self, from: $0) })

    static func feed(bpm: Int?, eligible: Bool) {
        let before = monitor.alerted
        let alert = monitor.feed(bpm: bpm, now: Date(), eligible: eligible, limits: limits,
                                 maxGap: LiveState.heartRateSilenceSeconds)
        if monitor.alerted != before, let data = try? JSONEncoder().encode(monitor.alerted) {
            UserDefaults.standard.set(data, forKey: alertedKey)
        }
        if let alert { post(alert) }
    }

    /// Shows the system dialog only if it was never answered; returns once it is.
    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    private static func post(_ alert: HeartRateAlert) {
        let title = alert.title
        let body = alert.body
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            center.add(UNNotificationRequest(identifier: "heart-rate-alert",
                                             content: content, trigger: nil))
        }
    }
}
