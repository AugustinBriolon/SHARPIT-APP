import SwiftUI

/// A session as one fine line that warms with the effort, over a veil of the same heat fading down.
struct SteelLine: View {
    let shape: [SteelSession.Stretch]
    var height: CGFloat = 42
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let profile = SteelProfile(shape)
        let warmth = profile.warmth(isDark: colorScheme == .dark)
        ZStack {
            SteelProfileShape(profile: profile, isClosed: true)
                .fill(warmth)
                .opacity(0.16)
                .mask { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom) }
            SteelProfileShape(profile: profile)
                .stroke(warmth, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
        .frame(height: height)
        .steelTraced()
        .accessibilityHidden(true)
    }
}

nonisolated extension SteelProfile {
    func warmth(isDark: Bool, startPoint: UnitPoint = .leading, endPoint: UnitPoint = .trailing) -> LinearGradient {
        LinearGradient(
            stops: heat.enumerated().map { index, effort in
                .init(color: SteelColor.line(effort, isDark: isDark), location: Double(index) / Double(heat.count - 1))
            },
            startPoint: startPoint, endPoint: endPoint
        )
    }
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

struct SteelProfileShape: Shape {
    let profile: SteelProfile
    var isClosed = false

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        for (index, rise) in profile.rise.enumerated() {
            let x = rect.minX + rect.width * Double(index) / Double(max(1, profile.rise.count - 1))
            let point = CGPoint(x: x, y: rect.maxY - rect.height * pow(rise, 1.4))
            index == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        if isClosed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
