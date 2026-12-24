import SwiftUI

/// A flat bar. What is poured in it says how much of each.
struct SteelTrack: View {
    struct Part: Equatable {
        var amount: Double
        var color: Color
    }

    var parts: [Part] = []
    /// What a full bar holds; nil when the parts fill it.
    var total: Double?
    /// The room it takes; the bar itself is slimmer.
    var height: CGFloat = 23

    var body: some View {
        Canvas { context, size in
            let bar = CGRect(origin: .zero, size: size)
            context.clip(to: Path(roundedRect: bar, cornerRadius: bar.height / 2))
            if total != nil || parts.isEmpty { context.fill(Path(bar), with: .color(SharpitColor.divider)) }
            let whole = total ?? parts.reduce(0) { $0 + $1.amount }
            guard whole > 0 else { return }
            var x: CGFloat = 0
            for part in parts where part.amount > 0 {
                let width = bar.width * min(1, part.amount / whole)
                let piece = CGRect(x: x, y: 0, width: max(0, width - (parts.count > 1 ? 2 : 0)), height: bar.height)
                // One amount ends round; amounts side by side are cut straight.
                context.fill(Path(roundedRect: piece, cornerRadius: parts.count > 1 ? 0 : bar.height / 2), with: .color(part.color))
                x += width
            }
        }
        .frame(height: min(12, max(6, height * 0.4)))
        .steelTraced(duration: 0.7)
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A value set by sliding a knob along its bar, always in the same colour: a height or a
/// weight is never coloured as good or bad.
struct SteelSlider: View {
    let name: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    /// The value said aloud, with its unit.
    let spoken: String

    @State private var valueAtTouch: Int?

    private static let knob: CGFloat = 44
    private static let trackHeight: CGFloat = 20

    var body: some View {
        GeometryReader { proxy in
            let run = proxy.size.width - Self.knob
            let share = Double(value - range.lowerBound) / Double(range.count - 1)
            ZStack(alignment: .leading) {
                SteelTrack(
                    parts: [.init(amount: Self.knob / 2 + run * share, color: SteelColor.fill)],
                    total: proxy.size.width,
                    height: Self.trackHeight
                )
                SteelGrip(isHeld: valueAtTouch != nil, diameter: 34).frame(width: Self.knob, height: Self.knob)
                    .offset(x: run * share)
            }
            .frame(height: Self.knob)
            .contentShape(.rect)
            .gesture(drag(run: run))
        }
        .frame(height: Self.knob)
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { direction in
            move(to: value + (direction == .increment ? 1 : -1))
        }
    }

    private func drag(run: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { touch in
                if valueAtTouch == nil { SharpitHaptics.prepare() }
                let start = valueAtTouch ?? value
                valueAtTouch = start
                move(to: start + Int((touch.translation.width / run * Double(range.count - 1)).rounded()))
            }
            .onEnded { _ in valueAtTouch = nil }
    }

    private func move(to wanted: Int) {
        let next = min(range.upperBound, max(range.lowerBound, wanted))
        guard next != value else { return }
        value = next
        SharpitHaptics.play(.notch(major: next.isMultiple(of: 10)))
    }
}
