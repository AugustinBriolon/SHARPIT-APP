import SwiftUI

/// What a list says when it has nothing to show and nothing is wrong (the athlete's call,
/// 2026-11-29: a blank page read as broken). A check in its good tint on a glass disc, the
/// sentence that says so, and what would fill it — never an empty sheet.
struct SharpitAllClear: View {
    let title: String
    var detail: String? = nil
    var symbol = "checkmark"

    var body: some View {
        VStack(spacing: SharpitSpacing.sm) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(SharpitColor.statusGoodMark)
                .frame(width: 52, height: 52)
                .sharpitGlassTrack(in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
                .multilineTextAlignment(.center)
            if let detail {
                Text(detail)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, SharpitSpacing.lg)
        .accessibilityElement(children: .combine)
    }
}
