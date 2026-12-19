import SwiftUI

/// The Settings window. Each section lives in its own file; the logic they show (login item, notification permission,
/// diagnostics, timings) lives in models and is unit-tested there.
struct SettingsView: View {
    static let size = NSSize(width: 540, height: 680)
    let controller: AppController

    var body: some View {
        Form {
            LaunchAtLoginSection(model: controller.loginItem)
            NotificationsSection(model: controller.notificationPermission)    // high up: the status that may need action
            CalendarsSection(model: controller.calendars)
            AutoJoinSection(settings: controller.settings)
            PreflightSection(controller: controller)
            AppearanceSection(appearance: controller.appearance)
            AboutSection(controller: controller)
        }
        .formStyle(.grouped)
        .frame(width: Self.size.width, height: Self.size.height)
        .themed(controller.appearance)
        .task {
            controller.loginItem.refresh()
            await controller.notificationPermission.refresh()
            controller.diagnostics.refreshSize()
            await controller.calendars.refresh()
        }
        // The user may change these in System Settings and come back.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            controller.loginItem.refresh()
            Task {
                await controller.notificationPermission.refresh()
                await controller.calendars.refresh()
            }
        }
    }
}
