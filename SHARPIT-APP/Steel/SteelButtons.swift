import SwiftUI

/// The app's own capsule, as wide as it is given: in ink it commits the body or the plan (one a screen
/// at most, often none), on the neutral tile it is every other action.
struct SteelButtonStyle: ButtonStyle {
    let isMain: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(SteelType.button)
            .foregroundStyle(isMain ? SharpitColor.primaryForeground : SharpitColor.foreground)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(isMain ? SharpitColor.primary : SharpitColor.tile, in: .capsule)
            .contentShape(.capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(SharpitMotion.selection, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == SteelButtonStyle {
    static var steelTempered: SteelButtonStyle { SteelButtonStyle(isMain: true) }
    static var steelCold: SteelButtonStyle { SteelButtonStyle(isMain: false) }
}

/// What a word speaks of, drawn before it: its glyph in its hue, and the tile in a touch of it.
struct SteelSign {
    let symbol: String
    let ink: SteelInk
}

/// The one word of a sentence that answers to a touch.
struct GlassWord: View {
    let text: String
    let size: CGFloat
    let sign: SteelSign?
    let action: () -> Void

    init(_ text: String, size: CGFloat = 26, sign: SteelSign? = nil, action: @escaping () -> Void) {
        self.text = text
        self.size = size
        self.sign = sign
        self.action = action
    }

    var body: some View {
        Button(action: action) { GlassLabel(text: text, size: size, sign: sign) }.buttonStyle(.sharpitPressable)
    }
}

/// The word itself, as large as the sentence around it, on the neutral tile.
struct GlassLabel: View {
    let text: String
    var opensMenu = false
    var sign: SteelSign?
    @ScaledMetric private var size: CGFloat

    init(text: String, size: CGFloat, opensMenu: Bool = false, sign: SteelSign? = nil) {
        self.text = text
        self.opensMenu = opensMenu
        self.sign = sign
        // Beside running text a word is a small button, never smaller than it reads.
        _size = ScaledMetric(wrappedValue: max(14, (size * 0.88).rounded()), relativeTo: .title)
    }

    var body: some View {
        HStack(spacing: size * 0.24) {
            if let sign { Image(systemName: sign.symbol).font(.system(size: size * 0.72, weight: .semibold)).foregroundStyle(sign.ink.color).accessibilityHidden(true) }
            Text(text).font(SteelType.fixed(size, weight: .semibold)).tracking(-size * 0.018).contentTransition(.numericText())
            if opensMenu { Image(systemName: "chevron.down").font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(SharpitColor.slate) }
        }
        .foregroundStyle(SharpitColor.foreground)
        .padding(.horizontal, 14)
        .frame(minHeight: max(36, size * 1.5))
        .background(sign?.ink.color.opacity(0.14) ?? SharpitColor.tile, in: .capsule)
        // Drawn slimmer than the finger needs.
        .padding(.vertical, max(0, (44 - size * 1.5) / 2 - 4))
        .contentShape(.rect)
    }
}
