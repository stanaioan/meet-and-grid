import Foundation

/// Text and tone for the status chips (countdown panel and pill). Pure, so it is unit-tested.
struct ChipModel: Equatable {
    enum Tone: Equatable { case good, neutral, warning, alert }
    var text: String
    var tone: Tone
    var symbol: String
    /// Optional action button inside the chip.
    var actionTitle: String?
}

enum PreflightChips {
    static func mic(_ status: MicStatus) -> ChipModel {
        switch status {
        case .mutedByJoiner:
            ChipModel(text: "Mic: muted by \(AppInfo.displayName)", tone: .good, symbol: "mic.slash.fill")
        case .alreadyMuted:
            ChipModel(text: "Mic: already muted", tone: .good, symbol: "mic.slash.fill")
        case .unmuted:
            ChipModel(text: "Mic: unmuted", tone: .neutral, symbol: "mic.fill")
        case .cannotMute:
            ChipModel(text: "Can't mute this microphone — mute it inside the meeting app",
                      tone: .warning, symbol: "exclamationmark.triangle.fill")
        case .noInputDevice:
            ChipModel(text: "No microphone found — mute it inside the meeting app",
                      tone: .warning, symbol: "exclamationmark.triangle.fill")
        case .muteFailed:
            ChipModel(text: "Couldn't mute the microphone — mute it inside the meeting app",
                      tone: .warning, symbol: "exclamationmark.triangle.fill")
        case .busy(let text):
            ChipModel(text: "Mic: \(text)", tone: .neutral, symbol: "hourglass")
        case .mutedAfterSwitch(let device, let previous, let disconnected):
            ChipModel(
                text: disconnected ? "Mic muted on \(device) — \(previous) disconnected"
                                   : "Mic muted on \(device) — default input changed from \(previous)",
                tone: .good, symbol: "mic.slash.fill")
        case .cannotMuteSwitched(let device):
            ChipModel(text: "Can't mute \(device) — mute it inside the meeting app",
                      tone: .warning, symbol: "exclamationmark.triangle.fill")
        }
    }

    static func camera(_ status: CameraStatus) -> ChipModel {
        switch status {
        case .off: ChipModel(text: "Camera: off", tone: .good, symbol: "video.slash.fill")
        case .on: ChipModel(text: "Camera: ON", tone: .alert, symbol: "video.fill")
        case .unavailable: ChipModel(text: "Camera: unknown", tone: .neutral, symbol: "video.fill")
        }
    }
}

extension PreflightChips {
    /// Title of the pill's mute button, or nil when there is nothing to toggle.
    static func pillAction(for status: MicStatus) -> String? {
        switch status {
        case .mutedByJoiner, .alreadyMuted, .mutedAfterSwitch: "Unmute"
        case .unmuted: "Mute"
        case .cannotMute, .noInputDevice, .muteFailed, .cannotMuteSwitched, .busy: nil
        }
    }
}
