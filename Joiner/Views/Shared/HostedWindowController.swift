import AppKit
import SwiftUI

/// One reusable, fixed-size window hosting a SwiftUI view (Settings, Welcome). Created on first use, brought to the front on
/// every later use. Owned by `AppController`, so every entry point (popover, Dashboard toolbar, Cmd+,) opens the same window,
/// and it works the same in an accessory (menu bar only) app and in UI-test mode.
///
/// The content has a FIXED size, so the window never has to follow its content's intrinsic size (the layout loop described in
/// CLAUDE.md "Floating panels" cannot happen).
@MainActor
final class HostedWindowController {
    private(set) var window: NSWindow?
    private let identifier: String
    private let title: String
    private let size: NSSize
    private let content: () -> AnyView
    /// Called when the user closes the window (red button, Cmd+W) and when `close()` is used.
    var onClose: (() -> Void)?

    init(identifier: String, title: String, size: NSSize, content: @escaping () -> AnyView) {
        self.identifier = identifier
        self.title = title
        self.size = size
        self.content = content
    }

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        #if DEBUG
        if UITestMode.isActive { UITestMode.place(window, size: size) }
        #endif
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()      // a menu bar app may be refused activation: the window must still appear
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() { window?.close() }

    private func makeWindow() -> NSWindow {
        let host = NSHostingController(rootView: content())
        let window = NSWindow(contentViewController: host)
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.setContentSize(size)
        window.setAccessibilityIdentifier(identifier)
        window.center()
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onClose?() }
        }
        return window
    }
}
