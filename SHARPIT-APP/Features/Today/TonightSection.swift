import SwiftUI

/// « Ce soir » on Résumé, under Nutrition: one row as a session's (the athlete's call, 2026-12-17,
/// after the dial read as a puzzle): the sleep hue's moon on its tile, « Au lit à 22:30 », the night it
/// buys and the wake under it, the 7-night debt at the row's end when it is worth naming. The screens'
/// hour stays on Sommeil, which a tap opens.
struct TonightSection: View {
    let sleep: V1SleepResponse
    let onOpen: () -> Void

    var body: some View {
        if let night = TonightReadout.night(sleep) {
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
                    HStack(alignment: .center, spacing: 14) {
                        Image(systemName: "moon.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(SharpitColor.pillarSleep)
                            .frame(width: SharpitTokens.tileSize, height: SharpitTokens.tileSize)
                            .background(SharpitColor.pillarSleep.opacity(0.14), in: Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Au lit à \(night.bedtime)")
                                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body, digits: true))
                                .foregroundStyle(SharpitColor.foreground)
                            Text("\(night.need) de sommeil · réveil \(night.wake)")
                                .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                                .foregroundStyle(SharpitColor.slate)
                        }
                        Spacer(minLength: SharpitSpacing.xs)
                        if let debt = night.debt {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(debt)
                                    .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .subheadline, digits: true))
                                Text("de dette")
                                    .font(SharpitTypography.meta)
                            }
                            .foregroundStyle(CliniqueStatus.watch.foreground)
                        }
                    }
                    .padding(.vertical, SharpitSpacing.xs)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(TonightReadout.spoken(night))
            .accessibilityHint(Text("Ouvre Sommeil"))
        }
    }
}

enum TonightReadout {
    struct Night: Equatable {
        let bedtime: String
        let wake: String
        let need: String
        /// Where bedtime and the night's length sit on the day, 0 to 1 from midnight.
        let start: Double
        let length: Double
        let windDown: String?
        let debt: String?
    }

    /// Nil until the server has a bedtime for tonight.
    static func night(_ sleep: V1SleepResponse) -> Night? {
        guard let bed = sleep.recommendedBedtimeMin else { return nil }
        let need = sleep.sleepNeededMin ?? sleep.recommendedDurationMin ?? sleep.targetMin
        let day = 1_440.0
        let bedOnClock = (bed.truncatingRemainder(dividingBy: day) + day).truncatingRemainder(dividingBy: day)
        let wake = (bedOnClock + need).truncatingRemainder(dividingBy: day)
        return Night(
            bedtime: SleepReadout.clock(bedOnClock),
            wake: SleepReadout.clock(wake),
            need: SleepReadout.duration(need),
            start: bedOnClock / day,
            length: min(max(need / day, 0), 1),
            windDown: sleep.windDownStartMin.map { SleepReadout.clock($0) },
            debt: sleep.debt7Min.flatMap { $0 >= 30 ? SleepReadout.duration($0) : nil }
        )
    }

    static func isWorthShowing(_ sleep: V1SleepResponse) -> Bool { night(sleep) != nil }

    static func spoken(_ night: Night) -> String {
        [
            String(localized: "Ce soir"),
            String(localized: "coucher \(night.bedtime)"),
            String(localized: "réveil \(night.wake)"),
            String(localized: "\(night.need) de sommeil"),
            night.windDown.map { String(localized: "écrans coupés à \($0)") },
            night.debt.map { String(localized: "dette \($0)") },
        ].compactMap { $0 }.joined(separator: ", ")
    }
}
