import SwiftUI
import UIKit

/// A scale answered with one finger, as a staircase (`docs/adr/0053`): one bar per step, each a
/// little taller than the one before, lit up to the answer. A tap or a slide across the bars sets
/// it, a notch per step under the finger, a firmer one where the colour band changes. The figure
/// above rolls up or down to the new step and the word slides in from the side it came from.
///
/// `.hero` asks one question in full: its name, the figure in large, the bars, the two ends.
/// `.compact` is one row among several: the name and the word on one line, short bars under them.
struct CliniqueScale: View {
    enum Style { case hero, compact }

    let title: String
    let values: [Int]
    let selection: Int?
    /// What a step stands for, « Dur »; nil where the scale has no word for it.
    var word: (Int) -> String? = { _ in nil }
    /// What the two ends of the scale mean (shown in `.hero`).
    let ends: (low: String, high: String)
    /// The colour a step lights in; ink unless the scale says otherwise.
    var hue: (Int) -> CliniqueScaleHue = { _ in .ink }
    /// A short line opposite the title, « Hier soir : 4 ».
    var note: String? = nil
    /// A step to mark on the bars, dashed while unlit, with its label under it: « hier ».
    var marker: (value: Int, label: String)? = nil
    var style: Style = .hero
    let onPick: (Int) -> Void

    /// Which way the last change went, so the word slides in from the side it came from.
    @State private var rising = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedIndex: Int? { selection.flatMap(values.firstIndex(of:)) }

