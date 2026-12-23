import SwiftUI

extension View {
    /// Lays a page on the app's own sheet colour, its text in ink.
    func steelPage() -> some View {
        foregroundStyle(SharpitColor.foreground).background { SharpitColor.card.ignoresSafeArea() }
    }

    /// The quiet fill of what is touched inside a page: glass is kept for what floats over it.
    func steelTile(in shape: some Shape = .capsule) -> some View {
        background(SharpitColor.tile, in: shape)
    }
}
