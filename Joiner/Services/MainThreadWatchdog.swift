#if DEBUG
import Foundation

/// Logs (category "preflight") when the main thread has been unresponsive for more than a second,
/// and again when it recovers. Debug builds only: compiled out of Release (`scripts/check-release.sh`
/// checks that). A background timer pings the main queue; an unanswered ping older than the threshold
/// means the main thread is blocked.
final class MainThreadWatchdog: @unchecked Sendable {
    private let lock = NSLock()
    private let logger: any PreflightLogging
    private let now: @Sendable () -> Date
    private let pingMain: @Sendable (@escaping @Sendable () -> Void) -> Void
    private let threshold: TimeInterval
    private let reminderEvery: TimeInterval
    private var pingSentAt: Date?
    private var lastLoggedBlock: TimeInterval = 0
    private var timer: DispatchSourceTimer?

    init(
        logger: any PreflightLogging, threshold: TimeInterval = 1, reminderEvery: TimeInterval = 5,
        now: @escaping @Sendable () -> Date = { Date() },
        pingMain: @escaping @Sendable (@escaping @Sendable () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) }
    ) {
        self.logger = logger
        self.threshold = threshold
        self.reminderEvery = reminderEvery
        self.now = now
        self.pingMain = pingMain
    }

    func start(interval: TimeInterval = 0.25) {
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.stana.Joiner.watchdog", qos: .utility))
        t.schedule(deadline: .now() + interval, repeating: interval)
        t.setEventHandler { [weak self] in self?.check() }
        t.resume()
        timer = t
    }

    /// One watchdog step: send a ping if none is outstanding, otherwise judge the outstanding one.
    func check() {
        let current = now()
        let shouldPing: Bool = lock.withLock {
            guard let sent = pingSentAt else {
                pingSentAt = current
                return true
            }
            let blocked = current.timeIntervalSince(sent)
            if blocked > threshold, blocked - lastLoggedBlock >= (lastLoggedBlock == 0 ? threshold : reminderEvery) {
                lastLoggedBlock = blocked
                logger.log("WATCHDOG main thread BLOCKED for \(String(format: "%.1f", blocked)) s")
            }
            return false
        }
        if shouldPing { pingMain { [weak self] in self?.pong() } }
    }

    private func pong() {
        let current = now()
        lock.withLock {
            if let sent = pingSentAt, lastLoggedBlock > 0 {
                logger.log("WATCHDOG main thread responsive again after \(String(format: "%.1f", current.timeIntervalSince(sent))) s")
            }
            pingSentAt = nil
            lastLoggedBlock = 0
        }
    }
}
#endif
