import SwiftUI

nonisolated enum SteelSeatState: Hashable, Sendable { case ahead, done, missed }

nonisolated struct SteelSeatLook: Hashable, Sendable {
    var symbol: String
    var state: SteelSeatState
    /// The effort it takes, or took: the colour of the temper.
    var heat: Double
}

/// A session as an object on the track: raw steel while it is to come, tempered once done, an empty
/// seat in the metal when it was missed.
struct SteelSeat: View {
    let look: SteelSeatLook
    static let diameter: CGFloat = 36

    var body: some View {
        if look.state == .missed {
            EmptySeat(symbol: look.symbol).frame(width: Self.diameter, height: Self.diameter)
        } else {
            SteelKnob(symbol: look.symbol, heat: look.state == .done ? look.heat : nil, diameter: Self.diameter)
        }
    }
}

private struct EmptySeat: View {
    let symbol: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        Circle()
            .fill(
                LinearGradient(
                    colors: isDark ? [Color(steel: 0x23272C), Color(steel: 0x3A4047)] : [Color(steel: 0x7E858C), Color(steel: 0xB4BABF)],
                    startPoint: .top, endPoint: .bottom
                )
                .shadow(.inner(color: .black.opacity(isDark ? 0.8 : 0.5), radius: 3, y: 3))
            )
            .strokeBorder(
                LinearGradient(colors: [.black.opacity(0.75), .white.opacity(0.85)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1.3
            )
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isDark ? Color.white.opacity(0.55) : .black.opacity(0.5))
            }
            .accessibilityHidden(true)
    }
}
