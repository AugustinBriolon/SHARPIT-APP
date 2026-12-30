import SwiftUI

/// How hard the session was on the body: a word from the zones, and the load against a usual day.
struct SteelEffortCard: View {
    let effort: SteelEffortReading?
    let load: SteelWideRule?
    /// Without a usual day to stand against, the load is only a figure.
    let bareLoad: Double?

    var body: some View {
        SteelDoneCard(title: String(localized: "Effort mesuré"), symbol: "flame") {
            if let effort {
                HStack(spacing: SharpitSpacing.md) {
                    SteelEffortSteps(level: effort.level)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(effort.name).font(SteelType.font(23, weight: .semibold, relativeTo: .title3)).tracking(-0.4)
                        Text(effort.why).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if effort != nil, load != nil || bareLoad != nil { CliniqueDivider() }
            if let load { load } else if let bareLoad { SteelNamedFigure(figure: .init(String(localized: "Charge"), "\(Int(bareLoad.rounded()))")) }
        }
    }
}

/// Five steps, filled up to the effort, each in its zone's colour.
private struct SteelEffortSteps: View {
    let level: Int
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let heats = SteelZones.heats(5)
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<5, id: \.self) { step in
                Capsule().fill(step <= level ? SteelColor.line(heats[step], isDark: colorScheme == .dark) : SharpitColor.divider)
                    .frame(width: 7, height: 14 + CGFloat(step) * 7)
            }
        }
        .frame(height: 42, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// Every figure of the session, two by two, to be read.
struct SteelFiguresCard: View {
    let figures: [SteelDoneFigure]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SteelDoneCard {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: SharpitSpacing.md, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: SharpitSpacing.md) {
                ForEach(figures) { SteelNamedFigure(figure: $0) }
            }
        }
    }
}

/// The heart from start to finish, on the athlete's zones.
struct SteelHeartCard: View {
    let recording: SteelRecording
    let heart: SteelMeasure
    let ghost: SteelDoneGhost?
    let held: SteelHeld<Double>

    var body: some View {
        SteelDoneCard(title: String(localized: "Fréquence cardiaque"), symbol: "heart") {
            ZStack(alignment: .leading) {
                HStack(spacing: SharpitSpacing.sm) {
                    SteelNamedFigure(figure: .init(String(localized: "Moyenne"), heart.total, unit: "bpm"), size: 19)
                    if let pulse = recording.pulse {
                        SteelNamedFigure(figure: .init(String(localized: "Min"), "\(Int(pulse.low.rounded()))", unit: "bpm"), size: 19)
                        SteelNamedFigure(figure: .init(String(localized: "Max"), "\(Int(pulse.high.rounded()))", unit: "bpm"), size: 19)
                    }
                }
                .opacity(held.value == nil ? 1 : 0)
                if let at = held.value { Text(recording.moment(of: heart, at: at)).font(SteelType.row).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7) }
            }
            SteelDeferred { SteelDoneLine(recording: recording, measure: heart, morph: SteelMorph(from: nil, to: heart), ghost: ghost, held: held) }
        }
    }
}

/// What a line sums up to, or the moment under the finger.
struct SteelReadLine: View {
    let recording: SteelRecording
    let measure: SteelMeasure
    let held: SteelHeld<Double>

