import Foundation

/// Runs blocking work (CoreAudio calls on a wedged Bluetooth device can stall) on a global queue and
/// gives up waiting after `seconds`. The abandoned call may still finish later; callers must treat
/// "nil" as "unknown" and stay idempotent.
enum BlockingTimeout {
    private final class Box<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: T?
        func set(_ v: T) { lock.withLock { value = v } }
        func get() -> T? { lock.withLock { value } }
    }

    static func run<T: Sendable>(_ seconds: TimeInterval, _ work: @escaping @Sendable () -> T) -> T? {
        let box = Box<T>()
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            box.set(work())
            done.signal()
        }
        return done.wait(timeout: .now() + seconds) == .success ? box.get() : nil
    }
}
