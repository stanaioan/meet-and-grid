import SwiftUI

/// Week or day grid: sticky day headers above a vertically scrolling hour grid.
struct CalendarGridView: View {
    let viewModel: MeetingsViewModel
    let calendarState: CalendarViewModel
    let onCreate: (Date) -> Void
    let onSelect: (Occurrence) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let now = viewModel.clock.now
            VStack(spacing: 0) {
                header(now: now)
                Rectangle().fill(theme.separator).frame(height: DesignTokens.Size.separator)
                ScrollViewReader { proxy in
                    ScrollView {
                        HStack(alignment: .top, spacing: 0) {
                            timeColumn
                            ForEach(calendarState.visibleDays, id: \.self) { day in
                                DayColumnView(
                                    day: day, viewModel: viewModel,
                                    isToday: viewModel.calendar.isDate(day, inSameDayAs: now),
                                    now: now, onCreate: onCreate, onSelect: onSelect)
                                    .accessibilityElement(children: .contain)
                                    .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                                    .accessibilityIdentifier("grid.column.\(AccessibilityText.dayKey(day, calendar: viewModel.calendar))")
                                Rectangle().fill(theme.separator).frame(width: DesignTokens.Size.separator)
                            }
                        }
                        .overlay(alignment: .topLeading) { scrollAnchors }
                    }
                    // Scroll after the first layout pass: calling scrollTo in onAppear races the layout and is ignored.
                    .task {
                        try? await Task.sleep(nanoseconds: DesignTokens.Motion.initialScrollDelay)
                        proxy.scrollTo(Self.initialScrollHour(now: viewModel.clock.now, calendar: viewModel.calendar), anchor: .top)
                    }
                }
            }
        }
    }

    /// The grid opens one hour above "now".
    static func initialScrollHour(now: Date, calendar: Calendar) -> Int {
        max(calendar.component(.hour, from: now) - 1, 0)
    }

    private func header(now: Date) -> some View {
        HStack(spacing: 0) {
            // A bare Color.clear is vertically greedy and stretched this row into a huge empty band.
            Color.clear.frame(width: GridMetrics.timeColumnWidth, height: DesignTokens.Size.gridHeaderMarkerHeight)
            ForEach(calendarState.visibleDays, id: \.self) { day in
                let isToday = viewModel.calendar.isDate(day, inSameDayAs: now)
                Button { calendarState.show(day: day) } label: {
                    VStack(spacing: DesignTokens.Spacing.xxs) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated))).font(DesignTokens.Typography.gridWeekday)
                            .foregroundStyle(theme.textSecondary)
                        Text(day.formatted(.dateTime.day()))
                            .font(DesignTokens.Typography.gridDate)
                            .frame(minWidth: DesignTokens.Size.todayMarker, minHeight: DesignTokens.Size.todayMarker)
                            .background(isToday ? theme.accent : .clear, in: Circle())
                            .foregroundStyle(isToday ? theme.onAccent : theme.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .help("Show day")
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .accessibilityIdentifier("grid.header.\(AccessibilityText.dayKey(day, calendar: viewModel.calendar))")
            }
        }
        .padding(.vertical, DesignTokens.Spacing.s)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var timeColumn: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                Text(label(hour))
                    .font(DesignTokens.Typography.gridHour).foregroundStyle(theme.textSecondary)
                    .frame(width: GridMetrics.timeColumnWidth - GridMetrics.hourLabelInset, height: GridMetrics.hourHeight,
                           alignment: .topTrailing)
                    .offset(y: -GridMetrics.hourLabelInset)
            }
        }
        .frame(width: GridMetrics.timeColumnWidth)
    }

    private func label(_ hour: Int) -> String {
        hour == 0 ? "" : (calendarHour(hour).formatted(date: .omitted, time: .shortened))
    }

    private func calendarHour(_ hour: Int) -> Date {
        let cal = viewModel.calendar
        return cal.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
    }

    /// Invisible per-hour anchors for `scrollTo`.
    private var scrollAnchors: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                Color.clear.frame(width: DesignTokens.Size.separator, height: GridMetrics.hourHeight).id(hour)
            }
        }
        .allowsHitTesting(false)
    }
}
