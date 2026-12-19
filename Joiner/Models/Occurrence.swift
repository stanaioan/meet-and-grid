import Foundation

/// One concrete instance of a `Meeting` on the calendar.
struct Occurrence: Identifiable, Hashable, Sendable {
    let meetingID: UUID
    let start: Date
    let end: Date

    var id: String { "\(meetingID.uuidString)@\(start.timeIntervalSince1970)" }
}
