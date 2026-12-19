import SwiftUI

struct OccurrenceBlock: View {
    let occurrence: Occurrence
    let meeting: Meeting
    let now: Date
    /// The block's drawn height: short blocks put title and time on one line.
    let height: CGFloat
    /// The meeting started on an earlier day (it crossed midnight): show when it ends instead.
    var continuesFromPreviousDay = false
    var isImported = false
    @Environment(\.theme) private var theme

    private var timeText: String {
        continuesFromPreviousDay
            ? "until " + occurrence.end.formatted(date: .omitted, time: .shortened)
            : occurrence.start.formatted(date: .omitted, time: .shortened)
    }

    /// The importance color as drawn (faded once the meeting is over) and text that stays readable on it.
    private var fill: (fill: Color, text: Color) {
        theme.importanceFill(meeting.importance,
                             opacity: occurrence.end <= now ? DesignTokens.Opacity.pastMeeting : DesignTokens.Opacity.futureMeeting)
    }

    var body: some View {
        Group {
            if height < DesignTokens.Size.shortBlockHeight {
                // Narrow lane (overlapping meetings): drop the time before the title gets cut off.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        Text(meeting.title).font(DesignTokens.Typography.blockTitle).lineLimit(1)
                        Text(timeText).font(DesignTokens.Typography.blockTime).lineLimit(1)
                        if isImported { ImportedMark().font(DesignTokens.Typography.blockTime) }
                    }
                    Text(meeting.title).font(DesignTokens.Typography.blockTitle).lineLimit(1)
                }
            } else {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                    Text(meeting.title).font(DesignTokens.Typography.blockTitle).lineLimit(DesignTokens.Typography.titleLines)
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        Text(timeText)
                        if isImported { ImportedMark() }
                    }
                    .font(DesignTokens.Typography.blockTime)
                }
            }
        }
        .foregroundStyle(fill.text)
        .padding(.horizontal, DesignTokens.Spacing.xs).padding(.vertical, DesignTokens.Spacing.xxs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(fill.fill, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.block))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meeting.title)
        .accessibilityValue(AccessibilityText.timeRange(occurrence.start, occurrence.end, calendar: .current))
        .accessibilityHint(isImported ? "From your calendar" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("occurrence.block")
    }
}
