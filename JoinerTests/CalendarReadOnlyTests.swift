import EventKit
import Foundation
import Testing
@testable import Joiner

/// The app must never change a calendar. macOS has no read-only permission, so this is enforced on the source: EventKit is used
/// in one file only (see `TestHostSafetyTests`), and that file contains no call that writes.
struct CalendarReadOnlyTests {
    private static let writingCalls = [
        ".save(", ".saveCalendar(", ".remove(", ".removeCalendar(", ".commit(", "span:", "EKEvent(", "EKCalendar(", "EKReminder(",
        "EKAlarm(", "EKRecurrenceRule(", "requestWriteOnlyAccess", "requestAccess(", "EventKitUI",
    ]

    private static func violations(in source: String) -> [String] {
        source.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in !line.hasPrefix("//") && writingCalls.contains { line.contains($0) } }
    }

    private static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theFileThatUsesEventKitContainsNoCallThatWrites() throws {
        let source = try Self.source("Joiner/Services/CalendarImport/SystemCalendarReader.swift")
        #expect(source.contains("import EventKit") && source.contains("predicateForEvents"))      // the scan looks at the right file
        #expect(Self.violations(in: source).isEmpty, "read-only: \(Self.violations(in: source))")
    }

    @Test(arguments: [
        "try store.save(event, span: .thisEvent)", "try store.remove(event, span: .futureEvents, commit: true)", "try store.commit()",
        "let e = EKEvent(eventStore: store)", "try store.saveCalendar(c, commit: true)", "try await store.requestWriteOnlyAccessToEvents()",
    ])
    func theScanCatchesWritingCalls(_ line: String) {
        #expect(Self.violations(in: "let a = 1\n    \(line)\n").count == 1)
    }

    @Test func everySystemStatusIsMapped() {
        #expect(CalendarPermission(.notDetermined) == .notDetermined && CalendarPermission(.fullAccess) == .granted)
        #expect(CalendarPermission(.writeOnly) == .addOnly && CalendarPermission(.denied) == .denied && CalendarPermission(.restricted) == .restricted)
    }

    @Test func theAppExplainsWhyItWantsAccess() {
        let text = Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") as? String ?? ""
        #expect(text.hasPrefix(AppInfo.displayName) && text.contains("only reads") && !text.contains("$("))
    }

    @Test func theSettingsButtonLeadsToTheCalendarPrivacyPane() {
        #expect(SystemCalendarReader.settingsURL.absoluteString.hasSuffix("?Privacy_Calendars"))
    }
}
