import SwiftUI

/// The year running down the page: time goes down, the load goes right, and every name stands at its
/// date. A name opens what it names; the line opens the phase under way.
struct SteelYearLine: View {
    let year: SteelYear
    /// What else can be done with a goal on the line.
    let choices: (SteelYear.Stop) -> [SteelChoice]
    let open: (SteelYear.Stop) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var line: CGFloat = 38

    private static let width: CGFloat = 104
    private static let names: CGFloat = 132

    /// At the largest sizes a date goes under its name, and takes a line of its own.
    private var gap: CGFloat { typeSize.isAccessibilitySize ? line * 1.35 : line }

    var body: some View {
        let height = max(520, CGFloat(year.stops.count - 1) * gap)
        let profile = SteelProfile(year.shape)
        let places = SteelYear.places(of: year.stops.map(\.share), height: height, gap: gap)
        ZStack(alignment: .topLeading) {
            year(profile, height: height)
            ForEach(Array(year.stops.enumerated()), id: \.element.id) { index, stop in
                let x = Self.width * CGFloat(profile.rise(at: stop.share))
                let y = height * stop.share
                if stop.kind.isLarge || abs(places[index] - y) > 4 {
                    Path {
                        $0.move(to: CGPoint(x: x + 12, y: y))
                        $0.addLine(to: CGPoint(x: Self.names - 8, y: places[index]))
                    }
                    .stroke(SharpitColor.foreground.opacity(stop.kind.isLarge ? 0.35 : 0.2), lineWidth: 1)
                }
                mark(stop, heat: profile.heat(at: stop.share)).position(x: x, y: y)
            }
            ForEach(Array(year.stops.enumerated()), id: \.element.id) { index, stop in
                name(stop).padding(.leading, Self.names).frame(height: gap).offset(y: places[index] - gap / 2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .padding(.vertical, gap / 2)
    }

    private func year(_ profile: SteelProfile, height: CGFloat) -> some View {
        let warmth = profile.warmth(isDark: colorScheme == .dark, startPoint: .top, endPoint: .bottom)
        return ZStack {
            SteelProfileDown(profile: profile, isClosed: true)
                .fill(warmth)
                .opacity(0.3)
                .mask { LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing) }
            SteelProfileDown(profile: profile).stroke(warmth, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        .frame(width: Self.width, height: height)
        .steelTraced(.vertical, duration: 1.3)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func mark(_ stop: SteelYear.Stop, heat: Double) -> some View {
        switch stop.kind {
        case .now:
            Circle().fill(SteelColor.plate).strokeBorder(.primary, lineWidth: 3.5).frame(width: 17, height: 17)
        case .phase:
            Circle().fill(SteelColor.plate).strokeBorder(SteelColor.line(heat, isDark: colorScheme == .dark), lineWidth: 2).frame(width: 9, height: 9)
        case .goal:
            Circle().fill(.primary).frame(width: 12, height: 12)
        }
    }

    private func name(_ stop: SteelYear.Stop) -> some View {
        let isLarge = stop.kind.isLarge
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return Button { open(stop) } label: {
            layout {
                Text(stop.name)
                    .font(SteelType.font(isLarge ? 26 : 18, weight: isLarge ? .medium : .regular, relativeTo: .title2))
                    .tracking(isLarge ? -1 : -0.2)
                    .minimumScaleFactor(0.6)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(stop.note).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate).minimumScaleFactor(0.8).layoutPriority(1)
            }
            .lineLimit(1)
            .opacity(isLarge ? 1 : 0.82)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .steelHold(choices(stop))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // a line of the drawing: larger, two dates would meet
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

extension SteelYear.Stop {
    /// What it opens; nil where there is no plan to open yet.
    var leaf: SteelSeasonLeaf? {
        switch kind {
        case .now(let phase): phase.map(SteelSeasonLeaf.phase)
        case .phase(let phase): .phase(phase)
        case .goal: .goal(id)
        }
    }
}

private extension SteelYear.Stop.Kind {
    var isLarge: Bool { if case .phase = self { false } else { true } }
}

/// A profile stood on its end: along the page instead of across it.
private struct SteelProfileDown: Shape {
    let profile: SteelProfile
    var isClosed = false

    nonisolated func path(in rect: CGRect) -> Path {
        let last = Double(max(1, profile.rise.count - 1))
        let points = profile.rise.enumerated().map { CGPoint(x: rect.width * pow($0.element, 1.4), y: rect.height * Double($0.offset) / last) }
        var path = Path()
        guard let first = points.first, let end = points.last else { return path }
        path.move(to: first)
        // Through the middle of each step: three times larger than a session's line, its corners would show.
        for (from, to) in zip(points, points.dropFirst()) {
            path.addQuadCurve(to: CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2), control: from)
        }
        path.addLine(to: end)
        if isClosed {
            path.addLine(to: CGPoint(x: 0, y: rect.height))
            path.addLine(to: .zero)
            path.closeSubpath()
        }
        return path
    }
}

private nonisolated extension SteelProfile {
    /// How far across the line stands at a share of the way.
    func rise(at share: Double) -> Double {
        guard rise.count > 1 else { return 0 }
        return pow(rise[min(rise.count - 1, Int((share * Double(rise.count - 1)).rounded()))], 1.4)
    }

    func heat(at share: Double) -> Double {
        heat.isEmpty ? 0 : heat[min(heat.count - 1, Int((share * Double(heat.count - 1)).rounded()))]
    }
}
