import Foundation

enum PreflightConfig {
    /// The mic is released this long after the meeting's end time, whatever else happens.
    static let restoreGrace: TimeInterval = 5 * 60
    /// After the default input stops changing for this long, the OLD devices are released.
    static let settleDelay: TimeInterval = 0.5
}

/// What the countdown chips and the pill say about the microphone.
enum MicStatus: Equatable, Sendable {
    case mutedByJoiner
    /// The mic was already muted when pre-flight started; Joiner holds nothing.
    case alreadyMuted
    /// The user unmuted (button, shortcut, or outside Joiner).
    case unmuted
    /// The default input has no settable Mute property.
    case cannotMute
    case noInputDevice
    /// Muting failed (write rejected, or the state record could not be saved first).
    case muteFailed
    /// The default input changed during the session and Joiner muted the new default automatically.
    case mutedAfterSwitch(device: String, previous: String, previousDisconnected: Bool)
    /// The default input changed to a device without a settable Mute: it is NOT muted.
    case cannotMuteSwitched(String)
    /// A CoreAudio operation is running in the background ("Muting…", "Unmuting…"). Never blocks the UI.
    case busy(String)
}

struct PreflightSessionInfo: Equatable, Sendable {
    var title: String
    var since: Date
    var endsAt: Date
    var device: AudioInputDevice?
    var originalMuted: Bool
    /// Joiner's mute is currently in effect.
    var heldMuted: Bool
    var mic: MicStatus
}

enum ReleaseReason: String, Sendable {
    case countdownCancelled, autoRestore, quit, restoreNow, dismissed
}

extension RecoveryReport {
    /// One-line feedback for "Restore microphone now".
    var userMessage: String {
        if !deferred.isEmpty {
            return "\(deferred.joined(separator: ", ")) isn't connected or refused the change. It will be restored when it is available."
        }
        if !restored.isEmpty { return "Microphone restored (\(restored.joined(separator: ", ")))." }
        return "Nothing to restore."
    }
}

/// Text for the menu's "Pending restore" lines. Pure, so it is unit-tested.
enum PendingRestoreLine {
    static func text(for record: PreflightState) -> String {
        let reason: String
        switch record.lastOutcome {
        case "deviceAbsent": reason = "not connected"
        case "failed": reason = "restore failed, will retry"
        case "timedOut": reason = "not responding, will retry"
        default: reason = "restoring…"
        }
        return "Pending restore: \(record.deviceName) (\(reason))"
    }

    /// Asked before dropping a record, because the device may stay muted at system level.
    static func forgetPrompt(deviceName: String) -> String {
        "\(deviceName) may stay muted at system level. Unmute it when it reconnects?"
    }
}
