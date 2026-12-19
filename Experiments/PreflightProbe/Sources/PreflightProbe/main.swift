import Foundation

setvbuf(stdout, nil, _IOLBF, 0)

let args = CommandLine.arguments
var cameraSeconds = 30
if let i = args.firstIndex(of: "--camera-seconds"), i + 1 < args.count, let n = Int(args[i + 1]) { cameraSeconds = n }
if args.contains("--help") {
    print("usage: PreflightProbe [--skip-mic] [--skip-camera] [--camera-seconds N] [--hold-mute [SECONDS]]")
    exit(0)
}

Restore.installSignalHandlers()
defer { Restore.runAll() }   // also covered by atexit and signal handlers

// --hold-mute [SECONDS] (default 60): mute-only hold, then restore. Runs instead of the tests.
if let i = args.firstIndex(of: "--hold-mute") {
    var seconds = 60
    if i + 1 < args.count, let n = Int(args[i + 1]) {
        guard n > 0 else { print("SECONDS must be positive."); exit(2) }
        seconds = n
    }
    exit(HoldMute.run(seconds: seconds) ? 0 : 1)   // atexit also restores
}

var mic: MicResult?
var cam: CameraResult?
if !args.contains("--skip-mic") { mic = MicTest.run() }
Restore.runAll()             // mic state is back to normal before the camera test
if !args.contains("--skip-camera") { cam = CameraTest.run(seconds: cameraSeconds) }

print("\n================ SUMMARY ================")
if let m = mic {
    print("Test 1 Microphone mute: \(m.verdict)")
    print("  device:            \(m.deviceName)")
    print("  mute supported:    \(m.muteSupported ? "yes" : "no")")
    print("  volume fallback:   \(m.volumeSupported ? "yes" : "no")")
    print("  RMS unmuted:       \(m.unmutedRMS.map { String(format: "%.5f", $0) } ?? "n/a")")
    for (k, v) in m.mutedRMS.sorted(by: { $0.key < $1.key }) { print("  RMS muted (\(k)): \(String(format: "%.5f", v))") }
    m.notes.forEach { print("  note: \($0)") }
}
if let c = cam {
    print("Test 2 Camera in use:   \(c.verdict)")
    print("  cameras found:     \(c.cameras)")
    print("  property readable: \(c.propertyReadable ? "yes" : "no")")
    print("  camera permission: \(c.permission)")
    print("  start/stop events: \(c.events)")
    print("  which app:         not provided by CoreMediaIO (frontmost app printed only as a hint)")
    c.notes.forEach { print("  note: \($0)") }
}
