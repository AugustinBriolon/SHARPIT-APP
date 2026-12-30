import SwiftUI

/// A figure with its unit muted beside it, at row size: « 3 590 kg », « 12 × ».
struct SharpitRowFigure: View {
    let value: String
    var unit: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(SharpitTypography.data)
                .foregroundStyle(SharpitColor.foreground)
            if let unit {
                Text(unit)
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .lineLimit(1)
        // At the accessibility sizes a six-figure load is wider than the screen: it shrinks
        // rather than push its card off the edge.
        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.5 : 1)
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
    }
}
