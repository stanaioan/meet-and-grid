import AppKit
import AVFoundation
import CoreAudio
import CoreMediaIO
import Foundation

struct CameraResult {
    var cameras = 0
    var propertyReadable = false
    var events = 0
    var permission = "?"
    var verdict = "FAIL"
    var notes: [String] = []
}

enum CameraTest {
    private struct Camera { let id: CMIOObjectID; let name: String; let transport: String }

    private static func address(_ selector: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(selector),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    private static func devices() -> [Camera] {
        var a = address(kCMIOHardwarePropertyDevices)
        var size: UInt32 = 0
        let sys = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(sys, &a, 0, nil, &size) == 0, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(sys, &a, 0, nil, size, &used, &ids) == 0 else { return [] }
        return ids.map { Camera(id: $0, name: name(of: $0), transport: transport(of: $0)) }
    }

    private static func name(of id: CMIOObjectID) -> String {
        var a = address(kCMIOObjectPropertyName)
        var ref: Unmanaged<CFString>?
        var used: UInt32 = 0
        let size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard CMIOObjectGetPropertyData(id, &a, 0, nil, size, &used, &ref) == 0, let ref else { return "?" }
        return ref.takeRetainedValue() as String
    }

    private static func transport(of id: CMIOObjectID) -> String {
        var a = address(kCMIODevicePropertyTransportType)
        var v: UInt32 = 0
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &v) == 0 else { return "?" }
        switch v {
        case kAudioDeviceTransportTypeBuiltIn: return "built-in"
        case kAudioDeviceTransportTypeUSB: return "USB"
        case kAudioDeviceTransportTypeBluetooth: return "Bluetooth"
        case kAudioDeviceTransportTypeVirtual: return "virtual"
        default: return fourCC(v)
        }
    }

    /// nil if the property can't be read.
    private static func isRunning(_ id: CMIOObjectID) -> Bool? {
        var a = address(kCMIODevicePropertyDeviceIsRunningSomewhere)
        var v: UInt32 = 0
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &v) == 0 else { return nil }
        return v != 0
    }

    static func run(seconds: Int) -> CameraResult {
        var result = CameraResult()
        print("\n=== Test 2: Camera in use (CoreMediaIO) ===")
        result.permission = {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: "authorized"
            case .denied: "DENIED"
            case .restricted: "restricted"
            case .notDetermined: "NOT DETERMINED (never asked: this probe does not request it)"
            @unknown default: "unknown"
            }
        }()
        print("Camera permission (TCC) for the terminal app: \(result.permission)")

        let initial = devices()
        result.cameras = initial.count
        print("Camera devices:")
        for c in initial {
            let r = isRunning(c.id).map { $0 ? "in use" : "idle" } ?? "UNREADABLE"
            print("  - \(c.name)  [\(c.transport)]  now: \(r)")
        }
        guard !initial.isEmpty else {
            result.notes.append("No CoreMediaIO devices found.")
            return result
        }
        result.propertyReadable = initial.contains { isRunning($0.id) != nil }

        print("\n>>> Watching for \(seconds) s. OPEN a camera app now (e.g. Photo Booth, FaceTime), then close it.")
        var last: [CMIOObjectID: Bool] = [:]
        for c in initial { last[c.id] = isRunning(c.id) ?? false }
        let deadline = Date().addingTimeInterval(Double(seconds))
        let stamp = DateFormatter(); stamp.dateFormat = "HH:mm:ss"
        while Date() < deadline {
            Thread.sleep(forTimeInterval: 1)
            for c in devices() {
                guard let now = isRunning(c.id) else { continue }
                let before = last[c.id] ?? false
                guard now != before else { continue }
                last[c.id] = now
                result.events += 1
                var line = "[\(stamp.string(from: Date()))] \(c.name): camera \(now ? "STARTED" : "STOPPED") being used"
                if now, let app = NSWorkspace.shared.frontmostApplication?.localizedName {
                    line += "  (frontmost app, only a hint: \(app))"
                }
                print(line)
            }
        }

        if !result.propertyReadable {
            result.verdict = "FAIL"
            result.notes.append("kCMIODevicePropertyDeviceIsRunningSomewhere not readable.")
        } else if result.events == 0 {
            result.verdict = "INCONCLUSIVE"
            result.notes.append("Property is readable, but no start/stop happened during the window.")
        } else {
            result.verdict = "PASS"
        }
        return result
    }
}
