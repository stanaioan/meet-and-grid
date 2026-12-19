import Foundation

/// An opaque sRGB color, each channel 0...1. The appearance logic works on these values (pure and unit-tested); views turn them
/// into SwiftUI colors. Opacity is not part of a color on purpose: contrast is computed on what is actually drawn.
struct RGBColor: Equatable, Hashable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = Self.clamp(red)
        self.green = Self.clamp(green)
        self.blue = Self.clamp(blue)
    }

    static let black = RGBColor(red: 0, green: 0, blue: 0)
    static let white = RGBColor(red: 1, green: 1, blue: 1)

    // MARK: Hex

    /// "#RRGGBB" or "RRGGBB", any case, surrounding spaces ignored. Anything else (3 digits, alpha, names) is rejected.
    init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, text.allSatisfy(\.isHexDigit), let value = UInt32(text, radix: 16) else { return nil }
        self.init(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    /// "#RRGGBB", upper case: what is stored and shown in Settings.
    var hex: String {
        String(format: "#%02X%02X%02X", Self.byte(red), Self.byte(green), Self.byte(blue))
    }

    // MARK: WCAG 2.x

    /// Relative luminance (WCAG 2.x definition, sRGB).
    var relativeLuminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Contrast ratio, 1...21. Symmetric.
    func contrast(with other: RGBColor) -> Double {
        let a = relativeLuminance, b = other.relativeLuminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// This color drawn with `opacity` over `background`: what the eye sees (and what contrast must be measured on).
    func blended(over background: RGBColor, opacity: Double) -> RGBColor {
        let a = Self.clamp(opacity)
        return RGBColor(red: red * a + background.red * (1 - a),
                        green: green * a + background.green * (1 - a),
                        blue: blue * a + background.blue * (1 - a))
    }

    private static func clamp(_ v: Double) -> Double { v.isNaN ? 0 : min(max(v, 0), 1) }
    private static func byte(_ v: Double) -> Int { Int((v * 255).rounded()) }
}
