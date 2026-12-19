import SwiftUI
import AppKit

struct MeetingRow: View {
    let occurrence: Occurrence
    let meeting: Meeting
    let now: Date
    var showDay = false
    var isImported = false
    let onJoin: () -> Void

    private var isPast: Bool { occurrence.end <= now }

    var body: some View {
        HStack(spacing: 8) {
            ImportanceDot(importance: meeting.importance)
            VStack(alignment: .leading, spacing: 1) {
                Text(meeting.title).lineLimit(1)
                HStack(spacing: 4) {
                    Text(timeText)
                    if isImported { ImportedMark() }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if meeting.link != nil {
                ServiceIcon(service: meeting.service)
                Button("Join", action: onJoin)
                    .controlSize(.small)
            }
        }
        .opacity(isPast ? 0.5 : 1)
    }

    private var timeText: String {
        let time = occurrence.start.formatted(date: .omitted, time: .shortened)
        guard showDay else { return time }
        return occurrence.start.formatted(.dateTime.weekday(.abbreviated)) + " " + time
    }
}
