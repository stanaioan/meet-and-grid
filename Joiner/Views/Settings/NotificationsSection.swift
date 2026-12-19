import SwiftUI

struct NotificationsSection: View {
    let model: NotificationPermissionModel

    var body: some View {
        Section("Notifications") {
            Text(model.statusText)
                .accessibilityIdentifier("settings.notifications.status")
                .accessibilityValue(model.statusKey)
            if model.showsAllow {
                Button("Allow notifications") { Task { await model.requestIfNeeded() } }
                    .accessibilityIdentifier("settings.notifications.allow")
            }
            if model.showsOpenSystemSettings {
                Button("Open Notification settings") { model.openSystemSettings() }
                    .accessibilityIdentifier("settings.notifications.openSystemSettings")
            }
        }
    }
}
