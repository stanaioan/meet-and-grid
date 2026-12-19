import SwiftUI

/// Today and Weekly under the greeting card, scrolling together. Refreshed every minute (past rows, the meeting in progress,
/// the day rolling over).
struct AgendaColumn: View {
    let viewModel: MeetingsViewModel
    let onSelect: (Occurrence) -> Void

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let now = viewModel.clock.now
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xl) {
                    TodaySection(viewModel: viewModel, now: now, onSelect: onSelect)
                    WeeklySection(viewModel: viewModel, now: now, onSelect: onSelect)
                }
                .padding(.bottom, DesignTokens.Spacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("agenda.scroll")
        }
    }
}
