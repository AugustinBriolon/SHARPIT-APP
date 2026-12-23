import SwiftUI

/// Tempered: commits the body or the plan. One a screen at most, often none. The heat runs further
/// along the metal while it is pressed.
struct SteelTemperedButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .steelButtonLabel()
            .foregroundStyle(.white)
            .glassEffect(.clear.interactive(isEnabled), in: .capsule)
            .background { TemperedMetal(reach: configuration.isPressed ? 1.4 : 0.72).clipShape(.capsule) }
            .saturation(isEnabled ? 1 : 0)
            .opacity(isEnabled ? 1 : 0.55)
            .animation(.easeOut(duration: configuration.isPressed ? 0.25 : 0.7), value: configuration.isPressed)
    }
}

/// Cold: every other action, clear glass on the steel.
struct SteelColdButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .steelButtonLabel()
            .foregroundStyle(.primary)
            .glassEffect(.regular.interactive(isEnabled), in: .capsule)
            .opacity(isEnabled ? 1 : 0.5)
    }
}

extension ButtonStyle where Self == SteelTemperedButtonStyle {
    static var steelTempered: SteelTemperedButtonStyle { SteelTemperedButtonStyle() }
}

extension ButtonStyle where Self == SteelColdButtonStyle {
    static var steelCold: SteelColdButtonStyle { SteelColdButtonStyle() }
}

private extension View {
    func steelButtonLabel() -> some View {
        font(SteelType.button)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 60)
            .contentShape(.capsule)
    }
}

/// The heat colours along a bar of steel, seen through the glass laid over it.
private struct TemperedMetal: View, Animatable {
    /// How far the heat reaches: 1 is about half the bar.
    var reach: Double

    var animatableData: Double {
        get { reach }
        set { reach = newValue }
    }

    private static let tints: [(at: Double, tint: UInt32)] = [
        (0, 0x153F7C), (0.30, 0x20246C), (0.52, 0x54254A), (0.70, 0x8A4022), (0.86, 0xB98232), (1, 0xD6BA76),
    ]

    var body: some View {
        let length = 0.02 + reach * 2.1
        ZStack {
            LinearGradient(
                stops: Self.tints.map { .init(color: Color(steel: $0.tint), location: $0.at * length) },
                startPoint: .leading,
                endPoint: .trailing
            )
            Image(.steelGrain).resizable().blendMode(.overlay)
        }
        .compositingGroup()
    }
}

/// The one word of a sentence that answers to a touch.
struct GlassWord: View {
    let text: String
    let size: CGFloat
    let action: () -> Void

    init(_ text: String, size: CGFloat = 26, action: @escaping () -> Void) {
        self.text = text
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) { GlassLabel(text: text, size: size) }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// The word itself, as large as the sentence around it.
struct GlassLabel: View {
    let text: String
    @ScaledMetric private var size: CGFloat

    init(text: String, size: CGFloat) {
        self.text = text
        _size = ScaledMetric(wrappedValue: size, relativeTo: .title)
    }

    var body: some View {
        Text(text)
            .font(.custom(SteelType.family, fixedSize: size))
            .tracking(-size * 0.043)
            .contentTransition(.numericText())
            .padding(.horizontal, 13)
            .frame(minHeight: max(44, size * 1.46))
            .contentShape(.capsule)
    }
}
