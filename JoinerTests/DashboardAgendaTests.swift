import Foundation
import Testing
@testable import Joiner

/// Today and Weekly on the Dashboard. Weekly is the NEXT 7 DAYS starting tomorrow (rolling); the popover keeps "This week".
@MainActor
struct DashboardAgendaTests {
    private typealias F = DashboardFixtures

    private func titles(_ days: [DashboardAgenda.Day], _ vm: MeetingsViewModel) -> [String] {
        days.flatMap { $0.occurrences.compactMap { vm.meeting(for: $0)?.title } }
    }

    @Test func todayListsEveryMeetingOfTodayInOrder() {
        let (vm, _) = F.viewModel([
            Meeting(title: "Late", start: F.date(10, 17)), Meeting(title: "Early", start: F.date(10, 8)),
            Meeting(title: "Tomorrow", start: F.date(11, 9)), Meeting(title: "Yesterday", start: F.date(9, 9)),
        ])
        #expect(DashboardAgenda.today(in: vm, now: F.now).compactMap { vm.meeting(for: $0)?.title } == ["Early", "Late"])
    }

    @Test func weeklyIsTheNextSevenDaysStartingTomorrowGroupedByDay() {
        // Now: Tuesday 10 March 14:30. Weekly: Wednesday 11 ... Tuesday 17 (7 days); not today, not Wednesday 18.
        let (vm, _) = F.viewModel([
            Meeting(title: "Today", start: F.date(10, 16)),
            Meeting(title: "Wed", start: F.date(11, 10)),
            Meeting(title: "Wed early", start: F.date(11, 8)),
            Meeting(title: "Sat", start: F.date(14, 10)),
            Meeting(title: "Next Tue", start: F.date(17, 23, 30)),
            Meeting(title: "Day 8", start: F.date(18, 0, 0)),
        ])
        let days = DashboardAgenda.nextSevenDays(in: vm, now: F.now)
        #expect(days.map(\.date) == [F.date(11, 0), F.date(14, 0), F.date(17, 0)], "days without meetings are left out")
        #expect(titles(days, vm) == ["Wed early", "Wed", "Sat", "Next Tue"])
        #expect(DashboardAgenda.weeklyRange(now: F.now, calendar: F.calendar) == F.date(11, 0)..<F.date(18, 0))
    }

    /// The reason Weekly is rolling: at the weekend "until the end of this week" has nothing left; the next 7 days do.
    @Test func onAWeekendWeeklyShowsTheComingDaysWhileThePopoversThisWeekIsEmpty() {
        let meetings = [Meeting(title: "Monday standup", start: F.date(16, 9)), Meeting(title: "Wednesday review", start: F.date(18, 14))]
        for now in [F.date(14, 11), F.date(15, 18)] {                         // Saturday 14 and Sunday 15 March
            let (vm, _) = F.viewModel(meetings, now: now)
            let weekly = DashboardAgenda.nextSevenDays(in: vm, now: now)
            #expect(titles(weekly, vm) == ["Monday standup", "Wednesday review"], "\(now)")
            #expect(vm.occurrencesLaterInWeek(of: now).isEmpty, "the popover's This week is unchanged: it ends on Sunday")
        }
    }

    @Test func nothingInTheNextSevenDaysGivesAnEmptyList() {
        let (vm, _) = F.viewModel([Meeting(title: "Today", start: F.date(10, 16)), Meeting(title: "Far", start: F.date(25, 9))])
        #expect(DashboardAgenda.nextSevenDays(in: vm, now: F.now).isEmpty)
    }

    @Test func aMeetingAcrossMidnightIsListedOnTheDayItStarts() {
        let (vm, _) = F.viewModel([Meeting(title: "Late call", start: F.date(11, 23, 30), durationMinutes: 60)])
        let days = DashboardAgenda.nextSevenDays(in: vm, now: F.now)
        #expect(days.map(\.date) == [F.date(11, 0)])
        // Starting tonight and running into tomorrow: in Today, not again in Weekly.
        let (tonight, _) = F.viewModel([Meeting(title: "Tonight", start: F.date(10, 23, 30), durationMinutes: 60)])
        #expect(DashboardAgenda.nextSevenDays(in: tonight, now: F.now).isEmpty)
        #expect(DashboardAgenda.today(in: tonight, now: F.now).count == 1)
    }

    @Test func aDaylightSavingChangeKeepsSevenWholeDays() throws {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        func local(_ day: Int, _ hour: Int) -> Date { berlin.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))! }
        // Clocks go forward on Sunday 29 March 2026. Now: Saturday 28 March, noon.
        let store = DashboardFixtures.Store()
        store.meetings = [Meeting(title: "Daily", start: local(20, 9), recurrence: .daily)]
        let vm = MeetingsViewModel(store: store, clock: FakeClock(local(28, 12)), calendar: berlin)
        let days = DashboardAgenda.nextSevenDays(in: vm, now: local(28, 12))
        #expect(days.count == 7)
        #expect(days.first?.date == local(29, 0))
        #expect(days.last?.date == berlin.date(from: DateComponents(year: 2026, month: 4, day: 4)))   // Saturday 4 April
        #expect(days.allSatisfy { $0.occurrences.count == 1 && berlin.component(.hour, from: $0.occurrences[0].start) == 9 })
    }
}
