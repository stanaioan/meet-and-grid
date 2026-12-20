import Foundation

struct RecoveryReport: Equatable, Sendable {
    var restored: [String] = []      // device names put back
    var deferred: [String] = []      // device absent / write failed / timed out: record kept, retried later
    var discarded = 0                // records that did not hold a mute
    var isClean: Bool { deferred.isEmpty }
}

enum RestoreOutcome: Equatable, Sendable {
    case restored
    /// The device is not in the current device list; the record is kept.
    case deviceAbsent
    case failed
    case timedOut
}

/// Restores recorded mutes. Used on launch, by "Restore microphone now", at quit, by signal handlers,
/// by `"Meet & Grid" --restore-mic` and by the background restorer. Touches no MainActor state.
enum PreflightRecovery {
    /// How long one CoreAudio call may block before we give up on it for now.
    static let callTimeout: TimeInterval = 3

    /// Resolves the stored UID against the CURRENT device list (never a cached object ID), writes the
    /// original value back, and drops the record only after the write is confirmed.
    static func restore(
        _ record: PreflightState, audio: any AudioInputControlling, records: PreflightRecords,
        logger: any PreflightLogging, reason: String, timeout: TimeInterval = callTimeout
    ) -> RestoreOutcome {
        let uid = record.deviceUID
        guard let lookup = BlockingTimeout.run(timeout, { audio.device(withUID: uid) }) else {
            logger.log("restore TIMED OUT resolving device='\(record.deviceName)' uid=\(uid) reason=\(reason), record kept")
            records.setOutcome(uid: uid, "timedOut")
            return .timedOut
        }
        guard let device = lookup else {
            logger.log("restore DEFERRED device='\(record.deviceName)' uid=\(uid) not present reason=\(reason), record kept")
            records.setOutcome(uid: uid, "deviceAbsent")
            return .deviceAbsent
        }
        let original = record.originalMuted
        guard let ok = BlockingTimeout.run(timeout, { audio.setMuted(original, on: device, reason: reason, logger: logger) }) else {
            logger.log("restore TIMED OUT writing device='\(record.deviceName)' uid=\(uid) reason=\(reason), record kept")
            records.setOutcome(uid: uid, "timedOut")
            return .timedOut
        }
        guard ok else {
            records.setOutcome(uid: uid, "failed")
            return .failed
        }
        records.remove(uid: uid, reason: "restored to muted=\(original) (\(reason))")
        return .restored
    }

    @discardableResult
    static func run(
        records: PreflightRecords, audio: any AudioInputControlling, logger: any PreflightLogging,
        reason: String, timeout: TimeInterval = callTimeout
    ) -> RecoveryReport {
        var report = RecoveryReport()
        for record in records.all() {
            guard record.heldMuted else {
                records.remove(uid: record.deviceUID, reason: "no mute held (\(reason))")
                report.discarded += 1
                continue
            }
            switch restore(record, audio: audio, records: records, logger: logger, reason: reason, timeout: timeout) {
            case .restored: report.restored.append(record.deviceName)
            case .deviceAbsent, .failed, .timedOut:
                report.deferred.append(record.deviceName)
                // The background restorer retries retained records when the device list changes.
                records.markRetained(uid: record.deviceUID, reason: "recovery deferred (\(reason))")
            }
        }
        return report
    }

    /// Variant for entry points without a shared record store (signal handlers, `--restore-mic`):
    /// the state file is the single source of truth, read fresh.
    @discardableResult
    static func run(
        store: any PreflightStateStoring, audio: any AudioInputControlling, logger: any PreflightLogging,
        reason: String, timeout: TimeInterval = callTimeout
    ) -> RecoveryReport {
        run(records: PreflightRecords(store: store, logger: logger), audio: audio, logger: logger,
            reason: reason, timeout: timeout)
    }
}
