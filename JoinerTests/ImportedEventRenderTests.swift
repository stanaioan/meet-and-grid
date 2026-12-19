import AppKit
import SwiftUI
import Testing
@testable import Joiner

/// Renders the views for imported events offscreen. The PNGs go to the temp directory so they can be looked at.
@MainActor
struct ImportedEventRenderTests {
    private typealias F = CalendarFixtures
    private final class NoMeetings: MeetingStore { func load() throws -> [Meeting] { [] }; func save(_: [Meeting], allowEmpty: Bool) throws {} }

    private func imported(_ events: [CalendarEvent], _ overrides: CalendarOverrides = .init()) -> [ImportedMeeting] {
        CalendarEventSelection(events, window: F.window).items.map { ImportedMeeting($0, overrides: overrides, preflightDefault: .followAutoJoin) }
    }

    @discardableResult
    private func render(_ view: some View, name: String, height: CGFloat? = nil) -> CGSize {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let size = height.map { NSSize(width: host.fittingSize.width, height: $0) } ?? host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print("RENDERED \(url.path)")
        }
        return host.fittingSize
    }

    @Test func theEditorForARecurringEventAndForOneWithoutALink() {
        let key = CalendarEventKey(externalID: "s", occurrenceDate: F.hours(2))
        var o = CalendarOverrides()
        o.apply(EventChange(importance: .high), to: key, start: F.hours(2), scope: .event)
        for (name, event, overrides) in [("series", F.event("s", title: "Weekly planning", occurrence: F.hours(2), location: F.meet), o),
                                         ("nolink", F.event("a", title: "Team lunch"), CalendarOverrides())] {
            let m = imported([event], overrides)[0]
            let target = ImportedEventTarget(imported: m, occurrence: Occurrence(meetingID: m.meeting.id, start: event.start, end: event.end))
            let size = render(ImportedEventSheet(target: target, preflightDefault: .followAutoJoin, remindsWithoutLink: false) { _ in },
                              name: "joiner-imported-\(name)")
            #expect(size.width == 440 && size.height > 150 && size.height < 620, "\(name): \(size)")
        }
    }

    @Test func thePopoverListsAreAsTallAsTheirContentUpToALimit() {
        let vm = MeetingsViewModel(store: NoMeetings(), clock: FakeClock(F.now))
        func height(_ name: String) -> CGFloat {
            render(MeetingListsView(viewModel: vm, now: F.now) { _, _ in }.frame(width: 296), name: name).height
        }
        let empty = height("joiner-popover-empty")
        #expect(empty > 60 && empty < 140, "\(empty)")
        vm.setImported(imported((0..<3).map { F.event("e\($0)", at: F.hours(Double($0) + 1), location: F.meet) }))
        let few = height("joiner-popover-few")
        #expect(few > empty && few < MeetingListsView.maxHeight, "\(few)")
        vm.setImported(imported((0..<60).map { F.event("e\($0)", at: F.hours(Double($0) + 1), location: $0 % 2 == 0 ? F.meet : nil) }))
        #expect(height("joiner-popover-many") == MeetingListsView.maxHeight)
    }

    @Test func importedBlocksAreMarkedInTheGrid() {
        let vm = MeetingsViewModel(store: NoMeetings(), clock: FakeClock(F.now))
        vm.setImported(imported([F.event("a", title: "Design review", at: F.hours(1), minutes: 60, location: F.meet), F.event("b", title: "Short", at: F.hours(3), minutes: 15)]))
        render(DayColumnView(day: F.now, viewModel: vm, isToday: false, now: F.now, onCreate: { _ in }, onSelect: { _ in }).frame(width: 170),
               name: "joiner-imported-grid", height: GridMetrics.totalHeight)
        #expect(vm.occurrences(in: F.window).allSatisfy { vm.imported(for: $0) != nil })
    }
}
