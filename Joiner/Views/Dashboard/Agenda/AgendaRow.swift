import SwiftUI

/// One meeting in Today (full) or Weekly (compact): time, importance dot, title, auto-join and the no-link state. Clicking it
/// opens the same editor as the calendar. Past meetings use the secondary text color (still >= 4.5:1), never a faded opacity.
struct AgendaRow: View {
    enum Style { case full, compact }

    let occurrence: Occurrence
    let meeting: Meeting
    let isImported: Bool
    let now: Date
    let calendar: Calendar
    let style: Style
    let onSelect: () -> Void
    @Environment(\.theme) private var theme

    private var isPast: Bool { occurrence.end <= now }
    private var isInProgress: Bool { occurrence.start <= now && now < occurrence.end }
    private var timeRange: String { AccessibilityText.timeRange(occurrence.start, occurrence.end, calendar: calendar) }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: DesignTokens.Spacing.s) {
                Text(style == .full ? timeRange : AccessibilityText.time(occurrence.start, calendar: calendar))
                    .font(style == .full ? DesignTokens.Typography.rowTime : DesignTokens.Typography.compactTime)
                    .foregroundStyle(theme.textSecondary)
                    .frame(minWidth: style == .full ? DesignTokens.Size.agendaTimeWidth : DesignTokens.Size.compactTimeWidth,
                           alignment: .leading)
                ImportanceDot(importance: meeting.importance)
                Text(meeting.title)
                    .font(style == .full ? DesignTokens.Typography.row : DesignTokens.Typography.compactRow)
                    .foregroundStyle(isPast ? theme.textSecondary : theme.textPrimary)
                    .lineLimit(style == .full ? DesignTokens.Typography.titleLines : 1)
                if isImported { ImportedMark().foregroundStyle(theme.textSecondary) }
                Spacer(minLength: DesignTokens.Spacing.s)
                if meeting.autoJoin {
                    Image(systemName: "bolt.fill").foregroundStyle(theme.accent).help("Auto-join on")
                }
                if meeting.link == nil {
                    Text("No link")
                        .font(DesignTokens.Typography.detail)
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, DesignTokens.Spacing.s)
                        .padding(.vertical, DesignTokens.Spacing.xxs)
                        .background(theme.surfaceMuted, in: Capsule())
                } else if style == .full {
                    ServiceIcon(service: meeting.service)
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.m)
            .padding(.vertical, style == .full ? DesignTokens.Spacing.s : DesignTokens.Spacing.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isInProgress ? theme.surfaceMuted : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open \(meeting.title)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meeting.title)
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(style == .full ? "today.row" : "weekly.row")
    }

    /// "09:00–09:15, high importance, auto-join, no link" (the time range first: the UI tests read it).
    private var accessibilityValue: String {
        var parts = [timeRange, "\(meeting.importance.rawValue) importance"]
        if isInProgress { parts.append("in progress") }
        if meeting.autoJoin { parts.append("auto-join") }
        if meeting.link == nil { parts.append("no link") }
        if isImported { parts.append("from your calendar") }
        return parts.joined(separator: ", ")
    }
}
