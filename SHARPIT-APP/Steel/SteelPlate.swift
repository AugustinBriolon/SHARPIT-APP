import SwiftUI

/// The brushed steel every page is laid on. A picture, not a shader: it never moves, so it costs
/// one texture.
struct SteelPlate: View {
    var body: some View {
        SteelColor.plate
            .overlay { Image(.steelPlate).resizable().scaledToFill() }
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

extension View {
    /// Lays a page on the steel. The app's root rounds every font for the Clinique screens, and Geist
    /// carries rounded shapes: a steel page asks for the plain ones.
    func steelPage() -> some View {
        fontDesign(.default).background { SteelPlate() }
    }
}
