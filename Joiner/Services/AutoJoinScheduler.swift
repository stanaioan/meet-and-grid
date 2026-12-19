import Foundation
import Observation

/// What the floating panel shows.
struct JoinCountdown: Equatable, Sendable {
    let occurrenceID: String
    let title: String
    let startsAt: Date
    /// Whether this meeting uses Pre-flight (the panel shows mic/camera chips only then).
    let preflight: Bool
}

/// Lifecycle notifications for consumers such as Pre-flight.
enum AutoJoinEvent {
    /// The occurrence entered its countdown window (fired once per occurrence).
    case countdownStarted(Meeting, Occurrence)
    /// Fired immediately before the link is opened (also when a late wake-up joins without a countdown).
    case willJoin(Meeting, Occurrence)
    /// The user cancelled the countdown.
    case cancelled(occurrenceID: String)
    /// The countdown disappeared without a join or cancel (meeting deleted, skipped, auto-join turned off).
    case withdrawn(occurrenceID: String)
}

/// Decides, from the clock alone, what to show and when to open links.
///
/// Stateless with respect to time: `tick()` recomputes everything from `clock.now`
/// and the meetings, so sleep/wake needs nothing more than another tick.
/// An occurrence is joined at most once (`ledger`), cancelled ones are never joined,
/// and skipped occurrences don't exist as far as the expander is concerned.
@MainActor
@Observable
final class AutoJoinScheduler {
    private(set) var countdown: JoinCountdown?

    @ObservationIgnored private let meetings: () -> [Meeting]
    @ObservationIgnored private let clock: any Clock
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let opener: any LinkOpening
    @ObservationIgnored private let ledger: any JoinLedger
    @ObservationIgnored private let timings: () -> AutoJoinTimings
    /// The timings in force when each occurrence entered its countdown. A change in Settings never alters an occurrence that
    /// is already counting down (a shorter countdown must not withdraw it, a shorter grace must not drop it): it applies to
    /// the next occurrence that enters its countdown.
    @ObservationIgnored private var snapshots: [String: AutoJoinTimings] = [:]
    @ObservationIgnored var onEvent: ((AutoJoinEvent) -> Void)?
    /// Occurrences announced via `.countdownStarted` and not yet joined or cancelled.
    @ObservationIgnored private var announced: Set<String> = []

    init(
        meetings: @escaping () -> [Meeting], clock: any Clock, calendar: Calendar,
        opener: any LinkOpening, ledger: any JoinLedger,
        timings: @escaping () -> AutoJoinTimings = { AutoJoinConfig.defaults }
    ) {
        self.timings = timings
        self.meetings = meetings
        self.clock = clock
        self.calendar = calendar
        self.opener = opener
        self.ledger = ledger
    }

    func tick() {
        let now = clock.now
        let current = timings()
        let candidates = meetings().filter { $0.autoJoin && $0.link != nil }
        // Wide enough for any timing the user may have chosen, now or earlier.
        let lead = max(AutoJoinConfig.maxCountdownLead, current.countdownLead)
        let grace = max(AutoJoinConfig.maxLateGrace, current.lateGrace)
        let range = now.addingTimeInterval(-grace - 1)..<now.addingTimeInterval(lead + 1)

        var upcoming: [(meeting: Meeting, occurrence: Occurrence)] = []
        for meeting in candidates {
            for o in RecurrenceExpander.occurrences(of: meeting, in: range, calendar: calendar) {
                guard !ledger.contains(o.id) else { continue }
                let snapshot = snapshots[o.id]
                let t = snapshot ?? current
                if o.start <= now {
                    guard o.start >= now.addingTimeInterval(-t.lateGrace) else { continue }   // missed
                    snapshots[o.id] = nil
                    ledger.insert(o.id, at: now)   // record first: never join twice
                    announced.remove(o.id)
                    onEvent?(.willJoin(meeting, o))
                    if let link = meeting.link { opener.open(link) }
                } else {
                    // Not yet counting down: it enters its countdown when the CURRENT lead says so, and from then on
                    // its timings stay frozen.
                    if snapshot == nil {
                        guard o.start <= now.addingTimeInterval(t.countdownLead) else { continue }
                        snapshots[o.id] = t
                    }
                    upcoming.append((meeting, o))
                }
            }
        }
        let upcomingIDs = Set(upcoming.map(\.occurrence.id))
        snapshots = snapshots.filter { upcomingIDs.contains($0.key) }

        for (meeting, o) in upcoming where !announced.contains(o.id) {
            announced.insert(o.id)
            onEvent?(.countdownStarted(meeting, o))
        }
        let currentIDs = Set(upcoming.map(\.occurrence.id))
        for id in announced.subtracting(currentIDs) {
            announced.remove(id)
            onEvent?(.withdrawn(occurrenceID: id))
        }

        if let next = upcoming.min(by: { $0.occurrence.start < $1.occurrence.start }) {
            countdown = JoinCountdown(
                occurrenceID: next.occurrence.id, title: next.meeting.title, startsAt: next.occurrence.start,
                preflight: next.meeting.preflight)
        } else {
            countdown = nil
        }
    }

    /// Cancels the occurrence being counted down; it will never be joined.
    func cancel(occurrenceID: String) {
        ledger.insert(occurrenceID, at: clock.now)
        announced.remove(occurrenceID)
        onEvent?(.cancelled(occurrenceID: occurrenceID))
        tick()
    }

    /// The user joined this occurrence by hand: auto-join must not open the link a second time.
    func markJoinedManually(occurrenceID: String) {
        ledger.insert(occurrenceID, at: clock.now)
        announced.remove(occurrenceID)
        tick()
    }
}
