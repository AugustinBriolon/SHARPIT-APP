import SwiftUI

/// How hard the session was: the share of time that makes the word, in its zone's colour.
struct SteelEffortCard: View {
    let effort: SteelEffortReading
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let color = SteelColor.line(SteelZones.heats(5)[effort.level], isDark: colorScheme == .dark), percent = Int((effort.share * 100).rounded())
        SteelSessionPart {
            HStack(spacing: SharpitSpacing.sm) {
                ZStack {
                    Circle().stroke(SteelShareBar.track, lineWidth: 6)
                    Circle().trim(from: 0, to: effort.share).stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)).steelTraced(duration: 0.8)
                    Text(verbatim: "\(percent)%").font(SteelType.fixed(14, weight: .bold)).foregroundStyle(color).monospacedDigit()
                }
                .frame(width: 50, height: 50).padding(3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(effort.name).font(SteelType.font(16, weight: .semibold, relativeTo: .headline))
                    Text(effort.why).font(SteelType.font(14, relativeTo: .footnote)).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(effort.name)
            .accessibilityValue(effort.why)
        }
    }
}

/// The figure a session is told by, large, then the others.
struct SteelFiguresCard: View {
    let lead: SteelDoneFigure
    let others: [SteelDoneFigure]
    /// Given, the first figure answers to a touch.
    var choices: [SteelChoice] = []
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if others.count == 1 {
            // Side by side in two halves, and further apart when the first is long.
            SteelBeside(alignment: .lastTextBaseline, spacing: SharpitSpacing.lg) {
                first.frame(minWidth: 158, alignment: .leading).layoutPriority(1)
                SteelNamedFigure(figure: others[0], size: 26)
            }
        } else {
            VStack(alignment: .leading, spacing: 20) {
                first
                if !others.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: SharpitSpacing.sm, alignment: .topLeading), count: columns), alignment: .leading, spacing: 20) {
                        ForEach(others) { SteelNamedFigure(figure: $0) }
                    }
                }
            }
        }
    }

    private var columns: Int { typeSize.isAccessibilitySize ? 1 : typeSize > .xLarge ? 2 : 3 }

    @ViewBuilder
    private var first: some View {
        let words = SteelLead(value: lead.value, unit: lead.unit, note: lead.name, opens: !choices.isEmpty)
        if choices.isEmpty { words } else { SteelMenu(choices: choices) { words.contentShape(.rect) } }
    }
}

/// The heart from start to finish, on the athlete's zones.
struct SteelHeartCard: View {
    let recording: SteelRecording
    let heart: SteelMeasure
    let ghost: SteelDoneGhost?
    let held: SteelHeld<Double>
    /// The way to every line together.
    var expand: (() -> Void)?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let heats = SteelZones.heats(recording.heartZones.count)
        SteelSessionPart {
            HStack(alignment: .top) {
                ZStack(alignment: .leading) {
                    SteelLead(value: heart.total, unit: "bpm", note: range).opacity(held.value == nil ? 1 : 0)
                    if let at = held.value { Text(recording.moment(of: heart, at: at)).font(SteelType.row).monospacedDigit() }
                }
                Spacer(minLength: 0)
                if let expand { SteelExpandSign(act: expand).foregroundStyle(SharpitColor.slate) }
            }
            SteelDeferred {
                SteelDoneLine(
                    recording: recording, measure: heart, morph: SteelMorph(from: nil, to: heart), ghost: ghost, held: held,
                    // Each mark is where a zone starts, in that zone's colour.
                    inks: heart.marks.count == heats.count - 1 ? heats.dropFirst().map { SteelColor.line($0, isDark: colorScheme == .dark) } : []
                )
            }
        }
    }

    private var range: String {
        guard let pulse = recording.pulse else { return String(localized: "En moyenne") }
        return String(localized: "En moyenne, de \(Int(pulse.low.rounded())) à \(Int(pulse.high.rounded()))")
    }
}

/// Every line together, from the corner of a part.
struct SteelExpandSign: View {
    let act: () -> Void

    var body: some View {
        Button(action: act) {
            Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 13, weight: .semibold)).frame(width: 44, height: 44, alignment: .trailing).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.vertical, -SharpitSpacing.sm)
        .accessibilityLabel("Toutes les courbes")
    }
}

/// The moment under the finger, in the corner of its part.
struct SteelReadMoment: View {
    let recording: SteelRecording
    let measure: SteelMeasure
    let held: SteelHeld<Double>

    var body: some View {
        if let at = held.value { Text(recording.moment(of: measure, at: at)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6) }
    }
}

