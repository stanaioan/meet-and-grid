import CoreGraphics
import Foundation

/// Pure geometry for one day column. No assumption about meeting length or minute alignment: a 5-minute
/// meeting at 10:07 is placed at its exact time and gets a minimum visual height so it stays visible and clickable.
enum DayGeometry {
    static let minBlockHeight: CGFloat = 22
    /// Clicking an empty slot creates a meeting at this granularity (the editor itself accepts any minute).
    static let createSnapMinutes = 5

    struct BlockFrame: Equatable {
        var y: CGFloat
        var height: CGFloat
    }

    /// Frame of an occurrence inside the day that starts at `dayStart`. Occurrences crossing midnight are
    /// clipped to this day: they end at the bottom of the day column here, and continue from the top of the next one.
    static func frame(
        start: Date, end: Date, dayStart: Date, hourHeight: CGFloat, minHeight: CGFloat = minBlockHeight
    ) -> BlockFrame {
        let total = hourHeight * 24
        func offset(_ date: Date) -> CGFloat {
            let hours = CGFloat(date.timeIntervalSince(dayStart) / 3600)
            return min(max(hours * hourHeight, 0), total)
        }
        let top = offset(start)
        let height = max(offset(end) - top, minHeight)
        // A minimum-height block at the very bottom of the day must not hang over the edge.
        let y = min(top, max(total - height, 0))
        return BlockFrame(y: y, height: height)
    }

    /// How much real time a minimum-height block visually covers. Lane assignment uses it, so two short
    /// meetings that touch visually are placed side by side.
    static func minDisplayDuration(hourHeight: CGFloat, minHeight: CGFloat = minBlockHeight) -> TimeInterval {
        TimeInterval(minHeight / hourHeight) * 3600
    }

    /// Clicked Y -> time, snapped DOWN to `snapMinutes`.
    static func time(
        atY y: CGFloat, dayStart: Date, hourHeight: CGFloat, calendar: Calendar, snapMinutes: Int = createSnapMinutes
    ) -> Date {
        let rawMinutes = max(Int(y / hourHeight * 60), 0)
        let minutes = rawMinutes / snapMinutes * snapMinutes
        return calendar.date(byAdding: .minute, value: minutes, to: dayStart) ?? dayStart
    }
}
