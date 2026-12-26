import SwiftUI

/// What stands for a thing at the head of its line.
enum SteelMark: Hashable {
    case symbol(String)
    /// Two letters, where the thing is known by them.
    case letters(String)
    case drawing(ImageResource)
}

/// A glyph on its round tile: in its own hue once on, done, or naming a sport; slate on the neutral
/// tile while it is off or simply opens a page.
struct SteelEngraving: View {
    let mark: SteelMark
    var ink: SteelInk = .copper
    var isLit = false
    var size: CGFloat = 28
    /// The glyph keeps its hue while off; only the tile then says it is on.
    var isInked = false

    /// The tile stands out of the glyph's own frame.
    private var side: CGFloat { size * 1.36 }

    var body: some View {
        glyph
            .foregroundStyle(isLit || isInked ? ink.color : SharpitColor.slate)
            .frame(width: side, height: side)
            .background(isLit ? ink.color.opacity(0.14) : SharpitColor.tile, in: .circle)
            .animation(SharpitMotion.selection, value: isLit)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var glyph: some View {
        switch mark {
        case .symbol(let name): Image(systemName: name).font(.system(size: size * 0.58, weight: .medium))
        case .letters(let text): Text(verbatim: text).font(SteelType.fixed(size * 0.5, weight: .semibold)).fixedSize()
        case .drawing(let image): Image(image).renderingMode(.template).resizable().scaledToFit().frame(width: size * 0.8, height: size * 0.8)
        }
    }
}
