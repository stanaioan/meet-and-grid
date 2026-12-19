import AppKit

@MainActor
protocol LinkOpening: AnyObject {
    func open(_ url: URL)
}

@MainActor
final class WorkspaceLinkOpener: LinkOpening {
    init() {
        #if DEBUG
        TestHost.forbid("the real URL opener")
        #endif
    }

    func open(_ url: URL) { SystemURL.open(url) }
}

/// The only call that asks macOS to open a URL (meeting links and System Settings panes).
enum SystemURL {
    @MainActor
    static func open(_ url: URL) {
        #if DEBUG
        TestHost.forbid("the real URL opener")
        #endif
        NSWorkspace.shared.open(url)
    }
}
