import SwiftUI

/// The session as blocks. The stretch under the finger keeps its colour, the
/// others step back; a length changed slides instead of jumping.
struct SteelEffortLine: View {
    let legs: [SteelLeg]
    /// The leg read under the line; nil lights the whole session.
    let picked: Int?
    /// Seconds across the full width: a session made shorter leaves the rest bare.
    let span: Double
    /// Nil takes the height it is given, as the line does while it grows out of its row.
    var height: CGFloat? = 112
    /// How far the others step back, from 0 to 1.
    var isolation = 1.0

    var body: some View {
        let window = window
        LineBody(
            legs: legs, span: max(span, 1), lengths: .init(values: legs.map(\.width)),
            from: window.lowerBound, to: window.upperBound, isolation: picked == nil ? 0 : isolation
        )
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private var window: ClosedRange<Double> {
        var start = 0.0
        for leg in legs {
            if leg.id == picked { return start...(start + leg.width) }
            start += leg.width
        }
        return 0...start
    }

    /// The leg drawn at `share` of the width.
    static func leg(at share: Double, in legs: [SteelLeg], span: Double) -> SteelLeg? {
        var end = 0.0
        return legs.first { leg in
            end += leg.width
            return share * span <= end
        }
    }
}

private struct LineBody: View, Animatable {
    let legs: [SteelLeg]
    let span: Double
    var lengths: Lengths
    var from: Double
    var to: Double
    var isolation: Double
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: AnimatablePair<Lengths, AnimatablePair<Double, AnimatablePair<Double, Double>>> {
        get { .init(lengths, .init(from, .init(to, isolation))) }
        set {
            lengths = newValue.first
            from = newValue.second.first
            to = newValue.second.second.first
            isolation = newValue.second.second.second
        }
    }

    var body: some View {
        let total = max(1, lengths.values.reduce(0, +))
        GeometryReader { proxy in
            SteelBlocks(stretches: stretches, isDark: colorScheme == .dark).frame(width: proxy.size.width * min(1, total / span), height: proxy.size.height)
        }
    }

    /// Each leg stretched to the length it has reached on its way; those not read step back.
    private var stretches: [(seconds: Double, effort: Double, presence: Double)] {
        var start = 0.0
        return zip(legs, lengths.values).flatMap { leg, seconds -> [(seconds: Double, effort: Double, presence: Double)] in
            guard leg.width > 0 else { return [] }
            let middle = start + seconds / 2
            start += seconds
            let presence = from...max(from, to) ~= middle ? 1 : 1 - 0.68 * isolation
            return leg.shape.map { (max(0.01, $0.seconds * seconds / leg.width), $0.effort, presence) }
        }
    }
}

/// Lengths that slide together.
nonisolated struct Lengths: VectorArithmetic, Sendable {
    var values: [Double] = []

    static let zero = Lengths()

    static func + (left: Lengths, right: Lengths) -> Lengths { merge(left, right, +) }
    static func - (left: Lengths, right: Lengths) -> Lengths { merge(left, right, -) }
    mutating func scale(by factor: Double) { values = values.map { $0 * factor } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }

    private static func merge(_ left: Lengths, _ right: Lengths, _ operation: (Double, Double) -> Double) -> Lengths {
        Lengths(values: (0..<max(left.values.count, right.values.count)).map { index in
            operation(index < left.values.count ? left.values[index] : 0, index < right.values.count ? right.values[index] : 0)
        })
    }
}
