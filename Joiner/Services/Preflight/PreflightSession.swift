import Foundation
import Observation

/// The pre-flight state machine. One session at a time; `idle` is `info == nil`.
///
/// A session can hold SEVERAL devices: if the default input changes while it holds the mic, the NEW default
/// is muted automatically, so the active mic is never left unmuted for the rest of the meeting.
///
/// Invariants:
/// - Joiner never mutes unless the device's own state record was saved first (with that device's own original value).
/// - Joiner never touches the volume (the port has no volume API).
/// - On a default-input change the NEW device is muted first; old devices are released only after the changes
///   settle (500 ms) and the new device is resolved. There is no window where the active mic is knowingly unmuted.
/// - Unmute, session end, quit, deadline and recovery release ALL devices the session muted, each to its own original.
/// - The main thread makes NO CoreAudio calls: everything runs on a worker with per-call timeouts; the UI shows `busy`.
/// - A completion that arrives after its session ended (epoch mismatch) never leaves a mute behind.
@MainActor
@Observable
final class PreflightSession {
    typealias Delay = @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void

    private(set) var info: PreflightSessionInfo?
    private(set) var camera: CameraStatus = .unavailable
    /// Records that still have to be restored (device missing, write failed, ...). Drives the menu line.
    private(set) var pendingRestores: [PreflightState] = []
    /// Shown once in the menu after a launch that restored the mic from a stale state file.
    private(set) var launchRecoveryNotice: String?
    /// UID of the pending record whose "Forget" is awaiting confirmation.
    private(set) var forgetRequest: String?

    /// Devices this session has muted and not yet released (the active one plus old ones awaiting release).
    private var held: [String: HeldDevice] = [:]

    private struct HeldDevice {
        let device: AudioInputDevice
        let originalMuted: Bool
    }

    var isActive: Bool { info != nil }
    /// Drives the menu bar badge: true while Joiner holds ANY device muted.
    var isHoldingMute: Bool { !held.isEmpty }
    /// True while any record exists (decides whether quitting has to wait for a restore).
    var hasRecords: Bool { !records.all().isEmpty }

    @ObservationIgnored private let audio: any AudioInputControlling
    @ObservationIgnored private let cameras: any CameraStatusProviding
    @ObservationIgnored private let records: PreflightRecords
    @ObservationIgnored private let restorer: any RestoreScheduling
    @ObservationIgnored private let worker: any AudioWorking
    @ObservationIgnored private let clock: any Clock
    @ObservationIgnored private let logger: any PreflightLogging
    @ObservationIgnored private let delay: Delay
    /// Bound for each CoreAudio call made on the worker.
    @ObservationIgnored private let audioTimeout: TimeInterval
    /// Bumped whenever a session starts or ends; completions from an older epoch are stale.
    @ObservationIgnored private var epoch = 0
    @ObservationIgnored private var inFlight = false
    @ObservationIgnored private var statusBeforeBusy: MicStatus?
    /// The latest default input reported by the system (known after the first probe or change event).
    @ObservationIgnored private var latestDefault: AudioInputDevice?
    @ObservationIgnored private var defaultKnown = false
    @ObservationIgnored private var switchContext: (name: String, disconnected: Bool)?
    /// The last device that was the active (default) one. When a headset dies the system often reports
    /// "no default input" first, so `old` can be nil by the time the new default arrives.
    @ObservationIgnored private var lastActive: AudioInputDevice?
    @ObservationIgnored private var settleSeq = 0

