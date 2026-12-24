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
            Canvas { context, size in draw(in: context, size: size) }.frame(height: height).steelTraced()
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
            context.stroke(line, with: .color(ink.color.opacity(0.55)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            beyond.stroke(line, with: .color(ink.color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
        // Days without a measure are crossed by dots: a line would say something was read there.
        for (before, after) in zip(runs, runs.dropFirst()) {
            guard let from = before.last, let to = after.first else { continue }
            var gap = Path()
            gap.move(to: from)
            gap.addLine(to: to)
            context.stroke(gap, with: .color(ink.color.opacity(0.5)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [0.5, 5]))
        }
        if let last = runs.last?.last { SteelBend.bead(at: last, in: context, color: ink.color) }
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

    static func bead(at point: CGPoint, in context: GraphicsContext, color: Color) {
        func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius)) }
        context.fill(disc(4.5), with: .color(color))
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
        .foregroundStyle(SharpitColor.slate)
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

/// The night, a block a stretch, each stage on its own line: the lower, the deeper.
struct SteelNight: View {
    let course: SteelNightCourse

    var body: some View {
        Canvas { context, size in
            let step = size.height / CGFloat(SteelNightCourse.Depth.allCases.count), tall = min(22, step - 6)
            for stretch in course.stretches {
                let start = size.width * stretch.from, width = max(3, size.width * (stretch.to - stretch.from) - 1)
                let block = CGRect(x: start, y: step * CGFloat(stretch.depth.rawValue) + (step - tall) / 2, width: width, height: tall)
                context.fill(Path(roundedRect: block, cornerRadius: min(6, width / 2)), with: .color(stretch.depth.ink.color))
            }
        }
        .steelTraced()
        .accessibilityHidden(true)
    }
}

/// Bars, one a day; `asked` stands pale behind.
struct SteelBars: View {
    let values: [Double?]
    var asked: [Double] = []
    let names: [String]
    let ink: SteelInk
    var shown: Int?
    /// A level to reach, dashed across.
    var aim: Double?
    var height: CGFloat = 104
    /// Opens the day of a bar.
    var choose: ((Int) -> Void)?
    @State private var isGrown = false
    @State private var width: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let top = max(1, (values.compactMap(\.self) + asked + [aim].compactMap(\.self)).max() ?? 1)
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 7) {
                ForEach(names.indices, id: \.self) { index in
                    let value = values.indices.contains(index) ? values[index] : nil
                    ZStack(alignment: .bottom) {
                        Color.clear
                        if asked.indices.contains(index) { bar(asked[index] / top, SharpitColor.foreground.opacity(0.13)) }
                        if let value, value > 0 {
                            bar(value / top, ink.color.opacity(shown == nil || shown == index ? 1 : 0.42))
                        } else if asked.isEmpty {
                            Capsule().fill(SharpitColor.divider).frame(height: 3)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.18).delay(Double(index) * 0.03), value: isGrown)
                }
            }
            .frame(height: height)
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { touch in
                guard width > 0 else { return }
                choose?(min(names.count - 1, max(0, Int(touch.location.x / width * CGFloat(names.count)))))
            }, isEnabled: choose != nil)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .steelSeen { isGrown = true }
            .overlay(alignment: .bottom) {
                if let aim {
                    SteelLevel().stroke(SharpitColor.foreground.opacity(0.6), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [1, 5])).frame(height: 1).offset(y: -height * aim / top)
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
        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color).frame(height: isGrown ? max(3, height * share) : 3)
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

/// A measure in its ring, its value at the heart.
struct SteelDial: View {
    let gauge: SteelGauge
    @State private var isFilled = false

    var body: some View {
        ZStack {
            Circle().stroke(SharpitColor.divider, lineWidth: 4)
            Circle().trim(from: 0, to: isFilled ? gauge.place ?? 0 : 0).stroke(gauge.ink.color, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .padding(2)
        .animation(SharpitMotion.gaugeFill, value: isFilled)
        .steelSeen { isFilled = true }
        .aspectRatio(1, contentMode: .fit)
        .overlay {
            Text(gauge.says).font(SteelType.font(gauge.says.count > 6 ? 13 : 15, weight: .medium)).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 11)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// A line with a range tinted on it, a value as a dot, and another as a tick. All from 0 to 1.
struct SteelStraight: View {
    let at: Double?
    var other: Double?
    let range: ClosedRange<Double>?
    let ink: SteelInk
    @State private var isPlaced = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, middle = proxy.size.height / 2
            Capsule().fill(SharpitColor.divider).frame(height: 8).position(x: width / 2, y: middle)
            if let range {
                Capsule().fill(ink.color.opacity(0.35)).frame(width: max(8, width * (range.upperBound - range.lowerBound)), height: 8)
                    .position(x: width * (range.lowerBound + range.upperBound) / 2, y: middle)
            }
            if let other { Capsule().fill(SharpitColor.foreground).frame(width: 2, height: 18).position(x: width * other, y: middle) }
            if let at { Circle().fill(ink.color).stroke(SharpitColor.card, lineWidth: 3).frame(width: 18, height: 18).position(x: 9 + (width - 18) * (isPlaced ? at : 0), y: middle) }
        }
        .frame(height: 24)
        .animation(SharpitMotion.gated(.spring(duration: 0.8, bounce: 0.12)), value: isPlaced)
        .steelSeen { isPlaced = true }
        .accessibilityHidden(true)
    }
}

/// A long straight scale: the range asked for tinted, the value a dot, a second value a tick.
struct SteelScale: View {
    let value: Double?
    let range: ClosedRange<Double>?
    let ends: ClosedRange<Double>
    let ink: SteelInk
    var other: Double?

    var body: some View {
        SteelStraight(at: value.map(share), other: other.map(share), range: range.map { share($0.lowerBound)...share($0.upperBound) }, ink: ink)
    }

    private func share(_ value: Double) -> Double { min(1, max(0, (value - ends.lowerBound) / (ends.upperBound - ends.lowerBound))) }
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
        .foregroundStyle(SharpitColor.slate)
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
                                    Text(reason.name).font(SteelType.font(16, weight: .medium))
                                    if !reason.detail.isEmpty { Text(reason.detail).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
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
