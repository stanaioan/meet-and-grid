import SwiftUI

struct WelcomeAboutStep: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(AppInfo.displayName) lives in the menu bar and keeps your meetings one click away.")
                .accessibilityIdentifier("welcome.about.intro")
            bullet("calendar", "See today's and this week's meetings from the menu bar icon, and plan them in the Dashboard.")
            bullet("bell", "Get a reminder before each meeting starts.")
            bullet("arrow.right.circle", "Optionally join automatically: a short countdown appears first, and you can cancel it.")
            bullet("mic.slash", "Pre-flight can mute your microphone before you join and always restores it afterwards.")
            bullet("lock", "Everything stays on this Mac: no accounts, no sync.")
        }
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(.tint)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct WelcomeNotificationsStep: View {
    let model: NotificationPermissionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(AppInfo.displayName) shows a notification shortly before each meeting. macOS asks for your permission "
                 + "first. Nothing is asked until you press the button below.")
                .fixedSize(horizontal: false, vertical: true)
            Text(model.statusText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityIdentifier("welcome.notifications.status")
                .accessibilityValue(model.statusKey)
            if model.showsAllow {
                Button("Allow notifications") { Task { await model.requestIfNeeded() } }
                    .accessibilityIdentifier("welcome.notifications.allow")
                Text("You can skip this and decide later in Settings.").font(.caption).foregroundStyle(.secondary)
            }
            if model.showsOpenSystemSettings {
                Button("Open Notification settings") { model.openSystemSettings() }
                    .accessibilityIdentifier("welcome.notifications.openSystemSettings")
            }
        }
    }
}

struct WelcomeLaunchAtLoginStep: View {
    let model: LoginItemModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("If you like, \(AppInfo.displayName) can start by itself when you log in, so your reminders are always on. "
                 + "This is optional and off unless you turn it on.")
                .fixedSize(horizontal: false, vertical: true)
            Toggle("Launch at login", isOn: Binding(get: { model.isOn }, set: { model.setOn($0) }))
                .accessibilityIdentifier("welcome.launchAtLogin")
            Text(model.explanation)
                .font(.caption)
                .foregroundStyle(model.errorMessage == nil ? Color.secondary : Color.red)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("welcome.launchAtLogin.explanation")
            if model.needsApproval {
                Button("Open Login Items settings") { model.openSystemSettings() }
                    .accessibilityIdentifier("welcome.launchAtLogin.openSystemSettings")
            }
            Text("Everything here can be changed later in Settings (the gear in the Dashboard, or Settings… in the menu bar popover).")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
