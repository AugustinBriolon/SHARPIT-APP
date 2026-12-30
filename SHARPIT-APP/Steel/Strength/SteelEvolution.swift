import SwiftUI

/// One figure a day over time, filled downwards, the load to come as a dotted line. A finger on it stops at
/// each session and reads it over the line; the last one is read until then.
struct SteelEvolution: View {
    let points: [ExerciseProgressionReadout.Point]
    let next: Double?
    /// What was done that day: « 3 × 12 à 20 kg ».
    let done: (Date) -> String?
    @State private var read: Date?

    private static let tall: CGFloat = 170
    /// Kept clear at both ends, for a bead to stand whole.
    private static let margin: CGFloat = 8

    private var place: Int { points.firstIndex { $0.date == read } ?? points.count - 1 }

    var body: some View {
        let point = points[place]
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(ExerciseProgressionReadout.figure(point)).font(SteelType.font(26, weight: .semibold, relativeTo: .title2)).tracking(-0.4).monospacedDigit().contentTransition(.numericText(value: point.value))
                    Text(point.measure.title).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                }
                Text([Self.day(point.date), done(point.date)].compactMap(\.self).joined(separator: ", "))
                    .font(SteelType.note).foregroundStyle(SharpitColor.slate).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
            GeometryReader { proxy in
                curve(in: proxy.size)
                    .contentShape(.rect)
                    .onTapGesture { stop(at: $0.x, wide: proxy.size.width) }
                    .gesture(SteelReadingPan { x in if let x { stop(at: x, wide: proxy.size.width) } })
            }
            .frame(height: Self.tall)
            .padding(.top, SharpitSpacing.md)
            HStack { Text(Self.day(points[0].date)); Spacer(); Text(Self.day(points[points.count - 1].date)) }
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
        }
        .accessibilityElement()
        .accessibilityLabel(point.measure.title)
        .accessibilityValue([ExerciseProgressionReadout.figure(point), Self.day(point.date), done(point.date)].compactMap(\.self).joined(separator: ", "))
        .accessibilityAdjustableAction { direction in
            read = points[min(points.count - 1, max(0, place + (direction == .increment ? 1 : -1)))].date
        }
    }

    private func stop(at x: CGFloat, wide width: CGFloat) {
        let near = Self.nearest(to: (x - Self.margin) / max(1, width - 2 * Self.margin), in: points)
        guard near != place else { return }
        SharpitHaptics.play(.notch(major: false))
        withAnimation(.snappy(duration: 0.22)) { read = points[near].date }
    }

    /// How far along the line each session stands, from 0 to 1.
    static func shares(of points: [ExerciseProgressionReadout.Point]) -> [Double] {
        guard let first = points.first?.date, let last = points.last?.date, last > first else { return points.map { _ in 0 } }
        return points.map { $0.date.timeIntervalSince(first) / last.timeIntervalSince(first) }
    }

    /// The session a finger is over: a line of a few days has nothing to say between two of them.
    static func nearest(to share: Double, in points: [ExerciseProgressionReadout.Point]) -> Int {
        shares(of: points).enumerated().min { abs($0.element - share) < abs($1.element - share) }?.offset ?? 0
    }

    private func curve(in size: CGSize) -> some View {
        let ink = SteelInk.plum.color
        let values = points.map(\.value) + [next].compactMap(\.self)
        let low = values.min() ?? 0, high = values.max() ?? 1, span = max(high - low, high * 0.08, 0.1)
        func height(_ value: Double) -> Double { 20 + (size.height * 0.8 - 20) * (1 - (value - low) / span) }
        let spots = zip(points, Self.shares(of: points)).map { point, share in
            CGPoint(x: Self.margin + (size.width - 2 * Self.margin) * share, y: height(point.value))
        }
        let held = spots[place]
        return ZStack(alignment: .topLeading) {
            Canvas { context, size in
                var line = Path()
                line.move(to: spots[0])
                for (from, to) in zip(spots, spots.dropFirst()) {
                    let middle = (from.x + to.x) / 2
                    line.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
                }
                var veil = line
                veil.addLine(to: CGPoint(x: spots[spots.count - 1].x, y: size.height))
                veil.addLine(to: CGPoint(x: spots[0].x, y: size.height))
                veil.closeSubpath()
                context.fill(veil, with: .linearGradient(Gradient(colors: [ink.opacity(0.26), ink.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                for spot in spots { context.fill(Path(ellipseIn: CGRect(x: spot.x - 3.5, y: spot.y - 3.5, width: 7, height: 7)), with: .color(ink)) }
                if let next {
                    var aim = Path()
                    aim.move(to: CGPoint(x: 0, y: height(next)))
                    aim.addLine(to: CGPoint(x: size.width, y: height(next)))
                    context.stroke(aim, with: .color(SharpitColor.foreground.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                    context.draw(Text("la prochaine").font(SteelType.fixed(11)).foregroundStyle(SharpitColor.slate), at: CGPoint(x: 0, y: height(next) - 4), anchor: .bottomLeading)
                }
            }
            Rectangle().fill(SharpitColor.slate.opacity(0.35)).frame(width: 1, height: max(0, size.height - held.y)).position(x: held.x, y: (held.y + size.height) / 2)
            Circle().fill(.white).stroke(.primary, lineWidth: 2.5).frame(width: 13, height: 13).position(held)
        }
    }

    static func day(_ date: Date) -> String { date.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale)) }
}
