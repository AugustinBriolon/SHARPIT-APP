import SwiftUI

extension View {
    /// Lays a page on the app's own sheet colour, its text in ink.
    func steelPage() -> some View {
        foregroundStyle(SharpitColor.foreground).background { SharpitColor.card.ignoresSafeArea() }
    }

    /// What answers a touch: the system's glass, which lights and stretches under the finger.
    /// Barely tinted: on a bare white page clear glass has nothing to bend, and could not be told from it.
    func steelGlass(in shape: some Shape = .capsule) -> some View {
        glassEffect(.regular.tint(SharpitColor.slate.opacity(0.09)).interactive(), in: shape)
    }

    /// The quiet fill of what is written in, or simply laid there.
    func steelTile(in shape: some Shape = .capsule) -> some View {
        background(SharpitColor.tile, in: shape)
    }
}
