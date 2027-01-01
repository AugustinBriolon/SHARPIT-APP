import SwiftUI

// What the effort page draws (`docs/adr/0118`): the day on its scale, the heart hour by hour, and what makes it up.

nonisolated enum SteelEffortWords {
    /// Where the ramp is right, along the groove that goes from 0.4 to 1.8.
    static let rampRight = rampPlace(0.9)...rampPlace(1.3)
    static func rampPlace(_ ratio: Double) -> Double { min(1, max(0, (ratio - 0.4) / 1.4)) }

    static func ramp(_ ratio: Double) -> String {
        ratio < 0.9 ? String(localized: "tu peux charger") : ratio > 1.3 ? String(localized: "tu montes vite") : String(localized: "au bon rythme")
    }

    /// What a day adds up, beside an ordinary one: « presque deux fois plus que d’habitude ».
    static func beside(_ measure: V1SleepMeasure) -> String? {
        guard let last = measure.last, let usual = measure.usual else { return nil }
        if let middle = usual.middle, middle > 0 {
            if last / middle >= 2.2 { return String(localized: "\(Int((last / middle).rounded())) fois plus que d’habitude") }
            if last / middle >= 1.75 { return String(localized: "presque deux fois plus que d’habitude") }
        }
        return SteelSleepWords.standing(measure)?.lowercasedFirst
    }

    /// Freshness in a word.
    static func fresh(_ tsb: Double) -> String {
        tsb > 8 ? String(localized: "tu es frais") : tsb < -10 ? String(localized: "tu es fatigué") : String(localized: "ni frais, ni fatigué")
    }

    /// « 65 au réveil, 18 le soir : tu as bien vidé la batterie. »
    static func drained(_ battery: SteelBattery) -> String? {
        guard let high = battery.levels.max(), let peak = battery.slots.firstIndex(of: high), let last = battery.reading(), let end = battery.slots.lastIndex(where: { $0 != nil }) else { return nil }
        let most = peak < 72 ? String(localized: "\(high) au réveil") : String(localized: "\(high) au plus haut")
        guard end > peak else { return most + "." }
        let course = most + ", " + (end >= 108 ? String(localized: "\(last.level) le soir") : String(localized: "\(last.level) à \(last.hour)"))
        return high - last.level >= 40 ? String(localized: "\(course) : tu as bien vidé la batterie.") : course + "."
    }

    /// « Dans ta zone 4 jours sur 7 », of the days whose zone is known.
    static func within(_ days: [(strain: Double, band: V1TodayTargetBand)]) -> String? {
        guard days.count > 2 else { return nil }
        let inside = days.count { $0.strain >= $0.band.low && $0.strain <= $0.band.high }
        let count = inside == 1 ? String(localized: "Dans ta zone 1 jour sur \(days.count).") : String(localized: "Dans ta zone \(inside) jours sur \(days.count).")
        return count + " " + String(localized: "Le couloir, c’est ce que ton corps pouvait prendre ce jour-là.")
    }
}

/// The day's effort poured along its scale, the zone advised between two marks.
struct SteelEffortScale: View {
    let value: Double?
    let zone: ClosedRange<Double>?
    let most: Double

    var body: some View {
        VStack(spacing: SharpitSpacing.xs) {
            SteelLitCanvas { context, size in
                let bar = CGRect(x: 0, y: 5, width: size.width, height: size.height - 10), ink = SteelInk.indigo
                func x(_ value: Double) -> CGFloat { size.width * min(1, max(0, value / most)) }
                context.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), with: .color(SharpitColor.slate.opacity(0.14)))
                if let zone { context.fill(Path(CGRect(x: x(zone.lowerBound), y: bar.minY, width: x(zone.upperBound) - x(zone.lowerBound), height: bar.height)), with: .color(ink.color.opacity(0.28))) }
                if let value, value > 0 { context.fillLit(CGRect(x: 0, y: bar.minY, width: max(bar.height, x(value)), height: bar.height), radius: bar.height / 2, ink: ink) }
                for edge in [zone?.lowerBound, zone?.upperBound].compactMap(\.self) {
                    context.fill(Path(roundedRect: CGRect(x: x(edge) - 1, y: 0, width: 2, height: size.height), cornerRadius: 1), with: .color(SharpitColor.foreground))
                }
            }
            .frame(height: 30).steelTraced()
            SteelEnds(from: String(localized: "repos"), to: String(localized: "épuisant")).overlay {
                if let zone {
                    GeometryReader { proxy in
                        Text("ta zone, \(SteelBodyWords.number(zone.lowerBound.rounded())) à \(SteelBodyWords.number(zone.upperBound.rounded()))")
                            .font(SteelType.font(12, weight: .semibold, relativeTo: .caption)).fixedSize()
                            .position(x: min(proxy.size.width - 90, max(90, proxy.size.width * (zone.lowerBound + zone.upperBound) / 2 / most)), y: proxy.size.height / 2)
                    }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Ton effort"))
        .accessibilityValue([value.map { String(localized: "\(EffortReadout.strain($0)) sur \(EffortReadout.strainScale)") }, zone.map { String(localized: "ta zone, \(SteelBodyWords.number($0.lowerBound)) à \(SteelBodyWords.number($0.upperBound))") }].compactMap(\.self).joined(separator: ", "))
    }
}

/// The heart through the day, a bar every twenty minutes as warm as it beat, each session marked on its hours. A finger
/// slid along reads any of them.
struct SteelHeartDay: View {
    let beats: [SteelBeat]
    let sessions: [V1BodyDaySession]
    @State private var finger: Int?
    @Environment(\.colorScheme) private var colorScheme

