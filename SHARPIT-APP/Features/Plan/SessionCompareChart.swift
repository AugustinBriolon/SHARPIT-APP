import SwiftUI

/// Two versions of a session on the same axes: the one before as a grey silhouette, the one after
/// in the sport's hue over it. What stands above the silhouette was added; the grey left bare was
/// taken out. Width is time and height what a minute costs, so the two areas differ by what the
/// load differs (`docs/adr/0074`).
struct SessionCompareChart: View {
    let shapes: V1SessionShapes
    let hue: Color
    var height: CGFloat = 56
    /// The new version rises over the old one on appearing: only where the page is about it.
    var rises = false

    @State private var isUp = false

    var body: some View {
        let layout = SessionCompareLayout(shapes: shapes)
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { proxy in
                ZStack(alignment: .bottomLeading) {
                    SessionSilhouette(bars: layout.from).fill(SharpitColor.tile)
                    ForEach(Array(layout.to.enumerated()), id: \.offset) { _, bar in
                        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3, style: .continuous)
                            .fill(tone(isWork: bar.isWork))
                            .frame(
                                width: max(1, proxy.size.width * bar.width - 1.5),
                                height: max(2, proxy.size.height * bar.height)
                            )
                            .offset(x: proxy.size.width * bar.x)
                    }
                    .scaleEffect(y: rises && !isUp ? 0.001 : 1, anchor: .bottom)
                    SessionSilhouette(bars: layout.from)
                        .stroke(SharpitColor.slate, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
            }
            .frame(height: height)
            legend(tones: Set(layout.to.map(\.isWork)))
        }
        .onAppear { SharpitMotion.run(SharpitMotion.gaugeFill) { isUp = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SessionCompareReadout.spoken(shapes))
    }

    private func tone(isWork: Bool) -> Color { hue.opacity(isWork ? 1 : 0.32) }

    /// What each drawing is; the new version's two tones named when it holds both.
    private func legend(tones: Set<Bool>) -> some View {
        let keys = Group {
            key(String(localized: "Avant")) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(SharpitColor.tile)
                    .strokeBorder(SharpitColor.slate, lineWidth: 1.5)
            }
            if tones.count == 2 {
                key(String(localized: "Après, facile")) { swatch(isWork: false) }
                key(String(localized: "Après, soutenu")) { swatch(isWork: true) }
            } else {
                key(String(localized: "Après")) { swatch(isWork: tones.contains(true)) }
            }
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: SharpitSpacing.sm) { keys }
            VStack(alignment: .leading, spacing: 2) { keys }
        }
        .font(SharpitTypography.system(size: 12, weight: .regular, relativeTo: .caption, digits: true))
        .foregroundStyle(SharpitColor.slate)
    }

    private func swatch(isWork: Bool) -> some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous).fill(tone(isWork: isWork))
    }

    private func key(_ name: String, @ViewBuilder swatch: () -> some View) -> some View {
        HStack(spacing: 5) {
            swatch().frame(width: 12, height: 10)
            Text(name)
        }
    }
}

/// Where each step stands, in shares of the chart: both versions on the longer one's time and the
/// harder one's height.
nonisolated struct SessionCompareLayout: Sendable {
    struct Bar: Equatable, Sendable {
        let x: Double
        let width: Double
        let height: Double
        let isWork: Bool
    }

    let from: [Bar]
    let to: [Bar]
    /// The length of the axis.
    let seconds: Double

    init(shapes: V1SessionShapes) {
        let total = { (steps: [V1SessionShapes.Step]) in steps.reduce(0) { $0 + $1.seconds } }
        let seconds = max(total(shapes.from), total(shapes.to), 1)
        let top = max((shapes.from + shapes.to).map(\.cost).max() ?? 1, 0.01)
        let bars = { (steps: [V1SessionShapes.Step]) in
            var elapsed = 0.0
            return steps.map { step in
                defer { elapsed += step.seconds }
                return Bar(x: elapsed / seconds, width: step.seconds / seconds, height: step.cost / top, isWork: step.isWork)
            }
        }
        self.seconds = seconds
        from = bars(shapes.from)
        to = bars(shapes.to)
    }
}

/// The outline of a session: up, across and down, step after step.
private nonisolated struct SessionSilhouette: Shape {
    let bars: [SessionCompareLayout.Bar]

    func path(in rect: CGRect) -> Path {
        guard let last = bars.last else { return Path() }
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for bar in bars {
            let top = rect.maxY - rect.height * bar.height
            path.addLine(to: CGPoint(x: rect.minX + rect.width * bar.x, y: top))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * (bar.x + bar.width), y: top))
        }
        path.addLine(to: CGPoint(x: rect.minX + rect.width * (last.x + last.width), y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

nonisolated enum SessionCompareReadout {
    /// « Avant : 1 h 15, dont 0 min dures. Après : 1 h 15, dont 24 min dures. »
    static func spoken(_ shapes: V1SessionShapes) -> String {
        let length = { (steps: [V1SessionShapes.Step]) in
            SharpitFigureFormat.duration(minutes: (steps.reduce(0) { $0 + $1.seconds } / 60).rounded())
        }
        let work = { (steps: [V1SessionShapes.Step]) in length(steps.filter(\.isWork)) }
        return String(localized: "Avant : \(length(shapes.from)), dont \(work(shapes.from)) d’effort soutenu. Après : \(length(shapes.to)), dont \(work(shapes.to)) d’effort soutenu.")
    }
}
