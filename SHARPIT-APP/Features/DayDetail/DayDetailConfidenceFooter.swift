import SwiftUI

/// The closing line of a reading: how sure it is, and what it stands on.
struct DayDetailConfidenceFooter: View {
    let pct: Double?
    let note: String

    var body: some View {
        VStack(spacing: SharpitSpacing.xxs) {
            SharpitConfidenceLine(pct: pct)
            Text(note)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
        }
        .frame(maxWidth: .infinity)
    }
}
