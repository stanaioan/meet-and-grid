import Foundation

/// The meeting the greeting card is about: the one in progress (the most recently started, if several), otherwise the next one
/// to start within `horizon`. Pure: everything comes from the meetings and `now`.
struct NextMeeting: Equatable {
    static let horizon: TimeInterval = 7 * 24 * 3600

    let meeting: Meeting
    let occurrence: Occurrence

    func isInProgress(at now: Date) -> Bool { occurrence.start <= now && now < occurrence.end }

    @MainActor
    static func find(in viewModel: MeetingsViewModel, now: Date) -> NextMeeting? {
        // Reach back far enough to see a meeting of the longest allowed duration that is still running.
        let lookBack = TimeInterval(MeetingLimits.maxDuration * 60)
        let occurrences = viewModel.occurrences(in: now.addingTimeInterval(-lookBack)..<now.addingTimeInterval(horizon))
        let running = occurrences.filter { $0.start <= now && now < $0.end }
            .max { ($0.start, $0.id) < ($1.start, $1.id) }
        let upcoming = occurrences.filter { $0.start > now }
            .min { ($0.start, $0.id) < ($1.start, $1.id) }
        guard let occurrence = running ?? upcoming, let meeting = viewModel.meeting(for: occurrence) else { return nil }
        return NextMeeting(meeting: meeting, occurrence: occurrence)
    }
}

/// The countdown line under the next meeting. Seconds are shown only in the last hour, so the line ticks visibly when it matters.
enum CountdownText {
    static func text(for next: NextMeeting, now: Date, calendar: Calendar) -> String {
        let o = next.occurrence
        if next.isInProgress(at: now) { return "Now · ends in " + duration(o.end.timeIntervalSince(now)) }
        let remaining = o.start.timeIntervalSince(now)
        if remaining < 3600 { return "Starts in " + clock(remaining) }
        if calendar.isDate(o.start, inSameDayAs: now) { return "Starts in " + duration(remaining) }
        let time = o.start.formatted(date: .omitted, time: .shortened)
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(o.start, inSameDayAs: tomorrow) {
            return "Tomorrow at " + time
        }
        return o.start.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)) + " at " + time
    }

    /// "29:59", rounded up so it never shows 00:00 before the start.
    static func clock(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded(.up)))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    /// "45 min", "2 h 05 min", "3 h". Rounded up to the minute.
    static func duration(_ interval: TimeInterval) -> String {
        let minutes = max(1, Int((interval / 60).rounded(.up)))
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) min" }
        return m == 0 ? "\(h) h" : String(format: "%d h %02d min", h, m)
    }
}
