import Foundation
@testable import Joiner

/// In-memory audio system for tests. Thread-safe so it can also be used from "signal" paths.
final class FakeAudioInput: AudioInputControlling, @unchecked Sendable {
    struct Device {
        var info: AudioInputDevice
        var muted: Bool
        var canMute: Bool = true
        var present: Bool = true
        /// When true, setMuted reports failure and leaves the value alone.
        var rejectsWrites: Bool = false
    }

    private let lock = NSLock()
    private var devices: [String: Device] = [:]
    private var defaultUID: String?
    private var handlers: [UUID: @Sendable () -> Void] = [:]
    private(set) var writes: [(uid: String, muted: Bool)] = []
    private var writeDelay: TimeInterval = 0
    private var readDelay: TimeInterval = 0

    init(_ list: [Device] = [], defaultUID: String? = nil) {
        for d in list { devices[d.info.uid] = d }
        self.defaultUID = defaultUID ?? list.first?.info.uid
    }

    static func device(_ uid: String, name: String? = nil, muted: Bool = false, canMute: Bool = true) -> Device {
        Device(info: AudioInputDevice(uid: uid, name: name ?? uid), muted: muted, canMute: canMute)
    }

    // MARK: Test controls

    func mutedValue(_ uid: String) -> Bool? { lock.withLock { devices[uid]?.muted } }
    func setDefault(_ uid: String?) { lock.withLock { defaultUID = uid }; notify() }
    /// A device disappears and the system moves the default input, as ONE change notification.
    func disconnect(_ uid: String, newDefault: String?) {
        lock.withLock { devices[uid]?.present = false; defaultUID = newDefault }
        notify()
    }
    /// A device comes back (still muted in hardware if it was), optionally becoming the default again.
    func connect(_ uid: String, asDefault: Bool) {
        lock.withLock { devices[uid]?.present = true; if asDefault { defaultUID = uid } }
        notify()
    }
    func setPresent(_ uid: String, _ present: Bool) { lock.withLock { devices[uid]?.present = present }; notify() }
    /// Makes every setMuted block for this long, like a wedged Bluetooth device.
    func setWriteDelay(_ seconds: TimeInterval) { lock.withLock { writeDelay = seconds } }
    /// Makes defaultInputDevice/canMute/isMuted block, like a wedged device.
    func setReadDelay(_ seconds: TimeInterval) { lock.withLock { readDelay = seconds } }
    func setRejectsWrites(_ uid: String, _ value: Bool) { lock.withLock { devices[uid]?.rejectsWrites = value } }
    func setExternally(_ uid: String, muted: Bool) { lock.withLock { devices[uid]?.muted = muted } }
    func add(_ d: Device) { lock.withLock { devices[d.info.uid] = d }; notify() }
    var writeCount: Int { lock.withLock { writes.count } }
    var observerCount: Int { lock.withLock { handlers.count } }

    private func notify() {
        let hs = lock.withLock { Array(handlers.values) }
        hs.forEach { $0() }
    }

    // MARK: AudioInputControlling

    func allInputDevices() -> [AudioInputDevice] {
        lock.withLock { devices.values.filter(\.present).map(\.info).sorted { $0.uid < $1.uid } }
    }

    private func stall() { let d = lock.withLock { readDelay }; if d > 0 { Thread.sleep(forTimeInterval: d) } }

    func defaultInputDevice() -> AudioInputDevice? {
        stall()
        return lock.withLock { defaultUID.flatMap { devices[$0] }.flatMap { $0.present ? $0.info : nil } }
    }

    func device(withUID uid: String) -> AudioInputDevice? {
        lock.withLock { devices[uid].flatMap { $0.present ? $0.info : nil } }
    }

    func canMute(_ device: AudioInputDevice) -> Bool {
        stall()
        return lock.withLock { devices[device.uid].map { $0.present && $0.canMute } ?? false }
    }

    func isMuted(_ device: AudioInputDevice) -> Bool? {
        stall()
        return lock.withLock { devices[device.uid].flatMap { $0.present ? $0.muted : nil } }
    }

    func setMuted(_ muted: Bool, on device: AudioInputDevice) -> Bool {
        let delay = lock.withLock { writeDelay }
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        return lock.withLock {
            guard var d = devices[device.uid], d.present, d.canMute, !d.rejectsWrites else { return false }
            d.muted = muted
            devices[device.uid] = d
            writes.append((device.uid, muted))
            return true
        }
    }

    func observeInputChanges(on queue: DispatchQueue, _ handler: @escaping @Sendable () -> Void) -> ObservationToken {
        let id = UUID()
        lock.withLock { handlers[id] = handler }
        return FakeToken { [weak self] in self?.lock.withLock { self?.handlers[id] = nil } }
    }
}

final class FakeToken: ObservationToken, @unchecked Sendable {
    private let onCancel: () -> Void
    init(_ onCancel: @escaping () -> Void) { self.onCancel = onCancel }
    func cancel() { onCancel() }
}

final class FakeCamera: CameraStatusProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var value: CameraStatus
    private(set) var reads = 0
    init(_ value: CameraStatus = .off) { self.value = value }
    func set(_ v: CameraStatus) { lock.withLock { value = v } }
    func status() -> CameraStatus { lock.withLock { reads += 1; return value } }
}
