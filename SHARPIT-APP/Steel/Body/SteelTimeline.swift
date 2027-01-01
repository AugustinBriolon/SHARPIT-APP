import SwiftUI

/// How far back a graph looks.
nonisolated enum SteelSpan: Int, CaseIterable, Identifiable, Sendable {
    case week = 7, month = 30, quarter = 91, half = 182, year = 365

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .week: String(localized: "7 j")
        case .month: String(localized: "1 mois")
        case .quarter: String(localized: "3 mois")
        case .half: String(localized: "6 mois")
        case .year: String(localized: "1 an")
        }
    }

    /// Past three months, a day is too thin to be drawn: a point is a week.
    var isByWeek: Bool { rawValue > 91 }

    /// The spans worth offering: up to the first that holds everything known.
    static func offered(since oldest: Date?, now: Date = .now) -> [SteelSpan] {
        guard let oldest else { return [.month] }
        let days = now.timeIntervalSince(oldest) / 86_400
        return allCases.filter { span in span == .week || allCases.last { $0.rawValue < span.rawValue }.map { days > Double($0.rawValue) } == true }
    }
}

/// What a graph draws of a history: one slot a day or a week, empty where nothing was measured.
nonisolated struct SteelTimelineCut: Equatable, Sendable {
    struct Slot: Equatable, Sendable {
        var start: Date
        var value: Double?
    }

    var slots: [Slot]

    init(_ points: [CorpsPoint], span: SteelSpan, now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now), size = span.isByWeek ? 7 : 1
        let count = Int((Double(span.rawValue) / Double(size)).rounded())
        let byDay = Dictionary(points.map { (calendar.startOfDay(for: $0.date), $0.value) }, uniquingKeysWith: { $1 })
        slots = (0..<count).compactMap { index in
            guard let start = calendar.date(byAdding: .day, value: -(count - index) * size + 1, to: today) else { return nil }
            let held = (0..<size).compactMap { calendar.date(byAdding: .day, value: $0, to: start).flatMap { byDay[$0] } }
            return Slot(start: start, value: held.isEmpty ? nil : held.reduce(0, +) / Double(held.count))
        }
    }

    var known: [Double] { slots.compactMap(\.value) }
    var mean: Double? { known.isEmpty ? nil : known.reduce(0, +) / Double(known.count) }
}

/// One measure through time: how far back is chosen over it, a finger slid along reads any point and leaves
/// the graph as it was, and where a day has its own page, the point touched opens it.
struct SteelTimeline: View {
    enum Look { case line, bars }

    let points: [CorpsPoint]
    let ink: SteelInk
    var look = Look.line
    /// Bars lit from above, on a page that has a sky.
    var isLit = false
    var aim: Double?
    /// Where bars start from, for a measure that never comes near zero.
    var foot: Double?
    /// The top of the scale, when it has one: each bar then stands in its tube.
    var most: Double?
    /// What was right that day, for the days it is known.
    var corridor: ((Date) -> ClosedRange<Double>?)?
    /// The least swing worth a lane of what is usual; nil draws none.
    var floor: Double?
    let says: (Double) -> String
    /// The day shown under the graph; nil where it only reads.
    var chosen: Binding<String>?
    /// How far back, held by a page that turns its days: the page beside then looks as far as this one.
    var reach: Binding<SteelSpan>?

    @State private var own = SteelSpan.month
    @State private var finger: Int?
    @State private var width: CGFloat = 1
    @State private var glances = 0

    private static let height: CGFloat = 170
    private var span: SteelSpan { reach?.wrappedValue ?? own }

