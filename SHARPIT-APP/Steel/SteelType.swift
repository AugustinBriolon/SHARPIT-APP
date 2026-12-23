import SwiftUI

/// Geist, the one typeface of the steel design, growing with the athlete's text size.
enum SteelType {
    static let family = "Geist"

    static func font(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(family, size: size, relativeTo: style).weight(weight)
    }

    static let button = font(19, weight: .medium)
    static let row = font(19)
    static let label = font(17)
    static let note = font(15, relativeTo: .subheadline)
    static let caption = font(13, relativeTo: .footnote)
}

/// A sentence that carries a page. Large Geist is set tight, and stays as tight at every text size.
struct SteelSentence: View {
    private let text: String
    @ScaledMetric private var size: CGFloat

    init(_ text: String, size: CGFloat = 30) {
        self.text = text
        _size = ScaledMetric(wrappedValue: size, relativeTo: .title)
    }

    var body: some View {
        Text(text)
            .font(.custom(SteelType.family, fixedSize: size))
            .tracking(-size * 0.043)
            .fixedSize(horizontal: false, vertical: true)
    }
}
