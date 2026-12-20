import Foundation
import Testing
import UserNotifications
@testable import Joiner

private struct FakeNotification: ReminderNotification {
    var identifier = "id#10"
    var title = "Standup"
    var body = "Starts in 10 minutes"
    var categoryIdentifier = ""
}

private final class ReminderLogRecorder: ReminderLogging, @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func log(_ message: String) { lock.withLock { lines.append(message) } }
    var all: [String] { lock.withLock { lines } }
}

struct ReminderDeliveryTests {
    @Test func aReminderIsShownAsBannerAndInTheListWithSoundWhileTheAppIsActive() {
        let presenter = NotificationPresenter(logger: ReminderLogRecorder())
        let options = presenter.presentation(for: FakeNotification())
        #expect(options.contains(.banner))
        #expect(options.contains(.list))
        #expect(options.contains(.sound))
        #expect(options == [.banner, .list, .sound])
    }

    @Test(arguments: ["", "joiner.reminder", "joiner.reminder.before", "joiner.reminder.start", "anything else", "UNKNOWN"])
    func everyCategoryGetsTheSameOptions(category: String) {
        let presenter = NotificationPresenter(logger: ReminderLogRecorder())
        let n = FakeNotification(categoryIdentifier: category)
        #expect(presenter.presentation(for: n) == [.banner, .list, .sound])
    }

    @Test func everyDeliveryCallbackIsLoggedWithItsIdentityAndTheDecision() {
        let log = ReminderLogRecorder()
        let presenter = NotificationPresenter(logger: log)
        _ = presenter.presentation(for: FakeNotification(identifier: "abc@1#10", title: "Board review", categoryIdentifier: "joiner.reminder"))
        _ = presenter.presentation(for: FakeNotification(identifier: "abc@1#0", title: "Board review"))
        #expect(log.all.count == 2)
        #expect(log.all[0].contains("willPresent") && log.all[0].contains("abc@1#10")
                && log.all[0].contains(LogTag.meeting("Board review")) && log.all[0].contains("joiner.reminder"))
        #expect(!log.all.contains { $0.contains("Board review") })                 // the title itself is never logged
        #expect(log.all[0].contains("banner+list+sound"))
        #expect(log.all[1].contains("abc@1#0"))
    }

    @Test func theForegroundOptionsConstantIsWhatTheDelegateReturns() {
        #expect(NotificationPresenter.foregroundOptions == [.banner, .list, .sound])
        #expect(NotificationPresenter.foregroundOptions != [.banner, .sound])    // the old value hid the notification center entry
    }

    @Test func theDelegateConformanceExists() {
        let presenter: any UNUserNotificationCenterDelegate = NotificationPresenter(logger: ReminderLogRecorder())
        #expect(presenter is NotificationPresenter)
    }
}

struct NotificationSettingsSnapshotTests {
    private func snapshot(authorization: String = "authorized", alertStyle: String = "banner") -> NotificationSettingsSnapshot {
        NotificationSettingsSnapshot(authorization: authorization, alertStyle: alertStyle, alertSetting: "enabled",
                                     soundSetting: "enabled", notificationCenterSetting: "enabled", lockScreenSetting: "enabled")
    }

    @Test func theSummaryNamesAuthorizationAndAlertStyle() {
        let s = snapshot().summary
        #expect(s.contains("authorization=authorized") && s.contains("alertStyle=banner"))
        #expect(!s.contains("WARNING"))
    }

    @Test func anAlertStyleOfNoneAndADeniedAuthorizationAreCalledOut() {
        #expect(snapshot(alertStyle: "none").summary.contains("alert style is None"))
        #expect(snapshot(authorization: "denied").summary.contains("denied for \(AppInfo.displayName)"))
    }
}
