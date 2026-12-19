import Foundation
import Testing
@testable import Joiner

struct CalendarOverridesTests {
    private typealias F = CalendarFixtures
    private func occurrence(_ h: Double, series: String = "s") -> CalendarEventKey { CalendarEventKey(externalID: series, occurrenceDate: F.hours(h)) }

    @Test func aSeriesChangeAppliesToEveryOccurrenceIncludingFutureOnes() {
        var o = CalendarOverrides()
        o.apply(EventChange(autoJoin: true), to: occurrence(1), start: F.hours(1), scope: .series)
        #expect(o.change(for: occurrence(1)).autoJoin == true)
        #expect(o.change(for: occurrence(1 + 7 * 24 * 30)).autoJoin == true)
        #expect(o.change(for: occurrence(1, series: "other")).isEmpty)
        #expect(!o.hasOwnChanges(occurrence(1)))
    }

    @Test func anEventsOwnChangeWinsOverItsSeriesAndLeavesTheOthersAlone() {
        var o = CalendarOverrides()
        o.apply(EventChange(importance: .high, autoJoin: true), to: occurrence(1), start: F.hours(1), scope: .series)
        o.apply(EventChange(autoJoin: false), to: occurrence(25), start: F.hours(25), scope: .event)
        #expect(o.change(for: occurrence(25)) == EventChange(importance: .high, autoJoin: false))
        #expect(o.change(for: occurrence(1)).autoJoin == true)
    }

    @Test func aLaterSeriesChangeReplacesOnlyTheSameSettingOnSingleEvents() {
        var o = CalendarOverrides()
        o.apply(EventChange(importance: .low, autoJoin: false), to: occurrence(25), start: F.hours(25), scope: .event)
        o.apply(EventChange(importance: .high), to: occurrence(1), start: F.hours(1), scope: .series)
        #expect(o.change(for: occurrence(25)) == EventChange(importance: .high, autoJoin: false))     // auto-join stays off here
        o.apply(EventChange(autoJoin: true), to: occurrence(1), start: F.hours(1), scope: .series)
        #expect(o.change(for: occurrence(25)).autoJoin == true && !o.hasOwnChanges(occurrence(25)))
    }

    @Test func entriesAreForgottenByAgeNeverBecauseAnEventIsMissing() {
        let single = CalendarEventKey(externalID: "one", occurrenceDate: nil)
        var o = CalendarOverrides()
        o.apply(EventChange(importance: .high), to: single, start: F.hours(1), scope: .event)
        o.apply(EventChange(importance: .high), to: occurrence(1), start: F.hours(1), scope: .series)
        o.update(seen: [], now: F.hours(24 * 30))
        #expect(!o.change(for: single).isEmpty && !o.change(for: occurrence(1)).isEmpty)
        o.update(seen: [], now: F.hours(24 * 90))
        #expect(o.change(for: single).isEmpty && !o.change(for: occurrence(1)).isEmpty)
        o.update(seen: [], now: F.hours(24 * 500))
        #expect(o.change(for: occurrence(1)).isEmpty)
    }

    @Test func anEventMovedFarAheadKeepsItsEntry() {
        let start = F.hours(24 * 80)
        var o = CalendarOverrides()
        let item = CalendarEventSelection([F.event("one", at: start)], window: F.now..<F.hours(24 * 100)).items[0]
        o.apply(EventChange(importance: .high), to: item.key, start: F.hours(1), scope: .event)
        o.update(seen: [item], now: F.hours(24 * 70))
        #expect(o.change(for: item.key).importance == .high)
    }

    // MARK: File

    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("joiner-overrides-\(UUID().uuidString)/calendar-overrides.json")
    }

    @MainActor @Test func changesSurviveARelaunchAndTheFileHoldsNoTitleOrEventId() throws {
        let file = temporaryFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let key = CalendarEventKey(externalID: "jane@example.com", occurrenceDate: F.hours(1))
        ImportedEventChanges(store: JSONCalendarOverrideStore(fileURL: file))
            .apply(EventChange(importance: .high, autoJoin: true), to: key, start: F.hours(1), scope: .series)
        let reloaded = ImportedEventChanges(store: JSONCalendarOverrideStore(fileURL: file))
        #expect(reloaded.overrides.change(for: key) == EventChange(importance: .high, autoJoin: true))
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(!text.contains("jane") && !text.lowercased().contains("title"))
    }

    @MainActor @Test func anUnreadableFileIsKeptAndNeverOverwritten() throws {
        let file = temporaryFile()
        let directory = file.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try "not json".write(to: file, atomically: true, encoding: .utf8)
        let changes = ImportedEventChanges(store: JSONCalendarOverrideStore(fileURL: file))
        #expect(changes.lastError != nil)
        changes.apply(EventChange(autoJoin: true), to: occurrence(1), start: F.hours(1), scope: .event)
        #expect(changes.overrides.change(for: occurrence(1)).autoJoin == true)                  // works for this session
        #expect(try String(contentsOf: file, encoding: .utf8) == "not json")
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).contains { $0.contains("corrupt") })
    }
}
