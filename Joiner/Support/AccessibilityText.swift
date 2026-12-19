import Foundation

/// Stable, locale-independent strings for accessibility identifiers and values (used by the UI tests).
enum AccessibilityText {
    /// "2026-03-10": identifies a day column or header.
    static func dayKey(_ day: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// "15:03–15:10" (24 h, in the calendar's time zone).
    static func timeRange(_ start: Date, _ end: Date, calendar: Calendar) -> String {
        func hm(_ d: Date) -> String {
            let c = calendar.dateComponents([.hour, .minute], from: d)
            return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        }
        return "\(hm(start))–\(hm(end))"
    }

    /// "2026-03-10 15:03": the value spoken/read for the "Starts" picker (24 h, unambiguous, locale independent).
    static func dateTime(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%04d-%02d-%02d %02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }

    /// "15:30": the value of the "Ends at" picker.
    static func time(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}
