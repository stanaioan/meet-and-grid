import SwiftUI

/// One day's column: hour lines, occurrence blocks, now-line. Click empty space to create.
struct DayColumnView: View {
    let day: Date
    let viewModel: MeetingsViewModel
    let isToday: Bool
    let now: Date
    let onCreate: (Date) -> Void
    let onSelect: (Occurrence) -> Void
    @Environment(\.theme) private var theme

    private var calendar: Calendar { viewModel.calendar }
    private var dayStart: Date { calendar.startOfDay(for: day) }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                background
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { value in
                        onCreate(date(atY: value.location.y))
                    })
                ForEach(slots, id: \.occurrence.id) { slot in
                    if let meeting = viewModel.meeting(for: slot.occurrence) {
                        let width = geo.size.width / CGFloat(slot.laneCount)
                        let f = frame(of: slot.occurrence)
                        OccurrenceBlock(
                            occurrence: slot.occurrence, meeting: meeting, now: now, height: f.height,
                            continuesFromPreviousDay: slot.occurrence.start < dayStart,
                            isImported: viewModel.imported(for: slot.occurrence) != nil)
                            .frame(width: width - GridMetrics.blockGap, height: f.height)
                            .offset(x: width * CGFloat(slot.lane), y: f.y)
                            .onTapGesture { onSelect(slot.occurrence) }
                    }
                }
                if isToday {
                    Rectangle().fill(theme.nowLine).frame(height: DesignTokens.Size.nowLine)
                        .offset(y: y(of: now))
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(height: GridMetrics.totalHeight)
        .background(isToday ? theme.accent.opacity(DesignTokens.Opacity.todayColumn) : .clear)
    }

    private var background: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { _ in
                Rectangle().fill(theme.separator).frame(height: DesignTokens.Size.separator)
                    .frame(height: GridMetrics.hourHeight, alignment: .top)
            }
        }
    }

    private var slots: [OccurrenceLayout.Slot] {
        guard let end = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return [] }
        return OccurrenceLayout.slots(
            for: viewModel.occurrences(in: dayStart..<end),
            minDisplayDuration: DayGeometry.minDisplayDuration(hourHeight: GridMetrics.hourHeight))
    }

    private func frame(of o: Occurrence) -> DayGeometry.BlockFrame {
        DayGeometry.frame(start: o.start, end: o.end, dayStart: dayStart, hourHeight: GridMetrics.hourHeight)
    }

    /// Y offset of `date` within this day, clamped to the day (used for the now-line).
    private func y(of date: Date) -> CGFloat {
        let minutes = max(0, date.timeIntervalSince(dayStart) / 60)
        return min(CGFloat(minutes) / 60 * GridMetrics.hourHeight, GridMetrics.totalHeight)
    }

    /// Clicked Y -> time snapped down to 5 minutes (the editor accepts any minute).
    private func date(atY y: CGFloat) -> Date {
        DayGeometry.time(atY: y, dayStart: dayStart, hourHeight: GridMetrics.hourHeight, calendar: calendar)
    }
}
