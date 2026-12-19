import Foundation

/// Settings > Appearance: which theme the app uses.
enum ThemeMode: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

/// One of the two themes. Each has its own set of custom colors.
enum ThemeVariant: String, CaseIterable, Identifiable, Sendable {
    case light, dark
    var id: String { rawValue }
    var label: String { self == .light ? "Light" : "Dark" }
}

/// The ONLY colors a user can change. Backgrounds and text colors are not here, so they cannot be overridden.
enum ColorRole: String, CaseIterable, Identifiable, Sendable {
    case accent, greeting, importanceLow, importanceMedium, importanceHigh
    var id: String { rawValue }

    var label: String {
        switch self {
        case .accent: "Accent"
        case .greeting: "Greeting card"
        case .importanceLow: "Low importance"
        case .importanceMedium: "Medium importance"
        case .importanceHigh: "High importance"
        }
    }

    static func importance(_ importance: Importance) -> ColorRole {
        switch importance {
        case .low: .importanceLow
        case .medium: .importanceMedium
        case .high: .importanceHigh
        }
    }
}

/// What is stored: the theme mode and, per theme, only the colors the user changed. Defaults stay in the design tokens, so
/// improving a default later reaches everyone who did not override it.
struct AppearancePreferences: Equatable, Sendable {
    var mode: ThemeMode = .system
    var light: [ColorRole: RGBColor] = [:]
    var dark: [ColorRole: RGBColor] = [:]

    func overrides(for variant: ThemeVariant) -> [ColorRole: RGBColor] { variant == .light ? light : dark }

    mutating func setOverride(_ color: RGBColor?, for role: ColorRole, variant: ThemeVariant) {
        switch variant {
        case .light: light[role] = color
        case .dark: dark[role] = color
        }
    }

    // MARK: Stored form

    /// JSON: {"mode":"dark","light":{"greeting":"#335577"},"dark":{}}. Readable with `defaults read`.
    private struct Stored: Codable {
        var mode: String?
        var light: [String: String]?
        var dark: [String: String]?
    }

    var json: String {
        func map(_ colors: [ColorRole: RGBColor]) -> [String: String] {
            Dictionary(uniqueKeysWithValues: colors.map { ($0.key.rawValue, $0.value.hex) })
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(Stored(mode: mode.rawValue, light: map(light), dark: map(dark)))) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// Tolerant: an unknown mode, role or an invalid color is dropped (its default is used); unreadable JSON means defaults.
    init(json: String?) {
        guard let data = json?.data(using: .utf8), let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return }
        func map(_ raw: [String: String]?) -> [ColorRole: RGBColor] {
            var out: [ColorRole: RGBColor] = [:]
            for (key, value) in raw ?? [:] {
                if let role = ColorRole(rawValue: key), let color = RGBColor(hex: value) { out[role] = color }
            }
            return out
        }
        mode = stored.mode.flatMap(ThemeMode.init(rawValue:)) ?? .system
        light = map(stored.light)
        dark = map(stored.dark)
    }

    init(mode: ThemeMode = .system, light: [ColorRole: RGBColor] = [:], dark: [ColorRole: RGBColor] = [:]) {
        self.mode = mode
        self.light = light
        self.dark = dark
    }
}
