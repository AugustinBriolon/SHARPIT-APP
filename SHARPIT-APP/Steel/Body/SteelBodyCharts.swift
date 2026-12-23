import SwiftUI

/// One measure through time. The pale lane is where the athlete usually is; what leaves it is drawn at
/// full strength.
struct SteelLane: View {
    let factor: SteelFactor
    let ink: SteelInk
    var height: CGFloat = 130
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Canvas { context, size in draw(in: context, size: size) }.frame(height: height)
            SteelAxis(ticks: factor.axis)
        }
        .accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let known = factor.values.compactMap(\.self), lanes = factor.usual.compactMap(\.self)
        guard factor.values.count > 1, let low = (known + lanes.map(\.lowerBound)).min(), let high = (known + lanes.map(\.upperBound)).max(), high > low else { return }
        func x(_ index: Int) -> CGFloat { 6 + (size.width - 12) * CGFloat(index) / CGFloat(factor.values.count - 1) }
        func y(_ value: Double) -> CGFloat { 6 + (size.height - 12) * CGFloat(1 - (value - low) / (high - low)) }

        var lane = Path()
        let top = factor.usual.enumerated().compactMap { index, range in range.map { CGPoint(x: x(index), y: y($0.upperBound)) } }
        let foot = factor.usual.enumerated().compactMap { index, range in range.map { CGPoint(x: x(index), y: y($0.lowerBound)) } }
        if top.count > 1 {
            lane = SteelBend.path(top)
            SteelBend.follow(Array(foot.reversed()), on: &lane)
            lane.closeSubpath()
            context.fill(lane, with: .color(ink.color.opacity(colorScheme == .dark ? 0.2 : 0.15)))
        }
        var outside = Path(CGRect(origin: .zero, size: size).insetBy(dx: -20, dy: -20))
        outside.addPath(lane)
        var beyond = context
        beyond.clip(to: outside, style: FillStyle(eoFill: true))
        let runs = SteelBend.runs(factor.values).map { $0.map { CGPoint(x: x($0.0), y: y($0.1)) } }
        for run in runs {
            let line = SteelBend.path(run)
            context.stroke(line, with: .color(ink.color.opacity(0.55)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            beyond.stroke(line, with: .color(ink.color), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        // Days without a measure are crossed by dots: a line would say something was read there.
        for (before, after) in zip(runs, runs.dropFirst()) {
            guard let from = before.last, let to = after.first else { continue }
            var gap = Path()
            gap.move(to: from)
            gap.addLine(to: to)
            context.stroke(gap, with: .color(ink.color.opacity(0.5)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [0.5, 5]))
        }
        if let last = runs.last?.last { SteelBend.bead(at: last, in: context, isDark: colorScheme == .dark) }
    }
}

/// Lines through points, bent halfway between them, so that none goes past a value.
enum SteelBend {
    static func path(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        if points.count == 1 { path.addLine(to: first) } else { join(points, on: &path) }
        return path
    }

    static func follow(_ points: [CGPoint], on path: inout Path) {
        guard let first = points.first else { return }
        path.addLine(to: first)
        join(points, on: &path)
    }

    private static func join(_ points: [CGPoint], on path: inout Path) {
        for (from, to) in zip(points, points.dropFirst()) {
            let middle = (from.x + to.x) / 2
            path.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
        }
    }

    /// The stretches without a hole, each value with its place.
    nonisolated static func runs(_ values: [Double?]) -> [[(Int, Double)]] {
        values.enumerated().reduce(into: [[]]) { runs, next in
            if let value = next.element { runs[runs.count - 1].append((next.offset, value)) } else if runs.last?.isEmpty == false { runs.append([]) }
        }
        .filter { !$0.isEmpty }
    }

    static func bead(at point: CGPoint, in context: GraphicsContext, isDark: Bool) {
        func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius)) }
        context.fill(disc(5.2), with: .color(.primary))
        context.fill(disc(2.4), with: .color(isDark ? .black : .white))
    }
}

/// The dates under a curve; the last one ends with it.
struct SteelAxis: View {
    let ticks: [SteelFactor.Tick]

