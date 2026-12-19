import Foundation

enum ServiceDetector {
    static func detect(_ url: URL) -> MeetingService {
        guard let host = url.host?.lowercased() else { return .other }
        func matches(_ domain: String) -> Bool { host == domain || host.hasSuffix("." + domain) }

        if matches("zoom.us") || matches("zoom.com") || matches("zoomgov.com") { return .zoom }
        if host == "meet.google.com" { return .meet }
        if matches("teams.microsoft.com") || matches("teams.live.com") { return .teams }
        if matches("webex.com") { return .webex }
        return .other
    }
}
