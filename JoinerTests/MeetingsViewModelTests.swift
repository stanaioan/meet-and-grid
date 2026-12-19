import Foundation
import Testing
@testable import Joiner

private final class MemoryStore: MeetingStore, @unchecked Sendable {
    var meetings: [Meeting] = []
    func load() throws -> [Meeting] { meetings }
    func save(_ meetings: [Meeting], allowEmpty: Bool) throws { self.meetings = meetings }
}

private struct FixedClock: Clock { var now: Date }

@MainActor
struct MeetingsViewModelTests {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = 2
        return c
    }

    private func date(_ d: Int, _ h: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 3, day: d, hour: h))!
    }

    // 2026-03-11 is a Wednesday; its week runs Mon 9th ... Sun 15th.
    private func makeVM(_ meetings: [Meeting]) -> (MeetingsViewModel, MemoryStore) {
        let store = MemoryStore()
        store.meetings = meetings
        return (MeetingsViewModel(store: store, clock: FixedClock(now: date(11, 8)), calendar: cal), store)
    }

    @Test func todayAndLaterThisWeek() {
        let (vm, _) = makeVM([
            Meeting(title: "mon", start: date(9, 10)),
            Meeting(title: "today", start: date(11, 10)),
            Meeting(title: "fri", start: date(13, 10)),
            Meeting(title: "nextweek", start: date(17, 10)),
        ])
        let now = vm.clock.now
        let today = vm.occurrences(onDayOf: now).compactMap { vm.meeting(for: $0)?.title }
        let later = vm.occurrencesLaterInWeek(of: now).compactMap { vm.meeting(for: $0)?.title }
        #expect(today == ["today"])
        #expect(later == ["fri"])
    }

    @Test func skipPersistsAndHidesOccurrence() {
        let m = Meeting(title: "daily", start: date(11, 10), recurrence: .daily)
        let (vm, store) = makeVM([m])
        let first = vm.occurrences(onDayOf: date(11, 0))[0]
        vm.skip(first)
        #expect(vm.occurrences(onDayOf: date(11, 0)).isEmpty)
        #expect(vm.occurrences(onDayOf: date(12, 0)).count == 1)
        #expect(store.meetings[0].skippedDates.count == 1)
    }

    @Test func addUpdateDelete() {
        let (vm, store) = makeVM([])
        var m = Meeting(title: "a", start: date(11, 10))
        vm.add(m)
        m.title = "b"
        vm.update(m)
        #expect(store.meetings.map(\.title) == ["b"])
        vm.delete(id: m.id)
        #expect(store.meetings.isEmpty)
    }
}