    var body: some View {
        SteelAxisLayout(places: ticks.map(\.at)) {
            ForEach(ticks, id: \.name) { Text($0.name).fixedSize() }
        }
        .font(SteelType.font(12, relativeTo: .caption))
        .opacity(0.76)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

private struct SteelAxisLayout: Layout {
    let places: [Double]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 0, height: subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        var free = bounds.minX
        for (view, place) in zip(subviews, places) {
            let width = view.sizeThatFits(.unspecified).width
            let wanted = bounds.minX + (bounds.width - width) * place
            // Two dates too close: the later one steps out rather than write over the other.
            let isClear = wanted >= free
            view.place(at: CGPoint(x: isClear ? wanted : bounds.maxX + 4_000, y: bounds.minY), proposal: .unspecified)
            if isClear { free = wanted + width + 8 }
        }
    }
}

/// The night going down into sleep: the lower the line, the deeper.
struct SteelNight: View {
    let course: SteelNightCourse

    private static func height(_ depth: SteelNightCourse.Depth, in size: CGSize) -> CGFloat {
        [8, size.height * 0.36, size.height * 0.64, size.height - 8][depth.rawValue]
    }

    var body: some View {
        Canvas { context, size in
            func x(_ share: Double) -> CGFloat { 3 + (size.width - 6) * share }
            var line = Path()
            for (index, stretch) in course.stretches.enumerated() {
                let y = Self.height(stretch.depth, in: size), start = x(stretch.from)
                if index == 0 { line.move(to: CGPoint(x: start, y: y)) } else {
                    let before = line.currentPoint ?? CGPoint(x: start, y: y)
                    let reach = min(5, (x(stretch.to) - start) / 2)
                    line.addCurve(to: CGPoint(x: start + reach, y: y), control1: CGPoint(x: start, y: before.y), control2: CGPoint(x: start, y: y))
                }
                line.addLine(to: CGPoint(x: max(x(stretch.to) - 4, line.currentPoint?.x ?? 0), y: y))
            }
            guard let last = line.currentPoint else { return }
            var veil = line
            veil.addLine(to: CGPoint(x: last.x, y: size.height))
            veil.addLine(to: CGPoint(x: x(0), y: size.height))
            veil.closeSubpath()
            let inks = SteelNightCourse.Depth.allCases.map { (color: $0.ink.color, at: Self.height($0, in: size) / size.height) }
            let foot = CGPoint(x: 0, y: size.height)
            context.fill(veil, with: .linearGradient(
                Gradient(stops: zip(inks, [0.4, 0.3, 0.16, 0.02]).map { .init(color: $0.color.opacity($1), location: $0.at) }), startPoint: .zero, endPoint: foot
            ))
            context.stroke(line, with: .linearGradient(
                Gradient(stops: inks.map { .init(color: $0.color, location: $0.at) }), startPoint: .zero, endPoint: foot
            ), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Bars standing on the steel, one a day; `asked` stands pale behind.
struct SteelBars: View {
    let values: [Double?]
    var asked: [Double] = []
    let names: [String]
    let ink: SteelInk
    var shown: Int?
    /// A level to reach, dashed across.
    var aim: Double?
    var height: CGFloat = 104

    var body: some View {
        let top = max(1, (values.compactMap(\.self) + asked + [aim].compactMap(\.self)).max() ?? 1)
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 7) {
                ForEach(names.indices, id: \.self) { index in
                    let value = values.indices.contains(index) ? values[index] : nil
                    ZStack(alignment: .bottom) {
                        Color.clear
                        if asked.indices.contains(index) { bar(asked[index] / top, .primary.opacity(0.13)) }
                        if let value, value > 0 {
                            bar(value / top, ink.color.opacity(shown == nil || shown == index ? 1 : 0.42))
                        } else if asked.isEmpty {
                            Capsule().fill(.primary.opacity(0.22)).frame(height: 3)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: height)
            .overlay(alignment: .bottom) {
                if let aim {
                    SteelLevel().stroke(.primary.opacity(0.6), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [1, 5])).frame(height: 1).offset(y: -height * aim / top)
                }
            }
            HStack(spacing: 7) {
                ForEach(names.indices, id: \.self) { index in
                    Text(names[index]).font(SteelType.font(12, weight: shown == index ? .medium : .regular, relativeTo: .caption)).opacity(shown == index ? 1 : 0.76)
                        .fixedSize().frame(maxWidth: .infinity)
                }
            }
            .frame(height: 16)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }

    private func bar(_ share: Double, _ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(color).frame(height: max(3, height * share))
    }
}

private struct SteelLevel: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.width, y: rect.midY))
        }
    }
}

/// A measure on a round rule: its usual range inked at the top, its needle.
struct SteelDial: View {
    let gauge: SteelGauge

