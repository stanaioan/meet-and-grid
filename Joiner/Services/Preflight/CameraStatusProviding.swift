import Foundation

enum CameraStatus: Equatable, Sendable {
    case off
    case on
    /// No camera found, or the status could not be read.
    case unavailable
}

protocol CameraStatusProviding: Sendable {
    /// `.on` if any camera is being used by any app (kCMIODevicePropertyDeviceIsRunningSomewhere).
    /// Needs no Camera permission.
    func status() -> CameraStatus
}
