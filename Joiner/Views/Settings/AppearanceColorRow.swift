import SwiftUI

/// One customizable color: a preview of the text that will be drawn on it, the system color picker and a hex field (an exact
/// value; applied as soon as it is a valid #RRGGBB, put back to the current color when left invalid).
struct AppearanceColorRow: View {
    let role: ColorRole
    let variant: ThemeVariant
    let appearance: AppearanceSettings
    @State private var hexText = ""
    @FocusState private var hexFocused: Bool

    private var color: RGBColor { appearance.color(role, for: variant) }
    private var isHexValid: Bool { RGBColor(hex: hexText) != nil }
    private var id: String { "settings.appearance.\(role.rawValue)" }

    var body: some View {
        LabeledContent {
            HStack(spacing: DesignTokens.Spacing.s) {
                preview
                ColorPicker(role.label, selection: Binding(
                    get: { Color(color) },
                    set: { appearance.setColor(RGBColor($0), for: role, variant: variant) }), supportsOpacity: false)
                    .labelsHidden()
                    .accessibilityIdentifier(id)
                TextField("Hex", text: $hexText, prompt: Text("#RRGGBB"))
                    .labelsHidden()
                    .font(.body.monospaced())
                    .frame(width: DesignTokens.Size.hexFieldWidth)
                    .focused($hexFocused)
                    .onChange(of: hexText) { if let typed = RGBColor(hex: hexText), typed != color { apply(typed) } }
                    .onSubmit { hexFocused = false }
                    .accessibilityLabel("\(role.label), hex value")
                    .accessibilityIdentifier("\(id).hex")
            }
        } label: {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                Text(role.label)
                if appearance.isCustomized(role, for: variant) {
                    Text("Custom").font(.caption).foregroundStyle(.secondary)
                }
                if hexFocused && !isHexValid && !hexText.isEmpty {
                    Text("Use #RRGGBB").font(.caption).foregroundStyle(.red).accessibilityIdentifier("\(id).hex.error")
                }
            }
        }
        .onAppear { hexText = color.hex }
        .onChange(of: variant) { hexText = color.hex }                      // another theme's colors: always refresh
        .onChange(of: color) { if !hexFocused || isHexValid { hexText = color.hex } }
        .onChange(of: hexFocused) { if !hexFocused { hexText = color.hex } }
    }

    private func apply(_ typed: RGBColor) { appearance.setColor(typed, for: role, variant: variant) }

    /// "Aa" in the text color the app will actually use on this color (see ReadableText).
    private var preview: some View {
        let palette = appearance.palette(for: variant)
        let preferred = role == .greeting ? palette.textPrimary : palette.onColorText
        let text = ReadableText.primary(on: color, preferred: preferred)
        return Text("Aa")
            .font(DesignTokens.Typography.chip)
            .foregroundStyle(Color(text))
            .frame(width: DesignTokens.Size.swatch, height: DesignTokens.Size.swatchHeight)
            .background(Color(color), in: RoundedRectangle(cornerRadius: DesignTokens.Radius.block))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.block).stroke(.separator))
            .help("How text looks on this color")
            .accessibilityHidden(true)
    }
}
