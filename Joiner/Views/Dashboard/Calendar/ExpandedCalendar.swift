import SwiftUI

/// The full, editable calendar (the existing week/day grid) that the tile expands into. Its header is the calendar's former
/// toolbar plus Close; Escape closes it too. Imported events open their own editor (read-only title, time and link).
struct ExpandedCalendar: View {
    let viewModel: MeetingsViewModel
    let calendarState: CalendarViewModel
    let onClose: () -> Void
    let onNew: () -> Void
    let onSettings: () -> Void
    let onCreate: (Date) -> Void
    let onSelect: (Occurrence) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(theme.separator).frame(height: DesignTokens.Size.separator)
            CalendarGridView(viewModel: viewModel, calendarState: calendarState, onCreate: onCreate, onSelect: onSelect)
        }
        .background(theme.background)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendar.expanded")
    }

    private var header: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Button(action: onClose) { Image(systemName: "arrow.down.right.and.arrow.up.left") }
                .keyboardShortcut(.cancelAction)
                .help("Back to the overview (Esc)")
                .accessibilityLabel("Close calendar").accessibilityIdentifier("calendar.close")
            Button { calendarState.previous() } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Previous").accessibilityIdentifier("toolbar.previous")
            Button("Today") { calendarState.goToToday(now: viewModel.clock.now) }
                .accessibilityIdentifier("toolbar.today")
            Button { calendarState.next() } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Next").accessibilityIdentifier("toolbar.next")
            Text(calendarState.title)
                .font(DesignTokens.Typography.toolbarTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .padding(.leading, DesignTokens.Spacing.s)
                .accessibilityIdentifier("toolbar.title")
            Spacer(minLength: DesignTokens.Spacing.s)
            Picker("View", selection: Bindable(calendarState).mode) {
                ForEach(CalendarMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .accessibilityIdentifier("toolbar.mode")
            DashboardActions(onNew: onNew, onSettings: onSettings)
        }
        .padding(DesignTokens.Spacing.m)
    }
}
