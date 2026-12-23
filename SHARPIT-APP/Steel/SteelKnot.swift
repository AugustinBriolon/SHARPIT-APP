import SwiftUI

/// The app icon's mark.
struct SteelKnot: View {
    var size: CGFloat = 172
    /// In a picture nothing moves.
    var isStill = false

    var body: some View {
        Image(systemName: Self.symbol)
            .font(.system(size: size * 0.62))
            .foregroundStyle(SharpitColor.brandMarkGradient)
            .symbolEffect(.breathe, isActive: !isStill && !SharpitMotion.isCalm)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    static let symbol = "circle.hexagonpath.fill"
}
