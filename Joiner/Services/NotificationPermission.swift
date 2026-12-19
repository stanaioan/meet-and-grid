import AppKit
import Foundation
import UserNotifications

/// What the user has decided about notifications for this app, reduced to what Settings and the welcome need to say.
enum NotificationPermission: Equatable, Sendable {
    case notDetermined
    case allowed
    /// Allowed, but the alert style is "None" in System Settings: reminders arrive silently in Notification Center.
    case allowedButAlertsOff
    case denied

    /// Pure mapping, so it can be tested (`UNNotificationSettings` cannot be constructed by hand).
    static func from(authorization: UNAuthorizationStatus, alertStyle: UNAlertStyle) -> NotificationPermission {
        switch authorization {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .authorized, .provisional, .ephemeral: return alertStyle == .none ? .allowedButAlertsOff : .allowed
        @unknown default: return .denied
        }
    }
}

/// The only seam to the system's notification permission (separate from scheduling). The real implementation is
/// `SystemNotificationPermission`; UI-test mode uses a scripted fake, so no test can prompt or change anything real.
protocol NotificationPermissionControlling: Sendable {
    func currentStatus() async -> NotificationPermission
    /// Shows the system prompt if the status is not yet determined; returns the resulting status.
    func request() async -> NotificationPermission
    /// Opens System Settings > Notifications.
    @MainActor func openSystemSettings()
}

struct SystemNotificationPermission: NotificationPermissionControlling {
    var logger: any ReminderLogging = OSReminderLogger()
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!

    func currentStatus() async -> NotificationPermission {
        let s = await SystemNotificationCenter.current().notificationSettings()
        return .from(authorization: s.authorizationStatus, alertStyle: s.alertStyle)
    }

    func request() async -> NotificationPermission {
        let center = SystemNotificationCenter.current()
        let granted = try? await center.requestAuthorization(options: [.alert, .sound])
        logger.log("authorization request finished: granted=\(granted.map(String.init(describing:)) ?? "error")")
        let settings = await center.notificationSettings()
        logger.log(NotificationSettingsSnapshot(settings).summary)   // why a reminder might not appear
        return .from(authorization: settings.authorizationStatus, alertStyle: settings.alertStyle)
    }

    @MainActor func openSystemSettings() { SystemURL.open(Self.settingsURL) }
}