    private static let bars = 72

    private var levels: [Double?] {
        let byBar = Dictionary(grouping: beats) { Int($0.hour * 3) }
        return (0..<Self.bars).map { byBar[$0]?.map(\.bpm).max() }
    }

    var body: some View {
        let levels = levels
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            Text(said(levels)).font(SteelType.note).foregroundStyle(SharpitColor.slate).contentTransition(.numericText()).fixedSize(horizontal: false, vertical: true)
            GeometryReader { proxy in
                SteelLitCanvas { context, size in draw(levels, in: context, size: size) }.steelTraced(duration: 1)
                    .contentShape(.rect)
                    .gesture(SteelReadingPan { x in
                        let next = x.map { min(Self.bars - 1, max(0, Int($0 / max(1, proxy.size.width) * CGFloat(Self.bars)))) }
                        guard next != finger else { return }
                        finger = next
                        if next != nil { SharpitHaptics.play(.point) }
                    })
            }
            .frame(height: 118)
            SteelAxis(ticks: [0, 6, 12, 18, 24].map { .init(name: $0 == 24 ? String(localized: "minuit") : SteelWords.clock(Double($0)), at: Double($0) / 24) })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Ton cœur, heure par heure"))
        .accessibilityValue(said(levels))
    }

    private func said(_ levels: [Double?]) -> String {
        if let finger, let bpm = levels[finger] { return String(localized: "\(Int(bpm.rounded())) battements vers \(SteelWords.clock(Double(finger) / 3))") }
        guard let high = levels.compactMap(\.self).max(), let place = levels.firstIndex(of: high) else { return "" }
        return String(localized: "Ton cœur, heure par heure. Le plus haut : \(Int(high.rounded())), vers \(SteelWords.clock(Double(place / 3))).")
    }

    private func draw(_ levels: [Double?], in context: GraphicsContext, size: CGSize) {
        let known = levels.compactMap(\.self), foot = size.height - 8
        guard let low = known.min(), let high = known.max() else { return }
        let slot = size.width / CGFloat(Self.bars), span = max(50, high - low)
        for (index, bpm) in levels.enumerated() {
            let x = slot * CGFloat(index), wide = max(2, slot * 0.78)
            guard let bpm else {
                context.fill(Path(ellipseIn: CGRect(x: x + wide / 2 - 1, y: foot - 2, width: 2, height: 2)), with: .color(SharpitColor.slate.opacity(0.4)))
                continue
            }
            let tall = 8 + (foot - 8) * CGFloat((bpm - low) / span), bar = CGRect(x: x, y: foot - tall, width: wide, height: tall)
            // Blue at rest, warmer as it beats: the day's own span, never a zone said to be reached.
            let warmth = 0.34 + 0.6 * min(1, max(0, (bpm - low - 12) / max(60, span)))
            context.fill(Path(roundedRect: bar, cornerRadius: wide / 2), with: .color(SteelColor.line(warmth, isDark: colorScheme == .dark).opacity(finger == nil || finger == index ? 1 : 0.35)))
        }
        for session in sessions where session.minutes > 0 {
            let from = size.width * session.startMin / 1_440, wide = max(4, size.width * session.minutes / 1_440)
            context.fill(Path(roundedRect: CGRect(x: from, y: size.height - 3, width: wide, height: 3), cornerRadius: 1.5), with: .color(session.sport.steelInk.color))
        }
    }
}
