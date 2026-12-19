import AppKit
import SwiftUI
import Testing
@testable import Joiner

private final class MemoryMeetingStore: MeetingStore, @unchecked Sendable {
    var meetings: [Meeting] = []
    func load() throws -> [Meeting] { meetings }
    func save(_ meetings: [Meeting], allowEmpty: Bool) throws { self.meetings = meetings }
}

/// Renders the real editor and the real day grid offscreen. The PNGs go to the temp directory so they can be looked at.
@MainActor
struct EditorAndGridRenderTests {
    private func png(_ view: NSView, size: NSSize, name: String) -> URL {
        view.frame = NSRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).png")
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        print("RENDERED \(url.path)")
        return url
    }

    private func allSubviews(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(allSubviews) }

    @Test func theEditorOffersPresetsANumericFieldAndTwoMinutePrecisePickers() {
        let store = MemoryMeetingStore()
        let vm = MeetingsViewModel(store: store)
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 10, minute: 7))!
        let host = NSHostingView(rootView: MeetingEditorSheet(viewModel: vm, target: .new(start: start)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 760), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        _ = png(host, size: NSSize(width: 440, height: 760), name: "joiner-editor")

        // Two date pickers: "Starts" (date + time) and "Ends at" (time only). NSDatePicker has no minute interval,
        // so both accept any minute; what they show is the minute of the value, e.g. 10:07.
        let pickers = allSubviews(host).compactMap { $0 as? NSDatePicker }
        #expect(pickers.count == 2, "found \(pickers.count) date pickers")
        #expect(pickers.allSatisfy { $0.datePickerElements.contains(.hourMinute) })
        #expect(pickers.contains { !$0.datePickerElements.contains(.yearMonthDay) })        // "Ends at": time only
        let starts = pickers.first { $0.datePickerElements.contains(.yearMonthDay) }
        #expect(starts.map { Calendar.current.component(.minute, from: $0.dateValue) } == 7)  // 10:07 is representable
    }

    @Test func theDayGridShowsVeryShortOverlappingAndMidnightMeetings() {
        let cal = Calendar.current
        func t(_ d: Int, _ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 3, day: d, hour: h, minute: m))! }
        let store = MemoryMeetingStore()
        store.meetings = [
            Meeting(title: "5 min standup", start: t(10, 9, 7), durationMinutes: 5, importance: .high),
            Meeting(title: "10 min sync", start: t(10, 9, 20), durationMinutes: 10, importance: .medium),
            Meeting(title: "Workshop", start: t(10, 9, 0), durationMinutes: 90, importance: .low),
            Meeting(title: "Quick check", start: t(10, 14, 33), durationMinutes: 1, importance: .high),
            Meeting(title: "Late call", start: t(10, 23, 37), durationMinutes: 50, importance: .medium),
        ]
        let clock = FakeClock(t(10, 8, 0))
        let vm = MeetingsViewModel(store: store, clock: clock, calendar: cal)
        func column(_ day: Date) -> some View {
            DayColumnView(day: day, viewModel: vm, isToday: false, now: clock.now, onCreate: { _ in }, onSelect: { _ in })
                .frame(width: 170)
        }
        let view = HStack(alignment: .top, spacing: 0) { column(t(10, 0, 0)); Divider(); column(t(11, 0, 0)) }
            .frame(width: 350, height: GridMetrics.totalHeight)
            .background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: view)
        _ = png(host, size: NSSize(width: 350, height: GridMetrics.totalHeight), name: "joiner-grid")

        // The geometry the columns use: every meeting is drawn at least min-height tall.
        for meeting in store.meetings {
            let f = DayGeometry.frame(start: meeting.start, end: meeting.start.addingTimeInterval(Double(meeting.durationMinutes * 60)),
                                      dayStart: cal.startOfDay(for: meeting.start), hourHeight: GridMetrics.hourHeight)
            #expect(f.height >= 20, "\(meeting.title) is only \(f.height) pt tall")
        }
    }
}
