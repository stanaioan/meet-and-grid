import Foundation

/// Mic and camera status on the greeting card. During a pre-flight session these are the live chips (the same as the countdown
/// panel and the pill); otherwise they say what will happen for the next meeting. The camera is only checked during a session
/// (nothing new is polled for the Dashboard), so outside one it says so instead of guessing.
enum DashboardPreflightStatus {
    static func chips(session: PreflightSessionInfo?, camera: CameraStatus, next: Meeting?) -> [ChipModel] {
        if let session {
            return [PreflightChips.mic(session.mic), PreflightChips.camera(camera)]
        }
        guard let next else { return [] }
        guard next.preflight else {
            return [ChipModel(text: "Pre-flight off for this meeting", tone: .neutral, symbol: "mic")]
        }
        return [
            ChipModel(text: next.autoJoin ? "Mic: muted when the countdown starts" : "Mic: muted when you join",
                      tone: .neutral, symbol: "mic.slash"),
            ChipModel(text: "Camera: checked during pre-flight", tone: .neutral, symbol: "video"),
        ]
    }
}
