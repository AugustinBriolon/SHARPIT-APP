import SwiftUI

/// A round grip of glass, tinted once what it stands for is done.
struct SteelBall: View {
    /// Its colour once filled; nil while it is bare.
    var tint: Color?

    /// Room left around it for its shadow.
    static let margin: CGFloat = 10

    var body: some View {
        Color.clear
            .contentShape(.circle)
            .glassEffect(.regular.tint(tint).interactive(), in: .circle)
            .padding(Self.margin)
            .accessibilityHidden(true)
    }
}

/// A grip with a sign on it. `diameter` is without its shadow.
struct SteelKnob: View {
    let symbol: String
    var tint: Color?
    /// The sign's own colour on a bare grip.
    var ink: Color = SharpitColor.foreground
    var diameter: CGFloat = 34

    var body: some View {
        SteelBall(tint: tint)
            .padding(-SteelBall.margin)
            .frame(width: diameter, height: diameter)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: diameter * 0.42, weight: .semibold))
                    .foregroundStyle(tint == nil ? ink : .white)
            }
            .accessibilityHidden(true)
    }
}

/// What the finger slides, as the system's own sliders have it: a small white pebble that swells into a
/// lens while it is held.
struct SteelGrip: View {
    let isHeld: Bool
    var diameter: CGFloat = 30

    var body: some View {
        ZStack {
            Circle().fill(.white).shadow(color: .black.opacity(0.16), radius: 4, y: 1).opacity(isHeld ? 0 : 1)
            Color.clear.glassEffect(.clear, in: .circle).opacity(isHeld ? 1 : 0)
        }
        .frame(width: diameter, height: diameter)
        .scaleEffect(isHeld ? 1.55 : 1)
        .animation(SharpitMotion.gated(.spring(duration: 0.32, bounce: 0.32)), value: isHeld)
        .accessibilityHidden(true)
    }
}
