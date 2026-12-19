import Foundation

/// The greeting on the Dashboard: by time of day only, never a name.
enum Greeting {
    /// 05:00–11:59 morning, 12:00–17:59 afternoon, otherwise evening.
    static func text(at date: Date, calendar: Calendar) -> String {
        switch calendar.component(.hour, from: date) {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
    }
}
