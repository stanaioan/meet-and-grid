import SwiftUI

/// Top-left of the Dashboard: a greeting by time of day (no name), the meeting in progress or the next one with a live countdown,
/// Join, and the pre-flight status. Colors: the greeting-card color of the theme; text switches automatically to stay readable.
struct GreetingCard: View {
    let viewModel: MeetingsViewModel
    let session: PreflightSession
    let onJoin: (Meeting, Occurrence) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        // Every second: the countdown shows seconds in the last hour (the clock is injectable; tests freeze it).
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = viewModel.clock.now
            let next = NextMeeting.find(in: viewModel, now: now)
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
                header(now: now)
                if let next {
                    nextMeeting(next, now: now)
                } else {
                    Text("No meetings in the next 7 days")
                        .font(DesignTokens.Typography.row)
                        .foregroundStyle(theme.onGreetingSecondary)
                        .accessibilityIdentifier("greeting.empty")
                }
                chips(next: next)
            }
            .padding(DesignTokens.Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(theme.onGreeting)
            .background(theme.greeting, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("greeting.card")
    }

    private func header(now: Date) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Text(Greeting.text(at: now, calendar: viewModel.calendar))
                .font(DesignTokens.Typography.greeting)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("greeting.title")
            Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(DesignTokens.Typography.compactRow)
                .foregroundStyle(theme.onGreetingSecondary)
        }
    }

    private func nextMeeting(_ next: NextMeeting, now: Date) -> some View {
        let meeting = next.meeting
        let isImported = viewModel.imported(for: next.occurrence) != nil
        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            SectionCaption(text: next.isInProgress(at: now) ? "Now" : "Next meeting")
                .foregroundStyle(theme.onGreetingSecondary)
            HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.s) {
                ImportanceDot(importance: meeting.importance)
                Text(meeting.title)
                    .font(DesignTokens.Typography.nextMeetingTitle)
                    .lineLimit(DesignTokens.Typography.titleLines)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("greeting.next.title")
            }
            HStack(spacing: DesignTokens.Spacing.xs) {
                Text(AccessibilityText.timeRange(next.occurrence.start, next.occurrence.end, calendar: viewModel.calendar))
                    .monospacedDigit()
                if meeting.link != nil { Text("· " + meeting.service.displayName) }
                if isImported { ImportedMark() }
            }
            .font(DesignTokens.Typography.compactRow)
            .foregroundStyle(theme.onGreetingSecondary)
            Text(CountdownText.text(for: next, now: now, calendar: viewModel.calendar))
                .font(DesignTokens.Typography.countdown)
                .accessibilityIdentifier("greeting.countdown")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DesignTokens.Spacing.m) { actions(next) }
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) { actions(next) }
            }
            .padding(.top, DesignTokens.Spacing.xs)
        }
    }

    @ViewBuilder
    private func actions(_ next: NextMeeting) -> some View {
        if next.meeting.link != nil {
            Button { onJoin(next.meeting, next.occurrence) } label: { Label("Join", systemImage: "video.fill") }
                .buttonStyle(AccentButtonStyle())
                .help("Open the meeting link" + (next.meeting.preflight ? " and mute the microphone first" : ""))
                .accessibilityIdentifier("greeting.join")
        } else {
            Label("No meeting link", systemImage: "link.badge.plus")
                .font(DesignTokens.Typography.compactRow)
                .foregroundStyle(theme.onGreetingSecondary)
                .accessibilityIdentifier("greeting.noLink")
        }
        if next.meeting.autoJoin {
            Label("Auto-join on", systemImage: "bolt.fill")
                .font(DesignTokens.Typography.compactRow)
                .accessibilityIdentifier("greeting.autoJoin")
        }
    }

    @ViewBuilder
    private func chips(next: NextMeeting?) -> some View {
        let models = DashboardPreflightStatus.chips(session: session.info, camera: session.camera, next: next?.meeting)
        if !models.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DesignTokens.Spacing.s) { ForEach(models, id: \.text) { ThemedStatusChip(model: $0) } }
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    ForEach(models, id: \.text) { ThemedStatusChip(model: $0) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("greeting.preflight")
        }
    }
}
