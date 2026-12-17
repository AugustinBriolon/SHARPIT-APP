import SwiftUI

/// The figures a change moves, two to a row between hairlines as a session's own figures are: the
/// new one large, by how much, and what it was. Shared by the morning's proposal and its detail.
struct SessionChangeFigures: View {
    let rows: [V1SessionChangeRow]
    @Environment(\.dynamicTypeSize) private var typeSize

    private var lines: [[V1SessionChangeRow]] {
        let perLine = typeSize.isAccessibilitySize ? 1 : 2
        return stride(from: 0, to: rows.count, by: perLine).map { Array(rows[$0..<min($0 + perLine, rows.count)]) }
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                CliniqueDivider()
                HStack(alignment: .top, spacing: SharpitSpacing.md) {
                    ForEach(line, id: \.self, content: figure)
                }
                .padding(.vertical, SharpitSpacing.sm)
            }
        }
    }

    private func figure(_ row: V1SessionChangeRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.label)
                .foregroundStyle(SharpitColor.slate)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(row.to)
                    .font(SharpitTypography.system(size: 20, weight: .semibold, relativeTo: .title3, digits: true))
                if let delta = row.delta {
                    Text(delta)
                        .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .footnote, digits: true))
                }
            }
            .foregroundStyle(SharpitColor.foreground)
            Text("Avant : \(row.from)")
                .foregroundStyle(SharpitColor.slate)
        }
        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote, digits: true))
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SessionChangeReadout.spoken(row))
    }
}

/// What the body said, the figures out of range first: each one against the athlete's own range,
/// with its last two weeks drawn beside it. A tap opens the four weeks, read with a finger.
struct BodySignalList: View {
    let signals: [V1BodySignal]
    @State private var opened: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(BodySignalReadout.summary(signals))
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, SharpitSpacing.sm)
            ForEach(BodySignalReadout.ordered(signals), id: \.label) { signal in
                CliniqueDivider()
                BodySignalRow(signal: signal, isOpen: opened == signal.label) {
                    withAnimation(SharpitMotion.reveal) { opened = opened == signal.label ? nil : signal.label }
                }
            }
        }
    }
}

private struct BodySignalRow: View {
    let signal: V1BodySignal
    let isOpen: Bool
    let onToggle: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Four weeks to read: hard work is seven yes-or-no days, already all on the line.
    private var chart: [SharpitScrubPoint]? {
        signal.key == "HARD_WORK" ? nil : BodySignalReadout.points(signal)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            if chart == nil {
                line
            } else {
                Button(action: onToggle) { line.contentShape(.rect) }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityValue(isOpen ? String(localized: "Ouvert") : String(localized: "Fermé"))
                    .accessibilityHint(String(localized: "Montre les quatre dernières semaines"))
            }
            if isOpen, let chart {
                fourWeeks(chart)
                    .transition(.opacity)
            }
        }
        .padding(.vertical, SharpitSpacing.sm)
    }

    private var line: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: SharpitSpacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(signal.label)
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
                Text("Repère : \(signal.reference)")
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote, digits: true))
                    .foregroundStyle(SharpitColor.slate)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            BodySignalSpark(signal: signal)
                .frame(width: 58, height: 28)
            figure
                .frame(minWidth: typeSize.isAccessibilitySize ? nil : 76, alignment: .trailing)
            // Kept on every line, so the figures stay in one column.
            Image(systemName: "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SharpitColor.slate)
                .rotationEffect(.degrees(isOpen ? 180 : 0))
                .opacity(chart == nil ? 0 : 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BodySignalReadout.spoken(signal))
    }

    private var figure: some View {
        VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
            Text(signal.value)
                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                .foregroundStyle(SharpitColor.foreground)
            if signal.status != .good {
                Label(BodySignalReadout.place(signal.status), systemImage: signal.status == .low ? "arrow.down" : "arrow.up")
                    .labelStyle(.titleAndIcon)
                    .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(CliniqueStatus.watch.foreground)
            }
        }
        .fixedSize()
    }

    private func fourWeeks(_ points: [SharpitScrubPoint]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SharpitScrubChart(
                points: points,
                band: BodySignalReadout.band(signal),
                axisName: signal.label,
                height: 120,
                hue: SharpitColor.foreground,
                axisLabel: { BodySignalReadout.figure($0, key: signal.key) },
                readout: { BodySignalReadout.figure($0, key: signal.key) }
            )
            HStack {
                Text(points.first?.date ?? .now, format: .dateTime.day().month(.abbreviated))
                Spacer(minLength: 0)
                Text("La bande est ton repère")
                Spacer(minLength: 0)
                Text(points.last?.date ?? .now, format: .dateTime.day().month(.abbreviated))
            }
            .font(SharpitTypography.system(size: 12, weight: .regular, relativeTo: .caption, digits: true))
            .foregroundStyle(SharpitColor.slate)
            .accessibilityHidden(true)
        }
    }
}

