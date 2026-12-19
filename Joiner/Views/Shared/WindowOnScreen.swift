import AppKit
import SwiftUI

/// Makes sure the window hosting this view is fully on a screen: once when the window first appears and every time `expanded`
/// turns true (the Dashboard's calendar opening). It never acts on other updates, so a window the user is moving is left alone.
struct WindowOnScreen: NSViewRepresentable {
    let expanded: Bool

    final class Coordinator {
        var placedOnce = false
        var lastExpanded = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let coordinator = context.coordinator
        let opened = expanded && !coordinator.lastExpanded
        coordinator.lastExpanded = expanded
        DispatchQueue.main.async {
            guard let window = view.window, opened || !coordinator.placedOnce else { return }
            coordinator.placedOnce = true
            Self.keepOnScreen(window)
        }
    }

    @MainActor
    static func keepOnScreen(_ window: NSWindow) {
        let visibleFrames = NSScreen.screens.map(\.visibleFrame)
        guard let target = WindowFitting.screen(for: window.frame, among: visibleFrames, fallback: NSScreen.main?.visibleFrame)
        else { return }
        let fitted = WindowFitting.fitted(window.frame, in: target, minSize: window.minSize)
        if fitted != window.frame { window.setFrame(fitted, display: true, animate: false) }
    }
}
