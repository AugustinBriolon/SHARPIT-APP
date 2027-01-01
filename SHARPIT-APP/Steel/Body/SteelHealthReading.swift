import SwiftUI

// What Santé draws (`docs/adr/0120`): a measure in its groove, large when it is apart, small when it is not, and the
// words a marker is read in.

/// A measure through time in the groove of what is usual, its last value lit.
struct SteelGrooved: View {
    /// Stretches without a hole, each value with its place along the time, from 0 to 1.
    let runs: [[(at: Double, value: Double)]]
    let usual: ClosedRange<Double>?
    var ink = SteelInk.flame
    /// Small beside its name; large, its end takes the colour of what is apart.
    var isSmall = false
    /// Each reading marked: they are few, and the line between them is only drawn.
    var isMarked = false
    /// Where the athlete wants it, and how that is said.
    var aim: (value: Double, name: String)?

    /// A value a day, oldest first, nil where nothing was read.
    init(days: [Double?], usual: ClosedRange<Double>?, ink: SteelInk = .flame, isSmall: Bool = false) {
        let last = Double(max(1, days.count - 1))
        self.init(runs: SteelBend.runs(days).map { $0.map { (Double($0.0) / last, $0.1) } }, usual: usual, ink: ink, isSmall: isSmall)
    }

    /// Readings where they fell, over the time that ends with `end`.
    init(points: [CorpsPoint], over days: Int, until end: Date = .now, usual: ClosedRange<Double>?, ink: SteelInk = .flame, aim: (value: Double, name: String)? = nil) {
        let length = Double(days) * 86_400, start = end.addingTimeInterval(-length)
        let shown = points.filter { $0.date >= start }.map { (at: min(1, $0.date.timeIntervalSince(start) / length), value: $0.value) }
        self.init(runs: shown.isEmpty ? [] : [shown], usual: usual, ink: ink, isMarked: true, aim: aim)
    }

    private init(runs: [[(at: Double, value: Double)]], usual: ClosedRange<Double>?, ink: SteelInk, isSmall: Bool = false, isMarked: Bool = false, aim: (value: Double, name: String)? = nil) {
        (self.runs, self.usual, self.ink, self.isSmall, self.isMarked, self.aim) = (runs, usual, ink, isSmall, isMarked, aim)
    }

    var body: some View {
        SteelLitCanvas { context, size in draw(in: context, size: size) }.steelTraced(duration: 0.7).accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        // Small, one day out of all proportion would flatten the others.
        let most = isSmall ? usual.map { $0.upperBound + 1.2 * ($0.upperBound - $0.lowerBound) } ?? .infinity : .infinity
        let known = runs.joined().map { min($0.value, most) } + (usual.map { [$0.lowerBound, $0.upperBound] } ?? []) + [aim?.value].compactMap(\.self)
        guard let low = known.min(), let high = known.max(), high > low else { return }
        func y(_ value: Double) -> CGFloat { 6 + (size.height - 12) * CGFloat((high - min(value, most)) / (high - low)) }
        func point(_ reading: (at: Double, value: Double)) -> CGPoint { CGPoint(x: (size.width - 8) * CGFloat(reading.at), y: y(reading.value)) }
        if let usual {
            // A groove: darker at its top edge.
            let lane = CGRect(x: 0, y: y(usual.upperBound), width: size.width, height: max(3, y(usual.lowerBound) - y(usual.upperBound)))
            context.fill(Path(roundedRect: lane, cornerRadius: min(8, lane.height / 2)), with: .linearGradient(
                Gradient(colors: [SharpitColor.slate.opacity(0.1), SharpitColor.slate.opacity(0.26)]), startPoint: CGPoint(x: 0, y: lane.minY), endPoint: CGPoint(x: 0, y: lane.maxY)
            ))
        }
        if let aim {
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y(aim.value)))
            line.addLine(to: CGPoint(x: size.width, y: y(aim.value)))
            context.stroke(line, with: .color(SharpitColor.slate), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [0.5, 5]))
            context.draw(Text(aim.name).font(SteelType.caption).foregroundStyle(SharpitColor.slate), at: CGPoint(x: 0, y: y(aim.value) - 5), anchor: .bottomLeading)
        }
        // The further back, the fainter.
        let near = SharpitColor.slate.mix(with: SharpitColor.foreground, by: isSmall ? 0.75 : 0.5)
        let trace = Gradient(stops: [.init(color: SharpitColor.slate.opacity(0.35), location: 0), .init(color: near, location: 0.82), .init(color: isSmall ? near : ink.color, location: 1)])
        for run in runs {
            context.stroke(
                SteelBend.path(run.map(point)), with: .linearGradient(trace, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)),
                style: StrokeStyle(lineWidth: isSmall ? 1.8 : 2.2, lineCap: .round, lineJoin: .round)
            )
            if isMarked {
                for middle in run.dropLast().map(point) { context.fill(Path(ellipseIn: CGRect(x: middle.x - 3, y: middle.y - 3, width: 6, height: 6)), with: .color(near)) }
            }
        }
        guard let last = runs.last?.last, isMarked || last.at == 1 else { return }
        let middle = point(last), size = isSmall ? 5.0 : 6.0
        func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius)) }
        context.fill(disc(size + 2.5), with: .color(SharpitColor.card))
        var lit = context
        lit.addFilter(.shadow(color: ink.color.opacity(isSmall ? 0.5 : 0.7), radius: size))
        lit.fill(disc(size), with: .color(ink.color))
    }
}

