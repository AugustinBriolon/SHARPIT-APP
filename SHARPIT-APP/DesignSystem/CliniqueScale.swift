import SwiftUI

/// A scale answered with one finger, as Apple's own sliders answer (WWDC 2018, fluid interfaces): its
/// name and the answer at the top, a continuous track with a knob that follows the finger one to one
/// and settles on the nearest step when it lets go. A tap or a slide sets it; a notch per step under
/// the finger. Ink only: an answer is not a warning.
struct CliniqueScale: View {
    let title: String
    let values: [Int]
    let selection: Int?
    /// What a step stands for, « Dur »; nil where the scale has no word for it.
    var word: (Int) -> String? = { _ in nil }
    /// What the two ends of the track mean.
    let ends: (low: String, high: String)
    let onPick: (Int) -> Void

    /// The knob's x while the finger is down; nil at rest, when the knob sits on the answer.
    @State private var dragX: CGFloat?
    private static let knob: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body))
                    .foregroundStyle(SharpitColor.foreground)
                Spacer(minLength: SharpitSpacing.xs)
                Text(CliniqueScaleReadout.answer(selection, outOf: values.last ?? 0, word: selection.flatMap(word)))
                    .font(SharpitTypography.system(size: 15, weight: selection == nil ? .regular : .semibold, relativeTo: .subheadline, digits: true))
                    .foregroundStyle(selection == nil ? SharpitColor.slate : SharpitColor.foreground)
                    .contentTransition(.opacity)
            }
            track
            HStack {
                Text(ends.low)
                Spacer(minLength: SharpitSpacing.xs)
                Text(ends.high)
            }
            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
            .foregroundStyle(SharpitColor.slate)
        }
        .animation(SharpitMotion.selection, value: selection)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(CliniqueScaleReadout.answer(selection, outOf: values.last ?? 0, word: selection.flatMap(word)))
        .accessibilityAdjustableAction { direction in
            let current = selection.flatMap(values.firstIndex(of:))
            switch direction {
            case .increment: pick(at: min((current ?? -1) + 1, values.count - 1))
            case .decrement: pick(at: max((current ?? 1) - 1, 0))
            @unknown default: break
            }
        }
    }

    /// The track, 44 pt tall under the finger: a hairline groove, the ink up to the knob, the knob
    /// itself — a white disc on a hairline, the one raised control of the scale.
    private var track: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let index = selection.flatMap(values.firstIndex(of:))
            let rest = index.map { CliniqueScaleReadout.center(of: $0, width: width, count: values.count) }
            let knobX = dragX ?? rest
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(SharpitColor.divider)
                    .frame(height: 8)
                Capsule()
                    .fill(SharpitColor.foreground)
                    .frame(width: max(knobX ?? 0, 0), height: 8)
                if let knobX {
                    Circle()
                        .fill(SharpitColor.card)
                        .overlay(Circle().strokeBorder(SharpitColor.divider, lineWidth: 1))
                        .sharpitShadow(.control)
                        .frame(width: Self.knob, height: Self.knob)
                        .offset(x: knobX - Self.knob / 2)
                        .transition(.opacity)
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let x = min(max(value.location.x, 0), width)
                        // The knob follows the finger as it is; the answer takes the step under it.
                        dragX = x
                        pick(at: CliniqueScaleReadout.step(at: x, width: width, count: values.count))
                    }
                    .onEnded { _ in
                        withAnimation(SharpitMotion.selection) { dragX = nil }
                    }
            )
        }
        .frame(height: 44)
        .onAppear { SharpitHaptics.prepare() }
    }

    private func pick(at index: Int) {
        guard values.indices.contains(index), values[index] != selection else { return }
        SharpitHaptics.play(.notch(major: false))
        onPick(values[index])
    }
}

nonisolated enum CliniqueScaleReadout {
    /// The step under the finger, held inside the track when the finger slides past an end.
    static func step(at x: CGFloat, width: CGFloat, count: Int) -> Int {
        guard width > 0, count > 0 else { return 0 }
        return min(max(Int(x / width * CGFloat(count)), 0), count - 1)
    }

    /// Where a step's knob rests: the middle of its band of the track.
    static func center(of index: Int, width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return (CGFloat(index) + 0.5) * width / CGFloat(count)
    }

    /// « 7 / 10 · Dur », « 4 / 5 », or « À noter » before any answer.
    static func answer(_ value: Int?, outOf: Int, word: String?) -> String {
        guard let value else { return String(localized: "À noter") }
        return ["\(value) / \(outOf)", word].compactMap { $0 }.joined(separator: " · ")
    }
}
