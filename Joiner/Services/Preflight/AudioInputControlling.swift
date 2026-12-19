import Foundation

struct AudioInputDevice: Equatable, Sendable, Codable {
    /// Stable across reconnects (unlike AudioObjectID).
    let uid: String
    let name: String
}

protocol ObservationToken: AnyObject, Sendable {
    func cancel()
}

/// Everything Pre-flight needs from the audio system. ONLY the master Mute property is used:
/// there is deliberately no volume API, so a volume fallback cannot be written by accident.
protocol AudioInputControlling: Sendable {
    /// The current default input device, if any.
    func defaultInputDevice() -> AudioInputDevice?
    /// Every input device currently present (used by `--unmute-all`, which must not depend on any state file).
    func allInputDevices() -> [AudioInputDevice]
    /// The device with this UID if it is currently present.
    func device(withUID uid: String) -> AudioInputDevice?
    /// True if the master Mute property exists, is readable and is settable.
    func canMute(_ device: AudioInputDevice) -> Bool
    /// Current master mute value; nil if unreadable or the device is gone.
    func isMuted(_ device: AudioInputDevice) -> Bool?
    /// Sets the master mute value and verifies it by reading it back. False if it did not stick.
    @discardableResult
    func setMuted(_ muted: Bool, on device: AudioInputDevice) -> Bool
    /// Calls `handler` on `queue` when the default input device or the device list changes.
    func observeInputChanges(on queue: DispatchQueue, _ handler: @escaping @Sendable () -> Void) -> ObservationToken
}