/// The last two weeks of a signal over the athlete's range, this morning marked; the week's hard
/// days as filled dots. Empty where the server sent no measures, so the figures stay aligned.
private struct BodySignalSpark: View {
    let signal: V1BodySignal
    private static let nights = 14

    var body: some View {
        if signal.key == "HARD_WORK", let days = signal.days {
            HStack(spacing: 3) {
                ForEach(days, id: \.day) { day in
                    Circle()
                        .fill(day.value > 0 ? SharpitColor.foreground : SharpitColor.tile)
                        .overlay(Circle().strokeBorder(SharpitColor.slate.opacity(day.value > 0 ? 0 : 0.5), lineWidth: 1))
                        .frame(width: 5.5, height: 5.5)
                }
            }
        } else if let days = signal.days, days.count > 1 {
            Canvas { context, size in draw(Array(days.suffix(Self.nights)), in: context, size: size) }
        } else {
            Color.clear
        }
    }

    private func draw(_ days: [V1BodySignal.Day], in context: GraphicsContext, size: CGSize) {
        let values = days.map(\.value)
        let bounds = values + [signal.low, signal.high].compactMap { $0 }
        guard let low = bounds.min(), let high = bounds.max() else { return }
        let inset: CGFloat = 4
        let y = { (value: Double) in
            size.height - inset - (size.height - 2 * inset) * CGFloat((value - low) / max(high - low, 1))
        }
        let x = { (index: Int) in inset + (size.width - 2 * inset) * CGFloat(index) / CGFloat(days.count - 1) }

        let top = signal.high.map(y) ?? 0
        let bottom = signal.low.map(y) ?? size.height
        context.fill(
            Path(roundedRect: CGRect(x: 0, y: top, width: size.width, height: max(bottom - top, 2)), cornerRadius: 3),
            with: .color(SharpitColor.slate.opacity(0.2))
        )
        var curve = Path()
        curve.addLines(values.enumerated().map { CGPoint(x: x($0.offset), y: y($0.element)) })
        context.stroke(curve, with: .color(SharpitColor.slate), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        let last = CGPoint(x: x(days.count - 1), y: y(values[values.count - 1]))
        context.fill(
            Path(ellipseIn: CGRect(x: last.x - 3.5, y: last.y - 3.5, width: 7, height: 7)),
            with: .color(signal.status == .good ? SharpitColor.foreground : CliniqueStatus.watch.mark)
        )
    }
}

nonisolated enum BodySignalReadout {
    /// What is out of range comes first: it is what decided.
    static func ordered(_ signals: [V1BodySignal]) -> [V1BodySignal] {
        signals.filter { $0.status != .good } + signals.filter { $0.status == .good }
    }

    static func summary(_ signals: [V1BodySignal]) -> String {
        let off = signals.count { $0.status != .good }
        return off == 0
            ? String(localized: "Tout est dans tes repères.")
            : String(localized: "\(off) sur \(signals.count) hors de tes repères.")
    }

    static func place(_ status: V1BodySignal.Status) -> String {
        switch status {
        case .good: String(localized: "dans ton repère")
        case .low: String(localized: "trop bas")
        case .high: String(localized: "trop haut")
        }
    }

    static func spoken(_ signal: V1BodySignal) -> String {
        let place = signal.status == .good
            ? String(localized: "dans ton repère")
            : String(localized: "hors de ton repère")
        return String(localized: "\(signal.label) : \(signal.value), \(place), \(signal.reference)")
    }

    static func points(_ signal: V1BodySignal) -> [SharpitScrubPoint]? {
        let points = (signal.days ?? []).compactMap { day in
            TrainingDayId.date(day.day).map { SharpitScrubPoint(date: $0, value: day.value) }
        }
        return points.count > 1 ? points : nil
    }

    /// The range to shade; its open side reaches the furthest measure.
    static func band(_ signal: V1BodySignal) -> ClosedRange<Double>? {
        let values = (signal.days ?? []).map(\.value)
        guard signal.low != nil || signal.high != nil, let least = values.min(), let most = values.max() else { return nil }
        let low = signal.low ?? min(least, signal.high ?? least)
        return low...max(signal.high ?? most, low)
    }

    static func figure(_ value: Double, key: String?) -> String {
        switch key {
        case "SLEEP": SharpitFigureFormat.duration(minutes: value)
        case "RESTING_HR": "\(Int(value.rounded())) bpm"
        default: "\(Int(value.rounded())) ms"
        }
    }
}
