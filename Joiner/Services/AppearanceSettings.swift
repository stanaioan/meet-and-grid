import Foundation
import Observation

/// Settings > Appearance: theme mode and the user's colors, one set per theme. Stored as one small JSON string in the same
/// injectable UserDefaults as `AppSettings` (never in meetings.json, never logged, so never in "Copy diagnostics").
@MainActor
@Observable
final class AppearanceSettings {
    nonisolated static let key = "joiner.appearance"

    private(set) var preferences: AppearancePreferences
    /// Called after the theme mode changed (the app applies it to every window).
    @ObservationIgnored var onModeChanged: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    /// No default argument on purpose: the caller says which preferences it means (see `AppDefaults`).
    init(defaults: UserDefaults) {
        #if DEBUG
        TestHost.forbidRealPreferences(defaults)
        #endif
        self.defaults = defaults
        preferences = AppearancePreferences(json: defaults.string(forKey: Self.key))
    }

    var mode: ThemeMode { preferences.mode }

    /// The theme's defaults with the user's colors on top.
    func palette(for variant: ThemeVariant) -> Palette {
        DesignTokens.Palettes.palette(for: variant).applying(preferences.overrides(for: variant))
    }

    func color(_ role: ColorRole, for variant: ThemeVariant) -> RGBColor { palette(for: variant)[role] }

    func isCustomized(_ role: ColorRole, for variant: ThemeVariant) -> Bool {
        preferences.overrides(for: variant)[role] != nil
    }

    var hasCustomColors: Bool { !preferences.light.isEmpty || !preferences.dark.isEmpty }

    // MARK: Changes

    func setMode(_ mode: ThemeMode) {
        guard mode != preferences.mode else { return }
        preferences.mode = mode
        save()
        onModeChanged?()
    }

    /// Choosing exactly the default color stores nothing: the role keeps following the tokens.
    func setColor(_ color: RGBColor, for role: ColorRole, variant: ThemeVariant) {
        let isDefault = DesignTokens.Palettes.palette(for: variant)[role] == color
        let new: RGBColor? = isDefault ? nil : color
        guard preferences.overrides(for: variant)[role] != new else { return }
        preferences.setOverride(new, for: role, variant: variant)
        save()
    }

    /// Settings' "Reset to defaults": the five colors of BOTH themes. The theme mode is left alone.
    func resetColors() {
        guard hasCustomColors else { return }
        preferences.light = [:]
        preferences.dark = [:]
        save()
    }

    private func save() { defaults.set(preferences.json, forKey: Self.key) }
}
