import SwiftUI

struct MeetingEditorSheet: View {
    let viewModel: MeetingsViewModel
    /// The occurrence being edited, or nil when creating.
    let occurrence: Occurrence?
    @State private var draft: MeetingDraft
    @State private var confirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    private let isNew: Bool

    init(viewModel: MeetingsViewModel, target: EditorTarget, preflightDefault: PreflightDefault = .followAutoJoin) {
        self.viewModel = viewModel
        switch target {
        case .new(let start):
            _draft = State(initialValue: MeetingDraft(newMeetingAt: start, preflightDefault: preflightDefault))
            occurrence = nil
            isNew = true
        case .existing(let o):
            let meeting = viewModel.meeting(for: o)
            _draft = State(initialValue: meeting.map(MeetingDraft.init) ?? MeetingDraft(newMeetingAt: o.start))
            occurrence = o
            isNew = meeting == nil
        }
    }

    private var isRecurring: Bool { draft.recurrenceKind != .none }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Title", text: $draft.title)
                    .accessibilityIdentifier("editor.title")
                DatePicker("Starts", selection: $draft.start)
                    .accessibilityValue(AccessibilityText.dateTime(draft.start, calendar: draft.calendar))
                    .accessibilityIdentifier("editor.start")
                durationSection
                TextField("Link", text: $draft.linkText, prompt: Text("https://…"))
                    .accessibilityIdentifier("editor.link")
                if !draft.isLinkValid {
                    Text("Enter a valid http(s) link.").font(.caption).foregroundStyle(.red)
                }
                Picker("Repeat", selection: $draft.recurrenceKind) {
                    ForEach(MeetingDraft.RecurrenceKind.allCases) { Text($0.rawValue).tag($0) }
                }
                if draft.recurrenceKind == .weekly { weekdayPicker }
                Picker("Importance", selection: $draft.importance) {
                    ForEach(Importance.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Auto-join", isOn: $draft.autoJoin)
                    .accessibilityIdentifier("editor.autoJoin")
                Toggle("Pre-flight (mute microphone)", isOn: Binding(
                    get: { draft.preflight }, set: { draft.setPreflight($0) }))
                    .accessibilityIdentifier("editor.preflight")
                if draft.autoJoin && draft.link == nil {
                    Text("Auto-join needs a valid meeting link.").font(.caption).foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            Divider()
            buttons
        }
        .frame(width: 440)
        .confirmationDialog(
            isRecurring ? "Delete entire series?" : "Delete this meeting?",
            isPresented: $confirmingDelete, titleVisibility: .visible
        ) {
            Button(isRecurring ? "Delete Series" : "Delete", role: .destructive) {
                viewModel.delete(id: draft.id)
                dismiss()
            }
        }
    }

    private var weekdayPicker: some View {
        HStack {
            ForEach(Weekday.allCases, id: \.self) { day in
                Toggle(symbol(day), isOn: Binding(
                    get: { draft.weekdays.contains(day) },
                    set: { on in
                        if on { draft.weekdays.insert(day) } else { draft.weekdays.remove(day) }
                    }))
                .toggleStyle(.button)
            }
        }
        .help("No days selected repeats on the start date's weekday.")
    }

    private var buttons: some View {
        HStack {
            if !isNew {
                Button("Delete", role: .destructive) { confirmingDelete = true }
                    .accessibilityIdentifier("editor.delete")
                if isRecurring, let occurrence {
                    Button("Skip This Occurrence") {
                        viewModel.skip(occurrence)
                        dismiss()
                    }
                }
            }
            Spacer()
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("editor.cancel")
            Button(isNew ? "Add" : "Save") {
                let meeting = draft.makeMeeting()
                if isNew { viewModel.add(meeting) } else { viewModel.update(meeting) }
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!draft.isValid)
            .accessibilityIdentifier("editor.save")
        }
        .padding(12)
    }

    /// Presets, any whole number of minutes (1-720) with a 5-minute stepper, and an "Ends at" picker kept in sync.
    @ViewBuilder
    private var durationSection: some View {
        LabeledContent("Duration") {
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(MeetingLimits.durationPresets, id: \.self) { minutes in
                        let selected = draft.durationError == nil && draft.durationMinutes == minutes
                        DurationChip(minutes: minutes, selected: selected) { draft.setDuration(minutes) }
                    }
                }
                HStack(spacing: 4) {
                    TextField("Minutes", text: $draft.durationText)
                        .labelsHidden()                                // inside a Form the title would be drawn as a wrapped label
                        .multilineTextAlignment(.trailing)
                        .frame(width: 60)
                        .accessibilityLabel("Duration in minutes")
                        .accessibilityIdentifier("editor.duration.field")
                    Text("min").foregroundStyle(.secondary)
                    Stepper(
                        "Duration",
                        onIncrement: draft.canIncrementDuration ? { draft.stepDuration(by: MeetingLimits.durationStep) } : nil,
                        onDecrement: draft.canDecrementDuration ? { draft.stepDuration(by: -MeetingLimits.durationStep) } : nil)
                        .labelsHidden()
                        .accessibilityIdentifier("editor.duration.stepper")
                }
            }
        }
        if let error = draft.durationError {
            Text(error).font(.caption).foregroundStyle(.red)
                .accessibilityIdentifier("editor.duration.error")
        }
        DatePicker("Ends at", selection: Binding(
            get: { draft.end }, set: { draft.setEnd(timeOf: $0) }), displayedComponents: .hourAndMinute)
            .accessibilityValue(AccessibilityText.time(draft.end, calendar: draft.calendar))
            .accessibilityIdentifier("editor.end")
        if draft.endsOnNextDay {
            Text("Ends the next day: the meeting continues past midnight.")
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("editor.endsNextDay")
        }
    }

    private func symbol(_ day: Weekday) -> String {
        Calendar.current.veryShortStandaloneWeekdaySymbols[day.rawValue - 1]
    }
}

/// A quick-pick duration button; the current one is filled.
private struct DurationChip: View {
    let minutes: Int
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Group {
            if selected {
                Button("\(minutes)", action: action).buttonStyle(.borderedProminent)
            } else {
                Button("\(minutes)", action: action).buttonStyle(.bordered)
            }
        }
        .controlSize(.small)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor, lineWidth: selected ? 1.5 : 0))
        .accessibilityLabel("\(minutes) minutes")
        .accessibilityValue(selected ? "selected" : "not selected")     // not only the outline: tests (and VoiceOver) read this
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("editor.duration.chip.\(minutes)")
    }
}
