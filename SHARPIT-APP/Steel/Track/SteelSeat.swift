import SwiftUI

nonisolated enum SteelSeatState: Hashable, Sendable { case ahead, done, missed }

nonisolated struct SteelSeatLook: Hashable, Sendable {
    var symbol: String
    var state: SteelSeatState
    /// Its sport's.
    var ink: SteelInk
}

/// A session on the track: its sport's glyph on glass while it is to come, filled with its sport's hue
/// once done, pale when it was missed.
struct SteelSeat: View {
    let look: SteelSeatLook
    static let diameter: CGFloat = 36

    var body: some View {
        SteelKnob(symbol: look.symbol, tint: look.state == .done ? look.ink.color : nil, ink: look.ink.color, diameter: Self.diameter)
            .opacity(look.state == .missed ? 0.5 : 1)
    }
}
