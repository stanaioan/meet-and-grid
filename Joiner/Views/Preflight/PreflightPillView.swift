import SwiftUI

/// The small pill shown after joining: mic status, Unmute/Mute, camera status, dismiss.
struct PreflightPillView: View {
    let session: PreflightSession
    let onDismiss: () -> Void

    var body: some View {
        if let info = session.info {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    StatusChip(model: PreflightChips.mic(info.mic))
                    StatusChip(model: PreflightChips.camera(session.camera))
                }
                if let title = PreflightChips.pillAction(for: info.mic) {
                    Button(title) { session.toggleMute() }
                        .help("\(title) (\(ShortcutSetting.load().displayString))")
                        .controlSize(.regular)
                }
                Button(action: onDismiss) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("End pre-flight and restore the microphone")
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}
