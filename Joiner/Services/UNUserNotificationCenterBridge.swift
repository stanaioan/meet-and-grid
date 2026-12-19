import UserNotifications

/// Keeps the UserNotifications delegate wiring out of the controller.
enum UNUserNotificationCenterBridge {
    @MainActor
    static func setDelegate(_ delegate: UNUserNotificationCenterDelegate) {
        SystemNotificationCenter.current().delegate = delegate
    }
}
