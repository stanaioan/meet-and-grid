import SwiftUI

struct LaunchAtLoginSection: View {
    let model: LoginItemModel

    var body: some View {
        Section("General") {
            Toggle("Launch at login", isOn: Binding(get: { model.isOn }, set: { model.setOn($0) }))
                .accessibilityIdentifier("settings.launchAtLogin")
            Text(model.explanation)
                .font(.caption)
                .foregroundStyle(model.errorMessage == nil ? Color.secondary : Color.red)
                .accessibilityIdentifier("settings.launchAtLogin.explanation")
            if model.needsApproval {
                Button("Open Login Items settings") { model.openSystemSettings() }
                    .accessibilityIdentifier("settings.launchAtLogin.openSystemSettings")
            }
        }
    }
}
