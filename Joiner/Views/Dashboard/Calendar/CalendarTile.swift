import SwiftUI

/// Top right of the Dashboard: a small week calendar in the style of a notes-app widget. Today is marked and every day shows a
/// short bar per meeting in its importance color. A click expands it in place into the full calendar.
struct CalendarTile: View {
    let viewModel: MeetingsViewModel
    let onOpen: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let now = viewModel.clock.now
            let summary = CalendarTileSummary.make(viewModel: viewModel, now: now)
            Button(action: onOpen) { content(summary, now: now) }
                .buttonStyle(.plain)
                .help("Open the calendar")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Week calendar")
                .accessibilityValue(footer(summary))
                .accessibilityHint("Opens the full calendar")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("calendar.tile")
        }
    }

    private func content(_ summary: CalendarTileSummary, now: Date) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text(now.formatted(.dateTime.month(.wide).year()))
                    .font(DesignTokens.Typography.tileMonth)
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: DesignTokens.Spacing.s)
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(DesignTokens.Typography.detail)
                    .foregroundStyle(theme.textSecondary)
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(summary.days) { day in dayColumn(day).frame(maxWidth: .infinity) }
            }
            Text(footer(summary))
                .font(DesignTokens.Typography.detail)
                .foregroundStyle(theme.textSecondary)
        }
        .padding(DesignTokens.Spacing.l)
        .frame(width: DesignTokens.Size.tileWidth, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.tile))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.tile)
            .stroke(theme.separator, lineWidth: DesignTokens.Size.separator))
        .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.tile))
    }

    private func dayColumn(_ day: CalendarTileSummary.Day) -> some View {
        VStack(spacing: DesignTokens.Spacing.xs) {
            Text(day.date.formatted(.dateTime.weekday(.narrow)))
                .font(DesignTokens.Typography.tileWeekday)
                .foregroundStyle(theme.textSecondary)
            Text(day.date.formatted(.dateTime.day()))
                .font(DesignTokens.Typography.tileDate)
                .monospacedDigit()
                .frame(minWidth: DesignTokens.Size.tileTodayMarker, minHeight: DesignTokens.Size.tileTodayMarker)
                .background(day.isToday ? theme.accent : .clear, in: Circle())
                .foregroundStyle(day.isToday ? theme.onAccent : theme.textPrimary)
            VStack(spacing: DesignTokens.Spacing.xxs) {
                ForEach(Array(day.importances.prefix(DesignTokens.Size.tileBarsPerDay).enumerated()), id: \.offset) { _, importance in
                    Capsule().fill(theme.importance(importance)).frame(height: DesignTokens.Size.tileBar)
                }
                if day.importances.count > DesignTokens.Size.tileBarsPerDay {
                    Text("+\(day.importances.count - DesignTokens.Size.tileBarsPerDay)")
                        .font(DesignTokens.Typography.tileWeekday)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.xs)
        }
    }

    private func footer(_ summary: CalendarTileSummary) -> String {
        switch summary.meetingCount {
        case 0: "No meetings this week"
        case 1: "1 meeting this week"
        default: "\(summary.meetingCount) meetings this week"
        }
    }
}
