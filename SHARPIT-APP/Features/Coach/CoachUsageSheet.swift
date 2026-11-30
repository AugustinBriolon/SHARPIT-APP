import SwiftUI

/// « Consommation » — what is left of the coach budget, read in exchanges: the count big, what it
/// is out of and over which window, a bar of what remains, and one sentence only when the budget
/// asks something of the athlete. No tier pill: the sheet is about the budget, not the plan
/// (the athlete's call, 2026-11-30).
struct CoachUsageSheet: View {
    let quota: V1CoachQuota?
    let onUpgrade: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
            CliniqueSheetTitle(String(localized: "Consommation"))
            if let quota {
                usage(quota)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, SharpitSpacing.xl)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SharpitColor.card)
        .cliniqueSheetCross { dismiss() }
        .presentationDetents([.height(Self.height(for: quota))])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    private func usage(_ quota: V1CoachQuota) -> some View {
        let level = CoachQuotaReadout.level(quota)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
                Text("\(max(0, quota.remainingQuestions))")
                    .font(SharpitTypography.system(size: 52, weight: .semibold, relativeTo: .largeTitle, digits: true))
                    .tracking(-1.5)
                    .foregroundStyle(SharpitColor.foreground)
                    .contentTransition(.numericText())
                Text(CoachQuotaReadout.remainingCaption(quota))
                    .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body))
                    .foregroundStyle(SharpitColor.foreground)
            }
            Text(CoachQuotaReadout.window(quota))
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .padding(.top, 2)
            SharpitBarTrack(fraction: CoachQuotaReadout.remainingFraction(quota), tone: Self.tone(level))
                .frame(height: 6)
                .padding(.top, SharpitSpacing.md)
                .accessibilityHidden(true)
            if let note = CoachQuotaReadout.note(quota) {
                Text(note)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(level == .ample ? SharpitColor.slate : SharpitColor.statusWatchForeground)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, SharpitSpacing.sm)
            }
            if !quota.isPro {
                Button { onUpgrade() } label: { Text("Passer Pro").frame(maxWidth: .infinity) }
                    .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                    .padding(.top, SharpitSpacing.lg)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The bar takes the coach's hue while there is room, the watch then alert ink as it runs out.
    static func tone(_ level: CoachQuotaReadout.Level?) -> Color {
        switch level {
        case .low: SharpitColor.statusWatchMark
        case .spent: SharpitColor.statusAlertMark
        case .ample, nil: SharpitColor.pillarCoach
        }
    }

    private static func height(for quota: V1CoachQuota?) -> CGFloat {
        guard let quota else { return 210 }
        var height: CGFloat = 210
        if CoachQuotaReadout.note(quota) != nil { height += 44 }
        if !quota.isPro { height += 76 }
        return height
    }
}

/// The bar's « Consommation » button: the gauge's needle follows the spend, and from
/// `CoachQuotaReadout.lowThreshold` a dot in the watch (then alert) ink says it is running out —
/// in place of the line that used to sit under the composer.
struct CoachUsageBarIcon: View {
    let level: CoachQuotaReadout.Level?

    var body: some View {
        Image(systemName: CoachQuotaReadout.symbol(level))
            .contentTransition(.symbolEffect(.replace))
            .overlay(alignment: .topTrailing) {
                if level == .low || level == .spent {
                    Circle()
                        .fill(CoachUsageSheet.tone(level))
                        .frame(width: 8, height: 8)
                        .offset(x: 4, y: -3)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .animation(SharpitMotion.selection, value: level)
            .accessibilityLabel(Text("Consommation"))
            .accessibilityValue(Text(CoachQuotaReadout.accessibilityValue(level) ?? ""))
    }
}
