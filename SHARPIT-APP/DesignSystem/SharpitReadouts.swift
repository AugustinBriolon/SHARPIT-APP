import SwiftUI

/// How sure the reading is, as a quiet closing line — the last step of the causal column.
struct SharpitConfidenceLine: View {
    let pct: Double?

    var body: some View {
        if let pct {
            let rounded = Int(pct.rounded())
            HStack(spacing: SharpitSpacing.xs) {
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { index in
                        Capsule()
                            .fill(index < ConfidenceBars.filled(fromPct: rounded)
                                  ? SharpitColor.primary
                                  : SharpitColor.divider)
                            .frame(width: 10, height: 4)
                    }
                }
                Text("Confiance \(rounded) %")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Confiance \(rounded) pour cent")
        }
    }
}
