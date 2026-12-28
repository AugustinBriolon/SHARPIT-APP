import SwiftData
import SwiftUI

// MARK: - Markers

/// A section's name, over its table.
struct SanteSectionTitle: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(SharpitTypography.sectionTitle)
            .tracking(SharpitTypography.sectionTitleTracking)
            .foregroundStyle(SharpitColor.foreground)
            .padding(.bottom, SharpitSpacing.sm)
            .accessibilityAddTraits(.isHeader)
    }
}