    init(
        audio: any AudioInputControlling, cameras: any CameraStatusProviding, records: PreflightRecords,
        restorer: any RestoreScheduling, worker: any AudioWorking, clock: any Clock,
        logger: any PreflightLogging, audioTimeout: TimeInterval = 2,
        delay: @escaping Delay = { seconds, work in
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { work() } }
        }
    ) {
        self.audio = audio
        self.cameras = cameras
        self.records = records
        self.restorer = restorer
        self.worker = worker
        self.clock = clock
        self.logger = logger
        self.audioTimeout = audioTimeout
        self.delay = delay
        refreshPending()
    }

    private enum Probe: Sendable {
        case noDevice
        case timedOut(AudioInputDevice)
        case unmutable(AudioInputDevice)
        case ready(AudioInputDevice, muted: Bool, previousDisconnected: Bool)
    }

    // MARK: Starting

    /// Starts a session (countdown start, or manual Join). `meetingEnd + 5 min` is the hard release deadline.
    /// Returns immediately; the microphone work happens on the worker.
    func begin(title: String, meetingEnd: Date) {
        let endsAt = meetingEnd.addingTimeInterval(PreflightConfig.restoreGrace)
        if var current = info {
            current.endsAt = max(current.endsAt, endsAt)
            info = current
            persistAllHeld(reason: "session extended")
            log("session extended by \(LogTag.meeting(title)), ends \(format(current.endsAt))")
            return
        }
        epoch += 1
        held = [:]
        defaultKnown = false
        latestDefault = nil
        switchContext = nil
        lastActive = nil
        settleSeq += 1
        info = PreflightSessionInfo(
            title: title, since: clock.now, endsAt: endsAt, device: nil,
            originalMuted: false, heldMuted: false, mic: .busy("checking…"))
        log("session BEGIN \(LogTag.meeting(title)), release at \(format(endsAt))")
        probe(device: nil, previous: nil, isSwitch: false)
        refreshCamera()
    }

    // MARK: User actions (asynchronous; ignored while another operation is in flight)

    /// Unmute button. Explicit: sets the active mic unmuted, releases every other device this session
    /// muted (each to its own original state) and stops holding. The session stays for toggling.
    func unmute() {
        guard !inFlight, let s = info, let device = s.device else { return }
        let e = epoch
        markBusy("unmuting…")
        let timeout = audioTimeout
        worker.run({ [audio, logger] in
            BlockingTimeout.run(timeout) { audio.setMuted(false, on: device, reason: "user unmute", logger: logger) }
        }, then: { [self] ok in finishUnmute(ok, device: device, epoch: e) })
    }

    /// Global shortcut / pill button: unmute if Joiner's state says muted, mute if unmuted.
    func toggleMute() {
        guard !inFlight, let s = info, s.device != nil else { return }
        switch s.mic {
        case .mutedByJoiner, .alreadyMuted, .mutedAfterSwitch: unmute()
        case .unmuted: startMute(reason: "user mute")
        default: break
        }
    }

    // MARK: Ending

    /// Ends the session. Every device it muted is handed to the background restorer, which puts each
    /// back to its own original state (records for absent devices stay until they reconnect).
    func release(_ reason: ReleaseReason) {
        guard let s = info else { return }
        info = nil
        epoch += 1
        inFlight = false
        settleSeq += 1
        defaultKnown = false
        log("session END (\(reason.rawValue)) \(LogTag.meeting(s.title))")
        releaseHeld(except: nil, reason: "session end (\(reason.rawValue))")
    }

    /// App is quitting. Restores EVERY recorded device on the worker and calls `completion` on the main
    /// actor when done (the app delegate then lets the process exit; it also enforces its own time limit).
    func prepareForQuit(completion: @escaping @MainActor () -> Void) {
        release(.quit)
        worker.run({ [records, audio, logger] in
            PreflightRecovery.run(records: records, audio: audio, logger: logger, reason: "quit")
        }, then: { _ in completion() })
    }

    // MARK: Launch recovery / "Restore microphone now"

    /// Synchronous recovery for tests and non-UI callers. The app uses the restorer's background variant at launch.
    @discardableResult
    func recoverOnLaunch() -> RecoveryReport {
        log("launch recovery: checking records")
        return PreflightRecovery.run(records: records, audio: audio, logger: logger, reason: "launch recovery")
    }

    /// Called with the result of the background launch recovery. Shows a one-time notice if it restored something.
    func noteLaunchRecovery(_ report: RecoveryReport) {
        refreshPending()
        guard !report.restored.isEmpty else { return }
        launchRecoveryNotice = "\(AppInfo.displayName) restored your microphone after an unexpected stop"
        log("launch recovery restored: \(report.restored.joined(separator: ", "))")
    }

    func acknowledgeLaunchNotice() { launchRecoveryNotice = nil }

    /// Menu item: ends any session, then restores every recorded mute and clears stale records.
    /// Runs on the worker; `completion` gets the result on the main actor.
    func restoreNow(completion: @escaping @MainActor (RecoveryReport) -> Void = { _ in }) {
        log("RESTORE NOW requested")
        release(.restoreNow)
        worker.run({ [records, audio, logger] in
            PreflightRecovery.run(records: records, audio: audio, logger: logger, reason: "restore now")
        }, then: { [self] report in
            refreshPending()
            completion(report)
        })
    }

    // MARK: Pending records: "Forget" with confirmation

    /// First step of "Forget": asks for confirmation. Nothing is dropped yet.
    func requestForget(uid: String) {
        guard pendingRestores.contains(where: { $0.deviceUID == uid }) else { return }
        forgetRequest = uid
    }

    /// "Unmute when it reconnects" (the default): keeps the record, so the device is restored on reconnect.
    func keepPendingRecord() { forgetRequest = nil }

    /// "Forget anyway": drops the record WITHOUT touching the device; it may stay muted at system level.
    func confirmForget() {
        guard let uid = forgetRequest else { return }
        forgetRequest = nil
        records.remove(uid: uid, reason: "forgotten by user (confirmed)")
        refreshPending()
    }

    /// Re-reads the retained records for the menu. Called whenever the records change.
    func refreshPending() {
        pendingRestores = records.all().filter { $0.retained }
        if let uid = forgetRequest, !pendingRestores.contains(where: { $0.deviceUID == uid }) { forgetRequest = nil }
    }

    // MARK: Time and system events

    /// Call about once per second. No CoreAudio work happens here; the camera is polled only while active.
    func tick() {
        guard let s = info else { return }
        if clock.now >= s.endsAt {
            release(.autoRestore)
            return
        }
        refreshCamera()
    }

    /// The default input (or device list) changed. `current` was read off the main thread.
    /// The new default is muted IMMEDIATELY; old devices are released only after the changes settle.
    func inputsChanged(defaultDevice current: AudioInputDevice?) {
        guard info != nil else { return }
        latestDefault = current
        defaultKnown = true
        settleSeq += 1                       // flapping: every change restarts the settle timer
        if inFlight { return }               // reconcile() runs as soon as the operation completes
        reconcile()
        scheduleSettle()
    }

    /// Reported by the background restorer: someone else unmuted this device.
    func externalUnmuteDetected(uid: String) {
        held[uid] = nil
        guard var s = info, s.device?.uid == uid, !inFlight else { return }
        s.heldMuted = false
        s.mic = .unmuted
        info = s
        log("mic unmuted outside \(AppInfo.displayName) on '\(s.device?.name ?? uid)', no longer holding")
    }

    /// Reported by the background restorer: the end+5-minute deadline restore completed for this device.
    func deadlineRestored(uid: String) {
        held[uid] = nil
        guard let s = info, s.device?.uid == uid else { return }
        info = nil
        epoch += 1
        inFlight = false
        settleSeq += 1
        log("session END (deadline restore by background) \(LogTag.meeting(s.title))")
    }

    // MARK: Internals: default-input handling

    /// If the system's default differs from the device the session manages, switch to it.
    private func reconcile() {
        guard !inFlight, defaultKnown, let s = info, latestDefault?.uid != s.device?.uid else { return }
        switchTo(latestDefault)
    }

    private func switchTo(_ current: AudioInputDevice?) {
        guard var s = info else { return }
        let old = s.device
        if let old { lastActive = old }
        log("default input changed '\(old?.name ?? "none")' -> '\(current?.name ?? "none")'")
        // The old device (if held) stays in `held`: it is released only after the changes settle.
        s.device = nil
        s.heldMuted = false
        info = s
        guard let current else {
            s.mic = .noInputDevice
            info = s
            return
        }
        log("default input changed -> auto-mute new device \(current.name)")
        // Which device did we lose? The one that was active, even across an interim "no input" report.
        let previous = old ?? lastActive
        if let previous, previous.uid != current.uid { switchContext = (previous.name, false) } else { switchContext = nil }
        // Already muted by this session (the default flapped back): nothing to write.
        if let h = held[current.uid] {
            s.device = current
            s.originalMuted = h.originalMuted
            s.heldMuted = true
            s.mic = mutedStatus(for: current)
            info = s
            persistAllHeld(reason: "default input flapped back")
            if switchContext != nil, let previous { refreshPreviousPresence(previous) }
            return
        }
        markBusy("muting…")
        probe(device: current, previous: switchContext == nil ? nil : previous, isSwitch: true)
    }

    /// The chip says "<old> disconnected" only if it really is gone. Checked on the worker, then the chip is refreshed.
    private func refreshPreviousPresence(_ previous: AudioInputDevice) {
        let e = epoch
        let timeout = audioTimeout
        worker.run({ [audio] in
            ((BlockingTimeout.run(timeout) { audio.device(withUID: previous.uid) }) ?? nil) == nil
        }, then: { [self] gone in
            guard e == epoch, var s = info, let c = switchContext, c.name == previous.name else { return }
            switchContext = (c.name, gone)
            if let d = s.device, case .mutedAfterSwitch = s.mic {
                s.mic = mutedStatus(for: d)
                info = s
            }
        })
    }

    private func scheduleSettle() {
        guard info != nil else { return }
        let activeUID = info?.device?.uid
        guard held.keys.contains(where: { $0 != activeUID }) else { return }   // nothing old to release
        settleSeq += 1
        let seq = settleSeq
        let e = epoch
        delay(PreflightConfig.settleDelay) { [self] in settleFired(seq: seq, epoch: e) }
    }

    private func settleFired(seq: Int, epoch e: Int) {
        guard seq == settleSeq, e == epoch, info != nil, !inFlight else { return }   // finish* reschedules
        releaseHeld(except: info?.device?.uid, reason: "default input settled")
    }

    /// Hands held devices (all, or all but one) to the restorer: each is put back to its own original state.
    private func releaseHeld(except keep: String?, reason: String) {
        let victims = held.filter { $0.key != keep }
        for (uid, h) in victims {
            log("releasing '\(h.device.name)' uid=\(uid): \(reason)")
            records.markRetained(uid: uid, reason: reason)
            held[uid] = nil
        }
        if !victims.isEmpty { restorer.requestRetry(reason: reason) }
    }

    // MARK: Internals: asynchronous operations

    private func markBusy(_ text: String) {
        guard var s = info else { return }
        statusBeforeBusy = s.mic
        s.mic = .busy(text)
        info = s
        inFlight = true
    }

    /// Reads (if `given` is nil, the default device) and probes a device on the worker.
    private func probe(device given: AudioInputDevice?, previous: AudioInputDevice?, isSwitch: Bool) {
        let e = epoch
        inFlight = true
        let timeout = audioTimeout
        worker.run({ [audio] () -> Probe in
            let device: AudioInputDevice
            if let given {
                device = given
            } else {
                guard let lookup = BlockingTimeout.run(timeout, { audio.defaultInputDevice() }),
                      let found = lookup else { return .noDevice }
                device = found
            }
            guard let state = BlockingTimeout.run(timeout, { (audio.canMute(device), audio.isMuted(device)) })
            else { return .timedOut(device) }
            guard state.0, let muted = state.1 else { return .unmutable(device) }
            var disconnected = false
            if let previous {
                let still = BlockingTimeout.run(timeout) { audio.device(withUID: previous.uid) } ?? nil
                disconnected = still == nil
            }
            return .ready(device, muted: muted, previousDisconnected: disconnected)
        }, then: { [self] p in finishProbe(p, epoch: e, isSwitch: isSwitch) })
    }

    private func finishProbe(_ p: Probe, epoch e: Int, isSwitch: Bool) {
        guard e == epoch, var s = info else { return }
        inFlight = false
        s.heldMuted = false

        if !defaultKnown {
            switch p {
            case .noDevice: latestDefault = nil
            case .timedOut(let d), .unmutable(let d), .ready(let d, _, _): latestDefault = d
            }
            defaultKnown = true
        }

        switch p {
        case .noDevice:
            s.device = nil
            s.mic = .noInputDevice
            info = s
            log("no input device, nothing to mute")
        case .timedOut(let device):
            s.device = device
            s.mic = unmutableStatus(device, isSwitch: isSwitch)
            info = s
            log("audio query for '\(device.name)' timed out: not muting")
        case .unmutable(let device):
            s.device = device
            s.mic = unmutableStatus(device, isSwitch: isSwitch)
            info = s
            log("'\(device.name)' has no settable Mute: not muting")
        case .ready(let device, let original, let disconnected):
            s.device = device
            if var c = switchContext, isSwitch { c.disconnected = disconnected; switchContext = c }
            // An earlier restore that never completed: keep its original value, don't mistake our mute for the user's.
            if original, let pending = records.record(for: device.uid), pending.heldMuted {
                s.originalMuted = pending.originalMuted
                s.heldMuted = true
                s.mic = mutedStatus(for: device)
                info = s
                held[device.uid] = HeldDevice(device: device, originalMuted: pending.originalMuted)
                writeRecord(device, original: pending.originalMuted, mutedAt: clock.now, reason: "adopted unfinished mute")
                log("adopted unfinished mute on '\(device.name)' (original muted=\(pending.originalMuted))")
            } else {
                s.originalMuted = original
                info = s
                if original {
                    s.mic = .alreadyMuted
                    info = s
                    log("'\(device.name)' already muted, holding nothing")
                } else {
                    startMute(reason: isSwitch
                        ? "default input changed -> auto-mute new device \(device.name)"
                        : "pre-flight session \(LogTag.meeting(s.title))")
                }
            }
        }
        if !inFlight {
            reconcile()
            scheduleSettle()
        }
    }

    /// Persist first, then mute (on the worker). If the record can't be saved, the mic is NOT muted.
    private func startMute(reason: String) {
        guard var s = info, let device = s.device else { return }
        guard writeRecord(device, original: s.originalMuted, mutedAt: nil, reason: "about to mute") else {
            s.heldMuted = false
            s.mic = .muteFailed
            info = s
            log("could not save state record: NOT muting '\(device.name)'")
            return
        }
        markBusy("muting…")
        let e = epoch
        let original = s.originalMuted
        let timeout = audioTimeout
        worker.run({ [audio, logger] in
            BlockingTimeout.run(timeout) { audio.setMuted(true, on: device, reason: reason, logger: logger) }
        }, then: { [self] ok in finishMute(ok, device: device, original: original, epoch: e) })
    }

    private func finishMute(_ ok: Bool?, device: AudioInputDevice, original: Bool, epoch e: Int) {
        guard e == epoch, var s = info else {
            // The session ended while the write was in flight. The record was saved before the write,
            // so whatever landed is handed to the restorer: nothing stays muted.
            if ok != false {
                records.markRetained(uid: device.uid, reason: "mute finished after its session ended")
                restorer.requestRetry(reason: "late mute completion")
                log("late mute completion on '\(device.name)': handed to restorer")
            } else {
                records.remove(uid: device.uid, reason: "mute write failed (session already ended)")
            }
            return
        }
        inFlight = false
        switch ok {
        case .some(true):
            held[device.uid] = HeldDevice(device: device, originalMuted: original)
            s.heldMuted = true
            s.mic = mutedStatus(for: device)
            info = s
            writeRecord(device, original: original, mutedAt: clock.now, reason: "mute confirmed")
            log("MUTED '\(device.name)' uid=\(device.uid) (original muted=\(original))")
        case .some(false):
            s.heldMuted = false
            s.mic = .muteFailed
            info = s
            records.remove(uid: device.uid, reason: "mute write failed")
            log("mute FAILED on '\(device.name)'")
        case .none:
            // Unknown whether the write landed: the restorer puts the original value back.
            s.heldMuted = false
            s.mic = .muteFailed
            info = s
            records.markRetained(uid: device.uid, reason: "mute write timed out, unknown state")
            restorer.requestRetry(reason: "mute write timed out")
            log("mute TIMED OUT on '\(device.name)', restoring original in background")
        }
        reconcile()
        scheduleSettle()
    }

    private func finishUnmute(_ ok: Bool?, device: AudioInputDevice, epoch e: Int) {
        guard e == epoch, var s = info, s.device?.uid == device.uid else { return }   // session ended: release() handled it
        inFlight = false
        guard ok == true else {
            s.mic = statusBeforeBusy ?? .mutedByJoiner
            info = s
            log("unmute \(ok == nil ? "TIMED OUT" : "FAILED") on '\(device.name)'")
            reconcile()
            return
        }
        held[device.uid] = nil
        s.heldMuted = false
        s.mic = .unmuted
        info = s
        switchContext = nil
        records.remove(uid: device.uid, reason: "user unmuted")
        log("UNMUTED by user on '\(device.name)'")
        releaseHeld(except: nil, reason: "user unmute releases all devices")
        reconcile()
    }

    // MARK: Helpers

    private func mutedStatus(for device: AudioInputDevice) -> MicStatus {
        guard let c = switchContext else { return .mutedByJoiner }
        return .mutedAfterSwitch(device: device.name, previous: c.name, previousDisconnected: c.disconnected)
    }

    private func unmutableStatus(_ device: AudioInputDevice, isSwitch: Bool) -> MicStatus {
        isSwitch ? .cannotMuteSwitched(device.name) : .cannotMute
    }

    private func refreshCamera() { camera = cameras.status() }

    @discardableResult
    private func writeRecord(_ device: AudioInputDevice, original: Bool, mutedAt: Date?, reason: String) -> Bool {
        guard let s = info else { return false }
        return records.upsert(PreflightState(
            deviceUID: device.uid, deviceName: device.name, originalMuted: original,
            heldMuted: true, since: s.since, endsAt: s.endsAt, meetingTitle: s.title,
            retained: false, mutedAt: mutedAt), reason: reason)
    }

    private func persistAllHeld(reason: String) {
        for h in held.values {
            writeRecord(h.device, original: h.originalMuted,
                        mutedAt: records.record(for: h.device.uid)?.mutedAt, reason: reason)
        }
    }

    private func log(_ message: String) { logger.log(message) }

    private func format(_ date: Date) -> String { date.formatted(date: .omitted, time: .standard) }
}