    var body: some View {
        Canvas { context, size in
            let radius = size.width / 2 - 1, centre = CGPoint(x: size.width / 2, y: size.height / 2)
            func mark(_ share: Double, tall: CGFloat, width: CGFloat, color: Color) {
                let angle = ((share - 0.5) * 270 - 90) * .pi / 180
                var path = Path()
                path.move(to: CGPoint(x: centre.x + cos(angle) * radius, y: centre.y + sin(angle) * radius))
                path.addLine(to: CGPoint(x: centre.x + cos(angle) * (radius - tall), y: centre.y + sin(angle) * (radius - tall)))
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            for index in 0..<37 {
                let share = Double(index) / 36, isUsual = SteelGauge.band.contains(share)
                mark(share, tall: radius * (isUsual ? 0.2 : 0.11), width: isUsual ? 2 : 1.1, color: isUsual ? gauge.ink.color : .primary.opacity(0.4))
            }
            if let place = gauge.place { mark(place, tall: radius * 0.31, width: 3.6, color: .primary) }
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay {
            Text(gauge.says).font(SteelType.font(gauge.says.count > 6 ? 14 : 16, weight: .medium)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 13)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// A long straight rule: the range asked for inked, the value a needle.
struct SteelScale: View {
    let value: Double?
    let range: ClosedRange<Double>?
    let ends: ClosedRange<Double>
    let ink: SteelInk
    var marks = 63
    /// A second, quieter needle.
    var other: Double?

    var body: some View {
        Canvas { context, size in
            func x(_ value: Double) -> CGFloat {
                2 + (size.width - 4) * min(1, max(0, (value - ends.lowerBound) / (ends.upperBound - ends.lowerBound)))
            }
            func mark(_ place: CGFloat, tall: CGFloat, width: CGFloat, color: Color) {
                var path = Path()
                path.move(to: CGPoint(x: place, y: size.height - 1))
                path.addLine(to: CGPoint(x: place, y: size.height - tall))
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            for index in 0...marks {
                let at = ends.lowerBound + (ends.upperBound - ends.lowerBound) * Double(index) / Double(marks)
                let isAsked = range?.contains(at) == true
                mark(x(at), tall: isAsked ? 20 : index.isMultiple(of: 9) ? 13 : 8, width: isAsked ? 1.8 : 1, color: isAsked ? ink.color : .primary.opacity(0.4))
            }
            if let other { mark(x(other), tall: 26, width: 3.2, color: .primary.opacity(0.55)) }
            if let value { mark(x(value), tall: size.height - 3, width: 3.4, color: .primary) }
        }
        .frame(height: 38)
        .accessibilityHidden(true)
    }
}

/// Two words at the ends of a curve or a rule.
struct SteelEnds: View {
    let from: String
    let to: String

    var body: some View {
        HStack {
            Text(from)
            Spacer()
            Text(to)
        }
        .font(SteelType.caption)
        .opacity(0.78)
        .accessibilityHidden(true)
    }
}

/// A sentence whose glass word says why, in a few lines.
struct SteelWhy: View {
    let lead: String
    let word: String
    let reasons: [(name: String, detail: String)]
    var size: CGFloat = 26
    @State private var isOpen = false

    var body: some View {
        SteelWordFlow {
            if !lead.isEmpty { SteelSentence(lead, size: size) }
            if reasons.isEmpty {
                SteelSentence(word, size: size).frame(minHeight: 44)
            } else {
                GlassWord(word, size: size) { isOpen = true }
                    .steelPopover(isPresented: $isOpen, width: 300) {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(reasons, id: \.name) { reason in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(reason.name).font(SteelType.font(17, weight: .medium))
                                    Text(reason.detail).font(SteelType.note).opacity(0.78)
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                    }
            }
        }
    }
}

/// Two columns of rules, one under the other at the largest text sizes.
struct SteelPairs<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 26, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 30) { content }
    }
}
