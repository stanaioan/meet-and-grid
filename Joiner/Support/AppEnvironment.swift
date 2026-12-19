import Foundation

/// Everything the app takes from the outside world. `live` talks to the real system; the UI-test mode
/// (Debug builds only, see `UITestMode`) swaps every one of these for an in-memory double, so automated
/// UI tests can never touch the real microphone, camera, browser, notifications, shortcuts or files.
struct AppEnvironment {
    let audio: any AudioInputControlling
    let cameras: any CameraStatusProviding
    let opener: any LinkOpening
    let notifications: any NotificationScheduling
    let loginItem: any LoginItemControlling
    let notificationPermission: any NotificationPermissionControlling
    let pasteboard: any PasteboardWriting
    let calendar: any CalendarReading
    let clock: any Clock
    /// Global hot key, signal handlers, notification delegate/permission: only for the real app.
    let usesRealSystemServices: Bool

    @MainActor
    static func make() -> AppEnvironment {
        #if DEBUG
        if TestHost.isActive { return TestHost.makeEnvironment() }       // unit tests: nothing real
        if UITestMode.isActive { return UITestMode.makeEnvironment() }
        #endif
        return LaunchTiming.measure("system services (audio, camera, ...)") {
            AppEnvironment(
                audio: CoreAudioInputController(), cameras: CoreMediaIOCameraStatus(), opener: WorkspaceLinkOpener(),
                notifications: SystemNotificationScheduler(), loginItem: SystemLoginItem(),
                notificationPermission: SystemNotificationPermission(), pasteboard: SystemPasteboard(),
                calendar: SystemCalendarReader(), clock: SystemClock(),
                usesRealSystemServices: true)
        }
    }
}
