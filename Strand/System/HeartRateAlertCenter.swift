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

    static var limits: HeartRateAlertLimits? {
        let d = UserDefaults.standard
        return HeartRateAlertLimits(high: d.string(forKey: highKey).flatMap { Int($0) },
                                    low: d.string(forKey: lowKey).flatMap { Int($0) },
                                    minutes: d.string(forKey: minutesKey).flatMap { Int($0) })
    }

    private static var monitor = HeartRateAlertMonitor()

    static func feed(bpm: Int?, eligible: Bool) {
        guard let alert = monitor.feed(bpm: bpm, now: Date(), eligible: eligible, limits: limits,
                                       maxGap: LiveState.heartRateSilenceSeconds) else { return }
        post(alert)
    }

    /// Asked when the three numbers first become valid, so the system dialog appears while the user is setting it up.
    static func requestAuthorization() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { _, _ in }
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
