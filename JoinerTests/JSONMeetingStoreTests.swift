import Foundation
import Testing
@testable import Joiner

struct JSONMeetingStoreTests {
    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("meetings.json")
    }

    @Test func loadMissingFileIsEmpty() throws {
        #expect(try JSONMeetingStore(fileURL: tempURL()).load().isEmpty)
    }

    @Test func roundTrips() throws {
        let store = JSONMeetingStore(fileURL: tempURL())
        let m = Meeting(
            title: "Standup", start: Date(timeIntervalSince1970: 1_700_000_000),
            durationMinutes: 15, link: URL(string: "https://zoom.us/j/1"),
            importance: .high, autoJoin: true,
            recurrence: .weekly([.monday, .friday]),
            skippedDates: [CalendarDay(year: 2026, month: 1, day: 5)])
        try store.save([m])
        #expect(try store.load() == [m])
    }
}

struct MeetingFileSafetyTests {
    private func tempDir() -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private func meeting(_ title: String) -> Meeting {
        Meeting(title: title, start: Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test func refusesToReplaceMeetingsWithAnEmptyListUnlessExplicit() throws {
        let url = tempDir().appendingPathComponent("meetings.json")
        let store = JSONMeetingStore(fileURL: url)
        try store.save([meeting("keep me")])
        #expect(throws: MeetingStoreError.self) { try store.save([]) }
        #expect(try store.load().map(\.title) == ["keep me"])
        try store.save([], allowEmpty: true)                       // an explicit delete may empty it
        #expect(try store.load().isEmpty)
    }

    @Test func emptyOverEmptyIsFine() throws {
        let store = JSONMeetingStore(fileURL: tempDir().appendingPathComponent("meetings.json"))
        try store.save([])
        try store.save([])
        #expect(try store.load().isEmpty)
    }

    @Test func keepsARollingBackupOfTheLastNonEmptyFile() throws {
        let url = tempDir().appendingPathComponent("meetings.json")
        let store = JSONMeetingStore(fileURL: url)
        try store.save([meeting("one")])
        try store.save([meeting("one"), meeting("two")])
        try store.save([], allowEmpty: true)
        let backup = JSONMeetingStore(fileURL: url.appendingPathExtension("bak"))
        #expect(try backup.load().map(\.title).sorted() == ["one", "two"])
    }

    @Test func unreadableFileIsQuarantinedAndLoadThrows() throws {
        let dir = tempDir()
        let url = dir.appendingPathComponent("meetings.json")
        try Data("{ not json".utf8).write(to: url)
        let store = JSONMeetingStore(fileURL: url)
        #expect(throws: (any Error).self) { try store.load() }
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(names.contains { $0.hasPrefix("meetings.corrupt-") })
        #expect(FileManager.default.fileExists(atPath: url.path))   // the original is not deleted
    }

    @MainActor
    @Test func failedLoadNeverLeadsToOverwritingTheFile() throws {
        let url = tempDir().appendingPathComponent("meetings.json")
        let original = Data("{ not json".utf8)
        try original.write(to: url)
        let vm = MeetingsViewModel(store: JSONMeetingStore(fileURL: url))
        #expect(vm.persistenceBlocked && vm.lastError != nil)
        vm.add(meeting("new"))                                      // a later mutation must not clobber the file
        #expect(try Data(contentsOf: url) == original)
    }

    @MainActor
    @Test func deletingAnUnknownMeetingWritesNothing() throws {
        let url = tempDir().appendingPathComponent("meetings.json")
        let store = JSONMeetingStore(fileURL: url)
        try store.save([meeting("keep")])
        let before = try Data(contentsOf: url)
        let vm = MeetingsViewModel(store: store)
        vm.delete(id: UUID())
        #expect(try Data(contentsOf: url) == before)
    }

    @MainActor
    @Test func deletingTheLastMeetingExplicitlyIsAllowed() throws {
        let url = tempDir().appendingPathComponent("meetings.json")
        let store = JSONMeetingStore(fileURL: url)
        let m = meeting("only")
        try store.save([m])
        let vm = MeetingsViewModel(store: store)
        vm.delete(id: m.id)
        #expect(try store.load().isEmpty && vm.lastError == nil)
    }
}
