import SwiftUI

struct CountdownView: View {
    let countdown: JoinCountdown
    let clock: any Clock
    let session: PreflightSession
    let onCancel: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let remaining = max(0, Int(countdown.startsAt.timeIntervalSince(clock.now).rounded(.up)))
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "video.fill").foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(countdown.title).font(.headline).lineLimit(1)
                        Text("Joining in \(remaining)s").monospacedDigit().foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    Button("Cancel", action: onCancel)
                }
                if countdown.preflight { PreflightChipsView(session: session) }
            }
            .padding(14)
            .frame(width: 360, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
