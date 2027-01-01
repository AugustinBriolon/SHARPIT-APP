import SwiftUI

// What Santé draws (`docs/adr/0120`): a measure in its groove, large when it is apart, small when it is not, and the
// words a marker is read in.

/// A measure through time in the groove of what is usual, its last value lit.
struct SteelGrooved: View {
    /// Stretches without a hole, each value with its place along the time, from 0 to 1.
    let runs: [[(at: Double, value: Double)]]
    let usual: ClosedRange<Double>?
    var ink = SteelInk.flame
    /// Each reading marked: they are few, and the line between them is only drawn.
    var isMarked = false

    /// A value a day, oldest first, nil where nothing was read.
    init(days: [Double?], usual: ClosedRange<Double>?, ink: SteelInk = .flame) {
        let last = Double(max(1, days.count - 1))
        (runs, self.usual, self.ink) = (SteelBend.runs(days).map { $0.map { (Double($0.0) / last, $0.1) } }, usual, ink)
    }

    /// Readings where they fell, from the first of them to now.
    init(points: [CorpsPoint], until end: Date = .now, usual: ClosedRange<Double>?, ink: SteelInk) {
        let start = points.first?.date ?? end, length = max(1, end.timeIntervalSince(start))
        (runs, self.usual, self.ink, isMarked) = (points.count < 2 ? [] : [points.map { (at: min(1, $0.date.timeIntervalSince(start) / length), value: $0.value) }], usual, ink, true)
    }

    var body: some View {
        SteelLitCanvas { context, size in draw(in: context, size: size) }.steelTraced(duration: 0.7).accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let known = runs.joined().map(\.value) + (usual.map { [$0.lowerBound, $0.upperBound] } ?? [])
        guard let low = known.min(), let high = known.max(), high > low else { return }
        func y(_ value: Double) -> CGFloat { 6 + (size.height - 12) * CGFloat((high - value) / (high - low)) }
        func point(_ reading: (at: Double, value: Double)) -> CGPoint { CGPoint(x: (size.width - 8) * CGFloat(reading.at), y: y(reading.value)) }
        if let usual {
            // A groove: darker at its top edge.
            let lane = CGRect(x: 0, y: y(usual.upperBound), width: size.width, height: max(3, y(usual.lowerBound) - y(usual.upperBound)))
            context.fill(Path(roundedRect: lane, cornerRadius: min(8, lane.height / 2)), with: .linearGradient(
                Gradient(colors: [SharpitColor.slate.opacity(0.1), SharpitColor.slate.opacity(0.26)]), startPoint: CGPoint(x: 0, y: lane.minY), endPoint: CGPoint(x: 0, y: lane.maxY)
            ))
        }
        // The further back, the fainter.
        let near = SharpitColor.slate.mix(with: SharpitColor.foreground, by: 0.5)
        let trace = Gradient(stops: [.init(color: SharpitColor.slate.opacity(0.35), location: 0), .init(color: near, location: 0.82), .init(color: ink.color, location: 1)])
        for run in runs {
            context.stroke(
                SteelBend.path(run.map(point)), with: .linearGradient(trace, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)),
                style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
            )
            if isMarked {
                for middle in run.dropLast().map(point) { context.fill(Path(ellipseIn: CGRect(x: middle.x - 2.5, y: middle.y - 2.5, width: 5, height: 5)), with: .color(near)) }
            }
        }
        guard let last = runs.last?.last, isMarked || last.at == 1 else { return }
        let middle = point(last), size = 6.0
        func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius)) }
        context.fill(disc(size + 2.5), with: .color(SharpitColor.card))
        var lit = context
        lit.addFilter(.shadow(color: ink.color.opacity(0.7), radius: size))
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

enum SteelHealthWords {
    /// Short: three stand on a line.
    static func name(_ key: V1HealthMarker.Key) -> String {
        switch key {
        case .restingHr: String(localized: "Pouls")
        case .hrv: String(localized: "Variabilité")
        case .steps: String(localized: "Pas")
        case .vo2max: String(localized: "VO₂ max")
        case .bodyFatPct: String(localized: "Graisse")
        case .visceralFat: String(localized: "Viscérale")
        default: SteelMarkerWords.name(key)
        }
    }

    /// And its unit: « 48 bpm », « 68 ms ».
    static func says(_ marker: V1HealthMarker) -> String {
        switch marker.key {
        case .restingHr: "\(Int(marker.value.rounded())) bpm"
        case .respiration, .visceralFat: SteelBodyWords.number(marker.value, digits: 1)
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

    /// What makes the body younger, the strongest first; nil when nothing does.
    static func younger(_ age: V1BiologicalAge) -> String? {
        guard let gap = SteelAgePage.gap(age) else { return nil }
        let help = (age.contributions ?? []).filter { $0.years < 0 }.min { $0.years < $1.years }.flatMap { SteelAgePage.name($0.key)?.lowercasedFirst }
        guard let civil = age.chronologicalYears, age.years.rounded() < civil.rounded(), let help else { return gap.capitalizedFirst + "." }
        return String(localized: "\(gap.capitalizedFirst), grâce surtout à \(help).")
    }
}
