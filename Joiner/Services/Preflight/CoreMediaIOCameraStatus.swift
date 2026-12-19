import CoreMediaIO
import Foundation

struct CoreMediaIOCameraStatus: CameraStatusProviding {
    init() {
        #if DEBUG
        TestHost.forbid("the real cameras")
        #endif
    }

    func status() -> CameraStatus {
        var anyReadable = false
        for id in deviceIDs() {
            guard let running = isRunning(id) else { continue }
            anyReadable = true
            if running { return .on }
        }
        return anyReadable ? .off : .unavailable
    }

    private func address(_ selector: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(selector),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    private func deviceIDs() -> [CMIOObjectID] {
        var a = address(kCMIOHardwarePropertyDevices)
        var size: UInt32 = 0
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(system, &a, 0, nil, &size) == 0, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &a, 0, nil, size, &used, &ids) == 0 else { return [] }
        return ids
    }

    private func isRunning(_ id: CMIOObjectID) -> Bool? {
        var a = address(kCMIODevicePropertyDeviceIsRunningSomewhere)
        var value: UInt32 = 0
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &value) == 0
        else { return nil }
        return value != 0
    }
}
