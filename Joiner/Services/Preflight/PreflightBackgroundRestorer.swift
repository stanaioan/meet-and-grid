import Foundation

/// Restore requests from the session. Implemented off the main thread.
protocol RestoreScheduling: Sendable {
    func requestRetry(reason: String)
}

/// Everything that must keep working when the main thread is stuck:
/// - the end+5-minute deadline restore,
/// - retrying retained records when the device list changes, and once at launch,
/// - noticing that the mic was unmuted outside Joiner.
/// All of it runs on its own serial queue; results reach the UI through callbacks.
final class PreflightBackgroundRestorer: RestoreScheduling, @unchecked Sendable {
    struct Callbacks: Sendable {
        /// Default input after a device-list/default change (computed on the restorer queue).
        var inputsChanged: @Sendable (AudioInputDevice?) -> Void = { _ in }
        /// The deadline restore completed for this device UID.
        var deadlineRestored: @Sendable (String) -> Void = { _ in }
        /// The mic was unmuted by someone else for this device UID.
        var externalUnmute: @Sendable (String) -> Void = { _ in }
    }

    private let audio: any AudioInputControlling
    private let records: PreflightRecords
    private let clock: any Clock
    private let logger: any PreflightLogging
    private let queue: DispatchQueue
    /// How work is scheduled onto the queue. Tests pass `{ $0() }` to run inline.
    private let execute: @Sendable (@escaping @Sendable () -> Void) -> Void
    private let timeout: TimeInterval
    private var callbacks = Callbacks()
    private var observation: ObservationToken?
    private var timer: DispatchSourceTimer?
    private var tickCount = 0
    /// A mute must have been confirmed this long ago before "unmuted" can mean "unmuted by someone else".
    private let externalGrace: TimeInterval = 3

    init(
        audio: any AudioInputControlling, records: PreflightRecords, clock: any Clock, logger: any PreflightLogging,
        timeout: TimeInterval = PreflightRecovery.callTimeout,
        execute: (@Sendable (@escaping @Sendable () -> Void) -> Void)? = nil
    ) {
        self.audio = audio
        self.records = records
        self.clock = clock
        self.logger = logger
        self.timeout = timeout
        let q = DispatchQueue(label: "com.stana.Joiner.preflight.restore", qos: .userInitiated)
        queue = q
        self.execute = execute ?? { work in q.async(execute: work) }
    }

    /// Starts listening for device changes and (optionally) the 1 s deadline timer.
    func start(startTimer: Bool = true, callbacks: Callbacks) {
        self.callbacks = callbacks
        // The first CoreAudio call connects to the audio server and can take long (50-85 ms warm, far more
        // when a Bluetooth device is waking up). Never do it on the main thread at launch.
        let run = execute
        let me = WeakRef(self)
        let queue = self.queue
        let audio = self.audio
        execute { [weak self] in
            let token = audio.observeInputChanges(on: queue) { run { me.value?.deviceListChanged() } }
            self?.setObservation(token)
        }
        if startTimer {
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now() + 1, repeating: 1)
            t.setEventHandler { [weak self] in self?.timerTick() }
            t.resume()
            timer = t
        }
    }

    // MARK: RestoreScheduling

    func requestRetry(reason: String) {
        execute { [weak self] in self?.retryRetained(reason: reason) }
    }

    /// Launch-time recovery of whatever a previous run left behind, off the main thread.
    func recoverOnLaunch(completion: @escaping @Sendable (RecoveryReport) -> Void) {
        execute { [self] in
            logger.log("launch recovery (background): checking records")
            let report = PreflightRecovery.run(
                records: records, audio: audio, logger: logger, reason: "launch recovery", timeout: timeout)
            completion(report)
        }
    }

    // MARK: Work (runs on the restorer queue)

    func deviceListChanged() {
        retryRetained(reason: "device list changed")
        callbacks.inputsChanged(BlockingTimeout.run(timeout) { [audio] in audio.defaultInputDevice() } ?? nil)
    }

    func retryRetained(reason: String) {
        for record in records.all() where record.retained && record.heldMuted {
            _ = PreflightRecovery.restore(
                record, audio: audio, records: records, logger: logger, reason: reason, timeout: timeout)
        }
    }

    private func setObservation(_ token: ObservationToken) {
        queue.async { [self] in observation = token }
    }

    private func timerTick() {
        tickCount += 1
        checkDeadlines()
        if tickCount % 5 == 0 { checkExternalUnmutes() }
    }

    /// Restores live holds whose end+5-minute deadline has passed, whatever the UI is doing.
    func checkDeadlines() {
        let now = clock.now
        for record in records.all() where record.heldMuted && !record.retained && record.endsAt <= now {
            let outcome = PreflightRecovery.restore(
                record, audio: audio, records: records, logger: logger,
                reason: "deadline end+5min", timeout: timeout)
            if outcome == .restored { callbacks.deadlineRestored(record.deviceUID) }
            else { records.markRetained(uid: record.deviceUID, reason: "deadline restore \(outcome)") }
        }
    }

    func checkExternalUnmutes() {
        let now = clock.now
        for record in records.all() where record.heldMuted && !record.retained {
            guard let mutedAt = record.mutedAt, now.timeIntervalSince(mutedAt) >= externalGrace else { continue }
            let uid = record.deviceUID
            let audio = self.audio
            guard let state = BlockingTimeout.run(timeout, { () -> Bool? in
                audio.device(withUID: uid).flatMap { audio.isMuted($0) }
            }), let muted = state, muted == false else { continue }
            records.remove(uid: uid, reason: "unmuted outside \(AppInfo.displayName), no longer holding")
            callbacks.externalUnmute(uid)
        }
    }
}

private final class WeakRef<T: AnyObject>: @unchecked Sendable {
    weak var value: T?
    init(_ value: T) { self.value = value }
}
