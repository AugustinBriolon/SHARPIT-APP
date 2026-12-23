import SwiftUI

/// A turned steel ball, seen from above: bare, or tempered once what it stands for is done.
struct SteelBall: View {
    /// The effort the metal took, nil while it is bare.
    var heat: Double?

    /// Room left around the ball for the shadow it casts.
    static let margin: CGFloat = 10

    private static let turning: [(at: Double, tint: UInt32)] = [
        (0, 0xB3B8BE), (0.1, 0x8C9298), (0.2, 0xE9ECEE), (0.32, 0x959BA1), (0.5, 0xB3B8BE),
        (0.6, 0x8C9298), (0.7, 0xF6F7F8), (0.82, 0x959BA1), (1, 0xB3B8BE),
    ]

    var body: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = size.width / 2 - Self.margin
            let rim = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius))
            let inner = radius - 2.2
            let face = Path(ellipseIn: CGRect(x: centre.x - inner, y: centre.y - inner, width: 2 * inner, height: 2 * inner))
            let from = CGPoint(x: centre.x - radius, y: centre.y - radius)
            let to = CGPoint(x: centre.x + radius, y: centre.y + radius)

            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(0.45), radius: 3, y: 2))
                layer.fill(rim, with: .color(.gray))
            }
            context.fill(rim, with: .linearGradient(
                Gradient(colors: [.white, Color(steel: 0x8E949A), Color(steel: 0x4A4F55)]), startPoint: from, endPoint: to
            ))
            context.fill(face, with: .conicGradient(
                Gradient(stops: Self.turning.map { .init(color: Color(steel: $0.tint), location: $0.at) }), center: centre
            ))
            if let heat {
                context.drawLayer { layer in
                    layer.blendMode = .multiply
                    layer.fill(face, with: .linearGradient(Gradient(colors: [
                        SteelColor.heat(max(0.5, heat - 0.12)), SteelColor.heat(max(0.55, heat)), SteelColor.heat(min(1, heat + 0.1)),
                    ]), startPoint: from, endPoint: to))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A ball with a sign cut in it. `diameter` is the metal's own, without its shadow.
struct SteelKnob: View {
    let symbol: String
    var heat: Double?
    var diameter: CGFloat = 34

    var body: some View {
        SteelBall(heat: heat)
            .padding(-SteelBall.margin)
            .frame(width: diameter, height: diameter)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: diameter * 0.46, weight: .bold))
                    .foregroundStyle(heat == nil ? SteelColor.onBall : .white)
                    .shadow(color: heat == nil ? .white.opacity(0.7) : .black.opacity(0.35), radius: 0, y: heat == nil ? 0.8 : -0.6)
            }
            .accessibilityHidden(true)
    }
}
