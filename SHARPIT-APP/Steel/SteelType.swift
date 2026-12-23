import SwiftUI

/// SF Pro in the app's two weights, growing with the athlete's text size.
enum SteelType {
    static func font(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        SharpitTypography.system(size: size, weight: weight == .regular ? .regular : .semibold, relativeTo: style)
    }

    /// A size that does not grow: inside a drawing, or already scaled.
    static func fixed(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .default) }

    static let button = font(16, weight: .semibold)
    static let row = font(16, weight: .semibold)
    static let label = font(16)
    static let note = font(14, relativeTo: .subheadline)
    static let caption = font(12, relativeTo: .footnote)
}

/// A sentence that carries a page.
struct SteelSentence: View {
    private let text: String
    @ScaledMetric private var size: CGFloat

    init(_ text: String, size: CGFloat = 30) {
        self.text = text
        _size = ScaledMetric(wrappedValue: (size * 0.88).rounded(), relativeTo: .title)
    }

    var body: some View {
        Text(text)
            .font(SteelType.fixed(size, weight: .semibold))
            .tracking(-size * 0.018)
            .fixedSize(horizontal: false, vertical: true)
    }
}
