import SwiftUI

/// A scale answered with one finger, as Apple's own sliders answer (WWDC 2018, fluid interfaces): its
/// name and the answer at the top, a continuous track with a knob that follows the finger one to one
/// and settles on the nearest step when it lets go. A tap or a slide sets it; a notch per step under
/// the finger. Ink by default: an answer is not a warning. The effort of a done session is the one
/// exception (`docs/adr/0051`): its track fills with the ramp of the zones, easy to hard.
struct CliniqueScale: View {
    let title: String
    let values: [Int]
    let selection: Int?
    /// What a step stands for, « Dur »; nil where the scale has no word for it.
    var word: (Int) -> String? = { _ in nil }
    /// What the two ends of the track mean.
    let ends: (low: String, high: String)
    /// Fills the track with these colours laid along its whole length, revealed up to the knob; nil
    /// keeps the ink.
    var ramp: [Gradient.Stop]? = nil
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
                answer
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

    /// « 7 / 10 · 🥵 Dur »: the figure rolls to its new value, the word and its emoji blur into the
    /// next one; « – / 10 » before any answer, so the empty track reads as a question.
    private var answer: some View {
        let outOf = values.last ?? 0
        let said = selection.flatMap(word)
        return HStack(spacing: 4) {
            Text(CliniqueScaleReadout.figure(selection, outOf: outOf))
                .contentTransition(.numericText(value: Double(selection ?? 0)))
            if let said {
                Text("·")
                Text(said)
                    .id(said)
                    .transition(.blurReplace)
            }
        }
        .font(SharpitTypography.system(size: 15, weight: selection == nil ? .regular : .semibold, relativeTo: .subheadline, digits: true))
        .foregroundStyle(selection == nil ? SharpitColor.slate : SharpitColor.foreground)
        .animation(SharpitMotion.gated(.spring(duration: 0.3, bounce: 0)), value: selection)
    }

    /// The track, 44 pt tall under the finger: a hairline groove, the ink up to the knob, the knob
    /// itself — a white disc on a hairline in both appearances, the one raised control of the scale.
    private var track: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let index = selection.flatMap(values.firstIndex(of:))
            // Unanswered, the knob waits at the start: something to take, not a bare line.
            let rest = CliniqueScaleReadout.center(of: index ?? 0, width: width, count: values.count, inset: Self.knob / 2)
            let knobX = dragX.map { min(max($0, Self.knob / 2), width - Self.knob / 2) } ?? rest
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(SharpitColor.divider)
                    .frame(height: 8)
                fill(width: width)
                    .frame(width: width, height: 8)
                    .mask(alignment: .leading) {
                        Capsule().frame(width: index == nil && dragX == nil ? 0 : knobX, height: 8)
                    }
                // White in both appearances, as the system's slider knob: a card-coloured knob
                // vanished into the dark sheet. A ring in the sheet's colour parts it from the fill,
                // which in dark mode is near-white ink.
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.08), lineWidth: 1))
                    .background(Circle().fill(SharpitColor.card).padding(-2))
                    .sharpitShadow(.control)
                    .frame(width: Self.knob, height: Self.knob)
                    // Grows under the finger, as the system's own slider knob does.
                    .scaleEffect(dragX == nil ? 1 : 1.18)
                    .animation(SharpitMotion.gated(.spring(duration: 0.25, bounce: 0)), value: dragX == nil)
                    .offset(x: knobX - Self.knob / 2)
                    .transition(.opacity)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let x = min(max(value.location.x, 0), width)
                        // The knob follows the finger as it is; the answer takes the step under it.
                        dragX = x
                        pick(at: CliniqueScaleReadout.step(at: x, width: width, count: values.count, inset: Self.knob / 2))
                    }
                    .onEnded { _ in
                        withAnimation(SharpitMotion.selection) { dragX = nil }
                    }
            )
        }
        .frame(height: 44)
        .onAppear { SharpitHaptics.prepare() }
    }

    /// The ramp laid along the whole track, so a colour stands for a place on the scale, not for
    /// how far the knob went; the ink when there is none.
    @ViewBuilder
    private func fill(width: CGFloat) -> some View {
        if let ramp {
            Capsule().fill(LinearGradient(stops: ramp, startPoint: .leading, endPoint: .trailing))
        } else {
            Capsule().fill(SharpitColor.foreground)
        }
    }

    private func pick(at index: Int) {
        guard values.indices.contains(index), values[index] != selection else { return }
        SharpitHaptics.play(.notch(major: false))
        onPick(values[index])
    }
}

extension CliniqueScale {
    /// Effort from very easy to all out, in the zones' hues: grey, then the endurance green, the
    /// threshold orange and the red of the top zone.
    static let effortRamp: [Gradient.Stop] = [
        .init(color: SharpitColor.outline, location: 0),
        .init(color: SharpitColor.zone2, location: 0.45),
        .init(color: SharpitColor.zone4, location: 0.75),
        .init(color: SharpitColor.zone5, location: 1),
    ]
}

nonisolated enum CliniqueScaleReadout {
    /// The step nearest the finger, the first and last at the track's two ends (`inset` keeps the
    /// knob inside), held there when the finger slides past.
    static func step(at x: CGFloat, width: CGFloat, count: Int, inset: CGFloat = 14) -> Int {
        guard width > 2 * inset, count > 1 else { return 0 }
        let fraction = (x - inset) / (width - 2 * inset)
        return min(max(Int((fraction * CGFloat(count - 1)).rounded()), 0), count - 1)
    }

    /// Where a step's knob rests: the first at the start, the last at the end, the rest evenly between.
    static func center(of index: Int, width: CGFloat, count: Int, inset: CGFloat = 14) -> CGFloat {
        guard count > 1 else { return width / 2 }
        return inset + CGFloat(index) / CGFloat(count - 1) * (width - 2 * inset)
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
