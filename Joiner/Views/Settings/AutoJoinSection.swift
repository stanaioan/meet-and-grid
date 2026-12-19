import SwiftUI

struct AutoJoinSection: View {
    let settings: AppSettings

    var body: some View {
        Section("Auto-join") {
            Picker("Show the countdown for", selection: Binding(
                get: { settings.countdownLeadSeconds }, set: { settings.setCountdownLead($0) })) {
                ForEach(AutoJoinConfig.countdownOptions, id: \.self) { Text("\($0) seconds").tag($0) }
            }
            .accessibilityIdentifier("settings.countdown")
            .accessibilityValue("\(settings.countdownLeadSeconds)")
            Picker("Still join after waking up late, up to", selection: Binding(
                get: { settings.lateWakeGraceSeconds }, set: { settings.setLateWakeGrace($0) })) {
                ForEach(AutoJoinConfig.graceOptions, id: \.self) { Text("\($0) seconds").tag($0) }
            }
            .accessibilityIdentifier("settings.grace")
            .accessibilityValue("\(settings.lateWakeGraceSeconds)")
            Text("A change applies to the next meeting, never to a countdown that is already running.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