    var body: some View {
        Text(held.value.map { recording.moment(of: measure, at: $0) } ?? measure.summary ?? measure.kind.name)
            .font(SteelType.row).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// What stands behind a line, and how long the axis is against this session.
struct SteelDoneGhost {
    let drawn: SteelTrace.Ghost
    let axis: Double
    let name: String
}

/// One line of the session with its marks, its hours and the finger that reads it.
struct SteelDoneLine: View {
    let recording: SteelRecording
    let measure: SteelMeasure
    let morph: SteelMorph
    var blend = 1.0
    let ghost: SteelDoneGhost?
    let held: SteelHeld<Double>

    var body: some View {
        let axis = max(ghost?.axis ?? 1, 0.01)
        VStack(alignment: .leading, spacing: 0) {
            if let ghost { Text(ghost.name).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
            SteelChart(
                morph: morph, blend: blend, seconds: (recording.detail.duration ?? 0) * axis, share: min(1, 1 / axis), ghost: ghost?.drawn, finger: held.value,
                tall: recording.detail.type == .hike && measure.kind == .climb ? 180 : 130
            ) { held.value = $0 }
                .accessibilityElement()
                .accessibilityLabel("\(measure.kind.name), minute par minute")
                .accessibilityValue(held.value.map { recording.moment(of: measure, at: $0) } ?? measure.summary ?? "")
                .accessibilityAdjustableAction { held.value = min(1, max(0, (held.value ?? 0) + ($0 == .increment ? 0.05 : -0.05))) }
        }
    }
}

/// The time in each zone, a line each, the hardest first as on the curve.
struct SteelZonesCard: View {
    let title: String
    let symbol: String
    let zones: [V1ActivityAnalysis.Zone]
    let unit: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // As wide in every row, or the bars would not compare.
        let clock: CGFloat = zones.contains { $0.seconds >= 3_600 } ? 58 : 42
        let heats = SteelZones.heats(zones.count), whole = max(1, zones.reduce(0) { $0 + $1.seconds })
        SteelDoneCard(title: title, symbol: symbol) {
            VStack(spacing: SharpitSpacing.sm) {
                ForEach(Array(zones.enumerated().reversed()), id: \.element.id) { index, zone in
                    row(index, zone, color: SteelColor.line(heats[index], isDark: colorScheme == .dark), share: zone.seconds / whole, clock: clock)
                }
            }
        }
    }

    private func row(_ index: Int, _ zone: V1ActivityAnalysis.Zone, color: Color, share: Double, clock: CGFloat) -> some View {
        HStack(spacing: SharpitSpacing.xs) {
            Text(verbatim: "\(index + 1)").font(SteelType.font(16, weight: .semibold)).frame(minWidth: 12)
            VStack(alignment: .leading, spacing: 0) {
                if zones.count == 5 { Text(SteelEffortReading.name(index)).font(SteelType.font(14, weight: .medium, relativeTo: .subheadline)) }
                Text(SteelZones.range(zone, unit: unit)).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            }
            .frame(width: typeSize.isAccessibilitySize ? 120 : 86, alignment: .leading)
            SteelShareBar(share: share, color: color)
            Text("\(Int((share * 100).rounded())) %").font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline)).frame(width: 44, alignment: .trailing)
            Text(SteelMeasureWords.clock(zone.seconds)).font(SteelType.note).foregroundStyle(SharpitColor.slate).frame(width: clock, alignment: .trailing)
        }
        .lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
        .opacity(zone.seconds < 1 ? 0.45 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Zone \(index + 1)")
    }
}

/// How fast the heart came down once the effort eased.
struct SteelRecoveryCard: View {
    let recovery: SteelHeartRecovery
    let date: Date

    var body: some View {
        SteelDoneCard(title: String(localized: "Récupération du cœur"), symbol: "arrow.down.heart") {
            HStack(alignment: .bottom, spacing: SharpitSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: "−\(recovery.drop)").font(SteelType.font(26, weight: .semibold, relativeTo: .title2)).tracking(-0.4)
                        Text("bpm en 1 min").font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    }
                    Text("De \(recovery.from) à \(recovery.to), à \(SteelMomentLines.hour(of: date.addingTimeInterval(recovery.start)))").font(SteelType.note).foregroundStyle(SharpitColor.slate)
                }
                .lineLimit(1).minimumScaleFactor(0.7).monospacedDigit().layoutPriority(1)
                SteelFallingLine(values: recovery.beats).stroke(SteelInk.rose.color, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .steelTraced(duration: 0.8).frame(maxWidth: .infinity).frame(height: 44).accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            // How a health figure is worked out is said beside it (App Review 1.4.1).
            Text("Ta plus forte baisse en une minute pendant la séance, lue sur ta montre. Un indicateur, pas un avis médical.")
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
        }
    }
}

nonisolated private struct SteelFallingLine: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        guard values.count > 1, let low = values.min(), let high = values.max(), high > low else { return Path() }
        return Path { path in
            path.addLines(values.enumerated().map { index, value in
                CGPoint(x: rect.minX + rect.width * Double(index) / Double(values.count - 1), y: rect.maxY - rect.height * (value - low) / (high - low))
            })
        }
    }
}

/// What the session asked of each muscle: a share worked out from the sport or the exercises, never measured.
struct SteelMusclesCard: View {
    let shares: [SteelMuscleLoad.Portion]
    let color: Color

    var body: some View {
        SteelDoneCard(title: String(localized: "Répartition estimée"), symbol: "figure.arms.open") {
            VStack(spacing: SharpitSpacing.sm) {
                ForEach(shares) { portion in
                    HStack(spacing: SharpitSpacing.sm) {
                        SteelMuscleSign(muscle: portion.muscle, percent: 0, side: 36, ink: color)
                        Text(ExerciseAnatomy.muscle(portion.muscle.rawValue)).font(SteelType.font(14, weight: .medium, relativeTo: .subheadline)).lineLimit(2).minimumScaleFactor(0.8).frame(width: 96, alignment: .leading)
                        SteelShareBar(share: Double(portion.percent) / Double(max(1, shares.first?.percent ?? 1)), color: color)
                        Text("\(portion.percent) %").font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline)).monospacedDigit().frame(minWidth: 38, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
