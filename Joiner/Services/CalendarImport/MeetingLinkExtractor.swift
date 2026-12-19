import Foundation

/// Finds the link that joins a meeting in an event's URL field, location or notes (in that order). Only join links of the known
/// services count: a support page, a dial-in list or any other site is not something to open when a meeting starts.
enum MeetingLinkExtractor {
    /// Enough for any invitation; keeps a huge note from costing time.
    private static let maxTextLength = 20_000

    static func link(url: URL?, location: String?, notes: String?) -> URL? {
        if let url, let link = joinLink(from: url) { return link }
        for text in [location, notes] {
            if let text, let link = urls(in: text).lazy.compactMap(joinLink).first { return link }
        }
        return nil
    }

    private static func urls(in text: String) -> [URL] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        // Some servers send the notes as HTML, where "&" in a link is written "&amp;".
        let text = String(text.prefix(maxTextLength)).replacingOccurrences(of: "&amp;", with: "&")
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url)
    }

    /// The https link to open, or nil if `url` is not a join link.
    static func joinLink(from url: URL) -> URL? {
        guard var parts = URLComponents(url: unwrapped(url), resolvingAgainstBaseURL: false),
              let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
              parts.user == nil, parts.port == nil
        else { return nil }
        parts.scheme = "https"
        guard let link = parts.url, isJoinPage(link) else { return nil }
        return link
    }

    private static func isJoinPage(_ url: URL) -> Bool {
        let path = url.path.lowercased()
        let parts = path.split(separator: "/").map(String.init)
        guard let first = parts.first else { return false }
        switch ServiceDetector.detect(url) {
        case .zoom:
            return parts.count >= 2 && (["j", "w", "s", "my"].contains(first) || (first == "wc" && parts.contains("join")))
        case .meet:
            return (first == "lookup" && parts.count == 2) || path.wholeMatch(of: /\/[a-z]{3}-[a-z]{4}-[a-z]{3}\/?/) != nil
        case .teams:
            return path.hasPrefix("/l/meetup-join/") || (first == "meet" && parts.count >= 2)
        case .webex:
            return path.hasSuffix("/j.php") || (["meet", "join", "wbxmjs"].contains(first) && parts.count >= 2)
                || (first == "webappng" && parts.contains("meeting"))
        case .other:
            return false
        }
    }

    /// Mail and calendar services wrap links in their own redirect; the real link is a parameter, so no network is needed.
    private static func unwrapped(_ url: URL) -> URL {
        guard let host = url.host?.lowercased() else { return url }
        let parameters: [String]
        if host.hasSuffix(".safelinks.protection.outlook.com") { parameters = ["url"] }
        else if host == "www.google.com", url.path == "/url" { parameters = ["q", "url"] }
        else { return url }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        for name in parameters {
            if let text = items.first(where: { $0.name == name })?.value, let inner = URL(string: text) { return inner }
        }
        return url
    }
}
