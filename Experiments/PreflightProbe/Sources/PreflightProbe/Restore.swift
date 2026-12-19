import Foundation

/// Registry of "put it back" actions. Idempotent; safe to call from a signal handler queue.
/// Runs from: normal exit (defer), errors, atexit, SIGINT/SIGTERM/SIGHUP.
enum Restore {
    private static let lock = NSLock()
    private static var actions: [(name: String, run: () -> Void)] = []

    static func register(_ name: String, _ run: @escaping () -> Void) {
        lock.lock(); defer { lock.unlock() }
        actions.append((name, run))
    }

    /// Runs all pending actions once, newest first.
    static func runAll() {
        lock.lock()
        let pending = actions.reversed()
        actions.removeAll()
        lock.unlock()
        for a in pending {
            a.run()
            print("  [restore] \(a.name)")
        }
    }

    private static var signalSources: [DispatchSourceSignal] = []

    /// Signal sources live on a global queue (not main), so they fire even while
    /// the main thread is blocked in a sleep or recording.
    static func installSignalHandlers() {
        atexit { Restore.runAll() }
        for sig in [SIGINT, SIGTERM, SIGHUP] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .global())
            src.setEventHandler {
                print("\nSignal \(sig) received, restoring state...")
                Restore.runAll()
                exit(130)
            }
            src.resume()
            signalSources.append(src)
        }
    }
}
