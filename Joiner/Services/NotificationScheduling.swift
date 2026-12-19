import Foundation
import UserNotifications

protocol NotificationScheduling: Sendable {
    /// Replaces every pending reminder with `reminders`.
    func replaceAll(with reminders: [PlannedReminder]) async
}

struct SystemNotificationScheduler: NotificationScheduling {
    var logger: any ReminderLogging = OSReminderLogger()

    func replaceAll(with reminders: [PlannedReminder]) async {
        let center = SystemNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for r in reminders {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = .default
            let parts = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: r.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
        }
        let next = reminders.first.map { "next: \(LogTag.meeting($0.title)) at \($0.fireDate.formatted(date: .omitted, time: .standard))" } ?? "none pending"
        logger.log("scheduled \(reminders.count) reminder(s); \(next)")
    }
}

// MARK: Foreground presentation

/// What the presenter needs to know about a delivered notification. `UNNotification` cannot be constructed in a unit
/// test, so the delegate method hands a value of this shape to the logic that is tested.
protocol ReminderNotification {
    var identifier: String { get }
    var title: String { get }
    var body: String { get }
    var categoryIdentifier: String { get }
}

extension UNNotification: ReminderNotification {
    var identifier: String { request.identifier }
    var title: String { request.content.title }
    var body: String { request.content.body }
    var categoryIdentifier: String { request.content.categoryIdentifier }
}

/// Without a delegate (or with one that omits options), macOS does NOT show a notification while the app that
/// scheduled it is the active app: Joiner's Dashboard or editor being open would swallow the reminder.
/// This delegate shows every reminder, whatever its category, as a banner, in Notification Center, with sound.
/// It must be installed before any notification can be delivered (see `AppController`), and the notification center
/// only keeps a weak reference to it, so the owner has to retain it.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let foregroundOptions: UNNotificationPresentationOptions = [.banner, .list, .sound]

    private let logger: any ReminderLogging

    init(logger: any ReminderLogging = OSReminderLogger()) {
        self.logger = logger
    }

    /// The logic of `willPresent`, testable with a fake notification.
    func presentation(for notification: some ReminderNotification) -> UNNotificationPresentationOptions {
        logger.log("delivery willPresent (app is active) id=\(notification.identifier) \(LogTag.meeting(notification.title)) "
                   + "category='\(notification.categoryIdentifier)' -> banner+list+sound")
        return Self.foregroundOptions
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        presentation(for: notification)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let n = response.notification
        logger.log("delivery didReceive action=\(response.actionIdentifier) id=\(n.identifier) \(LogTag.meeting(n.title))")
    }
}

// MARK: Settings diagnostics

/// A printable copy of the notification settings (also constructible by hand, for tests).
struct NotificationSettingsSnapshot: Equatable {
    var authorization: String
    var alertStyle: String
    var alertSetting: String
    var soundSetting: String
    var notificationCenterSetting: String
    var lockScreenSetting: String

    init(authorization: String, alertStyle: String, alertSetting: String, soundSetting: String,
         notificationCenterSetting: String, lockScreenSetting: String) {
        self.authorization = authorization; self.alertStyle = alertStyle; self.alertSetting = alertSetting
        self.soundSetting = soundSetting; self.notificationCenterSetting = notificationCenterSetting
        self.lockScreenSetting = lockScreenSetting
    }

    init(_ s: UNNotificationSettings) {
        func setting(_ v: UNNotificationSetting) -> String {
            switch v {
            case .enabled: "enabled"
            case .disabled: "disabled"
            case .notSupported: "notSupported"
            @unknown default: "unknown"
            }
        }
        let auth: String
        switch s.authorizationStatus {
        case .notDetermined: auth = "notDetermined"
        case .denied: auth = "denied"
        case .authorized: auth = "authorized"
        case .provisional: auth = "provisional"
        case .ephemeral: auth = "ephemeral"
        @unknown default: auth = "unknown"
        }
        let style: String
        switch s.alertStyle {
        case .none: style = "none"
        case .banner: style = "banner"
        case .alert: style = "alert"
        @unknown default: style = "unknown"
        }
        self.init(authorization: auth, alertStyle: style, alertSetting: setting(s.alertSetting),
                  soundSetting: setting(s.soundSetting), notificationCenterSetting: setting(s.notificationCenterSetting),
                  lockScreenSetting: setting(s.lockScreenSetting))
    }

    var summary: String {
        "notification settings: authorization=\(authorization) alertStyle=\(alertStyle) alert=\(alertSetting) "
            + "sound=\(soundSetting) notificationCenter=\(notificationCenterSetting) lockScreen=\(lockScreenSetting)"
            + (alertStyle == "none" ? "  WARNING: alert style is None, so banners will not appear (System Settings > Notifications > \(AppInfo.displayName))" : "")
            + (authorization == "denied" ? "  WARNING: notifications are denied for \(AppInfo.displayName)" : "")
    }
}
