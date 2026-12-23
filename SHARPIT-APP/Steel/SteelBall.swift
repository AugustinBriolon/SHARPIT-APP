import SwiftUI

/// A round grip: white under a hairline, or filled once what it stands for is done.
struct SteelBall: View {
    /// Its colour once filled; nil while it is bare.
    var tint: Color?

    /// Room left around it for its shadow.
    static let margin: CGFloat = 10

    var body: some View {
        Circle()
            .fill(tint ?? SharpitColor.popover)
            .overlay { if tint == nil { Circle().strokeBorder(SharpitColor.outline, lineWidth: 1) } }
            .shadow(color: .black.opacity(tint == nil ? 0.1 : 0), radius: 3, y: 1)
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
