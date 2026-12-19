import Foundation

/// Startup work that runs on the main thread. A phase that takes noticeably long is logged ("preflight" category and the local
/// diagnostic log), so a slow launch or a main-thread stall at startup names its cause instead of needing a guess.
enum LaunchTiming {
    static let thresholdMilliseconds = 250.0

    @discardableResult
    static func measure<T>(_ name: String, logger: any PreflightLogging = OSPreflightLogger(), _ body: () -> T) -> T {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = body()
        let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        if let line = report(name, milliseconds: ms) { logger.log(line) }
        return result
    }

    /// The log line for a phase, or nil when it was quick enough not to matter.
    static func report(_ name: String, milliseconds: Double) -> String? {
        guard milliseconds >= thresholdMilliseconds else { return nil }
        return "startup phase '\(name)' took \(Int(milliseconds.rounded())) ms on the main thread"
    }
}
