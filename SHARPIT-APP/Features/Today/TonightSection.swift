import SwiftUI

/// « Ce soir » on Résumé, the night dial the athlete picked (2026-12-17, proposal A of three): a
/// 24-hour dial, midnight at the top, the night to come drawn in the sleep hue from bedtime to wake,
/// the hours of sleep it holds in its centre; bedtime and wake read big beside it; the screens off and
/// the 7-night debt on one line under it. A tap opens Sommeil.
struct TonightSection: View {
    let sleep: V1SleepResponse
    let onOpen: () -> Void

    var body: some View {
        if let night = TonightReadout.night(sleep) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: SharpitSpacing.md) {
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
                    HStack(spacing: SharpitSpacing.lg) {
                        TonightDial(night: night)
                            .frame(width: 132, height: 132)
                        VStack(alignment: .leading, spacing: 14) {
                            figure(String(localized: "Coucher"), night.bedtime)
                            figure(String(localized: "Réveil"), night.wake)
                        }
                        Spacer(minLength: 0)
                    }
                    if night.windDown != nil || night.debt != nil {
                        VStack(spacing: 0) {
                            CliniqueDivider()
                            HStack {
                                if let windDown = night.windDown {
                                    Text("Écrans coupés à \(windDown)")
                                        .foregroundStyle(SharpitColor.slate)
                                }
                                Spacer(minLength: SharpitSpacing.xs)
                                if let debt = night.debt {
                                    Text("Dette \(debt)")
                                        .fontWeight(.semibold)
                                        .foregroundStyle(CliniqueStatus.watch.foreground)
                                }
                            }
                            .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .subheadline, digits: true))
                            .padding(.vertical, 12)
                            CliniqueDivider()
                        }
                    }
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

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
            Text(value)
                .font(SharpitTypography.system(size: 24, weight: .semibold, relativeTo: .title2, digits: true))
                .foregroundStyle(SharpitColor.foreground)
        }
    }
}

/// The 24-hour dial: a quiet ring, the night as an arc in the sleep hue, the quarters dotted inside.
private struct TonightDial: View {
    let night: TonightReadout.Night
    private let line: CGFloat = 14

    var body: some View {
        ZStack {
            Circle()
                .stroke(SharpitColor.tile, lineWidth: line)
            Circle()
                .trim(from: 0, to: night.length)
                .stroke(SharpitColor.pillarSleep, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90 + night.start * 360))
            VStack(spacing: 0) {
                Text(night.need)
                    .font(SharpitTypography.system(size: 22, weight: .semibold, relativeTo: .title3, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text("de sommeil")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
            .padding(.horizontal, line + 6)
            // Midnight, 6 h, noon and 18 h as dots just inside the ring.
            GeometryReader { geo in
                let radius = geo.size.width / 2 - line - 5
                ForEach(0..<4, id: \.self) { quarter in
                    let angle = Double(quarter) * .pi / 2
                    Circle()
                        .fill(SharpitColor.slate.opacity(quarter == 0 ? 0.9 : 0.45))
                        .frame(width: 3, height: 3)
                        .position(
                            x: geo.size.width / 2 + radius * sin(angle),
                            y: geo.size.height / 2 - radius * cos(angle)
                        )
                }
            }
        }
        .padding(line / 2)
        .accessibilityHidden(true)
    }
}

enum TonightReadout {
    struct Night: Equatable {
        let bedtime: String
        let wake: String
        let need: String
        /// Where bedtime and the night's length sit on the dial, 0 to 1 from midnight.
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
