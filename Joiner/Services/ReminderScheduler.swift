import Foundation

/// Keeps the system's pending notifications in sync with the meetings.
/// Call `reschedule` whenever meetings change, on wake, and periodically.
@MainActor
final class ReminderScheduler {
    private let notifications: any NotificationScheduling
    private let clock: any Clock
    private let calendar: Calendar

    init(notifications: any NotificationScheduling, clock: any Clock, calendar: Calendar) {
        self.notifications = notifications
        self.clock = clock
        self.calendar = calendar
    }

    func reschedule(meetings: [Meeting]) async {
        let plan = ReminderPlanner.plan(meetings: meetings, now: clock.now, calendar: calendar)
        await notifications.replaceAll(with: plan)
    }
}