/// What is out of the ordinary, in full: what it is, what it means, and how it came there.
struct SteelStandout: View {
    let name: String
    let value: String
    /// Against what is usual.
    let word: String
    let meaning: String
    let trace: SteelGrooved
    var tall: CGFloat = 92
    /// The two ends of what is usual, said under it.
    var usual: (low: String, high: String)?
    var span: String?
    var opens = true
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(name).font(SteelType.font(16, weight: .medium))
                Spacer(minLength: 8)
                if opens { SteelPoint() }
            }
            SteelWordFlow(gap: 8) {
                Text(value).font(SteelType.font(26, weight: .semibold, relativeTo: .title2)).tracking(-0.6)
                // On white, orange this small cannot be read: the dot alone keeps it.
                Text(word).font(SteelType.font(14, weight: .medium)).foregroundStyle(colorScheme == .dark ? SteelInk.flame.color : SharpitColor.foreground)
            }
            .padding(.top, 2)
            Text(meaning).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
            if !trace.runs.isEmpty {
                trace.frame(height: tall).padding(.top, SharpitSpacing.sm)
                HStack {
                    if let usual { Text("D’habitude, \(usual.low) à \(usual.high)") }
                    Spacer(minLength: 8)
                    if let span { Text(span) }
                }
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A measure as it usually is: its figure, its month in its groove, and a word.
struct SteelMonthly: View {
    let name: String
    let value: String
    let note: String?
    let trace: SteelGrooved

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelGauged(name: name, value: value, place: nil, usual: nil, opens: true)
            if !trace.runs.isEmpty { trace.frame(height: 50).padding(.top, SharpitSpacing.xs) }
            if let note { Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, 5) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The age of the body beside the athlete's own, twelve years along.
struct SteelAgeRule: View {
    let years: Double
    let civil: Double

    var body: some View {
        VStack(spacing: SharpitSpacing.xs) {
            SteelLitCanvas { context, size in
                let bar = CGRect(x: 0, y: size.height / 2 - 7, width: size.width, height: 14)
                func x(_ age: Double) -> CGFloat { size.width * SteelAgePage.share(age, civil: civil) }
                context.fill(Path(roundedRect: bar, cornerRadius: 7), with: .color(SharpitColor.slate.opacity(0.14)))
                let ink = years <= civil ? SteelInk.moss : .flame, here = x(years), own = x(civil)
                context.fill(Path(CGRect(x: min(here, own), y: bar.minY, width: abs(own - here), height: bar.height)), with: .linearGradient(
                    Gradient(colors: [ink.color, ink.color.opacity(0.25)]), startPoint: CGPoint(x: here, y: 0), endPoint: CGPoint(x: own, y: 0)
                ))
                context.fill(Path(roundedRect: CGRect(x: own - 1, y: 0, width: 2, height: size.height), cornerRadius: 1), with: .color(SharpitColor.foreground))
                func disc(_ radius: CGFloat) -> CGRect { CGRect(x: here - radius, y: size.height / 2 - radius, width: 2 * radius, height: 2 * radius) }
                context.fill(Path(ellipseIn: disc(10)), with: .color(SharpitColor.card))
                context.fillLit(disc(7.5), radius: 7.5, ink: ink)
            }
            .frame(height: 26).steelTraced()
            SteelEnds(from: String(localized: "\(Int((civil - 6).rounded())) ans"), to: String(localized: "\(Int((civil + 6).rounded())) ans")).overlay {
                Text("toi, \(Int(civil.rounded())) ans").font(SteelType.font(12, weight: .semibold, relativeTo: .caption))
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .accessibilityHidden(true)
    }
}

enum SteelHealthWords {
    /// Alone beside its figure, a measure says its whole name.
    static func name(_ key: V1HealthMarker.Key) -> String {
        switch key {
        case .hrv: String(localized: "Variabilité du cœur")
        case .steps: String(localized: "Pas par jour")
        case .vo2max: String(localized: "Souffle, VO₂ max")
        default: SteelMarkerWords.name(key)
        }
    }

    /// And its unit: « 48 bpm », « 14,7 par min ».
    static func says(_ marker: V1HealthMarker) -> String {
        switch marker.key {
        case .restingHr: "\(Int(marker.value.rounded())) bpm"
        case .respiration: String(localized: "\(SteelBodyWords.number(marker.value, digits: 1)) par min")
        case .visceralFat: SteelBodyWords.number(marker.value, digits: 1)
        default: SteelMarkerWords.says(marker)
        }
    }

    /// Against the athlete's own month: « comme d’habitude », « 2 000 de moins ».
    static func moved(_ marker: V1HealthMarker) -> String? {
        guard let trend = marker.trend else { return nil }
        if trend.stable { return String(localized: "Comme d’habitude").lowercasedFirst }
        let size = abs(trend.delta), said = marker.key == .steps ? EffortReadout.steps((size / 100).rounded() * 100) : [SanteReadout.reading(size, of: marker.key).text, SteelMarkerWords.unit(marker.key)].compactMap(\.self).joined(separator: " ")
        return trend.delta > 0 ? String(localized: "\(said) de plus") : String(localized: "\(said) de moins")
    }

    /// « plus haut que d’habitude », nil while it is not.
    static func apart(_ marker: V1HealthMarker, usual: ClosedRange<Double>?) -> String? {
        guard let usual, !usual.contains(marker.value) else { return nil }
        let isAbove = marker.value > usual.upperBound
        let said = switch marker.key {
        case .hrv: isAbove ? String(localized: "Plus haute que d’habitude") : String(localized: "Plus basse que d’habitude")
        case .sleep: isAbove ? String(localized: "Plus longue que d’habitude") : String(localized: "Plus courte que d’habitude")
        default: isAbove ? String(localized: "Plus haut que d’habitude") : String(localized: "Plus bas que d’habitude")
        }
        return said.lowercasedFirst
    }

    /// This morning's mark among the week's: the best of them, or between which two they stood.
    static func morning(_ score: Double, among week: [Double]) -> String? {
        guard week.count > 3, let low = week.min(), let high = week.max() else { return nil }
        return score >= high ? String(localized: "ton meilleur en 7 jours") : String(localized: "entre \(Int(low.rounded())) et \(Int(high.rounded())) cette semaine")
    }

    /// What makes the body younger, the strongest first; nil when nothing does.
    static func younger(_ age: V1BiologicalAge) -> String? {
        guard let gap = SteelAgePage.gap(age) else { return nil }
        let help = (age.contributions ?? []).filter { $0.years < 0 }.min { $0.years < $1.years }.flatMap { SteelAgePage.name($0.key)?.lowercasedFirst }
        guard let civil = age.chronologicalYears, age.years.rounded() < civil.rounded(), let help else { return gap.capitalizedFirst + "." }
        return String(localized: "\(gap.capitalizedFirst), grâce surtout à \(help).")
    }
}
