import Foundation
import Observation

/// Single source of truth for meetings. The user's own are persisted through a `MeetingStore`; imported calendar events are only
/// held in memory, next to them, so no import can ever change or delete an own meeting.
@MainActor
@Observable
final class MeetingsViewModel {
    /// The user's own meetings: exactly what is saved.
    private(set) var meetings: [Meeting] = []
    /// Calendar events, replaced as a whole by every import. Never saved.
    private(set) var imported: [ImportedMeeting] = []
    private(set) var lastError: String?
    /// True when the meetings file could not be read. Nothing is written until the next launch, so a
    /// failed load can never be followed by a save that replaces the file with an empty list.
    private(set) var persistenceBlocked = false
    /// Called after every successful or failed mutation, so schedulers can recompute.
    @ObservationIgnored var onMeetingsChanged: (() -> Void)?

    let clock: any Clock
    let calendar: Calendar
    private let store: any MeetingStore

    init(store: any MeetingStore, clock: any Clock = SystemClock(), calendar: Calendar = .current) {
        self.store = store
        self.clock = clock
        self.calendar = calendar
        do {
            meetings = try store.load()
        } catch {
            persistenceBlocked = true
            lastError = "Couldn't read the meetings file, so changes won't be saved this session. A copy was kept next to it. (\(error.localizedDescription))"
        }
    }

    // MARK: Queries

    /// Own and imported meetings: everything that is shown and can be joined.
    var allMeetings: [Meeting] { meetings + imported.map(\.meeting) }

    /// What reminders are scheduled for. Imported events without a join link are left out unless the user wants them.
    func meetingsForReminders(remindWithoutLink: Bool) -> [Meeting] {
        meetings + imported.map(\.meeting).filter { remindWithoutLink || $0.link != nil }
    }

    func occurrences(in range: Range<Date>) -> [Occurrence] {
        RecurrenceExpander.occurrences(of: allMeetings, in: range, calendar: calendar)
    }

    func meeting(for occurrence: Occurrence) -> Meeting? {
        meetings.first { $0.id == occurrence.meetingID } ?? imported(for: occurrence)?.meeting
    }

    /// The calendar event behind an occurrence, nil for the user's own meetings.
    func imported(for occurrence: Occurrence) -> ImportedMeeting? {
        imported.first { $0.meeting.id == occurrence.meetingID }
    }

    /// Occurrences on the calendar day containing `date`.
    func occurrences(onDayOf date: Date) -> [Occurrence] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return occurrences(in: start..<end)
    }

    /// Occurrences from the day after `date` to the end of its calendar week.
    func occurrencesLaterInWeek(of date: Date) -> [Occurrence] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)),
              tomorrow < week.end
        else { return [] }
        return occurrences(in: tomorrow..<week.end)
    }

    // MARK: Imported events

    func setImported(_ new: [ImportedMeeting]) {
        guard new != imported else { return }      // most refreshes change nothing: nothing to reschedule
        imported = new
        onMeetingsChanged?()
    }

    // MARK: Mutations (the user's own meetings only)

    func add(_ meeting: Meeting) {
        meetings.append(meeting)
        persist()
    }

    func update(_ meeting: Meeting) {
        // An unknown meeting is added below; an imported one must never end up in the user's file that way.
        guard !imported.contains(where: { $0.meeting.id == meeting.id }) else { return }
        guard let i = meetings.firstIndex(where: { $0.id == meeting.id }) else { return add(meeting) }
        meetings[i] = meeting
        persist()
    }

    /// Deletes the whole meeting (for recurring meetings: the entire series).
    func delete(id: UUID) {
        guard meetings.contains(where: { $0.id == id }) else { return }   // nothing to delete: nothing to write
        meetings.removeAll { $0.id == id }
        persist(allowEmpty: true)                                          // the only explicit delete path
    }

    /// Skips a single occurrence: it disappears and never notifies or auto-joins.
    func skip(_ occurrence: Occurrence) {
        guard let i = meetings.firstIndex(where: { $0.id == occurrence.meetingID }) else { return }
        meetings[i].skippedDates.insert(CalendarDay(occurrence.start, calendar: calendar))
        persist()
    }

    private func persist(allowEmpty: Bool = false) {
        defer { onMeetingsChanged?() }
        guard !persistenceBlocked else { return }
        do {
            try store.save(meetings, allowEmpty: allowEmpty)
            lastError = nil
        } catch {
            lastError = "Couldn't save meetings: \(error.localizedDescription)"
        }
    }
}
