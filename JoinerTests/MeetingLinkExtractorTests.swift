import Foundation
import Testing
@testable import Joiner

struct MeetingLinkExtractorTests {
    private func inNotes(_ notes: String) -> String? { MeetingLinkExtractor.link(url: nil, location: nil, notes: notes)?.absoluteString }

    @Test(arguments: [
        "https://meet.google.com/abc-defg-hij", "https://meet.google.com/lookup/team-sync",
        "https://zoom.us/j/123456789", "https://acme.zoom.us/j/123456789?pwd=a1B2", "https://acme.zoom.us/my/jane.doe", "https://zoom.us/w/99",
        "https://teams.microsoft.com/l/meetup-join/19%3ameeting_x%40thread.v2/0?context=%7b%22Tid%22%3a%221%22%7d",
        "https://teams.microsoft.com/meet/2345678?p=abc", "https://teams.live.com/meet/9345",
        "https://acme.webex.com/acme/j.php?MTID=m1234", "https://acme.webex.com/meet/jane", "https://acme.webex.com/join/jane",
    ])
    func joinLinksAreRecognisedUnchanged(_ link: String) {
        #expect(inNotes("Join here: \(link) see you") == link)
        #expect(MeetingLinkExtractor.link(url: URL(string: link), location: nil, notes: nil)?.absoluteString == link)
        #expect(MeetingLinkExtractor.link(url: nil, location: link, notes: nil)?.absoluteString == link)
    }

    @Test(arguments: [
        "https://support.zoom.us/hc/en-us", "https://zoom.us/u/abcdef", "https://zoom.us/download", "https://zoom.us/meeting/register/x",
        "https://meet.google.com", "https://meet.google.com/tel/abc-defg-hij", "https://teams.microsoft.com/meetingOptions/?organizerId=1",
        "https://help.webex.com/en-us/article/1", "https://acme.webex.com/acme/globalcallin.php?MTID=m1",
        "https://example.com/j/123", "https://zoom.us.evil.com/j/123", "https://evilzoom.us/j/123", "https://zoom.us@evil.com/j/123",
        "https://zoom.us:8443/j/123", "https://calendar.google.com/event?eid=1", "ftp://zoom.us/j/123",
    ])
    func otherPagesAreNotJoinLinks(_ link: String) {
        #expect(inNotes("See \(link) for details") == nil)
        #expect(MeetingLinkExtractor.link(url: URL(string: link), location: nil, notes: nil) == nil)
    }

    @Test func theUrlFieldWinsThenLocationThenNotes() {
        let a = "https://zoom.us/j/1", b = "https://zoom.us/j/2", c = "https://zoom.us/j/3"
        #expect(MeetingLinkExtractor.link(url: URL(string: a), location: b, notes: c)?.absoluteString == a)
        #expect(MeetingLinkExtractor.link(url: URL(string: "https://example.com/agenda"), location: b, notes: c)?.absoluteString == b)
        #expect(MeetingLinkExtractor.link(url: nil, location: "Room 4", notes: c)?.absoluteString == c)
        #expect(MeetingLinkExtractor.link(url: nil, location: nil, notes: nil) == nil)
    }

    @Test func theJoinLinkIsFoundAfterOtherLinksInLongNotes() {
        let notes = """
        Agenda: https://docs.google.com/document/d/1
        Need help? https://support.zoom.us
        Join Zoom Meeting
        <https://acme.zoom.us/j/987654321?pwd=Q1w2>
        Find your local number: https://acme.zoom.us/u/kd9
        """
        #expect(inNotes(notes) == "https://acme.zoom.us/j/987654321?pwd=Q1w2")
    }

    @Test func htmlNotesAndPlainAddressesWork() {
        #expect(inNotes(#"<a href="https://acme.zoom.us/j/1?a=b&amp;pwd=c">Join</a>"#) == "https://acme.zoom.us/j/1?a=b&pwd=c")
        #expect(inNotes("zoom.us/j/55") == "https://zoom.us/j/55")                     // always opened over https
        #expect(inNotes("http://zoom.us/j/55") == "https://zoom.us/j/55")
    }

    @Test func linksWrappedByOutlookOrGoogleAreUnwrapped() {
        #expect(inNotes("https://eur01.safelinks.protection.outlook.com/?url=https%3A%2F%2Fteams.microsoft.com%2Fl%2Fmeetup-join%2F19&data=05")
                == "https://teams.microsoft.com/l/meetup-join/19")
        #expect(inNotes("https://www.google.com/url?q=https://zoom.us/j/77&sa=D") == "https://zoom.us/j/77")
        #expect(inNotes("https://eur01.safelinks.protection.outlook.com/?url=https%3A%2F%2Fevil.example%2Fj%2F1") == nil)
    }
}
