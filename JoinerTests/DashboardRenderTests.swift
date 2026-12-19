import AppKit
import SwiftUI
import Testing
@testable import Joiner

/// Renders the Dashboard's parts offscreen at their narrowest widths, in both themes, with default and custom colors and at larger
/// text sizes: nothing may need more width than the layout gives it (text wraps instead). The PNGs go to the temp directory.
@MainActor
struct DashboardRenderTests {
    private typealias F = DashboardFixtures
    private let link = URL(string: "https://meet.google.com/abc-defg-hij")!

    private var meetings: [Meeting] {
        [
            Meeting(title: "Standup", start: F.date(10, 9), durationMinutes: 15, link: link, importance: .high, autoJoin: true),
            Meeting(title: "Budget check with a much longer title that has to wrap somewhere", start: F.date(10, 11)),
            Meeting(title: "Design review", start: F.date(10, 15), durationMinutes: 45, link: link, autoJoin: true),
            Meeting(title: "Vendor call", start: F.date(10, 16, 30), link: link, importance: .low),
            Meeting(title: "Sprint planning", start: F.date(11, 10), durationMinutes: 60, link: link, importance: .high),
            Meeting(title: "Run club", start: F.date(14, 10), importance: .low),
        ]
    }

    private static let customDark = AppearancePreferences(json: ##"{"dark":{"greeting":"#E9D8A6","accent":"#F28C28"}}"##)
    private static let customLight = AppearancePreferences(json: ##"{"light":{"greeting":"#2F4858","accent":"#8E3B9E"}}"##)

    private func themes() -> [(String, Theme, ColorScheme)] {
        [
            ("light-default", Theme(variant: .light, palette: DesignTokens.Palettes.light), .light),
            ("dark-default", Theme(variant: .dark, palette: DesignTokens.Palettes.dark), .dark),
            ("light-custom", Theme(variant: .light, palette: DesignTokens.Palettes.light.applying(Self.customLight.light)), .light),
            ("dark-custom", Theme(variant: .dark, palette: DesignTokens.Palettes.dark.applying(Self.customDark.dark)), .dark),
        ]
    }

    private func rig() -> SessionRig {
        SessionRig(audio: FakeAudioInput([FakeAudioInput.device("mic", name: "Mic")], defaultUID: "mic"), camera: FakeCamera(.off),
                   store: InMemoryStateStore(), clock: FakeClock(F.now), logger: RecordingLogger())
    }

    /// The size the view asks for when offered `width`; also writes a PNG at that width.
    @discardableResult
    private func render(_ view: some View, width: CGFloat, theme: Theme, scheme: ColorScheme, text: DynamicTypeSize = .large,
                        name: String) -> CGSize {
        let root = view
            .environment(\.theme, theme)
            .environment(\.colorScheme, scheme)
            .dynamicTypeSize(text)
            .frame(width: width)
            .background(theme.background)
        let controller = NSHostingController(rootView: root)
        let wanted = NSHostingController(rootView: view.environment(\.theme, theme).dynamicTypeSize(text))
            .sizeThatFits(in: CGSize(width: width, height: 20_000))
        let size = controller.sizeThatFits(in: CGSize(width: width, height: 20_000))
        let host = controller.view
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.contentViewController = controller
        host.layoutSubtreeIfNeeded()
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("joiner-\(name).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print("RENDERED \(url.path)")
        }
        return wanted
    }

    /// Measured on macOS 27 / Xcode 27: SwiftUI's text styles ignore `dynamicTypeSize` (185 x 31 pt at .large and at
    /// .accessibility3), so larger text cannot be simulated here; see CLAUDE.md "Known gaps". What can be checked: at the narrowest
    /// widths the layout allows, with a long title, nothing needs more width than it gets (text wraps instead of spilling over).
    @Test func everyPartFitsItsNarrowestWidthInBothThemesWithDefaultAndCustomColors() {
        let (vm, _) = F.viewModel(meetings)
        let session = rig().session
        for (name, theme, scheme) in themes() {
            let width = DesignTokens.Size.contentMinWidth
            let card = render(GreetingCard(viewModel: vm, session: session) { _, _ in }, width: width,
                              theme: theme, scheme: scheme, name: "card-\(name)")
            let today = render(TodaySection(viewModel: vm, now: F.now) { _ in }, width: width,
                               theme: theme, scheme: scheme, name: "today-\(name)")
            let weekly = render(WeeklySection(viewModel: vm, now: F.now) { _ in }, width: width,
                                theme: theme, scheme: scheme, name: "weekly-\(name)")
            render(CalendarTile(viewModel: vm) {}, width: DesignTokens.Size.tileWidth, theme: theme, scheme: scheme, name: "tile-\(name)")
            for (part, size) in [("card", card), ("today", today), ("weekly", weekly)] {
                #expect(size.width <= width + 0.5, "\(name) \(part) needs \(size.width) pt at \(width) pt")
            }
            #expect(card.height > 200 && today.height > 150 && weekly.height > 100, "\(name): \(card) \(today) \(weekly)")
        }
    }

    @Test func theNarrowestDashboardStillHasRoomForBothColumns() {
        // Two columns side by side: the card/list column at its minimum, the gap, the tile, the outer padding.
        let needed = DesignTokens.Size.contentMinWidth + DesignTokens.Spacing.xl + DesignTokens.Size.tileWidth + 2 * DesignTokens.Spacing.xl
        #expect(needed <= DesignTokens.Size.dashboardMinWidth, "\(needed) pt do not fit the minimum width")
        // The minimum window fits the smallest "Larger Text" display setting of a 13-inch MacBook (1024 x 640 points).
        #expect(DesignTokens.Size.dashboardMinWidth <= 1024 && DesignTokens.Size.dashboardMinHeight + 28 + 24 <= 640)
    }
}
