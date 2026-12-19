import AppKit
import SwiftUI

/// The palette of the theme in effect, as SwiftUI colors, plus readable text for every color a user can choose.
/// Views read it from the environment (`@Environment(\.theme)`); `ThemeRoot` puts it there.
struct Theme: Equatable {
    let variant: ThemeVariant
    let palette: Palette

    static let `default` = Theme(variant: .light, palette: DesignTokens.Palettes.light)

    // Customizable.
    var accent: Color { Color(palette.accent) }
    var greeting: Color { Color(palette.greeting) }
    func importance(_ importance: Importance) -> Color { Color(palette.importance(importance)) }

    // Fixed by the theme.
    var background: Color { Color(palette.background) }
    var surface: Color { Color(palette.surface) }
    var surfaceMuted: Color { Color(palette.surfaceMuted) }
    var separator: Color { Color(palette.separator) }
    var textPrimary: Color { Color(palette.textPrimary) }
    var textSecondary: Color { Color(palette.textSecondary) }
    var nowLine: Color { Color(palette.nowLine) }

    func tone(_ tone: ChipModel.Tone) -> Color {
        switch tone {
        case .good: Color(palette.toneGood)
        case .neutral: textSecondary
        case .warning: Color(palette.toneWarning)
        case .alert: Color(palette.toneAlert)
        }
    }

    // MARK: Text on colors the user may choose (contrast safety, see ReadableText)

    var onGreeting: Color { Color(ReadableText.primary(on: palette.greeting, preferred: palette.textPrimary)) }
    var onGreetingSecondary: Color { Color(ReadableText.secondary(on: palette.greeting, preferred: palette.textPrimary)) }
    var onAccent: Color { Color(ReadableText.primary(on: palette.accent, preferred: palette.onColorText)) }

    /// An importance fill drawn with `opacity` over the theme's background, and the text that stays readable on it.
    func importanceFill(_ importance: Importance, opacity: Double) -> (fill: Color, text: Color) {
        let drawn = palette.importance(importance).blended(over: palette.background, opacity: opacity)
        return (Color(drawn), Color(ReadableText.primary(on: drawn, preferred: palette.onColorText)))
    }
}

extension Color {
    init(_ rgb: RGBColor) { self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue) }
}

extension RGBColor {
    /// The color a ColorPicker hands back, in sRGB (opacity dropped: chosen colors are opaque).
    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        self.init(red: Double(ns.redComponent), green: Double(ns.greenComponent), blue: Double(ns.blueComponent))
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.default
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Resolves the theme for the window's color scheme (which follows Settings > Appearance through `AppAppearance`) and the
/// user's colors, and hands it down. Changes apply live: the settings are observable.
struct ThemeRoot: ViewModifier {
    let appearance: AppearanceSettings
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let variant: ThemeVariant = colorScheme == .dark ? .dark : .light
        let theme = Theme(variant: variant, palette: appearance.palette(for: variant))
        content
            .environment(\.theme, theme)
            .tint(theme.accent)
    }
}

extension View {
    func themed(_ appearance: AppearanceSettings) -> some View { modifier(ThemeRoot(appearance: appearance)) }
}

/// Applies the theme mode to every window of the app (Dashboard, Settings, welcome, popover, panels). `nil` follows the
/// system and, unlike SwiftUI's `preferredColorScheme(nil)`, reliably switches back.
@MainActor
enum AppAppearance {
    static func apply(_ mode: ThemeMode) {
        let app = NSApplication.shared
        switch mode {
        case .system: app.appearance = nil
        case .light: app.appearance = NSAppearance(named: .aqua)
        case .dark: app.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
