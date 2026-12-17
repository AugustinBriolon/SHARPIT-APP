import SwiftUI

/// « Ce soir » on Résumé (the athlete's call, 2026-12-17; the first big « Au lit à 22:30 » was turned
/// down): the evening as a short line of time — screens off, in bed, awake — the night itself in the
/// sleep hue, each moment's hour under it. The 7-night debt, when it is worth naming, closes it. A tap
/// opens Sommeil.
struct TonightSection: View {
    let sleep: V1SleepResponse
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Ce soir")
                        .font(SharpitTypography.sectionTitle)
                        .tracking(SharpitTypography.sectionTitleTracking)
                        .foregroundStyle(SharpitColor.foreground)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: SharpitSpacing.xs)
                    if let need = TonightReadout.need(sleep) {
                        Text(need)
                            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                    }
                    Image(systemName: "arrow.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
                TonightTrack(moments: TonightReadout.moments(sleep))
                if let debt = TonightReadout.debtLine(sleep) {
                    Label(debt, systemImage: "exclamationmark.circle")
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote, digits: true))
                        .foregroundStyle(CliniqueStatus.watch.foreground)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TonightReadout.spoken(sleep))
        .accessibilityHint(Text("Ouvre Sommeil"))
    }
}

/// The moments on one line: a dotted lead-in to bed, the night as a bar in the sleep hue, each
/// moment's hour and name under its dot.
private struct TonightTrack: View {
    let moments: [TonightReadout.Moment]

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    ForEach(Array(zip(moments, moments.dropFirst())), id: \.0.id) { from, to in
                        let x0 = width * from.at, x1 = width * to.at
                        if to.isNight {
                            Capsule()
                                .fill(SharpitColor.pillarSleep.opacity(0.85))
                                .frame(width: max(x1 - x0, 6), height: 8)
                                .offset(x: x0)
                        } else {
                            Path { path in
                                path.move(to: CGPoint(x: x0, y: 4))
                                path.addLine(to: CGPoint(x: x1, y: 4))
                            }
                            .stroke(SharpitColor.slate.opacity(0.5), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 5]))
                        }
                    }
                    ForEach(moments) { moment in
                        Circle()
                            .fill(SharpitColor.card)
                            .overlay(Circle().strokeBorder(moment.isNight || moment.id == "bed" ? SharpitColor.pillarSleep : SharpitColor.slate, lineWidth: 2))
                            .frame(width: 12, height: 12)
                            .offset(x: width * moment.at - 6, y: -2)
                    }
                }
            }
            .frame(height: 8)
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(moments.enumerated()), id: \.element.id) { index, moment in
                    VStack(alignment: alignment(index), spacing: 2) {
                        Text(moment.clock)
                            .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body, digits: true))
                            .foregroundStyle(SharpitColor.foreground)
                        Text(moment.label)
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                    }
                    .frame(maxWidth: .infinity, alignment: frameAlignment(index))
                }
            }
        }
        .padding(.horizontal, 6)
    }

    private func alignment(_ index: Int) -> HorizontalAlignment {
        index == 0 ? .leading : (index == moments.count - 1 ? .trailing : .center)
    }

    private func frameAlignment(_ index: Int) -> Alignment {
        index == 0 ? .leading : (index == moments.count - 1 ? .trailing : .center)
    }
}

enum TonightReadout {
    struct Moment: Identifiable, Equatable {
        let id: String
        let label: String
        let clock: String
        /// Its place along the evening, 0 to 1.
        let at: Double
        /// True for the end of the night: the bar before it is sleep.
        var isNight = false
    }

    /// Shown once the server has a bedtime for tonight.
    static func isWorthShowing(_ sleep: V1SleepResponse) -> Bool {
        sleep.recommendedBedtimeMin != nil
    }

    /// Screens off (when known), in bed, awake after the night's need — placed by their hours.
    static func moments(_ sleep: V1SleepResponse) -> [Moment] {
        guard let bed = sleep.recommendedBedtimeMin else { return [] }
        let need = sleep.sleepNeededMin ?? sleep.recommendedDurationMin ?? sleep.targetMin
        let start = sleep.windDownStartMin.map { $0 > bed ? $0 - 1_440 : $0 } ?? bed
        let wake = bed + need
        let span = max(wake - start, 1)
        var moments: [Moment] = []
        if let windDown = sleep.windDownStartMin, start < bed {
            moments.append(Moment(id: "screens", label: String(localized: "Écrans coupés"), clock: SleepReadout.clock(windDown), at: 0))
        }
        moments.append(Moment(id: "bed", label: String(localized: "Au lit"), clock: SleepReadout.clock(bed), at: (bed - start) / span))
        moments.append(Moment(id: "wake", label: String(localized: "Réveil"), clock: SleepReadout.clock(wake.truncatingRemainder(dividingBy: 1_440)), at: 1, isNight: true))
        return moments
    }

    /// « Besoin 8 h 15 ».
    static func need(_ sleep: V1SleepResponse) -> String? {
        (sleep.sleepNeededMin ?? sleep.recommendedDurationMin).map { String(localized: "Besoin \(SleepReadout.duration($0))") }
    }

    /// « 1 h 36 de dette sur 7 nuits », from half an hour owed; nil otherwise.
    static func debtLine(_ sleep: V1SleepResponse) -> String? {
        guard let debt = sleep.debt7Min, debt >= 30 else { return nil }
        return String(localized: "\(SleepReadout.duration(debt)) de dette sur 7 nuits")
    }

    static func spoken(_ sleep: V1SleepResponse) -> String {
        let moments = moments(sleep).map { "\($0.label) \($0.clock)" }
        return ([String(localized: "Ce soir")] + moments + [need(sleep), debtLine(sleep)].compactMap { $0 }).joined(separator: ", ")
    }
}
