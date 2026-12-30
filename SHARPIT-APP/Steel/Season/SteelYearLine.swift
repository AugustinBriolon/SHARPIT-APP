import SwiftUI

/// The season running down the page, from where it began: time goes down, the load goes right, and every
/// name stands at its date. Above today, what was really done, full, with the plan as a dotted line
/// behind it; under today, what the plan asks. A name opens what it names; a week touched says its load.
struct SteelYearLine: View {
    let year: SteelYear
    /// What else can be done with a goal on the line.
    let choices: (SteelYear.Stop) -> [SteelChoice]
    let open: (SteelYear.Stop) -> Void

    /// The week touched on the drawing.
    @State private var picked: Int?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var line: CGFloat = 38
    @ScaledMetric(relativeTo: .subheadline) private var small: CGFloat = 17

    private static let width: CGFloat = 104
    private static let names: CGFloat = 132

    private var weeks: [SteelSeasonWeeks.Week] { year.season.weeks }
    /// At the largest sizes a date goes under its name, and takes a line of its own.
    private var gap: CGFloat { typeSize.isAccessibilitySize ? line * 1.35 : line }
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        let rooms = year.stops.map { Double($0.under.count) * Double(small) }
        let height = max(560, CGFloat(year.stops.count - 1) * gap + CGFloat(rooms.dropLast().reduce(0, +)), CGFloat(weeks.count) * 14)
        let places = SteelYear.places(of: year.stops.map(\.share), height: height, gap: gap, rooms: rooms)
        ZStack(alignment: .topLeading) {
            drawing(height)
            ForEach(Array(year.stops.enumerated()), id: \.element.id) { index, stop in
                let y = height * stop.share, x = across(at: stop.share)
                if stop.kind.isLarge || abs(places[index] - y) > 4 {
                    Path {
                        $0.move(to: CGPoint(x: x + 12, y: y))
                        $0.addLine(to: CGPoint(x: Self.names - 8, y: places[index]))
                    }
                    .stroke(SharpitColor.foreground.opacity(stop.kind.isLarge ? 0.35 : 0.2), lineWidth: 1)
                }
                mark(stop).position(x: x, y: y)
            }
            .allowsHitTesting(false)
            ForEach(Array(year.stops.enumerated()), id: \.element.id) { index, stop in
                name(stop).padding(.leading, Self.names).offset(y: places[index] - gap / 2)
            }
            if let picked, weeks.indices.contains(picked) { reading(picked, height: height) }
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .padding(.top, gap / 2)
        .padding(.bottom, gap / 2 + CGFloat(rooms.last ?? 0))
    }

    // MARK: - The drawing

    private var top: Double { max(1, weeks.map { max($0.asked ?? 0, $0.done ?? 0) }.max() ?? 1) }

    private func x(_ load: Double) -> CGFloat { Self.width * (0.1 + 0.9 * load / top) }

    /// A week's place down the page: its middle.
    private func y(_ index: Int, _ height: CGFloat) -> CGFloat { height * (CGFloat(index) + 0.5) / CGFloat(max(1, weeks.count)) }

    /// What stands on the line: what was done up to today, what is asked after.
    private func load(_ index: Int) -> Double { (index <= (year.season.now ?? -1) ? weeks[index].done : weeks[index].asked) ?? 0 }

    private func across(at share: Double) -> CGFloat {
        guard !weeks.isEmpty else { return x(0) }
        let at = share * Double(weeks.count) - 0.5, low = min(weeks.count - 1, max(0, Int(at.rounded(.down)))), high = min(weeks.count - 1, low + 1)
        return x(load(low) + (load(high) - load(low)) * min(1, max(0, at - Double(low))))
    }

    private func drawing(_ height: CGFloat) -> some View {
        let now = year.season.now ?? -1, all = weeks.indices
        let lived = all.filter { $0 <= now }.map { CGPoint(x: x(weeks[$0].done ?? 0), y: y($0, height)) }
        let coming = all.filter { $0 >= max(0, now) }.map { CGPoint(x: x(load($0)), y: y($0, height)) }
        let asked = all.filter { $0 <= now && weeks[$0].asked != nil }.map { CGPoint(x: x(weeks[$0].asked ?? 0), y: y($0, height)) }
        let warmth = LinearGradient(stops: all.map { .init(color: SteelColor.line(0.34 + 0.6 * load($0) / top, isDark: isDark), location: y($0, height) / height) }, startPoint: .top, endPoint: .bottom)
        return ZStack {
            curve(coming, isClosed: true).fill(warmth).opacity(0.22)
                .mask { LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing) }
            curve(coming).stroke(warmth, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            // Lived: full, where what comes is only a veil.
            curve(lived, isClosed: true).fill(warmth).opacity(0.72)
            curve(lived).stroke(warmth, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            curve(asked).stroke(SharpitColor.foreground.opacity(0.5), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [2, 4]))
            if let picked, weeks.indices.contains(picked) {
                Circle().fill(SteelColor.plate).strokeBorder(SharpitColor.slate, lineWidth: 2.5).frame(width: 12, height: 12).position(x: x(load(picked)), y: y(picked, height))
            }
        }
        .frame(width: Self.width, height: height)
        .steelTraced(.vertical, duration: 1.3)
        .contentShape(.rect)
        .onTapGesture { touch in
            let index = min(weeks.count - 1, max(0, Int(touch.y / height * CGFloat(weeks.count))))
            withAnimation(.snappy) { picked = picked == index ? nil : index }
        }
        .accessibilityElement()
        .accessibilityLabel("Ta saison, semaine par semaine")
        .accessibilityValue((picked ?? year.season.now).map(said) ?? "")
        .accessibilityAdjustableAction { picked = min(weeks.count - 1, max(0, (picked ?? year.season.now ?? 0) + ($0 == .increment ? 1 : -1))) }
    }

