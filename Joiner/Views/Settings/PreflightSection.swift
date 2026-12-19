import SwiftUI

struct PreflightSection: View {
    let controller: AppController
    @State private var restoreMessage: String?
    @State private var isRestoring = false
    private var settings: AppSettings { controller.settings }

    var body: some View {
        Section("Pre-flight (microphone)") {
            Picker("Pre-flight for new meetings", selection: Binding(
                get: { settings.preflightDefault }, set: { settings.setPreflightDefault($0) })) {
                ForEach(PreflightDefault.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .accessibilityIdentifier("settings.preflightDefault")
            .accessibilityValue(settings.preflightDefault.rawValue)
            Text(settings.preflightDefault.help)
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("settings.preflightDefault.help")
            LabeledContent("Mute shortcut") {
                Text(controller.shortcutDisplay).monospaced().accessibilityIdentifier("settings.shortcut")
            }
            Text("Active only during a pre-flight session. To change it, see the README.")
                .font(.caption).foregroundStyle(.secondary)
            Button(isRestoring ? "Restoring…" : "Restore microphone now") {
                isRestoring = true
                restoreMessage = nil
                controller.restoreMicrophoneNow { message in
                    restoreMessage = message
                    isRestoring = false
                }
            }
            .disabled(isRestoring)
            .accessibilityIdentifier("settings.restoreMic")
            if let restoreMessage {
                Text(restoreMessage).font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("settings.restoreMic.message")
            }
        }
    }
}
