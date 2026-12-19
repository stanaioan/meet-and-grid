import CoreAudio
import Foundation

/// Real implementation. Stateless, so it is trivially Sendable and safe to use from a signal-handler queue.
struct CoreAudioInputController: AudioInputControlling {
    private static let muteAddress = audioAddress(
        kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeInput,
        element: kAudioObjectPropertyElementMain)

    init() {
        #if DEBUG
        TestHost.forbid("the real audio devices")
        #endif
    }

    func defaultInputDevice() -> AudioInputDevice? {
        defaultInputDeviceID().flatMap(describe)
    }

    func allInputDevices() -> [AudioInputDevice] {
        allAudioDevices().compactMap(describe)
    }

    func device(withUID uid: String) -> AudioInputDevice? {
        objectID(forUID: uid).flatMap(describe)
    }

    func canMute(_ device: AudioInputDevice) -> Bool {
        guard let id = objectID(forUID: device.uid) else { return false }
        let a = Self.muteAddress
        return audioHas(id, a) && audioSettable(id, a) && audioGetU32(id, a) != nil
    }

    func isMuted(_ device: AudioInputDevice) -> Bool? {
        guard let id = objectID(forUID: device.uid) else { return nil }
        return audioGetU32(id, Self.muteAddress).map { $0 != 0 }
    }

    func setMuted(_ muted: Bool, on device: AudioInputDevice) -> Bool {
        guard let id = objectID(forUID: device.uid),
              audioSetU32(id, Self.muteAddress, muted ? 1 : 0) else { return false }
        return audioGetU32(id, Self.muteAddress).map { ($0 != 0) == muted } ?? false
    }

    func observeInputChanges(on queue: DispatchQueue, _ handler: @escaping @Sendable () -> Void) -> ObservationToken {
        CoreAudioObservation(queue: queue, handler: handler)
    }

    // MARK: Helpers

    private func describe(_ id: AudioObjectID) -> AudioInputDevice? {
        guard inputChannelCount(id) > 0, let uid = audioGetString(id, kAudioDevicePropertyDeviceUID) else { return nil }
        return AudioInputDevice(uid: uid, name: audioGetString(id, kAudioObjectPropertyName) ?? uid)
    }

    private func objectID(forUID uid: String) -> AudioObjectID? {
        allAudioDevices().first { audioGetString($0, kAudioDevicePropertyDeviceUID) == uid }
    }
}

/// Listens for default-input and device-list changes until cancelled or deallocated.
private final class CoreAudioObservation: ObservationToken, @unchecked Sendable {
    private let block: AudioObjectPropertyListenerBlock
    private let selectors = [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDevices]
    private let queue: DispatchQueue
    private var active = true

    init(queue: DispatchQueue, handler: @escaping @Sendable () -> Void) {
        self.queue = queue
        block = { _, _ in handler() }
        for s in selectors {
            var a = audioAddress(s)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, queue, block)
        }
    }

    func cancel() {
        guard active else { return }
        active = false
        for s in selectors {
            var a = audioAddress(s)
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, queue, block)
        }
    }

    deinit { cancel() }
}
