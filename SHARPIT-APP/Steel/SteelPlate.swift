import SwiftUI

extension View {
    /// Lays a page on the app's own sheet colour, its text in ink.
    /// A page of cards stands on the tinted ground they lift from (`docs/adr/0110`).
    func steelPage(isOfCards: Bool = false) -> some View {
        foregroundStyle(SharpitColor.foreground).background {
            if isOfCards {
                // A touch of night at the head, gone before the first figures.
                SharpitElevatedColor.groupedCanvas
                    .overlay(alignment: .top) { LinearGradient(colors: [SharpitColor.pillarSleep.opacity(0.13), .clear], startPoint: .top, endPoint: .bottom).frame(height: 400) }
                    .ignoresSafeArea()
            } else {
                SharpitColor.card.ignoresSafeArea()
            }
        }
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
