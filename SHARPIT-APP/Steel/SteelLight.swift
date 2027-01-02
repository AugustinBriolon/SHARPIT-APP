import SwiftUI

// Depth by light alone, never by a box (`docs/adr/0117`): a sky behind the head of a page, and drawings lit from above
// whose hue spills a little on what is under them. Every colour is made from the page's own ink.

extension SteelInk {
    /// Lit from above.
    var lit: Gradient { Gradient(colors: [color.mix(with: .white, by: 0.24), color.mix(with: .black, by: 0.08)]) }
}

extension GraphicsContext {
    /// The room a glow needs around a drawing. Within what `steelTraced` lets show.
    nonisolated static let glowRoom: CGFloat = 12

    /// A block lit from above, its hue spilling under it.
    func fillLit(_ rect: CGRect, radius: CGFloat, ink: SteelInk, opacity: Double = 1, glows: Bool = true) {
        var context = self
        context.opacity = opacity
        if glows { context.addFilter(.shadow(color: ink.color.opacity(0.4), radius: 6, y: 3)) }
        context.fill(
            Path(roundedRect: rect, cornerRadius: radius),
            with: .linearGradient(ink.lit, startPoint: CGPoint(x: rect.midX, y: rect.minY), endPoint: CGPoint(x: rect.midX, y: rect.maxY))
        )
    }
}

/// A canvas whose glows are not cut at its edges; it takes the same room as one without.
struct SteelLitCanvas: View {
    let draw: (GraphicsContext, CGSize) -> Void

    var body: some View {
        Canvas { context, size in
            let room = GraphicsContext.glowRoom
            context.translateBy(x: room, y: room)
            draw(context, CGSize(width: size.width - 2 * room, height: size.height - 2 * room))
        }
        .padding(-GraphicsContext.glowRoom)
    }
}

/// How far the page has gone under its bar: read by the sky alone, so that the page is not drawn again as it scrolls.
@Observable
final class SteelSkyDepth {
    var depth: CGFloat = 0
}

/// The light behind the head of a page, in its own hue; it goes up with the page. Only sleep has a night: its stars meant
/// nothing over a weight or an effort (the athlete, 2027-01-01).
struct SteelSky: View {
    let ink: SteelInk
    let drift: SteelSkyDepth
    @Environment(\.colorScheme) private var colorScheme

    private static let height: CGFloat = 820
    /// Drawn once and for all: always the same sky.
    private static let stars: [(x: Double, y: Double, size: Double, light: Double)] = {
        var random = SleepCourseEstimate.SplitMix(7)
        return (0..<54).map { _ in
            (random.next(in: 0...1), pow(random.next(in: 0...1), 1.7), random.next(in: 1.1...2.2), random.next(in: 0.15...0.6))
        }
        // None in the line of the page's title, where one read as a full stop.
        .filter { !(0.2...0.36).contains($0.1) }
    }()

    var body: some View {
        let isDark = colorScheme == .dark, ground = SharpitColor.card
        // Black alone turned the blue of sleep to teal: a night is bluer than its ink.
        let night = ink.color.mix(with: SteelInk.indigo.color, by: 0.26)
        let high = isDark ? night.mix(with: .black, by: 0.74) : ink.color.mix(with: .white, by: 0.8)
        ZStack(alignment: .top) {
            LinearGradient(stops: [.init(color: high, location: 0), .init(color: high.mix(with: ground, by: 0.62), location: 0.45), .init(color: ground, location: 1)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [(isDark ? night : ink.color).opacity(isDark ? 0.36 : 0.28), .clear], center: UnitPoint(x: 0.78, y: 0), startRadius: 0, endRadius: 430)
            if isDark, ink == .sky {
                Canvas { context, size in
                    for star in Self.stars {
                        context.fill(Path(ellipseIn: CGRect(x: star.x * size.width, y: star.y * size.height, width: star.size, height: star.size)), with: .color(.white.opacity(star.light * (1 - star.y * 0.6))))
                    }
                }
                .frame(height: 300)
            }
        }
        .frame(height: Self.height)
        .frame(maxHeight: .infinity, alignment: .top)
        // Pulled down, it stays at the top rather than leave the bare page above it.
        .offset(y: -max(0, drift.depth))
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
