import SwiftUI

/// What the user clicked: an imported event and the occurrence shown for it, kept as they were when the sheet opened.
struct ImportedEventTarget: Identifiable {
    let imported: ImportedMeeting
    let occurrence: Occurrence
    var id: String { occurrence.id }
}

/// Editor for an imported event. Title, time and link come from the calendar and can't be changed here; importance, auto-join and
/// pre-flight belong to this app.
struct ImportedEventSheet: View {
    let target: ImportedEventTarget
    let remindsWithoutLink: Bool
    let onSave: (ImportedEventDraft) -> Void
    @State private var draft: ImportedEventDraft
    @Environment(\.dismiss) private var dismiss

    init(target: ImportedEventTarget, preflightDefault: PreflightDefault, remindsWithoutLink: Bool, onSave: @escaping (ImportedEventDraft) -> Void) {
        self.target = target
        self.remindsWithoutLink = remindsWithoutLink
        self.onSave = onSave
        _draft = State(initialValue: ImportedEventDraft(target.imported, preflightDefault: preflightDefault))
    }

    private var meeting: Meeting { target.imported.meeting }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    LabeledContent("Title") { Text(meeting.title).accessibilityIdentifier("imported.title") }
                    LabeledContent("Time") { Text(timeText).accessibilityIdentifier("imported.time") }
                    LabeledContent("Link") {
                        Text(meeting.link == nil ? "No meeting link" : meeting.service.displayName)
                            .help(meeting.link?.absoluteString ?? "")
                            .accessibilityIdentifier("imported.link")
                    }
                } footer: {
                    Text("From your calendar. To change these, use your calendar app.").font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    Picker("Importance", selection: $draft.importance) {
                        ForEach(Importance.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("imported.importance")
                    if draft.hasLink {
                        Toggle("Auto-join", isOn: $draft.autoJoin)
                            .accessibilityIdentifier("imported.autoJoin")
                        Toggle("Pre-flight (mute microphone)", isOn: Binding(get: { draft.preflight }, set: { draft.setPreflight($0) }))
                            .accessibilityIdentifier("imported.preflight")
                    } else {
                        note(remindsWithoutLink
                             ? "Without a meeting link there is nothing to join."
                             : "Without a meeting link there is nothing to join, and no reminder. To get reminders for such events, turn them on in Settings > Calendars.",
                             id: "imported.noLink")
                    }
                }
                if draft.key.isRecurring {
                    Section {
                        Picker("Apply to", selection: $draft.scope) {
                            ForEach(ChangeScope.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.radioGroup)
                        .accessibilityIdentifier("imported.scope")
                        if target.imported.hasOwnChanges, draft.scope == .series {
                            note("This event also has settings of its own. Only what you change now is applied to the whole series.", id: "imported.ownChanges")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("imported.cancel")
                Button("Save") {
                    onSave(draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("imported.save")
            }
            .padding(12)
        }
        .frame(width: 440)
    }

    private func note(_ text: String, id: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(id)
    }

    private var timeText: String {
        let o = target.occurrence
        return o.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) + ", "
            + (o.start..<max(o.end, o.start)).formatted(date: .omitted, time: .shortened)
    }
}
