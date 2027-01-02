import SwiftUI

/// The line of a session with what it is read by: its values on the right, time under it, and the finger
/// that asks for one moment.
struct SteelChart: View {
    let morph: SteelMorph
    var blend = 1.0
    /// How long the axis is, in seconds.
    let seconds: Double
    /// How far the session runs along it.
    var share = 1.0
    var ghost: SteelTrace.Ghost?
    var finger: Double?
    var tall: CGFloat = 150
    /// The hour it began at: the axis then says hours, not minutes.
    var starts: Date?
    /// A colour a mark, when each is where a zone begins.
    var inks: [Color] = []
    /// How far the line reaches past the words, to the edge of an iPhone.
    var bleed: CGFloat = 0
    /// Where the finger stands in the session; nil once it leaves.
    let move: (Double?) -> Void

    /// What the values take beside the line.
    private static let labels: CGFloat = 38

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topLeading) {
                rules
                trace.padding(.trailing, Self.labels)
            }
            .frame(height: tall + SteelTrace.head)
            times.padding(.trailing, Self.labels).padding(.leading, bleed)
        }
        .padding(.leading, -bleed)
    }

    private var trace: some View {
        SteelTrace(morph: morph, grown: 1, blend: blend, share: share, ghost: ghost, presence: ghost == nil ? 0 : 1, finger: finger, tall: tall)
            .steelTraced(duration: 1.6)
            .overlay {
                GeometryReader { proxy in
                    Color.clear.contentShape(.rect).gesture(SteelReadingPan { x in
                        guard let x else { return withAnimation(.snappy) { move(nil) } }
                        let next = min(1, max(0, (x + bleed) / max(1, proxy.size.width * share)))
                        if Int(next * 40) != finger.map({ Int($0 * 40) }) { SharpitHaptics.play(.point) }
                        move(next)
                    })
                    // The edge itself is left to the way back.
                    .padding(.leading, bleed)
                }
            }
    }

    private var rules: some View {
        let marks = morph.to?.marks ?? []
        return Canvas { context, size in
            for (index, mark) in marks.enumerated() {
                let y = SteelTrace.head + tall * (1 - mark.rise)
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width - Self.labels, y: y))
                context.stroke(line, with: .color(inks.indices.contains(index) ? inks[index].opacity(0.6) : SharpitColor.slate.opacity(0.28)), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                context.draw(Text(mark.label).font(SteelType.fixed(12)).foregroundStyle(SharpitColor.slate), at: CGPoint(x: size.width, y: y), anchor: .trailing)
            }
        }
        .accessibilityHidden(true)
    }

    private var times: some View {
        HStack {
            Text(said(0))
            Spacer()
            Text(said(seconds / 2))
            Spacer()
            Text(said(seconds))
        }
        .font(SteelType.caption).foregroundStyle(SharpitColor.slate).monospacedDigit()
        .accessibilityHidden(true)
    }

    private func said(_ after: Double) -> String { starts.map { SteelMomentLines.hour(of: $0.addingTimeInterval(after)) } ?? (after > 0 ? Self.minutes(after) : "0") }

    static func minutes(_ seconds: Double) -> String { SteelWords.duration(Int((seconds / 60).rounded())) }
}

/// A finger that goes sideways reads the line; one that goes up or down is left to the page, which could
/// not be scrolled from a line otherwise.
struct SteelReadingPan: UIGestureRecognizerRepresentable {
    /// Where the finger is, in points; nil once it has left.
    let read: (CGFloat?) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: read(context.converter.localLocation.x)
        case .ended, .cancelled, .failed: read(nil)
        default: break
        }
    }

    func makeCoordinator(converter _: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let way = pan.velocity(in: pan.view), isSideways = abs(way.x) > abs(way.y)
            // Made at the first notch, its engine held a frame.
            if isSideways { SharpitHaptics.prepare() }
            return isSideways
        }
    }
}

extension SteelRecording {
    /// What a line is drawn of, in the order its sport reads them. A distance is drawn as its speed: it is
    /// only offered where no pace is.
    var lines: [SteelMeasure] {
        let hasPace = measures.contains { [.pace, .speed, .swimPace].contains($0.kind) && $0.isDrawn }
        return measures.filter { $0.isDrawn && !($0.kind == .distance && hasPace) }
    }

    func measure(_ kind: SteelMeasure.Kind?) -> SteelMeasure? { kind.flatMap { kind in measures.first { $0.kind == kind } } }

    /// « 152 battements, zone 3, à 12 min et 2,3 km » : one moment of the session.
    func moment(of measure: SteelMeasure, at share: Double) -> String {
        var said = measure.kind == .climb ? String(localized: "\(measure.reading(at: share)) d’altitude")
            : measure.kind == .power || measure.kind == .distance ? measure.reading(at: share) : "\(measure.reading(at: share)) \(measure.unit)"
        let zones = measure.kind == .heart ? heartZones : measure.kind == .power ? powerZones : []
        if let value = measure.value(at: share), let zone = zones.lastIndex(where: { value >= ($0.min ?? 0) }) { said += ", " + String(localized: "zone \(zone + 1)") }
        let minute = SteelChart.minutes(share * (detail.duration ?? 0))
        guard measure.kind != .distance, let metres = self.measure(.distance), !metres.values.isEmpty else { return said + ", " + String(localized: "à \(minute)") }
        return said + ", " + String(localized: "à \(minute) et \(metres.reading(at: share))")
    }
}

extension SteelMeasure.Kind {
    var name: String {
        switch self {
        case .heart: String(localized: "Cœur")
        case .pace, .swimPace: String(localized: "Allure")
        case .speed, .distance: String(localized: "Vitesse")
        case .power: String(localized: "Puissance")
        case .climb: String(localized: "Relief")
        case .cadence: String(localized: "Cadence")
        }
    }
}

/// Which line is shown: the same control on the page and under the open map.
struct SteelLinePicker: View {
    let lines: [SteelMeasure]
    let shown: SteelMeasure.Kind?
    let pick: (SteelMeasure) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let choice = Picker("Courbe", selection: Binding(get: { shown }, set: { kind in lines.first { $0.kind == kind }.map(pick) })) {
            ForEach(lines) { Text($0.kind.name).tag(Optional($0.kind)) }
        }
        if typeSize.isAccessibilitySize { choice.pickerStyle(.menu) } else { choice.pickerStyle(.segmented) }
    }
}

/// Every line of the session, one under the other: a finger on one asks them all for the same moment.
struct SteelLinesPage: View {
    let recording: SteelRecording
    let small: String
    @State private var held = SteelHeld<Double>()

    var body: some View {
        SteelLeaf(small: small) {
            VStack(alignment: .leading, spacing: 34) {
                ForEach(recording.lines) { line in SteelDeferred { chart(line) } }
            }
            .padding(.top, SharpitSpacing.xs)
        }
    }

    private func chart(_ line: SteelMeasure) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            SteelHead(title: line.kind.name)
            Text(held.value.map { recording.moment(of: line, at: $0) } ?? line.summary ?? " ")
                .font(SteelType.note).foregroundStyle(SharpitColor.slate).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            SteelChart(morph: SteelMorph(from: nil, to: line), seconds: recording.detail.duration ?? 0, finger: held.value, tall: 100) { held.value = $0 }
        }
        .accessibilityElement(children: .combine)
    }
}
