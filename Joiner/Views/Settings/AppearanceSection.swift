import SwiftUI

/// Settings > Appearance: the theme (System / Light / Dark) and, per theme, the five colors a user may change. Changes apply live.
/// Text on a chosen color switches automatically to stay readable; each row previews the text color that will be used.
struct AppearanceSection: View {
    let appearance: AppearanceSettings
    @State private var editing: ThemeVariant
    @Environment(\.colorScheme) private var colorScheme

    init(appearance: AppearanceSettings) {
        self.appearance = appearance
        // The theme in effect when Settings opens (inside a Form, onAppear on a Section is not reliable for this).
        let systemIsDark = NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        _editing = State(initialValue: Self.variant(for: appearance.mode, systemIsDark: systemIsDark))
    }

    var body: some View {
        Section("Appearance") {
            Picker("Theme", selection: Binding(get: { appearance.mode }, set: { appearance.setMode($0) })) {
                ForEach(ThemeMode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings.appearance.theme")
            // Edit the colors of the theme being shown; follow an explicit theme choice.
            .onChange(of: appearance.mode) { editing = effectiveVariant }
            .onChange(of: colorScheme) { if appearance.mode == .system { editing = effectiveVariant } }
            Picker("Colors for", selection: $editing) {
                ForEach(ThemeVariant.allCases) { Text($0.label + " theme").tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings.appearance.palette")
            ForEach(ColorRole.allCases) { role in
                AppearanceColorRow(role: role, variant: editing, appearance: appearance)
            }
            Text("Backgrounds and text follow the theme. Text on these colors switches between dark and light by itself, so it stays readable (at least 4.5:1).")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Reset to defaults") { appearance.resetColors() }
                .disabled(!appearance.hasCustomColors)
                .help("The five colors of both themes go back to their defaults. The theme choice stays.")
                .accessibilityIdentifier("settings.appearance.reset")
        }
    }

    private var effectiveVariant: ThemeVariant { Self.variant(for: appearance.mode, systemIsDark: colorScheme == .dark) }

    static func variant(for mode: ThemeMode, systemIsDark: Bool) -> ThemeVariant {
        switch mode {
        case .light: .light
        case .dark: .dark
        case .system: systemIsDark ? .dark : .light
        }
    }
}
