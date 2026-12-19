import SwiftUI

/// "Weekly": the next 7 days starting tomorrow (rolling, so never empty by design on a weekend), grouped by day, compact rows.
struct WeeklySection: View {
    let viewModel: MeetingsViewModel
    let now: Date
    let onSelect: (Occurrence) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        let days = DashboardAgenda.nextSevenDays(in: viewModel, now: now)
        AgendaSection(title: "Weekly", subtitle: "Next 7 days", identifier: "weekly.section") {
            if days.isEmpty {
                AgendaEmptyText(text: "Nothing planned in the next 7 days", identifier: "weekly.empty")
            } else {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    if index > 0 { AgendaSeparator() }
                    dayGroup(day)
                }
            }
        }
    }

    private func dayGroup(_ day: DashboardAgenda.Day) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title(of: day.date))
                .font(DesignTokens.Typography.dayTitle)
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, DesignTokens.Spacing.m)
                .padding(.top, DesignTokens.Spacing.s)
                .padding(.bottom, DesignTokens.Spacing.xxs)
                .accessibilityAddTraits(.isHeader)
            ForEach(day.occurrences) { occurrence in
                if let meeting = viewModel.meeting(for: occurrence) {
                    AgendaRow(occurrence: occurrence, meeting: meeting, isImported: viewModel.imported(for: occurrence) != nil,
                              now: now, calendar: viewModel.calendar, style: .compact) { onSelect(occurrence) }
                }
            }
        }
        .padding(.bottom, DesignTokens.Spacing.xs)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weekly.day.\(AccessibilityText.dayKey(day.date, calendar: viewModel.calendar))")
    }

    /// "Tomorrow · Wed 11 Mar", then "Thu 12 Mar", ...
    private func title(of day: Date) -> String {
        let text = day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        guard let tomorrow = viewModel.calendar.date(byAdding: .day, value: 1, to: viewModel.calendar.startOfDay(for: now)),
              viewModel.calendar.isDate(day, inSameDayAs: tomorrow) else { return text }
        return "Tomorrow · " + text
    }
}
