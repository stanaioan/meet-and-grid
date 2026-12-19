import UserNotifications

/// The only way to the real notification center. It is shared by bundle id, so the unit-test host (which runs under the app's
/// id) must never reach it: replacing its pending reminders would replace the user's real ones.
enum SystemNotificationCenter {
    static func current() -> UNUserNotificationCenter {
        #if DEBUG
        TestHost.forbid("the real notification center")
        #endif
        return UNUserNotificationCenter.current()
    }
}
