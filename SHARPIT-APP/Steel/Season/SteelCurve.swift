import SwiftUI

/// A few values in the order they came, as one line over a veil fading down; where it should go is a
/// dashed level, its last value a bead.
struct SteelCurve: View {
    let values: [Double]
    let ink: SteelInk
    var aim: Double?
    var endsWithBead = true

    private static let edge: CGFloat = 7

    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            let points = Self.points(values, aim: aim, in: size)
            var line = Path()
            line.move(to: points[0])
            // Halfway handles: the line passes by every value without going past one.
            for (from, to) in zip(points, points.dropFirst()) {
                let middle = (from.x + to.x) / 2
                line.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
            }
            var veil = line
            veil.addLine(to: CGPoint(x: points[points.count - 1].x, y: size.height))
            veil.addLine(to: CGPoint(x: points[0].x, y: size.height))
            veil.closeSubpath()
            context.fill(veil, with: .linearGradient(
                Gradient(colors: [ink.color.opacity(0.28), ink.color.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            ))
            if let aim {
                let y = Self.height(of: aim, values: values, aim: aim, in: size)
                var level = Path()
                level.move(to: CGPoint(x: 0, y: y))
                level.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(level, with: .color(.primary.opacity(0.5)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [1, 5]))
            }
            context.stroke(line, with: .color(ink.color), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            if endsWithBead, let last = points.last {
                context.fill(Path(ellipseIn: CGRect(x: last.x - 5.5, y: last.y - 5.5, width: 11, height: 11)), with: .color(.primary))
            }
        }
        .accessibilityHidden(true)
    }

    /// Where each value stands; what is laid over the line asks the same.
    static func points(_ values: [Double], aim: Double? = nil, in size: CGSize) -> [CGPoint] {
        values.enumerated().map { index, value in
            CGPoint(
                x: edge + (size.width - 2 * edge) * Double(index) / Double(max(1, values.count - 1)),
                y: height(of: value, values: values, aim: aim, in: size)
            )
        }
    }

    private static func height(of value: Double, values: [Double], aim: Double?, in size: CGSize) -> CGFloat {
        let all = values + [aim].compactMap(\.self)
        guard let low = all.min(), let high = all.max(), high > low else { return size.height / 2 }
        return edge + (size.height - 2 * edge) * (1 - (value - low) / (high - low))
    }
}

/// The times still possible on a rule: the likely ones taller and inked, the forecast and the aim as two
/// needles.
struct SteelTimeScale: View {
    let low: Double
    let high: Double
    let finish: Double
    var aim: Double?

    var body: some View {
        let ends = Self.ends(low: low, high: high, aim: aim)
        VStack(spacing: 8) {
            Canvas { context, size in
                func x(_ seconds: Double) -> CGFloat { 2 + (size.width - 4) * (seconds - ends.lowerBound) / (ends.upperBound - ends.lowerBound) }
                for index in 0...70 {
                    let seconds = ends.lowerBound + (ends.upperBound - ends.lowerBound) * Double(index) / 70
                    let isLikely = (low...max(low, high)).contains(seconds)
                    mark(at: x(seconds), tall: isLikely ? 20 : index.isMultiple(of: 5) ? 13 : 8, color: isLikely ? SteelInk.copper.color : .primary.opacity(0.4), width: isLikely ? 1.8 : 1, in: context, size: size)
                }
                for seconds in [aim, finish].compactMap(\.self) { mark(at: x(seconds), tall: 34, color: .primary, width: 3.4, in: context, size: size) }
            }
            .frame(height: 38)
            HStack(alignment: .firstTextBaseline) {
                let range = String(localized: "entre \(SteelSeasonWords.time(low)) et \(SteelSeasonWords.time(high))")
                if let aim, aim < finish {
                    Text(SteelSeasonWords.time(aim))
                    Spacer()
                    Text(range)
                } else {
                    Text(range)
                    Spacer()
                    if let aim { Text(SteelSeasonWords.time(aim)) }
                }
            }
            .font(SteelType.caption).opacity(0.78)
        }
        .accessibilityElement(children: .combine)
    }

    static func ends(low: Double, high: Double, aim: Double?) -> ClosedRange<Double> {
        let (from, to) = (min(low, aim ?? low), max(high, aim ?? high))
        let room = max(30, (to - from) * 0.12)
        return (from - room)...(to + room)
    }

    private func mark(at x: CGFloat, tall: CGFloat, color: Color, width: CGFloat, in context: GraphicsContext, size: CGSize) {
        var path = Path()
        path.move(to: CGPoint(x: x, y: size.height - 1))
        path.addLine(to: CGPoint(x: x, y: size.height - tall))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}
