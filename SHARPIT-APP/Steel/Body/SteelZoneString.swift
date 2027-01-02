import SwiftUI

/// What the readings of a sore place say over time.
nonisolated struct SteelZonePast: Equatable {
    struct Point: Equatable {
        let date: Date
        let severity: Int
    }

    /// Oldest first.
    let points: [Point]
    let now: Date

    init(_ points: [Point], now: Date) { (self.points, self.now) = (points.sorted { $0.date < $1.date }, now) }

    init(_ zone: V1SensitiveZone, now: Date = .now) {
        self.init(zone.readings.compactMap { reading in reading.severity.map { Point(date: reading.date, severity: $0) } }, now: now)
    }

    var last: Point? { points.last }
    var lastFelt: Point? { points.last { $0.severity > 0 } }

    /// What is drawn: six months at most, from the first reading at the earliest. Nil under two readings a day apart.
    var span: ClosedRange<Date>? {
        guard let first = points.first?.date, points.count > 1, now.timeIntervalSince(first) > 86_400 else { return nil }
        return max(first, now.addingTimeInterval(-183 * 86_400))...now
    }

    /// The most it reached of late, and since when it has not been over it: « jamais au-dessus de 2 depuis le 5 juillet ».
    var ceiling: (most: Int, since: Date)? {
        guard points.count > 2, let most = points.filter({ now.timeIntervalSince($0.date) < 90 * 86_400 }).map(\.severity).max() else { return nil }
        let start = points.lastIndex { $0.severity > most }.map { $0 + 1 } ?? 0
        guard points.indices.contains(start), now.timeIntervalSince(points[start].date) > 14 * 86_400 else { return nil }
        return (most, points[start].date)
    }
}

/// A string held at both ends (`docs/adr/0130`): it hums on the days it hurt, as wide as it did, and is still between.
struct SteelZoneString: View {
    let past: SteelZonePast
    var height: CGFloat = 54

    /// Every point of the string, in the frame: still on its line, or humming around a felt reading.
    nonisolated static func wave(_ past: SteelZonePast, in size: CGSize) -> [CGPoint] {
        guard let span = past.span else { return [] }
        let felt = past.points.filter { $0.severity > 0 && span.contains($0.date) }.map { (x: place($0.date, in: span, width: size.width), severity: Double($0.severity)) }
        return stride(from: inset, through: size.width - inset, by: 0.5).map { x in
            let width = felt.map { $0.severity * exp(-pow((x - $0.x) / 7, 2)) }.max() ?? 0
            // Five out of ten takes the whole height: past it, it can only be as wide.
            return CGPoint(x: x, y: size.height / 2 + min(1, width / 5) * (size.height / 2 - 4) * sin(x * 1.55))
        }
    }

    nonisolated private static let inset: CGFloat = 7

    nonisolated private static func place(_ date: Date, in span: ClosedRange<Date>, width: CGFloat) -> CGFloat {
        inset + (width - 2 * inset) * date.timeIntervalSince(span.lowerBound) / max(1, span.upperBound.timeIntervalSince(span.lowerBound))
    }

    /// A plain green: the brand’s own, nearly yellow, read as the start of a pain.
    static let calm = SteelInk.hike.color

    var body: some View {
        if let span = past.span {
            VStack(spacing: SharpitSpacing.xxs) {
                Canvas { context, size in
                    let wave = Self.wave(past, in: size), shown = past.points.filter { span.contains($0.date) }, middle = size.height / 2
                    var stops = [Gradient.Stop(color: Self.calm, location: 0)]
                    for point in shown where point.severity > 0 {
                        let at = Self.place(point.date, in: span, width: size.width) / size.width
                        stops += [(-0.03, Self.calm), (0, SteelColor.heat(SteelBodyMark.level(ofPain: point.severity + 3))), (0.03, Self.calm)].map { Gradient.Stop(color: $1, location: min(1, max(0, at + $0))) }
                    }
                    stops = stops.sorted { $0.location < $1.location } + [Gradient.Stop(color: Self.calm, location: 1)]
                    context.stroke(Path { $0.addLines(wave) }, with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    func bead(_ x: CGFloat, _ radius: CGFloat, _ color: Color) { context.fill(Path(ellipseIn: CGRect(x: x - radius, y: middle - radius, width: 2 * radius, height: 2 * radius)), with: .color(color)) }
                    for point in shown where point.severity == 0 { bead(Self.place(point.date, in: span, width: size.width), 2.4, Self.calm) }
                    for end in [5, size.width - 5] { bead(end, 4.5, SharpitColor.slate) }
                }
                .frame(height: height)
                .steelTraced()
                months(span)
            }
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Ta douleur dans le temps"))
            .accessibilityValue(past.points.suffix(6).map { "\(SteelBodyWords.shortDay($0.date)) : \($0.severity)" }.joined(separator: ", "))
        }
    }

    /// The months it runs over, or its two ends when it is short.
    @ViewBuilder
    private func months(_ span: ClosedRange<Date>) -> some View {
        let calendar = Calendar.current, count = calendar.dateComponents([.month], from: span.lowerBound, to: span.upperBound).month ?? 0
        if count < 2 { SteelEnds(from: SteelBodyWords.shortDay(span.lowerBound), to: String(localized: "Aujourd’hui")) } else {
            HStack(spacing: 0) {
                ForEach(0...count, id: \.self) { index in
                    if index > 0 { Spacer(minLength: 0) }
                    Text((calendar.date(byAdding: .month, value: index, to: span.lowerBound) ?? span.upperBound).formatted(.dateTime.month(.abbreviated).locale(AppLanguage.locale)))
                }
            }
            .font(SteelType.fixed(12)).foregroundStyle(SharpitColor.slate)
        }
    }
}
