import SwiftUI

extension MeetingService {
    var symbolName: String {
        switch self {
        case .zoom: "video.fill"
        case .meet: "video.circle.fill"
        case .teams: "person.2.fill"
        case .webex: "dot.radiowaves.left.and.right"
        case .other: "link"
        }
    }

    var displayName: String {
        switch self {
        case .zoom: "Zoom"
        case .meet: "Google Meet"
        case .teams: "Microsoft Teams"
        case .webex: "Webex"
        case .other: "Link"
        }
    }
}

struct ServiceIcon: View {
    let service: MeetingService

    var body: some View {
        Image(systemName: service.symbolName)
            .foregroundStyle(.secondary)
            .help(service.displayName)
    }
}

/// Marks an event that comes from a calendar rather than from the user's own list.
struct ImportedMark: View {
    var body: some View {
        Image(systemName: "calendar")
            .imageScale(.small)
            .help("From your calendar")
            .accessibilityLabel("From your calendar")
    }
}
