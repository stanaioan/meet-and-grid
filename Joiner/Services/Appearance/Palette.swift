import Foundation

/// Every color of one theme, as values. The defaults live in `DesignTokens`; user overrides replace only the five
/// `ColorRole`s. Backgrounds, text and status colors are fixed by the theme.
struct Palette: Equatable, Sendable {
    // Customizable (ColorRole).
    private(set) var accent: RGBColor
    private(set) var greeting: RGBColor
    private(set) var importanceLow: RGBColor
    private(set) var importanceMedium: RGBColor
    private(set) var importanceHigh: RGBColor

    // Fixed by the theme.
    let background: RGBColor
    let surface: RGBColor
    let surfaceMuted: RGBColor
    let separator: RGBColor
    let textPrimary: RGBColor
    let textSecondary: RGBColor
    /// Preferred text on accent and importance fills (replaced automatically when it would be hard to read).
    let onColorText: RGBColor
    let toneGood: RGBColor
    let toneWarning: RGBColor
    let toneAlert: RGBColor
    let nowLine: RGBColor

    init(accent: RGBColor, greeting: RGBColor, importanceLow: RGBColor, importanceMedium: RGBColor, importanceHigh: RGBColor,
         background: RGBColor, surface: RGBColor, surfaceMuted: RGBColor, separator: RGBColor,
         textPrimary: RGBColor, textSecondary: RGBColor, onColorText: RGBColor,
         toneGood: RGBColor, toneWarning: RGBColor, toneAlert: RGBColor, nowLine: RGBColor) {
        self.accent = accent
        self.greeting = greeting
        self.importanceLow = importanceLow
        self.importanceMedium = importanceMedium
        self.importanceHigh = importanceHigh
        self.background = background
        self.surface = surface
        self.surfaceMuted = surfaceMuted
        self.separator = separator
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.onColorText = onColorText
        self.toneGood = toneGood
        self.toneWarning = toneWarning
        self.toneAlert = toneAlert
        self.nowLine = nowLine
    }

    subscript(role: ColorRole) -> RGBColor {
        switch role {
        case .accent: accent
        case .greeting: greeting
        case .importanceLow: importanceLow
        case .importanceMedium: importanceMedium
        case .importanceHigh: importanceHigh
        }
    }

    func importance(_ importance: Importance) -> RGBColor { self[ColorRole.importance(importance)] }

    /// The user's colors layered over these defaults.
    func applying(_ overrides: [ColorRole: RGBColor]) -> Palette {
        var p = self
        for (role, color) in overrides {
            switch role {
            case .accent: p.accent = color
            case .greeting: p.greeting = color
            case .importanceLow: p.importanceLow = color
            case .importanceMedium: p.importanceMedium = color
            case .importanceHigh: p.importanceHigh = color
            }
        }
        return p
    }
}
