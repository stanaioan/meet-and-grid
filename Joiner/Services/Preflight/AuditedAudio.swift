import Foundation

extension AudioInputControlling {
    /// EVERY mute or restore write to ANY device goes through here, so it is always logged with
    /// device name, UID, value, reason and result.
    func setMuted(
        _ muted: Bool, on device: AudioInputDevice, reason: String, logger: any PreflightLogging
    ) -> Bool {
        let ok = setMuted(muted, on: device)
        logger.log("MUTE WRITE muted=\(muted) device='\(device.name)' uid=\(device.uid) reason=\(reason) -> \(ok ? "ok" : "FAILED")")
        return ok
    }
}
