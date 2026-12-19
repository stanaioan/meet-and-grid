import SwiftUI

/// "Today" and "This week" in the popover. A busy calendar can fill a whole week, so the lists scroll beyond a fixed height: Restore
/// microphone and Quit below them must always stay on screen.
struct MeetingListsView: View {
    static let maxHeight: CGFloat = 440
    let viewModel: MeetingsViewModel
    let now: Date
    let onJoin: (Meeting, Occurrence) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                section("Today", occurrences: viewModel.occurrences(onDayOf: now), showDay: false)
                section("This week", occurrences: viewModel.occurrencesLaterInWeek(of: now), showDay: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: Self.maxHeight)
        .fixedSize(horizontal: false, vertical: true)       // as tall as its content, up to the limit
    }

    @ViewBuilder
    private func section(_ title: String, occurrences: [Occurrence], showDay: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            if occurrences.isEmpty {
                Text("No meetings").foregroundStyle(.secondary).font(.callout)
            } else {
                ForEach(occurrences) { occurrence in
                    if let meeting = viewModel.meeting(for: occurrence) {
                        MeetingRow(occurrence: occurrence, meeting: meeting, now: now, showDay: showDay,
                                   isImported: viewModel.imported(for: occurrence) != nil) { onJoin(meeting, occurrence) }
                    }
                }
            }
        }
    }
}
