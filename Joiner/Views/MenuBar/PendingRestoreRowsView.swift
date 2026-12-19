import SwiftUI

/// One block per record that still has to be restored. Shown only while such a record exists. The text wraps
/// onto as many lines as it needs and the buttons sit on their own line, so nothing is truncated.
struct PendingRestoreRowsView: View {
    let session: PreflightSession

    var body: some View {
        ForEach(session.pendingRestores, id: \.deviceUID) { record in
            VStack(alignment: .leading, spacing: 6) {
                Label {
                    Text(PendingRestoreLine.text(for: record))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.caption).foregroundStyle(.orange)

                if session.forgetRequest == record.deviceUID {
                    // Dropping the record can leave the device muted at system level: ask first.
                    Text(PendingRestoreLine.forgetPrompt(deviceName: record.deviceName))
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Unmute when it reconnects") { session.keepPendingRecord() }
                            .keyboardShortcut(.defaultAction)          // the safe choice is the default
                            .controlSize(.small)
                        Button("Forget anyway", role: .destructive) { session.confirmForget() }
                            .controlSize(.small)
                    }
                } else {
                    Button("Forget") { session.requestForget(uid: record.deviceUID) }
                        .controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
