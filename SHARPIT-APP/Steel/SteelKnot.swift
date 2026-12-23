import SwiftUI

/// The brand's knot, one milled track through three loops. Its trace runs once along the metal when
/// it appears.
struct SteelKnot: View {
    var size: CGFloat = 172
    /// Already run: in a picture nothing moves.
    var isStill = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var run = 0.0

    var body: some View {
        ZStack {
            Image(.steelKnotBare).resizable()
            Image(.steelKnotTempered)
                .resizable()
                .mask { KnotTrace(run: isStill ? 1 : run).stroke(style: StrokeStyle(lineWidth: size * 0.075, lineCap: .round)) }
        }
        .frame(width: size, height: size)
        .compositingGroup() // one shadow for the knot, or the trace casts its own on the metal
        .shadow(color: .black.opacity(0.35), radius: 9, y: 7)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return run = 1 }
            withAnimation(.easeOut(duration: 1.1).delay(0.3)) { run = 1 }
        }
    }
}

/// The part of the knot's middle line the trace has covered, `run` from 0 to 1.
nonisolated struct KnotTrace: Shape {
    var run: Double

    var animatableData: Double {
        get { run }
        set { run = newValue }
    }

    /// Where the trace starts and how much of the loop it takes, as in the icon's own drawing.
    static let start = 0.42
    static let length = 0.62

    func path(in rect: CGRect) -> Path {
        let loop = Self.loop(in: rect)
        let end = Self.start + Self.length * min(1, max(0, run))
        guard end > 1 else { return loop.trimmedPath(from: Self.start, to: end) }
        var trace = loop.trimmedPath(from: Self.start, to: 1)
        trace.addPath(loop.trimmedPath(from: 0, to: end - 1))
        return trace
    }

    /// A trefoil: the curve the pictures were lit from, in the same proportions.
    static func loop(in rect: CGRect) -> Path {
        let scale = 0.282, twist = 1.63, drop = -0.075, points = 220
        var path = Path()
        for index in 0..<points {
            let angle = Double(index) / Double(points) * 2 * .pi
            let x = scale * (sin(angle) + twist * sin(2 * angle))
            let y = -scale * (cos(angle) - twist * cos(2 * angle)) + drop
            let point = CGPoint(x: rect.midX + x * rect.width / 2, y: rect.midY - y * rect.height / 2)
            index == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}
