import SwiftUI

/// "Today's meetings": every meeting of today, past ones in the secondary color, the one in progress highlighted.
struct TodaySection: View {
    let viewModel: MeetingsViewModel
    let now: Date
    let onSelect: (Occurrence) -> Void

    var body: some View {
        let occurrences = DashboardAgenda.today(in: viewModel, now: now)
        AgendaSection(title: "Today's meetings", identifier: "today.section") {
            if occurrences.isEmpty {
                AgendaEmptyText(text: "No meetings today", identifier: "today.empty")
            } else {
                ForEach(Array(occurrences.enumerated()), id: \.element.id) { index, occurrence in
                    if let meeting = viewModel.meeting(for: occurrence) {
                        if index > 0 { AgendaSeparator() }
                        AgendaRow(occurrence: occurrence, meeting: meeting, isImported: viewModel.imported(for: occurrence) != nil,
                                  now: now, calendar: viewModel.calendar, style: .full) { onSelect(occurrence) }
                    }
                }
            }
        }
    }
}
