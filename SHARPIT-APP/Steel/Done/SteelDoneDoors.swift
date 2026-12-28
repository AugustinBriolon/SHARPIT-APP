import SwiftUI

/// The routines around a session, a line that opens their page.
struct SteelDoneDoors: View {
    let store: SteelDoneStore
    let recording: SteelRecording
    let small: String
    @State private var isOpen: Bool?

    var body: some View {
        if let routines = store.routines, SessionRoutinesReadout.hasMoves(routines) {
            Button { isOpen = true } label: {
                SteelItem(name: String(localized: "Avant et après"), note: said(of: routines)) {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).opacity(0.6)
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 26)
            .steelPush(item: $isOpen) { _ in
                SteelRoutinePage(routines: routines, small: small, sport: recording.detail.type) { store.mark($0, as: $1) }
            }
        }
    }

    private func said(of routines: V1SessionRoutines) -> String {
        let said: [V1RoutinePart: V1RoutineStatus?] = [.warmup: routines.warmup.routineStatus, .cooldown: routines.cooldown.routineStatus]
        return ActivityRoutinesReadout.line(routines, said: said.compactMapValues(\.self)).replacingOccurrences(of: " · ", with: ", ")
    }
}

/// The session kilometre by kilometre, or by longer stretches.
nonisolated enum SteelSplits {
    struct Row: Identifiable, Equatable, Sendable {
        let id: Int
        let name: String
        let figure: String
        let heart: Double?
        let watts: Double?
        let climb: Double
        /// How fast it was among the others, from 0 to 1.
        let rise: Double
    }

    /// The stretches offered, in metres: the first is the one shown.
    static func steps(of recording: SteelRecording) -> [Double] {
        let steps: [Double] = recording.detail.type == .bike ? [5_000, 10_000] : [1_000, 5_000]
        return steps.filter { $0 == steps[0] || (recording.stream?.samples.last?.d ?? 0) > $0 }
    }

    /// Empty for a sport that is not cut, or a session shorter than one stretch.
    static func rows(of detail: V1ActivityDetail, samples: [V1ActivityStreamSample], step: Double? = nil) -> [Row] {
        let type = detail.type, step = step ?? type.splitDistance
        guard type.supportsSplits, (samples.last?.d ?? 0) > step else { return [] }
        let splits = ActivitySplit.make(samples: samples, totalDuration: detail.duration, segmentDistance: step)
        let scale = SteelMeasureReading.spread(of: splits.map { 1_000 / $0.paceSeconds }, least: 0.4)
        return splits.map { split in
            let watts = samples.filter { $0.d >= Double(split.id) * step && $0.d < Double(split.id + 1) * step }.compactMap(\.watts)
            return Row(
                id: split.id, name: split.distanceLabel.replacingOccurrences(of: " km", with: ""),
                figure: type == .bike ? SteelMeasureWords.decimal(3_600 / split.paceSeconds) : SteelMeasureWords.clock(split.paceSeconds),
                heart: split.heartRate, watts: watts.isEmpty ? nil : watts.reduce(0, +) / Double(watts.count), climb: split.elevationGain,
                rise: SteelMeasure.height(1_000 / split.paceSeconds, on: scale)
            )
        }
    }
}

/// The session running down the page, as the season does: time goes down, speed goes right, and every
/// kilometre says beside the line how it was run and what it cost.
struct SteelKilometres: View {
    let recording: SteelRecording
    @State private var step: Double?
    /// Cut again only for another stretch: the recording holds the usual one.
    @State private var others: [SteelSplits.Row]?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var tall: CGFloat = 42

    private var width: CGFloat { typeSize.isAccessibilitySize ? 48 : 104 }

