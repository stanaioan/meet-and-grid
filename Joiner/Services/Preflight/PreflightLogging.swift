import Foundation
import os

/// Every pre-flight state transition goes through here.
protocol PreflightLogging: Sendable {
    func log(_ message: String)
}

/// Visible with: log show --last 10m --predicate 'category == "preflight"'   (no --info needed: notice level is persisted)
struct OSPreflightLogger: PreflightLogging {
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.stana.Joiner", category: "preflight")

    func log(_ message: String) {
        logger.notice("\(message, privacy: .public)")   // .notice is persisted; .info is not
        DiagnosticLog.current?.append(category: "preflight", message)
    }
}
