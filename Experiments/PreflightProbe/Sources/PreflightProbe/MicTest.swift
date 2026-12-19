import AVFoundation
import CoreAudio
import Foundation

/// One readable/settable control (mute or volume) on one element of the input scope.
struct Control {
    enum Kind: String { case mute = "Mute", volume = "VolumeScalar" }
    let kind: Kind
    let element: AudioObjectPropertyElement
    let readable: Bool
    let settable: Bool
    let original: Double?

    var elementName: String { element == kAudioObjectPropertyElementMain ? "master" : "ch\(element)" }

    var address: AudioObjectPropertyAddress {
        audioAddress(kind == .mute ? kAudioDevicePropertyMute : kAudioDevicePropertyVolumeScalar,
                     scope: kAudioDevicePropertyScopeInput, element: element)
    }
}

struct MicResult {
    var deviceName = "?"
    var muteSupported = false
    var volumeSupported = false
    var unmutedRMS: Double?
    var mutedRMS: [String: Double] = [:]   // strategy -> RMS
    var verdict = "FAIL"
    var notes: [String] = []
}

/// Probes mute and volume on master + per-channel elements of the input scope.
func probeControls(_ device: AudioObjectID) -> [Control] {
    let channels = max(inputChannelCount(device), 2)
    var controls: [Control] = []
    for kind in [Control.Kind.mute, .volume] {
        for element in 0...AudioObjectPropertyElement(channels) {
            let probe = Control(kind: kind, element: element, readable: false, settable: false, original: nil)
            let a = probe.address
            guard audioHas(device, a) else { continue }
            let original: Double? = kind == .mute
                ? audioGetU32(device, a).map(Double.init)
                : audioGetF32(device, a).map(Double.init)
            controls.append(Control(kind: kind, element: element, readable: original != nil,
                                    settable: audioSettable(device, a), original: original))
        }
    }
    return controls
}

enum MicTest {
    static func run() -> MicResult {
        var result = MicResult()
        print("=== Test 1: Microphone mute (CoreAudio) ===")

        // 1. List input devices.
        let devices = allAudioDevices().filter { inputChannelCount($0) > 0 }
        let defaultID = defaultInputDevice()
        print("Input devices:")
        for d in devices {
            let mark = d == defaultID ? " (default)" : ""
            print("  - \(audioGetString(d, kAudioObjectPropertyName) ?? "?")  [\(transportName(d))]  \(inputChannelCount(d)) ch\(mark)")
        }
        guard let device = defaultID else {
            result.notes.append("No default input device.")
            return result
        }
        result.deviceName = audioGetString(device, kAudioObjectPropertyName) ?? "?"

        // 2. Probe controls: master (0) and per channel.
        let controls = probeControls(device)
        print("\nControls on '\(result.deviceName)' (input scope):")
        if controls.isEmpty { print("  (no mute or volume properties exposed)") }
        for c in controls {
            let o = c.original.map { String(format: "%g", $0) } ?? "n/a"
            print("  \(c.kind.rawValue) [\(c.elementName)]: readable=\(c.readable) settable=\(c.settable) value=\(o)")
        }
        let muteControls = controls.filter { $0.kind == .mute && $0.readable && $0.settable }
        let volumeControls = controls.filter { $0.kind == .volume && $0.readable && $0.settable }
        result.muteSupported = !muteControls.isEmpty
        result.volumeSupported = !volumeControls.isEmpty

        // Register restoration BEFORE touching anything.
        let saved = controls.filter { $0.readable && $0.settable }
        Restore.register("input device '\(result.deviceName)' mute/volume") {
            for c in saved {
                guard let o = c.original else { continue }
                if c.kind == .mute { audioSetU32(device, c.address, UInt32(o)) }
                else { audioSetF32(device, c.address, Float32(o)) }
            }
        }

        // Master wins; otherwise every settable channel.
        func preferred(_ list: [Control]) -> [Control] {
            let master = list.filter { $0.element == kAudioObjectPropertyElementMain }
            return master.isEmpty ? list : master
        }
        func apply(_ strategy: [Control], muted: Bool) {
            for c in strategy {
                if c.kind == .mute { audioSetU32(device, c.address, muted ? 1 : 0) }
                else { audioSetF32(device, c.address, muted ? 0 : Float32(c.original ?? 1)) }
            }
        }
        func restoreOriginals() {
            for c in saved {
                guard let o = c.original else { continue }
                if c.kind == .mute { audioSetU32(device, c.address, UInt32(o)) }
                else { audioSetF32(device, c.address, Float32(o)) }
            }
        }

        // 3. Microphone permission is needed to record.
        let auth = AVCaptureDevice.authorizationStatus(for: .audio)
        print("\nMicrophone permission: \(describe(auth))")
        if auth == .notDetermined {
            print("Requesting microphone access (a system dialog will appear)...")
            let sem = DispatchSemaphore(value: 0)
            AVCaptureDevice.requestAccess(for: .audio) { _ in sem.signal() }
            sem.wait()
        }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            result.notes.append("Microphone permission not granted to the terminal app: cannot verify silence.")
            result.verdict = "INCONCLUSIVE"
            return result
        }

