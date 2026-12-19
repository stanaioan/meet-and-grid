import AppKit
import SwiftUI

/// Quit handling: Cmd+Q, the Quit button and an Apple Event quit all end up in `applicationShouldTerminate`.
/// If Joiner holds the microphone (or any record exists), the app waits, without blocking the main thread,
/// for the worker to restore it, then exits. A time limit guarantees the app can always quit.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var controller: AppController?
    #if DEBUG
    private var uiTestWindow: NSWindow?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        defer { Self.controller?.showWelcomeIfNeeded() }   // after the Dashboard exists in UI-test mode
        #if DEBUG
        if UITestMode.isActive {
            // UI tests drive a normal windowed app: an accessory (menu bar only) app is awkward for XCUITest.
            NSApp.setActivationPolicy(.regular)
            if let controller = Self.controller {
                // The real Dashboard is a Window scene that only opens on demand; tests host the same DashboardView
                // in a plain window, placed so it is visible whatever display/Space the run started from.
                uiTestWindow = UITestMode.presentDashboard(controller)
            }
            NSApp.activate(ignoringOtherApps: true)
        }
        #endif
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let controller = Self.controller, controller.needsRestoreBeforeQuit else { return .terminateNow }
        controller.prepareForQuit { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
}
