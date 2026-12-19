import Foundation
import Testing
@testable import Joiner

struct ServiceDetectorTests {
    @Test(arguments: [
        ("https://us02web.zoom.us/j/123456?pwd=abc", MeetingService.zoom),
        ("https://zoom.us/j/1", .zoom),
        ("https://meet.google.com/abc-defg-hij", .meet),
        ("https://teams.microsoft.com/l/meetup-join/xyz", .teams),
        ("https://acme.webex.com/meet/jane", .webex),
        ("https://example.com/call", .other),
        ("https://notzoom.us/j/1", .other),
        ("https://evil.com/zoom.us", .other),
        ("https://MEET.GOOGLE.COM/abc", .meet),
    ])
    func detects(urlString: String, expected: MeetingService) throws {
        let url = try #require(URL(string: urlString))
        #expect(ServiceDetector.detect(url) == expected)
    }

    @Test func meetingServiceIsDerivedFromLink() {
        let m = Meeting(title: "x", start: .now, link: URL(string: "https://meet.google.com/a"))
        #expect(m.service == .meet)
        #expect(Meeting(title: "y", start: .now).service == .other)
    }
}