        // 4. Baseline, then each mute strategy.
        print("\n>>> SPEAK (or tap the desk) continuously for the next 2 seconds: UNMUTED baseline.")
        Thread.sleep(forTimeInterval: 1)
        guard let base = record(seconds: 2) else {
            result.notes.append("Recording failed (see message above).")
            return result
        }
        result.unmutedRMS = base
        print(String(format: "  unmuted RMS = %.5f  (%.1f dBFS)", base, dbfs(base)))
        let baselineUsable = base > 0.002
        if !baselineUsable { result.notes.append("Baseline was near-silent: you probably did not speak; results unreliable.") }

        var strategies: [(String, [Control])] = []
        if result.muteSupported { strategies.append(("Mute property", preferred(muteControls))) }
        if result.volumeSupported { strategies.append(("Volume=0 fallback", preferred(volumeControls))) }
        if strategies.isEmpty {
            result.notes.append("Neither mute nor volume is settable on this device.")
            result.verdict = "FAIL"
            return result
        }

        var anySilent = false
        for (name, strategy) in strategies {
            apply(strategy, muted: true)
            print("\n>>> KEEP SPEAKING for 2 seconds: MUTED via \(name).")
            Thread.sleep(forTimeInterval: 1)
            let rms = record(seconds: 2)
            restoreOriginals()
            guard let rms else { continue }
            result.mutedRMS[name] = rms
            let ratio = base > 0 ? rms / base : 1
            let silent = baselineUsable && ratio < 0.05
            anySilent = anySilent || silent
            print(String(format: "  muted RMS = %.5f  (%.1f dBFS), %.1f%% of baseline -> %@",
                         rms, dbfs(rms), ratio * 100, silent ? "REALLY SILENT" : "STILL AUDIBLE"))
        }
        result.verdict = !baselineUsable ? "INCONCLUSIVE" : (anySilent ? "PASS" : "FAIL")
        return result
    }

    private static func describe(_ s: AVAuthorizationStatus) -> String {
        switch s {
        case .authorized: "authorized"
        case .denied: "DENIED"
        case .restricted: "restricted"
        case .notDetermined: "not determined"
        @unknown default: "unknown"
        }
    }

    private static func dbfs(_ rms: Double) -> Double { rms > 0 ? 20 * log10(rms) : -Double.infinity }

    /// Records from the default input via AVAudioEngine; returns overall RMS.
    private static func record(seconds: Double) -> Double? {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            print("  ! input format is empty (no usable input).")
            return nil
        }
        let lock = NSLock()
        var sumSquares = 0.0
        var count = 0
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            guard let data = buffer.floatChannelData else { return }
            let frames = Int(buffer.frameLength)
            var local = 0.0
            for ch in 0..<Int(buffer.format.channelCount) {
                for i in 0..<frames { let s = Double(data[ch][i]); local += s * s }
            }
            lock.lock(); sumSquares += local; count += frames * Int(buffer.format.channelCount); lock.unlock()
        }
        do { try engine.start() } catch {
            print("  ! engine failed to start: \(error)")
            input.removeTap(onBus: 0)
            return nil
        }
        Thread.sleep(forTimeInterval: seconds)
        engine.stop()
        input.removeTap(onBus: 0)
        lock.lock(); defer { lock.unlock() }
        return count > 0 ? (sumSquares / Double(count)).squareRoot() : nil
    }
}
