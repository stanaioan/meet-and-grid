import Foundation

struct PlannedReminder: Equatable, Sendable {
    let id: String
    let fireDate: Date
    let title: String
    let body: String
}

/// Pure planning of notifications. low = none; medium = 5 min before;
/// high = 10 min before and at start. Skipped occurrences never appear
/// because the expander already excludes them.
enum ReminderPlanner {
    static let horizon: TimeInterval = 7 * 24 * 3600
    /// UNUserNotificationCenter keeps at most 64 pending requests.
    static let maxReminders = 60

    static func plan(meetings: [Meeting], now: Date, calendar: Calendar) -> [PlannedReminder] {
        let range = now..<now.addingTimeInterval(horizon + 10 * 60)
        var reminders: [PlannedReminder] = []

        for meeting in meetings where meeting.importance != .low {
            for o in RecurrenceExpander.occurrences(of: meeting, in: range, calendar: calendar) {
                let offsets: [(minutes: Int, label: String)] = switch meeting.importance {
                case .low: []
                case .medium: [(5, "in 5 minutes")]
                case .high: [(10, "in 10 minutes"), (0, "now")]
                }
                for offset in offsets {
                    let fire = o.start.addingTimeInterval(-Double(offset.minutes) * 60)
                    guard fire > now else { continue }
                    reminders.append(PlannedReminder(
                        id: "\(o.id)#\(offset.minutes)", fireDate: fire,
                        title: meeting.title,
                        body: "Starts \(offset.label) · " + o.start.formatted(date: .omitted, time: .shortened)))
                }
            }
        }
        return Array(reminders.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }.prefix(maxReminders))
    }
}
