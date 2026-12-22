import Foundation
import UserNotifications

/// Foreground presentation delegate for the app's local notifications (wind-down nudge, smart-alarm
/// backup, battery/illness alerts).
///
/// Without a `UNUserNotificationCenterDelegate`, iOS/macOS suppress a notification's banner while the
/// app is in the FOREGROUND (the default). A user testing a reminder with the app open would see
/// nothing and conclude notifications are broken. Returning banner + sound + list here makes them
/// visible whether the app is open or not — matching what the user expects from a reminder.
///
/// Cross-platform (iOS + macOS). Register once at launch:
/// `UNUserNotificationCenter.current().delegate = NotificationPresenter.shared`.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {

    static let shared = NotificationPresenter()

    private override init() { super.init() }

    /// K5: wired by the app root (`StrandApp` on macOS, `StrandiOSApp` on iOS) at launch to route a
    /// tapped scheduled morning-brief notification to the Coach screen via `NavRouter.openCoach()`. nil
    /// is a safe no-op (the tap is simply not routed) rather than a crash if this ever fires before the
    /// root has wired it.
    var onCoachBriefTapped: (() -> Void)?

    /// iOS opens the brief itself. The notification date prevents an old tap showing a newer brief.
    var onStoredBriefTapped: ((Date) -> Void)?
    var onPaceForgeBriefTapped: ((String, Date, String?) -> Void)?

    /// Wired on iOS to open NOOP Today on what a PaceForge alert or Needs you notification is about. It receives the notification's
    /// `userInfo`; the iOS side reads it (`PFAlertRoute`).
    var onPaceForgeAlertTapped: (([AnyHashable: Any]) -> Void)?

    /// Build 530: wired on iOS to count an inbox alert the athlete swiped away (its category has the dismiss action). Receives `userInfo`.
    var onPaceForgeAlertDismissed: (([AnyHashable: Any]) -> Void)?

    /// Wired on iOS to save a Yes or No tapped on the afternoon journal question's notification, without opening the app (build 530).
    var onJournalAction: ((UNNotificationResponse) async -> Void)?

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    /// Handle a tap on a delivered notification. Only the scheduled morning-brief category (K5) routes
    /// anywhere; every other notification (wind-down, smart-alarm, battery/illness) just opens the app
    /// to wherever it was, matching the pre-K5 behaviour.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let content = response.notification.request.content
        // A Yes / No tapped on the afternoon journal question (action ids "pf530.journal.*", PFJournalAction530) saves the answer and finishes:
        // no routing, the app is not opened. It runs before every other branch.
        if let onJournalAction, response.actionIdentifier.hasPrefix("pf530.journal.") {
            Task {
                await onJournalAction(response)
                completionHandler()
            }
            return
        }
        // A swipe away is not a tap: it routes nowhere.
        if response.actionIdentifier == UNNotificationDismissActionIdentifier {
            if content.userInfo["pf.kind"] != nil { onPaceForgeAlertDismissed?(content.userInfo) }
            completionHandler()
            return
        }
        // A PaceForge alert or Needs you notification carries "pf.kind" (PFAlertRoute.kindKey) and shares the brief's category, so it is
        // checked before scheduled reminders.
        if content.userInfo["pf.kind"] != nil {
            onPaceForgeAlertTapped?(content.userInfo)
        } else if content.categoryIdentifier == CoachBriefScheduler.notificationCategoryId {
            if let onStoredBriefTapped { onStoredBriefTapped(response.notification.date) }
            else { onCoachBriefTapped?() }
        } else if content.categoryIdentifier == "paceforge.brief" {
            onPaceForgeBriefTapped?(response.notification.request.identifier, response.notification.date,
                                     content.userInfo["pf.session"] as? String)
        }
        completionHandler()
    }
}