    var body: some View {
        Group {
            switch style {
            case .hero: hero
            case .compact: compact
            }
        }
        .animation(SharpitMotion.gated(.spring(duration: 0.3, bounce: 0.15)), value: selection)
        .onChange(of: selection) { old, new in rising = (new ?? 0) >= (old ?? 0) }
        .onAppear { SharpitHaptics.prepare() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(CliniqueScaleReadout.answer(selection, outOf: values.last ?? 0, word: selection.flatMap(word)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: pick(at: min((selectedIndex ?? -1) + 1, values.count - 1))
            case .decrement: pick(at: max((selectedIndex ?? 1) - 1, 0))
            @unknown default: break
            }
        }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body))
                    .foregroundStyle(SharpitColor.foreground)
                Spacer(minLength: SharpitSpacing.xs)
                if let note {
                    Text(note)
                        .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .caption, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                        .contentTransition(.numericText())
                }
            }
            HStack(alignment: .lastTextBaseline, spacing: 10) {
                Text(selection.map(String.init) ?? "–")
                    .font(SharpitTypography.system(size: 56, weight: .semibold, relativeTo: .largeTitle, digits: true))
                    .tracking(-1.8)
                    .foregroundStyle(selection.map { hue($0).text } ?? SharpitColor.outline)
                    .contentTransition(.numericText(value: Double(selection ?? 0)))
                VStack(alignment: .leading, spacing: 0) {
                    Text("/ \(values.last ?? 0)")
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                    spokenWord(size: 20, unanswered: " ")
                }
            }
            .padding(.top, 8)
            bars(height: 104)
                .padding(.top, 16)
            if let marker {
                markerRow(marker)
                    .padding(.top, 6)
            }
            HStack {
                Text(ends.low)
                Spacer(minLength: SharpitSpacing.xs)
                Text(ends.high)
            }
            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
            .foregroundStyle(SharpitColor.slate)
            .padding(.top, 6)
        }
    }

    // MARK: Compact

    private var compact: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
                Spacer(minLength: SharpitSpacing.xs)
                spokenWord(size: 15)
            }
            bars(height: 40)
        }
    }

    // MARK: Parts

    /// The step's word, sliding in from below when the answer climbs, from above when it falls;
    /// `unanswered` before any answer — « — » in a row, nothing under the figure's own dash.
    private func spokenWord(size: CGFloat, unanswered: String = "—") -> some View {
        let said = selection.flatMap(word) ?? (selection == nil ? unanswered : "")
        return Text(said)
            .font(SharpitTypography.system(size: size, weight: .semibold, relativeTo: .body))
            .foregroundStyle(selection.map { hue($0).text } ?? SharpitColor.outline)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .id(said)
            .transition(
                reduceMotion
                    ? .opacity
                    : .asymmetric(
                        insertion: .push(from: rising ? .bottom : .top),
                        removal: .push(from: rising ? .bottom : .top)
                    )
            )
    }

    /// One bar per step, rising left to right, lit up to the answer. The whole row takes the finger.
    private func bars(height: CGFloat) -> some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                    bar(index: index, value: value, maxHeight: height)
                }
            }
            .frame(width: geo.size.width, height: height, alignment: .bottom)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        pick(at: CliniqueScaleReadout.step(at: drag.location.x, width: geo.size.width, count: values.count))
                    }
            )
        }
        .frame(height: height)
    }

    private func bar(index: Int, value: Int, maxHeight: CGFloat) -> some View {
        let lit = selectedIndex.map { index <= $0 } ?? false
        let chosen = index == selectedIndex
        // A hero's bars each keep their place on the ramp; a compact row is lit in its answer's
        // colour, so « En forme » does not open on a red step.
        let tone = style == .compact ? selection.map(hue) ?? .ink : hue(value)
        let shape = RoundedRectangle(cornerRadius: maxHeight > 60 ? 7 : 6, style: .continuous)
        let isMarked = marker?.value == value && !lit
        return shape
            .fill(lit ? AnyShapeStyle(tone.gradient) : AnyShapeStyle(SharpitColor.divider))
            .overlay {
                if isMarked {
                    shape.strokeBorder(SharpitColor.slate, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
            }
            .frame(height: CliniqueScaleReadout.barHeight(
                index: index, count: values.count, maxHeight: maxHeight, lowest: style == .compact ? 0.4 : 0.23
            ))
            .scaleEffect(x: 1, y: chosen ? 1.08 : 1, anchor: .bottom)
            .frame(maxWidth: .infinity)
    }

    private func markerRow(_ marker: (value: Int, label: String)) -> some View {
        HStack(spacing: 6) {
            ForEach(values, id: \.self) { value in
                Text(value == marker.value ? marker.label : " ")
                    .font(SharpitTypography.system(size: 10, weight: .semibold, relativeTo: .caption2))
                    .foregroundStyle(SharpitColor.slate)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func pick(at index: Int) {
        guard values.indices.contains(index), values[index] != selection else { return }
        let value = values[index]
        // A firmer notch where the colour band changes: the finger feels « Dur » begin.
        SharpitHaptics.play(.notch(major: selection.map { hue($0) != hue(value) } ?? false))
        onPick(value)
    }
}

/// The colour a step of a scale lights in. Ink by default — an answer is not a warning. The
/// effort and the wellness answers light their bars in a vivid ramp, their figures staying ink;
/// pain past « légère » is the one answer whose figure takes a hue, caution then risk, as Santé
/// reads a zone.
enum CliniqueScaleHue: Equatable {
    case ink, cool, easy, steady, hard, max, caution, risk

    var fill: Color {
        switch self {
        case .ink: SharpitColor.foreground
        case .cool: Color(uiColor: .systemCyan)
        case .easy: Color(uiColor: .systemGreen)
        case .steady: Color(uiColor: .systemYellow)
        case .hard, .caution: Color(uiColor: .systemOrange)
        case .max, .risk: Color(uiColor: .systemRed)
        }
    }

    /// The bar's lower end, so a lit bar reads as lit from within rather than a flat block.
    private var deep: Color {
        switch self {
        case .ink: SharpitColor.foreground
        case .cool: Self.shade(0x0A84B8)
        case .easy: Self.shade(0x1E8E3E)
        case .steady: Self.shade(0xC99A00)
        case .hard, .caution: Self.shade(0xD86A00)
        case .max, .risk: Self.shade(0xD70015)
        }
    }

    /// The figure and the word: ink, as every figure is, but for a warning.
    var text: Color {
        switch self {
        case .caution: SharpitColor.signalCaution
        case .risk: SharpitColor.signalRisk
        default: SharpitColor.foreground
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [fill, deep], startPoint: .top, endPoint: .bottom)
    }

    /// Effort, 1–10: recovery, endurance, tempo, threshold, all out.
    static func effort(_ rpe: Int) -> Self {
        switch rpe {
        case ...2: .cool
        case 3...4: .easy
        case 5...6: .steady
        case 7...8: .hard
        default: .max
        }
    }

    /// Pain, 0–10, in the bands Santé already reads a zone with (`ZoneSeverityTint`).
    static func pain(_ severity: Int) -> Self {
        switch severity {
        case ...3: .ink
        case 4...6: .caution
        default: .risk
        }
    }

    /// A 1–5 answer where `highIsGood` tells which end is good news (energy up, stress down).
    static func wellness(_ score: Int, highIsGood: Bool) -> Self {
        switch highIsGood ? score : 6 - score {
        case ...1: .max
        case 2: .hard
        case 3: .steady
        default: .easy
        }
    }

    private static func shade(_ hex: UInt32) -> Color { Color(uiColor: uiColor(hex)) }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

nonisolated enum CliniqueScaleReadout {
    /// The step under the finger: the row cut in as many equal slices as there are steps, held at
    /// the first and last when the finger slides past.
    static func step(at x: CGFloat, width: CGFloat, count: Int) -> Int {
        guard width > 0, count > 1 else { return 0 }
        return min(max(Int(x / width * CGFloat(count)), 0), count - 1)
    }

    /// A bar's height: the first `lowest` of the row, the last the whole of it, evenly between.
    static func barHeight(index: Int, count: Int, maxHeight: CGFloat, lowest: CGFloat = 0.23) -> CGFloat {
        let low = maxHeight * lowest
        guard count > 1 else { return maxHeight }
        return low + CGFloat(index) / CGFloat(count - 1) * (maxHeight - low)
    }

    /// « 7 / 10 », or « – / 10 » before any answer.
    static func figure(_ value: Int?, outOf: Int) -> String {
        "\(value.map(String.init) ?? "–") / \(outOf)"
    }

    /// « 7 / 10 · Dur », « 4 / 5 », or « – / 10 » before any answer (what VoiceOver reads).
    static func answer(_ value: Int?, outOf: Int, word: String?) -> String {
        guard value != nil else { return figure(nil, outOf: outOf) }
        return [figure(value, outOf: outOf), word].compactMap { $0 }.joined(separator: " · ")
    }
}
