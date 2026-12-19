import SwiftUI

struct CalendarsSection: View {
    @Bindable var model: CalendarsModel

    var body: some View {
        Section("Calendars") {
            Text(model.statusText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings.calendars.status")
                .accessibilityValue(model.statusKey)
            if model.showsAllow {
                Button("Allow calendar access") { Task { await model.allow() } }
                    .disabled(model.isAsking)
                    .accessibilityIdentifier("settings.calendars.allow")
            }
            if model.showsOpenSystemSettings {
                Button("Open Calendar privacy settings") { model.openSystemSettings() }
                    .accessibilityIdentifier("settings.calendars.openSystemSettings")
            }
            if model.showsChoices {
                ForEach(model.calendars) { calendar in
                    Toggle(isOn: Binding(get: { model.isChosen(calendar) }, set: { model.setChosen($0, calendar) })) {
                        Text(calendar.title)
                        if !calendar.account.isEmpty { Text(calendar.account) }
                    }
                    .accessibilityIdentifier("settings.calendar.\(calendar.id)")
                }
                Toggle(isOn: $model.remindWithoutLink) {
                    Text("Remind for events without a link")
                    Text("Events with a meeting link always get a reminder 5 minutes before, unless you change their importance.")
                }
                .accessibilityIdentifier("settings.remindWithoutLink")
            }
            if let error = model.errorText {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
    }
}
