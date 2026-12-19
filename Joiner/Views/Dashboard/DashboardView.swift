import SwiftUI

/// The Dashboard: an overview (greeting card, Today and Weekly on the left, a small week tile on the right) and the full calendar,
/// which the tile expands into in place (matched geometry, no animation with Reduce Motion) and Close or Escape collapses again.
struct DashboardView: View {
    let viewModel: MeetingsViewModel
    let settings: AppSettings
    let appearance: AppearanceSettings
    let calendarImport: CalendarImporter
    let preflight: PreflightSession
    let onJoin: (Meeting, Occurrence) -> Void
    let openSettings: () -> Void
    @State private var calendarState: CalendarViewModel
    @State private var editorTarget: EditorTarget?
    @State private var importedTarget: ImportedEventTarget?
    @State private var isCalendarExpanded = false
    @Namespace private var calendarNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let calendarSurface = "calendar.surface"

    init(viewModel: MeetingsViewModel, settings: AppSettings, appearance: AppearanceSettings, calendarImport: CalendarImporter,
         preflight: PreflightSession, onJoin: @escaping (Meeting, Occurrence) -> Void, openSettings: @escaping () -> Void) {
        self.viewModel = viewModel
        self.settings = settings
        self.appearance = appearance
        self.calendarImport = calendarImport
        self.preflight = preflight
        self.onJoin = onJoin
        self.openSettings = openSettings
        _calendarState = State(initialValue: CalendarViewModel(
            anchor: viewModel.clock.now, calendar: viewModel.calendar))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            overview
                .accessibilityHidden(isCalendarExpanded)          // covered: not reachable by VoiceOver (or by the UI tests)
                .allowsHitTesting(!isCalendarExpanded)
            if isCalendarExpanded {
                ExpandedCalendar(
                    viewModel: viewModel, calendarState: calendarState,
                    onClose: { setCalendarExpanded(false) }, onNew: newMeeting, onSettings: openSettings,
                    onCreate: { editorTarget = .new(start: $0) }, onSelect: select)
                    .matchedGeometryEffect(id: Self.calendarSurface, in: calendarNamespace)
                    .zIndex(1)
            }
        }
        .frame(minWidth: DesignTokens.Size.dashboardMinWidth, minHeight: DesignTokens.Size.dashboardMinHeight)
        .modifier(DashboardBackground())
        .background(WindowOnScreen(expanded: isCalendarExpanded))
        .sheet(item: $editorTarget) { target in
            MeetingEditorSheet(viewModel: viewModel, target: target, preflightDefault: settings.preflightDefault)
        }
        .sheet(item: $importedTarget) { target in
            ImportedEventSheet(target: target, preflightDefault: settings.preflightDefault, remindsWithoutLink: settings.remindWithoutLink) {
                calendarImport.save($0, for: target.occurrence)
            }
        }
        .themed(appearance)                                       // outermost, so the sheets get the theme too
    }

    private var overview: some View {
        VStack(spacing: 0) {
            OverviewBar(onNew: newMeeting, onSettings: openSettings)
            HStack(alignment: .top, spacing: DesignTokens.Spacing.xl) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xl) {
                    GreetingCard(viewModel: viewModel, session: preflight, onJoin: onJoin)
                    AgendaColumn(viewModel: viewModel, onSelect: select)
                }
                .frame(minWidth: DesignTokens.Size.contentMinWidth, maxWidth: .infinity, alignment: .topLeading)
                VStack {
                    if !isCalendarExpanded {
                        CalendarTile(viewModel: viewModel) { setCalendarExpanded(true) }
                            .matchedGeometryEffect(id: Self.calendarSurface, in: calendarNamespace)
                    }
                    Spacer(minLength: 0)
                }
                .frame(width: DesignTokens.Size.tileWidth)
            }
            .padding([.horizontal, .bottom], DesignTokens.Spacing.xl)
            .padding(.top, DesignTokens.Spacing.s)
        }
    }

    private func setCalendarExpanded(_ expanded: Bool) {
        guard expanded != isCalendarExpanded else { return }
        if reduceMotion {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { isCalendarExpanded = expanded }
        } else {
            withAnimation(DesignTokens.Motion.expand) { isCalendarExpanded = expanded }
        }
    }

    private func newMeeting() { editorTarget = .new(start: nextHalfHour()) }

    private func select(_ occurrence: Occurrence) {
        if let imported = viewModel.imported(for: occurrence) {
            importedTarget = ImportedEventTarget(imported: imported, occurrence: occurrence)
        } else {
            editorTarget = .existing(occurrence)
        }
    }

    private func nextHalfHour() -> Date {
        let now = viewModel.clock.now
        let cal = viewModel.calendar
        let comps = cal.dateComponents([.year, .month, .day, .hour], from: now)
        let minute = cal.component(.minute, from: now) < 30 ? 30 : 60
        return cal.date(from: comps).flatMap { cal.date(byAdding: .minute, value: minute, to: $0) } ?? now
    }
}

/// The overview's top bar: a title, New meeting and Settings.
private struct OverviewBar: View {
    let onNew: () -> Void
    let onSettings: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        HStack {
            Text("Overview").font(DesignTokens.Typography.toolbarTitle).foregroundStyle(theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            DashboardActions(onNew: onNew, onSettings: onSettings)
        }
        .padding(.horizontal, DesignTokens.Spacing.xl)
        .padding(.vertical, DesignTokens.Spacing.m)
    }
}

/// The theme's window background behind the whole Dashboard.
private struct DashboardBackground: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View { content.background(theme.background) }
}

enum EditorTarget: Identifiable {
    case new(start: Date)
    case existing(Occurrence)

    var id: String {
        switch self {
        case .new(let start): "new-\(start.timeIntervalSince1970)"
        case .existing(let o): o.id
        }
    }
}
