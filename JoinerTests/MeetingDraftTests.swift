import Foundation
import Testing
@testable import Joiner

struct MeetingDraftTests {
    @Test func validation() {
        var d = MeetingDraft(newMeetingAt: .now)
        #expect(!d.isValid)
        d.title = "  Standup "
        #expect(d.isValid)
        d.linkText = "not a url with spaces"
        #expect(!d.isValid)
        d.linkText = "zoom.us/j/123"
        #expect(d.isValid)
        #expect(d.link?.absoluteString == "https://zoom.us/j/123")
        d.linkText = "ftp://x.com/a"
        #expect(!d.isLinkValid)
    }

    @Test func autoJoinRequiresLinkAndIsKept() {
        var d = MeetingDraft(newMeetingAt: .now)
        d.title = "  Standup "
        d.autoJoin = true
        #expect(!d.isValid)                       // no link yet: can't save with auto-join on
        d.linkText = "https://meet.google.com/abc"
        #expect(d.isValid)
        let m = d.makeMeeting()
        #expect(m.title == "Standup")
        #expect(m.autoJoin)
        #expect(m.service == .meet)
    }

    @Test func roundTripsRecurrenceAndSkips() {
        let day = CalendarDay(year: 2026, month: 3, day: 3)
        let m = Meeting(title: "a", start: .now, recurrence: .weekly([.tuesday]), skippedDates: [day])
        #expect(MeetingDraft(m).makeMeeting() == m)
    }
}

struct MeetingPreflightTests {
    private let oldJSON = """
    [{"id":"11111111-1111-1111-1111-111111111111","title":"Old","start":"2026-03-10T09:00:00Z",
      "durationMinutes":30,"link":"https://zoom.us/j/1","importance":"high","autoJoin":%AUTO%,
      "recurrence":{"none":{}},"skippedDates":[]}]
    """

    private func decode(_ json: String) throws -> [Meeting] {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode([Meeting].self, from: Data(json.utf8))
    }

    @Test func oldJSONWithoutPreflightLoadsAndFollowsAutoJoin() throws {
        let on = try decode(oldJSON.replacingOccurrences(of: "%AUTO%", with: "true"))
        #expect(on[0].autoJoin && on[0].preflight)
        let off = try decode(oldJSON.replacingOccurrences(of: "%AUTO%", with: "false"))
        #expect(!off[0].autoJoin && !off[0].preflight)
    }

    @Test func oldJSONWithoutSkippedDatesOrLinkLoads() throws {
        let json = """
        [{"id":"11111111-1111-1111-1111-111111111111","title":"Old","start":"2026-03-10T09:00:00Z",
          "durationMinutes":30,"importance":"low","autoJoin":false,"recurrence":{"daily":{}}}]
        """
        let m = try decode(json)[0]
        #expect(m.link == nil && m.skippedDates.isEmpty && m.recurrence == .daily)
    }

    @Test func explicitPreflightIsKeptThroughEncodeDecode() throws {
        let m = Meeting(title: "a", start: Date(timeIntervalSince1970: 1_700_000_000),
                        link: URL(string: "https://zoom.us/j/1"), autoJoin: true, preflight: false)
        #expect(m.preflight == false)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let back = try d.decode(Meeting.self, from: try e.encode(m))
        #expect(back == m && back.autoJoin && !back.preflight)
    }

    @Test func preflightDefaultsToAutoJoin() {
        #expect(Meeting(title: "a", start: .now, autoJoin: true).preflight)
        #expect(!Meeting(title: "a", start: .now, autoJoin: false).preflight)
    }

    @Test func draftPreflightFollowsAutoJoinUntilTouched() {
        var d = MeetingDraft(newMeetingAt: .now)
        d.autoJoin = true
        #expect(d.preflight)
        d.autoJoin = false
        #expect(!d.preflight)
        d.autoJoin = true
        d.setPreflight(false)          // user decision wins from now on
        d.autoJoin = false
        d.autoJoin = true
        #expect(!d.preflight)
    }

    @Test func existingMeetingKeepsItsPreflight() {
        let m = Meeting(title: "a", start: .now, link: URL(string: "https://zoom.us/j/1"),
                        autoJoin: true, preflight: false)
        var d = MeetingDraft(m)
        d.autoJoin = false
        d.autoJoin = true
        #expect(!d.preflight)
        #expect(d.makeMeeting().preflight == false)
    }
}
