import Foundation

/// `"Meet & Grid" --unmute-all`: for every input device with a settable Mute property, set mute to 0 and report.
/// Deliberately independent of the state file and of any session: a last-resort tool that only needs CoreAudio.
/// No UI; every CoreAudio call is bounded by a timeout.
enum UnmuteAllCommand {
    struct Line: Equatable {
        let name: String
        let uid: String
        let previous: Bool?
        let now: Bool?
    }

    /// 0 = every muteable device is unmuted (or there were none); 1 = at least one could not be unmuted.
    static func run(
        audio: any AudioInputControlling, timeout: TimeInterval = PreflightRecovery.callTimeout,
        print out: (String) -> Void = { print($0) }
    ) -> Int32 {
        out("\(AppInfo.displayName) --unmute-all")
        guard let devices = BlockingTimeout.run(timeout, { audio.allInputDevices() }) else {
            out("Timed out listing input devices.")
            return 1
        }
        guard !devices.isEmpty else {
            out("No input devices found.")
            return 0
        }
        var failures = 0
        for device in devices {
            let probe = BlockingTimeout.run(timeout) { (audio.canMute(device), audio.isMuted(device)) }
            guard let probe, probe.0 else {
                out("  \(device.name) [\(device.uid)]: no settable Mute property, skipped")
                continue
            }
            let previous = probe.1
            _ = BlockingTimeout.run(timeout) { audio.setMuted(false, on: device) }
            let now = (BlockingTimeout.run(timeout) { audio.isMuted(device) }) ?? nil
            if now != false { failures += 1 }
            out("  \(device.name) [\(device.uid)]: previous muted=\(describe(previous)) -> now muted=\(describe(now))\(now == false ? "" : "  FAILED")")
        }
        out(failures == 0 ? "All muteable input devices are unmuted." : "\(failures) device(s) could not be unmuted.")
        return failures == 0 ? 0 : 1
    }

    private static func describe(_ v: Bool?) -> String { v.map { $0 ? "1" : "0" } ?? "unknown" }
}
