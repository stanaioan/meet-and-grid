import CoreGraphics
import Foundation
import Testing
@testable import Joiner

/// The week tile's summary and the rule that keeps the Dashboard window fully on a screen.
@MainActor
struct CalendarTileAndWindowFittingTests {
    private typealias F = DashboardFixtures

    @Test func theTileShowsTheCurrentWeekWithTodayAndEachDaysImportancesInOrder() {
        let (vm, _) = F.viewModel([
            Meeting(title: "Mon", start: F.date(9, 9), importance: .low),
            Meeting(title: "Tue late", start: F.date(10, 17), importance: .high),
            Meeting(title: "Tue early", start: F.date(10, 8), importance: .medium),
            Meeting(title: "Sun", start: F.date(15, 20), importance: .high),
            Meeting(title: "Next week", start: F.date(16, 9)),
        ])
        let summary = CalendarTileSummary.make(viewModel: vm, now: F.now)
        #expect(summary.days.map(\.date) == (9...15).map { F.date($0, 0) }, "Monday to Sunday (first weekday Monday)")
        #expect(summary.days.filter(\.isToday).map(\.date) == [F.date(10, 0)])
        #expect(summary.days[0].importances == [.low])
        #expect(summary.days[1].importances == [.medium, .high])
        #expect(summary.days[6].importances == [.high])
        #expect(summary.meetingCount == 4)
    }

    @Test func aMeetingAcrossMidnightCountsOnTheDayItStarts() {
        let (vm, _) = F.viewModel([Meeting(title: "Late", start: F.date(11, 23, 30), durationMinutes: 90)])
        let summary = CalendarTileSummary.make(viewModel: vm, now: F.now)
        #expect(summary.days[2].importances.count == 1 && summary.days[3].importances.isEmpty)
    }

    // MARK: Window fitting

    private let main = CGRect(x: 0, y: 0, width: 1440, height: 875)
    private let external = CGRect(x: 1440, y: -200, width: 2560, height: 1415)
    private let minSize = CGSize(width: 800, height: 560)

    @Test func aWindowAlreadyOnScreenIsLeftAlone() {
        let frame = CGRect(x: 100, y: 50, width: 1000, height: 720)
        #expect(WindowFitting.screen(for: frame, among: [main, external], fallback: main) == main)
        #expect(WindowFitting.fitted(frame, in: main, minSize: minSize) == frame)
    }

    @Test func aWindowHangingOverAnEdgeMovesBackOnItsScreen() {
        let frame = CGRect(x: 800, y: 400, width: 1000, height: 720)              // 304,000 pt² on the main display, 259,200 on the other
        let target = WindowFitting.screen(for: frame, among: [main, external], fallback: nil)
        #expect(target == main)
        let fitted = WindowFitting.fitted(frame, in: main, minSize: minSize)
        #expect(main.contains(fitted) && fitted.size == frame.size)
    }

    @Test func aWindowMostlyOnTheExternalDisplayStaysThere() {
        let frame = CGRect(x: 3500, y: 900, width: 1000, height: 720)
        let target = WindowFitting.screen(for: frame, among: [main, external], fallback: main)
        #expect(target == external)
        #expect(external.contains(WindowFitting.fitted(frame, in: external, minSize: minSize)))
    }

    @Test func aWindowOnADisconnectedDisplayComesToTheActiveScreen() {
        let frame = CGRect(x: 5000, y: 3000, width: 1000, height: 720)            // overlaps no screen
        let target = WindowFitting.screen(for: frame, among: [main], fallback: main)
        #expect(target == main)
        #expect(main.contains(WindowFitting.fitted(frame, in: main, minSize: minSize)))
    }

    @Test func aWindowLargerThanTheScreenShrinksButNeverBelowItsMinimum() {
        let small = CGRect(x: 0, y: 0, width: 1024, height: 640)
        let fitted = WindowFitting.fitted(CGRect(x: -50, y: -50, width: 1400, height: 900), in: small, minSize: minSize)
        #expect(fitted == small)
        let tiny = CGRect(x: 0, y: 0, width: 700, height: 500)
        let atMinimum = WindowFitting.fitted(CGRect(x: 0, y: 0, width: 900, height: 600), in: tiny, minSize: minSize)
        #expect(atMinimum.size == minSize && atMinimum.origin == tiny.origin)
    }
}
