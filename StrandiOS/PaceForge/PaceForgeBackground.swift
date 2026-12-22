import BackgroundTasks
import Foundation
import UserNotifications

extension Notification.Name {
    static let pfOpenToday = Notification.Name("noop.paceforge.openToday")
    static let pfSelectTab = Notification.Name("noop.paceforge.selectTab")
    /// A tapped PaceForge notification: scroll NOOP Today to the Needs you card, or open one activity's results.
    static let pfShowNeedsYou = Notification.Name("noop.paceforge.showNeedsYou")
    static let pfShowAlertActivity = Notification.Name("noop.paceforge.showAlertActivity")
}

/// Opens the app on its requested PaceForge section from a widget, notification or Control Center tap.
@MainActor
enum PFDeepLink {
    /// Held until the tab shell exists, so a cold launch from a widget still lands on the right tab.
    static var pending = false

    static func open(_ segment: PFSegment) {
        UserDefaults.standard.set(segment.rawValue, forKey: "noop.paceforge.segment")
        pending = true
        NotificationCenter.default.post(name: .pfOpenToday, object: nil)
    }

    static func openToday() { open(.today) }

    /// `noop://paceforge` opens Today; `noop://paceforge/coach` opens the shared Coach; week, insights and body open their sections;
    /// `noop://paceforge/standing` opens Insights with the "Where you stand" scorecard on top.
    /// `noop://paceforge/insights/power-curve` (or race-countdown, weight-goal, efficiency, sleep) opens Insights with that
    /// item's detail on top; `next-best-action` opens Today with its detail. The short form `noop://paceforge/sleep` works too.
    static func open(url: URL) {
        let name = url.pathComponents.dropFirst().first ?? ""
        if name == "standing" {
            open(.insights)
            PFStandingLink.open()
            return
        }
        if let id = PFInsightID.linkedID(pathComponents: url.pathComponents) {
            open(id == PFInsightID.nextBestAction ? .today : .insights)
            PFInsightLink.open(id)
            return
        }
        open(PFSegment(rawValue: name) ?? .today)
    }

    /// Picks up the request a Control Center control left in the App Group.
    static func openIfControlRequested() {
        if PFOpenRequest.consume() { openToday() }
    }
}

/// Opens NOOP Today on what a tapped PaceForge alert or Needs you notification is about.
@MainActor
enum PFAlertLink {
    /// The activity of a tap whose results have not opened yet, with the time of the tap: a tap nothing picked up must not
    /// open a sheet minutes later (`PFWantedActivity` holds it for a minute).
    private static var pendingActivity: PFWantedActivity?

    static func open(userInfo: [AnyHashable: Any]) {
        // An inbox notification (build 529) carries its own link: it opens what the inbox row opens.
        if let link = PFInboxPayload529.link(from: userInfo) {
            PFInboxRouter529.open(link: link)
            return
        }
        guard let route = PFAlertRoute(userInfo: userInfo) else { return }
        PFDeepLink.openToday()
        switch route {
        case .needsYou:
            if userInfo[PFAlertRoute.kindKey] as? String == PFAlertRoute.needsYouKind,
               let id = userInfo[PFAlertRoute.idKey] as? String, !id.isEmpty {
                PFInboxLanding529.shared.openQuestion(id)
            } else if userInfo[PFAlertRoute.kindKey] as? String == PFAlertRoute.alertKind,
                      let id = userInfo[PFAlertRoute.idKey] as? String, !id.isEmpty {
                PFInboxRouter529.open(link: PFInboxDoc.Link(route: "coach_noticed", id: "alert:" + id))
            } else {
                NotificationCenter.default.post(name: .pfShowNeedsYou, object: nil)
            }
        case .activity(let id):
            pendingActivity = PFWantedActivity(id: id, tappedAt: Date())
            NotificationCenter.default.post(name: .pfShowAlertActivity, object: nil)
        }
    }

    /// The activity of a tap made in the last minute, once.
    static func consumeActivity() -> PFWantedActivity? {
        defer { pendingActivity = nil }
        guard let pending = pendingActivity, !pending.isExpired() else { return nil }
        return pending
    }
}

/// Refreshes PaceForge every few hours in the background (BGAppRefreshTask): updates the widget summary
/// and uses the shared inbox for local notifications.
/// No push notification or APNs entitlement is involved.
@MainActor
enum PaceForgeBackground {
    static let taskIdentifier = (Bundle.main.bundleIdentifier ?? "com.noopapp.noop") + ".paceforge"
    static let notificationCategory = "paceforge.brief"
    private static let askedKey = "noop.paceforge.notificationsAsked"
    /// Preserve ids announced before inbox delivery was unified.
    static let notifiedAlertsKey = "noop.paceforge.notifiedAlerts"

    /// Register before launch finishes; the identifier is listed in BGTaskSchedulerPermittedIdentifiers.
    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            let worker = Task { @MainActor in
                schedule()
                let ok = await refresh()
                guard !Task.isCancelled else { return }
                task.setTaskCompleted(success: ok)
            }
            task.expirationHandler = { worker.cancel() }
        }
    }

    /// One pending request at a time; iOS picks the actual wake time, no earlier than three hours out.
    static func schedule() {
        guard PFAPI.isConfigured, !PFAPI.isFixture else { return }
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskIdentifier)
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date().addingTimeInterval(3 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Fetches PaceForge, rewrites the widget summary and checks the inbox.
    static func refresh() async -> Bool {
        guard PFAPI.isConfigured, !PFAPI.isFixture else { return false }
        // Beta only (see PaceForgeBeta.swift): the coordinator also republishes the widget summary when its inputs changed.
        if PFBeta.isOn {
            do {
                if try await PFRefreshCoordinator.shared.refresh(.everything).snapshot != nil {
                    return await deliver()
                }
                PFBeta.fallback("no-snapshot")
            } catch {
                PFBeta.fallback(PFBeta.reason(error))
            }
        }
        guard let raw = try? await PFAPI.fetchBundle(),
              let snapshot = PFBuilder.snapshot(from: raw, today: PFFormat.isoString(Date())) else { return false }
        PFSummaryWriter.publish(snapshot)
        return await deliver()
    }

    private static func deliver() async -> Bool {
        // The notifier serializes foreground and background checks. Never supplement a
        // quiet, muted or unavailable inbox by posting each item from the snapshot.
        await PFInboxNotifier529.checkIfDue(afterServerContact: true)
        return true
    }

    /// Asks once, the first time the PaceForge tab is open with sync set up.
    static func requestNotificationPermissionOnce() {
        let defaults = UserDefaults.standard
        guard PFAPI.isConfigured, !PFAPI.isFixture, !defaults.bool(forKey: askedKey) else { return }
        defaults.set(true, forKey: askedKey)
        // Badges too: the app icon shows how many inbox lines are unread. (A phone that already answered keeps its earlier answer.)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }
}
