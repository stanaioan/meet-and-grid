import Foundation

/// Runs CoreAudio work off the main thread and delivers the result back on the main actor.
/// Every user-triggered audio operation goes through this, so the UI never waits on a device.
protocol AudioWorking: Sendable {
    func run<T: Sendable>(_ work: @escaping @Sendable () -> T, then: @escaping @MainActor @Sendable (T) -> Void)
}

final class QueueAudioWorker: AudioWorking, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.stana.Joiner.preflight.audio", qos: .userInitiated)

    func run<T: Sendable>(_ work: @escaping @Sendable () -> T, then: @escaping @MainActor @Sendable (T) -> Void) {
        queue.async {
            let result = work()
            DispatchQueue.main.async { MainActor.assumeIsolated { then(result) } }
        }
    }
}