    var body: some View {
        let cut = SteelTimelineCut(points, span: span), spans = SteelSpan.offered(since: points.first?.date)
        VStack(alignment: .leading, spacing: 10) {
            // Chosen before it is read: under the graph, it was not looked for there (the athlete, 2027-01-01).
            if spans.count > 1 {
                Picker("Durée", selection: reach ?? $own) { ForEach(spans) { Text($0.name).tag($0) } }
                    .pickerStyle(.segmented).padding(.bottom, SharpitSpacing.xs)
            }
            head(cut)
            graph(cut)
            if look == .bars, span == .week { week(cut) } else { SteelAxis(ticks: ticks(cut)) }
        }
        .onChange(of: span) { finger = nil }
        // A point touched that has no page is read for a moment.
        .task(id: glances) {
            guard glances > 0, finger != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { rest() }
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - What it says

    /// The point under the finger, else the day shown, else the mean.
    private func read(_ cut: SteelTimelineCut) -> Int? {
        if let finger, cut.slots.indices.contains(finger) { return finger }
        guard let chosen, !span.isByWeek, let day = TrainingDayId.date(chosen.wrappedValue) else { return nil }
        return cut.slots.firstIndex { Calendar.current.isDate($0.start, inSameDayAs: day) }
    }

    private func head(_ cut: SteelTimelineCut) -> some View {
        let slot = read(cut).map { cut.slots[$0] }
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(slot.map { $0.value.map(says) ?? "—" } ?? cut.mean.map(says) ?? "—")
                .font(SteelType.font(26, weight: .semibold, relativeTo: .title)).tracking(-0.6).contentTransition(.numericText())
            Text(slot.map { span.isByWeek ? String(localized: "semaine du \(SteelBodyWords.shortDay($0.start))") : SteelBodyWords.shortDay($0.start) } ?? String(localized: "en moyenne"))
                .font(SteelType.note).foregroundStyle(SharpitColor.slate)
        }
        .animation(.snappy(duration: 0.18), value: finger)
        .accessibilityElement(children: .combine)
    }

    private func ticks(_ cut: SteelTimelineCut) -> [SteelFactor.Tick] {
        let last = cut.slots.count - 1
        guard last > 0 else { return [] }
        return [0, last / 3, last * 2 / 3, last].map { index in
            let start = cut.slots[index].start
            let name = index == last ? String(localized: "auj.")
                : span.isByWeek ? start.formatted(.dateTime.month(.abbreviated).locale(AppLanguage.locale))
                : span == .week ? start.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)) : SteelBodyWords.shortDay(start)
            return .init(name: name, at: Double(index) / Double(last))
        }
    }

    /// Seven days have room to say each its figure.
    private func week(_ cut: SteelTimelineCut) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(cut.slots.enumerated()), id: \.offset) { index, slot in
                VStack(spacing: 1) {
                    Text(slot.value.map(says) ?? "—").fontWeight(read(cut) == index ? .semibold : .regular).foregroundStyle(read(cut) == index ? SharpitColor.foreground : SharpitColor.slate)
                    Text(slot.start.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: "")).foregroundStyle(SharpitColor.slate)
                }
                .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
            }
        }
        .font(SteelType.caption).accessibilityHidden(true)
    }

    // MARK: - What it draws

    @ViewBuilder
    private func graph(_ cut: SteelTimelineCut) -> some View {
        if cut.known.isEmpty {
            Text("Rien de mesuré sur cette durée.").font(SteelType.label).foregroundStyle(SharpitColor.slate).frame(maxWidth: .infinity, minHeight: Self.height)
        } else {
            Canvas { context, size in draw(cut, read: read(cut), in: context, size: size) }
                .frame(height: Self.height)
                .steelTraced(duration: 0.7)
                .id(span)
                .transition(.opacity)
                .contentShape(.rect)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                // Sideways only: a finger going up or down from the graph scrolls the page.
                .gesture(SteelReadingPan { x in if let x { point(at: x, in: cut) } else { rest() } })
                .simultaneousGesture(SpatialTapGesture().onEnded { touch in
                    point(at: touch.location.x, in: cut)
                    open(cut)
                    glances += 1
                })
                .accessibilityElement()
                .accessibilityLabel(String(localized: "Graphe, \(span.name)"))
                .accessibilityValue(cut.mean.map { String(localized: "\(says($0)) en moyenne") } ?? "")
        }
    }

    private func point(at x: CGFloat, in cut: SteelTimelineCut) {
        let place = min(cut.slots.count - 1, max(0, Int((x / max(1, width) * CGFloat(cut.slots.count)).rounded(.down))))
        guard place != finger else { return }
        finger = place
        SharpitHaptics.play(.point)
    }

    private func rest() { withAnimation(.snappy) { finger = nil } }

    private func open(_ cut: SteelTimelineCut) {
        guard let finger, cut.slots.indices.contains(finger) else { return }
        // A week is only read: it has no page of its own.
        if let chosen, !span.isByWeek, cut.slots[finger].value != nil {
            chosen.wrappedValue = TrainingDayId.today(now: cut.slots[finger].start)
            self.finger = nil
        }
    }

    private func draw(_ cut: SteelTimelineCut, read: Int?, in context: GraphicsContext, size: CGSize) {
        let values = cut.slots.map(\.value), slot = size.width / CGFloat(values.count)
        let usual = look == .line ? floor.map { SteelUsual.lane(values, span: span.isByWeek ? 8 : 21, floor: $0) } ?? [] : []
        let edges = usual.compactMap(\.self).flatMap { [$0.lowerBound, $0.upperBound] }
        let corridors = look == .bars && !span.isByWeek ? cut.slots.map { corridor?($0.start) } : []
        let all = cut.known + edges + [aim, self.most].compactMap(\.self) + corridors.compactMap { $0?.upperBound }
        guard let least = all.min(), let most = all.max() else { return }
        let room = max((most - least) * 0.08, .ulpOfOne)
        // Bars stand on nothing; a line only needs its own room.
        let low = look == .bars ? foot ?? 0 : least - room, high = max(low + .ulpOfOne, most + room)
        func x(_ index: Int) -> CGFloat { slot * (CGFloat(index) + 0.5) }
        func y(_ value: Double) -> CGFloat { size.height * CGFloat(1 - (value - low) / (high - low)) }

        for share in [0.0, 0.5, 1] {
            context.fill(Path(CGRect(x: 0, y: (size.height - 1) * share, width: size.width, height: 1)), with: .color(SharpitColor.divider))
        }
        if let aim {
            var level = Path()
            level.move(to: CGPoint(x: 0, y: y(aim)))
            level.addLine(to: CGPoint(x: size.width, y: y(aim)))
            context.stroke(level, with: .color(SharpitColor.foreground.opacity(0.6)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [1, 5]))
        }
        if let read {
            context.fill(Path(roundedRect: CGRect(x: x(read) - max(1, slot * 0.5), y: 0, width: max(2, slot), height: size.height), cornerRadius: min(6, slot / 2)), with: .color(SharpitColor.foreground.opacity(0.06)))
        }
        switch look {
        case .bars:
            let wide = min(22, slot * 0.68)
            func groove(_ rect: CGRect, _ radius: CGFloat) {
                context.fill(Path(roundedRect: rect, cornerRadius: radius), with: .linearGradient(
                    Gradient(colors: [SharpitColor.slate.opacity(0.1), SharpitColor.slate.opacity(0.24)]), startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)
                ))
            }
            if let top = self.most { for index in values.indices { groove(CGRect(x: x(index) - wide / 2, y: y(top), width: wide, height: size.height - y(top)), min(11, wide / 2)) } }
            for (index, right) in corridors.enumerated() {
                guard let right else { continue }
                let broad = min(slot, wide * 1.5)
                groove(CGRect(x: x(index) - broad / 2, y: y(right.upperBound), width: broad, height: max(4, y(right.lowerBound) - y(right.upperBound))), min(8, broad / 3))
            }
            for (index, value) in values.enumerated() {
                guard let value, value > low else { continue }
                let top = min(y(value), size.height - 3)
                let bar = CGRect(x: x(index) - wide / 2, y: top, width: wide, height: size.height - top), strength = read == nil || read == index ? 1 : 0.4
                if isLit {
                    context.fillLit(bar, radius: min(self.most == nil ? 6 : 11, wide / 2), ink: ink, opacity: strength, glows: read == index)
                } else {
                    context.fill(Path(roundedRect: bar, cornerRadius: min(self.most == nil ? 6 : 11, wide / 2)), with: .color(ink.color.opacity(strength)))
                }
            }
        case .line:
            let top = usual.enumerated().compactMap { index, range in range.map { CGPoint(x: x(index), y: y($0.upperBound)) } }
            let foot = usual.enumerated().compactMap { index, range in range.map { CGPoint(x: x(index), y: y($0.lowerBound)) } }
            if top.count > 1 {
                var lane = SteelBend.path(top)
                SteelBend.follow(Array(foot.reversed()), on: &lane)
                lane.closeSubpath()
                context.fill(lane, with: .color(ink.color.opacity(0.14)))
            }
            let points = values.enumerated().compactMap { index, value in value.map { CGPoint(x: x(index), y: y($0)) } }
            context.stroke(SteelBend.path(points), with: .color(ink.color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            let bead = read.flatMap { index in values[index].map { CGPoint(x: x(index), y: y($0)) } } ?? points.last
            if let bead { SteelBend.bead(at: bead, in: context, color: ink.color) }
        }
    }
}
