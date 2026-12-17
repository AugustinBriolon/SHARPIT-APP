import SwiftUI

/// « Ce soir » on Résumé (the athlete's call, 2026-12-17): when to be in bed, read big, the screens
/// and the night's need on one line under it, the need drawn when something adds to it. A tap opens
/// Sommeil, where the reasons are.
struct TonightSection: View {
    let sleep: V1SleepResponse
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Ce soir")
                        .font(SharpitTypography.sectionTitle)
                        .tracking(SharpitTypography.sectionTitleTracking)
                        .foregroundStyle(SharpitColor.foreground)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
                if let bedtime = sleep.recommendedBedtimeMin {
                    HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
                        Image(systemName: "moon.zzz")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(SharpitColor.pillarSleep)
                            .accessibilityHidden(true)
                        Text("Au lit à \(SleepReadout.clock(bedtime))")
                            .font(SharpitTypography.system(size: 30, weight: .semibold, relativeTo: .title, digits: true))
                            .tracking(-0.8)
                            .foregroundStyle(SharpitColor.foreground)
                    }
                }
                if let line = SleepSheetReadout.tonightLine(sleep) {
                    Text(line)
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                }
                if let debt = TonightReadout.debtLine(sleep) {
                    Text(debt)
                        .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .footnote))
                        .foregroundStyle(CliniqueStatus.watch.foreground)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Ouvre Sommeil"))
    }
}

enum TonightReadout {
    /// Shown once the server has a bedtime for tonight.
    static func isWorthShowing(_ sleep: V1SleepResponse) -> Bool {
        sleep.recommendedBedtimeMin != nil
    }

    /// « 1 h 36 de dette sur 7 nuits », from half an hour owed; nil otherwise.
    static func debtLine(_ sleep: V1SleepResponse) -> String? {
        guard let debt = sleep.debt7Min, debt >= 30 else { return nil }
        return String(localized: "\(SleepReadout.duration(debt)) de dette sur 7 nuits")
    }
}
