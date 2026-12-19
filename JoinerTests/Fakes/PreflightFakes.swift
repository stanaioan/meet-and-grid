import Foundation
@testable import Joiner

final class FakeClock: Clock, @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ now: Date) { value = now }
    var now: Date { lock.withLock { value } }
    func set(_ d: Date) { lock.withLock { value = d } }
    func advance(_ seconds: TimeInterval) { lock.withLock { value = value.addingTimeInterval(seconds) } }
}

final class InMemoryStateStore: PreflightStateStoring, @unchecked Sendable {
    struct Failure: Error {}
    private let lock = NSLock()
    private var states: [PreflightState] = []
    private var failSaves = false
    private var onSave: (@Sendable () -> Void)?

    init(_ initial: [PreflightState] = []) { states = initial }

    var stored: [PreflightState] { lock.withLock { states } }
    func setFailSaves(_ v: Bool) { lock.withLock { failSaves = v } }
    func setOnSave(_ f: (@Sendable () -> Void)?) { lock.withLock { onSave = f } }

    func load() -> [PreflightState] { lock.withLock { states } }
    func save(_ s: [PreflightState]) throws {
        let hook: (@Sendable () -> Void)? = try lock.withLock {
            if failSaves { throw Failure() }
            return onSave
        }
        hook?()   // runs BEFORE the data becomes visible, i.e. at the moment of the write
        lock.withLock { states = s }
    }
    func clear() { lock.withLock { states = [] } }
}

final class RecordingLogger: PreflightLogging, @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func log(_ message: String) { lock.withLock { lines.append(message) } }
    var all: [String] { lock.withLock { lines } }
    func contains(_ fragment: String) -> Bool { all.contains { $0.contains(fragment) } }
}

/// Controls the session's 500 ms "settle" timer: tests decide when it fires.
@MainActor
final class ManualDelay {
    private(set) var scheduled: [TimeInterval] = []
    private var pending: [@MainActor () -> Void] = []
    func schedule(_ seconds: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        scheduled.append(seconds)
        pending.append(work)
    }
    /// Fires everything scheduled so far (superseded timers do nothing: the session checks a sequence number).
    func fire() {
        let work = pending
        pending = []
        work.forEach { $0() }
    }
}

/// A session wired like the app: shared records, a background restorer that runs inline (deterministic),
/// and the restorer's callbacks routed back into the session.
@MainActor
struct SessionRig {
    let session: PreflightSession
    let restorer: PreflightBackgroundRestorer
    let records: PreflightRecords
    let delay = ManualDelay()

    init(audio: FakeAudioInput, camera: FakeCamera, store: InMemoryStateStore, clock: FakeClock, logger: RecordingLogger,
         asyncWorkers: Bool = false) {
        records = PreflightRecords(store: store, logger: logger)
        // Inline by default (deterministic). `asyncWorkers: true` uses the real queues, like the app.
        let inline: @Sendable (@escaping @Sendable () -> Void) -> Void = { work in work() }
        let executor: (@Sendable (@escaping @Sendable () -> Void) -> Void)? = asyncWorkers ? nil : inline
        restorer = PreflightBackgroundRestorer(
            audio: audio, records: records, clock: clock, logger: logger, timeout: 2, execute: executor)
        session = PreflightSession(
            audio: audio, cameras: camera, records: records, restorer: restorer,
            worker: asyncWorkers ? QueueAudioWorker() : InlineAudioWorker(), clock: clock, logger: logger,
            delay: { [delay] seconds, work in delay.schedule(seconds, work) })
        let s = session
        // Inline mode runs callbacks on the (main) test thread; real queues must hop like the app does.
        let hop: @Sendable (@escaping @MainActor () -> Void) -> Void = { work in
            if asyncWorkers { Task { @MainActor in work() } } else { MainActor.assumeIsolated { work() } }
        }
        restorer.start(startTimer: false, callbacks: .init(
            inputsChanged: { d in hop { s.inputsChanged(defaultDevice: d) } },
            deadlineRestored: { uid in hop { s.deadlineRestored(uid: uid) } },
            externalUnmute: { uid in hop { s.externalUnmuteDetected(uid: uid) } }))
    }
}


/// Runs the work and the completion right away on the calling (main) thread: deterministic tests.
struct InlineAudioWorker: AudioWorking {
    func run<T: Sendable>(_ work: @escaping @Sendable () -> T, then: @escaping @MainActor @Sendable (T) -> Void) {
        let result = work()
        MainActor.assumeIsolated { then(result) }
    }
}