/// A hike's way down, and what the legs will say of it.
struct SteelNamedMetres: View {
    let metres: Int
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(metres, format: .number.locale(AppLanguage.locale)).font(SteelType.font(26, weight: .semibold, relativeTo: .title3)).tracking(-0.4)
                Text(verbatim: "m").font(SteelType.note).foregroundStyle(SharpitColor.slate)
            }
            Text(note).font(SteelType.font(14, relativeTo: .footnote)).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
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
    var inks: [Color] = []
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let axis = max(ghost?.axis ?? 1, 0.01)
        VStack(alignment: .leading, spacing: 0) {
            if let ghost { Text(ghost.name).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
            // The line keeps room over itself for a finger's bead: its part has given it some already.
            SteelChart(
                morph: morph, blend: blend, seconds: (recording.detail.duration ?? 0) * axis, share: min(1, 1 / axis), ghost: ghost?.drawn, finger: held.value,
                tall: 200, starts: measure.kind == .heart ? recording.detail.date : nil, inks: inks, bleed: sizeClass == .compact ? SharpitSpacing.lg : 0
            ) { held.value = $0 }
                .padding(.top, -SharpitSpacing.sm)
                .accessibilityElement()
                .accessibilityLabel("\(measure.kind.name), minute par minute")
                .accessibilityValue(held.value.map { recording.moment(of: measure, at: $0) } ?? measure.summary ?? "")
                .accessibilityAdjustableAction { held.value = min(1, max(0, (held.value ?? 0) + ($0 == .increment ? 0.05 : -0.05))) }
        }
    }
}

/// The time in each zone, a line each, from the easiest to the hardest.
struct SteelZonesCard: View {
    let title: String
    let zones: [V1ActivityAnalysis.Zone]
    let unit: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // As wide in every row, or the bars would not compare.
        let clock: CGFloat = zones.contains { $0.seconds >= 3_600 } ? 60 : 44
        let heats = SteelZones.heats(zones.count), whole = max(1, zones.reduce(0) { $0 + $1.seconds })
        SteelSessionPart(title: title) {
            VStack(spacing: 0) {
                ForEach(Array(zones.enumerated()), id: \.element.id) { index, zone in
                    row(index, zone, color: SteelColor.line(heats[index], isDark: colorScheme == .dark), share: zone.seconds / whole, clock: clock)
                }
            }
        } accessory: { Text(unit) }
    }

    private func row(_ index: Int, _ zone: V1ActivityAnalysis.Zone, color: Color, share: Double, clock: CGFloat) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            Text(verbatim: "\(index + 1)").font(SteelType.row).frame(width: 12, alignment: .leading)
            SteelShareBar(share: share, color: color).frame(minWidth: 60)
            Text("\(Int((share * 100).rounded())) %").font(SteelType.row).frame(width: 50, alignment: .trailing)
            Text(SteelMeasureWords.clock(zone.seconds)).font(SteelType.font(14, relativeTo: .footnote)).foregroundStyle(SharpitColor.slate).frame(width: clock, alignment: .trailing)
            Text(SteelZones.range(zone)).font(SteelType.font(14, relativeTo: .footnote)).foregroundStyle(SharpitColor.slate).frame(width: 62, alignment: .trailing)
        }
        .lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
        .padding(.vertical, 8)
        .opacity(zone.seconds < 1 ? 0.4 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Zone \(index + 1)")
    }
}

/// How fast the heart came down once the effort eased.
struct SteelRecoveryCard: View {
    let recovery: SteelHeartRecovery

    var body: some View {
        SteelSessionPart(title: String(localized: "Récupération du cœur")) {
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: "−\(recovery.drop)").font(SteelType.font(26, weight: .semibold, relativeTo: .title3)).tracking(-0.4)
                    Text("bpm en 1 min").font(SteelType.note).foregroundStyle(SharpitColor.slate)
                }
                Spacer(minLength: 8)
                Text("\(recovery.from) à \(recovery.to)").font(SteelType.row).foregroundStyle(SteelInk.plum.color)
            }
            .lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
            .accessibilityElement(children: .combine)
            SteelFalling(values: recovery.beats, color: SteelInk.plum.color).frame(height: 80).steelTraced(duration: 0.8).accessibilityHidden(true)
            // How a health figure is worked out is said beside it (App Review 1.4.1).
            Text("Ta plus forte baisse en une minute pendant la séance, lue sur ta montre. Un indicateur, pas un avis médical.")
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The minute itself, over a veil of its colour, its end a dot.
private struct SteelFalling: View {
    let values: [Double]
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard values.count > 1, let low = values.min(), let high = values.max(), high > low else { return }
            let points = values.enumerated().map { index, value in
                CGPoint(x: 2 + (size.width - 8) * Double(index) / Double(values.count - 1), y: 4 + (size.height - 16) * (high - value) / (high - low))
            }
            var line = Path()
            line.addLines(points)
            var veil = line
            veil.addLine(to: CGPoint(x: points[points.count - 1].x, y: size.height))
            veil.addLine(to: CGPoint(x: points[0].x, y: size.height))
            veil.closeSubpath()
            context.fill(veil, with: .color(color.opacity(0.18)))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: points[points.count - 1].x - 4, y: points[points.count - 1].y - 4, width: 8, height: 8)), with: .color(color))
        }
    }
}
