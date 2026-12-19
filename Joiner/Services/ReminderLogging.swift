import Foundation
import os

/// Reminder delivery diagnostics (os.Logger category "reminders", notice level so they are persisted):
///   log show --last 30m --predicate 'category == "reminders"'
protocol ReminderLogging: Sendable {
    func log(_ message: String)
}

struct OSReminderLogger: ReminderLogging {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.stana.Joiner", category: "reminders")

    func log(_ message: String) {
        logger.notice("\(message, privacy: .public)")
        DiagnosticLog.current?.append(category: "reminders", message)
    }
}