    var body: some View {
        let rows = others ?? recording.splits, steps = SteelSplits.steps(of: recording)
        let hasHeart = rows.contains { $0.heart != nil }, hasWatts = rows.contains { $0.watts != nil }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                SteelHead(title: String(localized: "Tes kilomètres"))
                if steps.count > 1 {
                    Picker("Découpage", selection: Binding(get: { step ?? steps[0] }, set: cut)) {
                        ForEach(steps, id: \.self) { Text(verbatim: "\(Int($0 / 1_000)) km").tag($0) }
                    }
                    .pickerStyle(.segmented).fixedSize()
                }
            }
            .padding(.bottom, 14)
            line(name: "km", figure: Text(verbatim: recording.detail.type == .bike ? "km/h" : "/km"), heart: hasHeart ? "bpm" : nil, watts: hasWatts ? "W" : nil, climb: "m +")
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.leading, width + 16)
                .accessibilityHidden(true)
            ZStack(alignment: .topLeading) {
                SteelRunningLine(rises: rows.map(\.rise), tall: tall).frame(width: width, height: tall * CGFloat(rows.count)).steelTraced(.vertical, duration: 1.3)
                VStack(spacing: 0) {
                    ForEach(rows) { split in
                        line(
                            name: split.name, figure: Text(split.figure).font(SteelType.font(18, weight: .semibold, relativeTo: .headline)).foregroundStyle(SharpitColor.foreground),
                            heart: hasHeart ? split.heart.map(whole) ?? "—" : nil, watts: hasWatts ? split.watts.map(whole) ?? "—" : nil, climb: whole(split.climb)
                        )
                        .font(SteelType.note).foregroundStyle(SharpitColor.slate)
                        .frame(height: tall)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(String(localized: "Kilomètre \(split.name)"))
                        .accessibilityValue([split.figure, split.heart.map { String(localized: "\(whole($0)) battements") }, split.watts.map { "\(whole($0)) W" }].compactMap(\.self).joined(separator: ", "))
                    }
                }
                .padding(.leading, width + 16)
            }
        }
        .monospacedDigit()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // larger, what stands beside the line would no longer fit
    }

    private func whole(_ value: Double) -> String { "\(Int(value.rounded()))" }

    private func cut(_ next: Double) {
        step = next
        others = next == SteelSplits.steps(of: recording)[0] ? nil : SteelSplits.rows(of: recording.detail, samples: recording.stream?.samples ?? [], step: next)
    }

    private func line(name: String, figure: Text, heart: String?, watts: String?, climb: String) -> some View {
        HStack(spacing: 6) {
            Text(name).frame(width: 34, alignment: .leading)
            figure.frame(maxWidth: .infinity, alignment: .leading)
            if let heart { Text(heart).frame(width: 34, alignment: .trailing) }
            if let watts { Text(watts).frame(width: 34, alignment: .trailing) }
            Text(climb).frame(width: 34, alignment: .trailing)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// The drawing of it: a full line, warm where it was fast, a bead at each stretch, as on the season.
private struct SteelRunningLine: View {
    let rises: [Double]
    let tall: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            guard let first = rises.first, let last = rises.last else { return }
            let isDark = colorScheme == .dark
            func hue(_ rise: Double) -> Color { SteelColor.line(0.40 + rise * 0.56, isDark: isDark) }
            func x(_ rise: Double) -> CGFloat { 8 + (size.width - 16) * rise }
            let beads = rises.enumerated().map { CGPoint(x: x($1), y: tall * (CGFloat($0) + 0.5)) }
            var line = Path()
            line.move(to: CGPoint(x: x(first), y: 0))
            var from = CGPoint(x: x(first), y: 0)
            for to in beads + [CGPoint(x: x(last), y: size.height)] {
                let middle = (from.y + to.y) / 2
                line.addCurve(to: to, control1: CGPoint(x: from.x, y: middle), control2: CGPoint(x: to.x, y: middle))
                from = to
            }
            var full = line
            full.addLine(to: CGPoint(x: 0, y: size.height))
            full.addLine(to: .zero)
            full.closeSubpath()
            let warmth = GraphicsContext.Shading.linearGradient(
                Gradient(stops: rises.enumerated().map { .init(color: hue($1), location: (Double($0) + 0.5) / Double(rises.count)) }), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            )
            context.drawLayer { layer in
                layer.opacity = 0.6
                layer.clipToLayer { $0.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [.black.opacity(0.12), .black]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))) }
                layer.fill(full, with: warmth)
            }
            context.stroke(line, with: warmth, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            for bead in beads {
                let disc = Path(ellipseIn: CGRect(x: bead.x - 4.5, y: bead.y - 4.5, width: 9, height: 9))
                context.fill(disc, with: .color(SteelColor.plate))
                context.stroke(disc, with: .color(SharpitColor.slate), lineWidth: 2)
            }
        }
        .accessibilityHidden(true)
    }
}

/// How the athlete felt, asked the same way after a session and after a brick.
struct SteelFeelingAsk: View {
    let feeling: SessionFeeling?
    var size: CGFloat = 26
    let answer: (SessionFeeling) -> Void

    var body: some View {
        SteelWordFlow {
            SteelSentence(String(localized: "Tu t’es senti"), size: size)
            GlassFaces(
                name: String(localized: "Ton ressenti"), text: feeling?.storedValue.lowercasedFirst.appending(".") ?? String(localized: "comment ?"), faces: .feelings,
                chosen: feeling.flatMap { SessionFeeling.allCases.firstIndex(of: $0) }, size: size
            ) { place in withAnimation(.snappy) { answer(SessionFeeling.allCases[place]) } }
        }
    }
}