    /// Through the middle of each step: a week's corner would show.
    private func curve(_ points: [CGPoint], isClosed: Bool = false) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last, points.count > 1 else { return }
            path.move(to: first)
            for (from, to) in zip(points, points.dropFirst()) { path.addQuadCurve(to: CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2), control: from) }
            path.addLine(to: last)
            if isClosed {
                path.addLine(to: CGPoint(x: 0, y: last.y))
                path.addLine(to: CGPoint(x: 0, y: first.y))
                path.closeSubpath()
            }
        }
    }

    /// « Semaine du 7 décembre, 251 faits sur 272 ».
    private func said(_ index: Int) -> String {
        [String(localized: "Semaine du \(SteelSeasonWords.day(weeks[index].start))"), SteelYear.load(of: weeks[index])].compactMap(\.self).joined(separator: ", ")
    }

    private func reading(_ index: Int, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Semaine du \(SteelSeasonWords.day(weeks[index].start))").font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline))
            Text([weeks[index].sessions > 1 ? String(localized: "\(weeks[index].sessions) séances") : weeks[index].sessions == 1 ? String(localized: "1 séance") : nil, SteelYear.load(of: weeks[index])].compactMap(\.self).joined(separator: ", "))
                .font(SteelType.note).foregroundStyle(SharpitColor.slate).contentTransition(.numericText())
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(SharpitColor.card, in: .rect(cornerRadius: SharpitRadius.inset, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
        .offset(x: Self.names - 14, y: min(height - 56, max(0, y(index, height) - 26)))
        .onTapGesture { withAnimation(.snappy) { picked = nil } }
        .transition(.scale(scale: 0.92, anchor: .leading).combined(with: .opacity))
        .accessibilityHidden(true)
    }

    // MARK: - What stands on it

    @ViewBuilder
    private func mark(_ stop: SteelYear.Stop) -> some View {
        switch stop.kind {
        case .now:
            Circle().fill(SteelColor.plate).strokeBorder(.primary, lineWidth: 3.5).frame(width: 17, height: 17)
        case .phase:
            Circle().fill(SteelColor.plate).strokeBorder(SharpitColor.slate, lineWidth: 2).frame(width: 9, height: 9)
        case .goal(let isRun):
            Circle().fill(.primary).frame(width: isRun ? 16 : 12, height: isRun ? 16 : 12)
                .overlay { if isRun { Image(systemName: "checkmark").font(.system(size: 8, weight: .black)).foregroundStyle(SteelColor.plate) } }
        }
    }

    private func note(_ words: String) -> some View {
        Text(words).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
    }

    private func name(_ stop: SteelYear.Stop) -> some View {
        let isLarge = stop.kind.isLarge
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return Button { open(stop) } label: {
            VStack(alignment: .leading, spacing: 0) {
                layout {
                    Text(stop.name)
                        .font(SteelType.font(isLarge ? 24 : 18, weight: isLarge ? .medium : .regular, relativeTo: .title2))
                        .tracking(isLarge ? -0.8 : -0.2)
                        .minimumScaleFactor(0.6)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    if !stop.note.isEmpty { note(stop.note).minimumScaleFactor(0.8).layoutPriority(1) }
                }
                .frame(height: gap)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(stop.under, id: \.self) { note($0).minimumScaleFactor(0.8).frame(height: small) }
                }
                .padding(.top, -6) // under its name, not under the name's own room
            }
            .lineLimit(1)
            .opacity(isLarge ? 1 : 0.82)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .steelHold(choices(stop))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // a line of the drawing: larger, two dates would meet
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

private extension SteelYear.Stop.Kind {
    var isLarge: Bool { if case .phase = self { false } else { true } }
}
