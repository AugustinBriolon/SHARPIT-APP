import SwiftUI

/// The edge Apple Intelligence draws while it works — a light turning around what is being read —
/// on the one thing SharpIt's own model reads (the athlete's call, 2026-12-08, `docs/adr/0056`).
/// Apple gives no public API for it, so it is drawn here: a thin iridescent line and a soft halo of
/// the same colours, turning once every four seconds. Only while the model runs; still under Reduce
/// Motion and Low Power Mode, where the colours stay and stop turning.
/// The one exception to « no coloured glow » (root CLAUDE.md): it says a model is at work, nothing else.
private struct SharpitIntelligenceGlow: ViewModifier {
    let isActive: Bool
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Apple Intelligence's hues, sampled from the system edge glow, blue through coral and back.
    static let colors: [Color] = [
        Color(red: 0.55, green: 0.62, blue: 1.00),
        Color(red: 0.74, green: 0.51, blue: 0.95),
        Color(red: 0.96, green: 0.73, blue: 0.92),
        Color(red: 1.00, green: 0.40, blue: 0.47),
        Color(red: 1.00, green: 0.73, blue: 0.44),
        Color(red: 0.55, green: 0.62, blue: 1.00),
    ]
    /// How far the halo spreads past the edge.
    static let halo: CGFloat = 20
    /// One turn, in seconds.
    static let period = 4.0

    func body(content: Content) -> some View {
        content
            .overlay {
                if isActive {
                    glow
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
            .animation(SharpitMotion.gated(.easeInOut(duration: 0.35)), value: isActive)
    }

    private var glow: some View {
        // 30 frames a second is plenty for one turn in four seconds, and halves the drawing.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || SharpitPower.shared.isLow)) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period) / Self.period
            let gradient = AngularGradient(colors: Self.colors, center: .center, angle: .degrees(turn * 360))
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            ZStack {
                shape.strokeBorder(gradient, lineWidth: 6).blur(radius: 8).opacity(0.55)
                shape.strokeBorder(gradient, lineWidth: 1.5)
            }
            // One Metal layer for the line and its blur; the padding keeps the halo from being cut.
            .padding(Self.halo)
            .drawingGroup()
            .padding(-Self.halo)
        }
    }
}

extension View {
    /// Apple Intelligence's working edge around this view while `isActive` (`docs/adr/0056`).
    func sharpitIntelligenceGlow(isActive: Bool, cornerRadius: CGFloat = SharpitSpacing.chipRadius) -> some View {
        modifier(SharpitIntelligenceGlow(isActive: isActive, cornerRadius: cornerRadius))
    }
}
