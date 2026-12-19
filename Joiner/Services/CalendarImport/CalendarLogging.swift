import Foundation
import os

/// Calendar import diagnostics (category "calendar"). Counts and states only: no event titles, calendar names or links.
protocol CalendarLogging: Sendable {
    func log(_ message: String)
}

struct OSCalendarLogger: CalendarLogging {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.stana.Joiner", category: "calendar")

    func log(_ message: String) {
        logger.notice("\(message, privacy: .public)")
        DiagnosticLog.current?.append(category: "calendar", message)
    }
}
