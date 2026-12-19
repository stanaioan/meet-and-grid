import CoreAudio
import Foundation

/// --hold-mute: mute the default input with the Mute property ONLY (no volume fallback),
/// hold it so you can test in Zoom/Meet/Teams, then restore the original state.
enum HoldMute {
    /// Returns true if muting worked and the state was restored and verified.
    static func run(seconds: Int) -> Bool {
        print("=== Hold mute (Mute property only) ===")
        guard let device = defaultInputDevice() else {
            print("ERROR: no default input device.")
            return false
        }
        let name = audioGetString(device, kAudioObjectPropertyName) ?? "?"
        print("Default input: \(name) [\(transportName(device))]")

        let controls = probeControls(device)
        let muteControls = controls.filter { $0.kind == .mute && $0.readable && $0.settable }
        guard !muteControls.isEmpty else {
            print("ERROR: this device has no settable Mute property (volume fallback is NOT used in this mode).")
            return false
        }
        let master = muteControls.filter { $0.element == kAudioObjectPropertyElementMain }
        let target = master.isEmpty ? muteControls : master

        // Everything we could touch or that matters for "original state".
        let saved = controls.filter { $0.readable && $0.settable }
        func current(_ c: Control) -> Double? {
            c.kind == .mute ? audioGetU32(device, c.address).map(Double.init)
                            : audioGetF32(device, c.address).map(Double.init)
        }

        // Registered BEFORE changing anything; runs on normal exit, errors, Ctrl-C, SIGTERM, SIGHUP.
        Restore.register("input device '\(name)' mute/volume") {
            var allOK = true
            for c in saved {
                guard let o = c.original else { continue }
                if c.kind == .mute { audioSetU32(device, c.address, UInt32(o)) }
                else { audioSetF32(device, c.address, Float32(o)) }
                let now = current(c)
                let ok = now.map { abs($0 - o) < 0.0001 } ?? false
                if !ok { allOK = false }
                print("    \(c.kind.rawValue) [\(c.elementName)]: original \(format(o)) -> now \(now.map(format) ?? "unreadable")  \(ok ? "OK" : "MISMATCH")")
            }
            print(allOK ? "  RESTORE RESULT: OK, original mute/volume state is back."
                        : "  RESTORE RESULT: FAILED for at least one control. Check System Settings > Sound > Input!")
            restoreOK = allOK
        }

        for c in target { audioSetU32(device, c.address, 1) }
        let verified = target.allSatisfy { audioGetU32(device, $0.address) == 1 }
        guard verified else {
            print("ERROR: set Mute=1 did not stick (read-back differs). Restoring.")
            Restore.runAll()
            return false
        }

        print("MIC MUTED for \(seconds) seconds — test it now in Zoom/Meet/Teams, then it will be restored")
        print("(Ctrl-C restores immediately.)")
        var remaining = seconds
        while remaining > 0 {
            let step = min(10, remaining)
            print("  \(remaining) s remaining...")
            Thread.sleep(forTimeInterval: Double(step))
            remaining -= step
        }
        print("Time is up, restoring...")
        Restore.runAll()
        return restoreOK
    }

    nonisolated(unsafe) private static var restoreOK = false

    private static func format(_ v: Double) -> String { String(format: "%g", v) }
}
