import SwiftUI

/// A session as blocks: as wide as they last, as high and as warm as they ask.
struct SteelLine: View {
    let shape: [SteelSession.Stretch]
    var height: CGFloat = 42
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        SteelBlocks(stretches: shape.map { ($0.seconds, $0.effort, 1) }, isDark: colorScheme == .dark)
            .frame(height: height)
            .steelTraced()
            .accessibilityHidden(true)
    }
}

/// The blocks of a session on one foot. A line through them read as a relief or a pulse; steps read as steps.
struct SteelBlocks: View {
    let stretches: [(seconds: Double, effort: Double, presence: Double)]
    let isDark: Bool
    /// One colour for them all: what is no longer.
    var ink: Color?

    var body: some View {
        Canvas { context, size in
            let total = max(1, stretches.reduce(0) { $0 + $1.seconds }), gap: CGFloat = stretches.count > 24 ? 1 : 2
            var x: CGFloat = 0
            for stretch in stretches {
                let wide = size.width * stretch.seconds / total, tall = size.height * Self.rise(stretch.effort)
                let block = CGRect(x: x, y: size.height - tall, width: max(1.5, wide - gap), height: tall), corner = min(5, block.width / 2, tall / 2)
                context.fill(Path(roundedRect: block, cornerRadius: corner, style: .continuous), with: .color((ink ?? SteelColor.line(stretch.effort, isDark: isDark)).opacity(stretch.presence)))
                x += wide
            }
        }
    }

    /// An easy stretch keeps a third of the height: it is still a block.
    nonisolated static func rise(_ effort: Double) -> Double { 0.28 + 0.72 * min(1, max(0, (effort - 0.3) / 0.65)) }
}

/// The outline of a session, sampled once. Its steps are rounded so that the metal bends rather
/// than breaks.
nonisolated struct SteelProfile: Equatable, Sendable {
    private(set) var rise: [Double] = []
    private(set) var heat: [Double] = []

    private static let points = 160
    private static let reach = 30

    init(_ shape: [SteelSession.Stretch]) {
        let total = shape.reduce(0) { $0 + $1.seconds }
        guard total > 0 else {
            (rise, heat) = ([0, 0], [0, 0])
            return
        }
        for index in 0...Self.points {
            let share = Double(index) / Double(Self.points)
            let near = Self.average(shape, total: total, around: share, spread: 0.026)
            let far = Self.average(shape, total: total, around: share, spread: 0.15)
            rise.append(near * 0.72 + far * 0.28)
            if index.isMultiple(of: 4) { heat.append(near) }
        }
    }

    /// Weighted like a bell.
    private static func average(_ shape: [SteelSession.Stretch], total: Double, around share: Double, spread: Double) -> Double {
        var (sum, weights) = (0.0, 0.0)
        for step in -reach...reach {
            let offset = Double(step) / Double(reach)
            let weight = pow(cos(offset * .pi / 2), 2)
            sum += effort(in: shape, total: total, at: min(1, max(0, share + offset * spread))) * weight
            weights += weight
        }
        return sum / weights
    }

    private static func effort(in shape: [SteelSession.Stretch], total: Double, at share: Double) -> Double {
        var passed = 0.0
        for stretch in shape {
            passed += stretch.seconds / total
            if share <= passed { return stretch.effort }
        }
        return shape.last?.effort ?? 0
    }
}
