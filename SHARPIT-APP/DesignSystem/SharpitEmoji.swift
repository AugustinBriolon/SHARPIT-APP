import SwiftUI

/// An Apple emoji where a thing is named — a food, the weather, a body, a habit (`docs/adr/0044`).
/// Sized like the symbol it stands for and scaled with the text; never a control's glyph.
struct SharpitEmoji: View {
    let emoji: String
    @ScaledMetric private var size: CGFloat

    init(_ emoji: String, size: CGFloat = 17, relativeTo style: Font.TextStyle = .body) {
        self.emoji = emoji
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    var body: some View {
        Text(emoji)
            .font(.system(size: size))
            .accessibilityHidden(true)
    }
}
