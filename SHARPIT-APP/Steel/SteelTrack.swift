import SwiftUI

/// A straight length of milled track. What is poured in it says how much of each.
struct SteelTrack: View {
    struct Part: Equatable {
        var amount: Double
        var color: Color
    }

    var parts: [Part] = []
    /// What a full track holds; nil when the parts fill it.
    var total: Double?
    var height: CGFloat = 23

    @Environment(\.colorScheme) private var colorScheme

    /// Room around the metal for its shadow, given back to the layout.
    private static let margin: CGFloat = 16

    private static let milling: [(at: Double, tint: UInt32)] = [
        (0, 0x8B9299), (0.10, 0x74797F), (0.24, 0xC9CED3), (0.38, 0x7A8087), (0.52, 0xA9AFB5),
        (0.66, 0xF4F6F7), (0.78, 0xA2A8AE), (0.90, 0x777D84), (1, 0xB7BCC2),
    ]

    var body: some View {
        Canvas { context, size in
            let bar = CGRect(origin: .zero, size: size).insetBy(dx: Self.margin, dy: Self.margin)
            let outline = Path(roundedRect: bar, cornerRadius: bar.height / 2)
            let lane = bar.insetBy(dx: bar.height * 0.3, dy: bar.height * 0.3)
            let slot = Path(roundedRect: lane, cornerRadius: lane.height / 2)
            drawMetal(outline, in: bar, context: context)
            context.stroke(slot.offsetBy(dx: 0.4, dy: 0.8), with: .color(.white.opacity(0.55)), lineWidth: 1.2)
            context.drawLayer { layer in
                layer.clip(to: slot)
                layer.fill(slot, with: .color(Color(steel: 0x1A1D21).opacity(total == nil ? 1 : 0.34)))
                pour(into: lane, context: layer)
                layer.fill(slot, with: .linearGradient(
                    Gradient(colors: [.black.opacity(0.32), .clear, .white.opacity(0.18)]),
                    startPoint: CGPoint(x: 0, y: lane.minY), endPoint: CGPoint(x: 0, y: lane.maxY)
                ))
            }
            context.stroke(slot, with: .color(.black.opacity(0.62)), lineWidth: 1.1)
        }
        .padding(-Self.margin)
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private func drawMetal(_ outline: Path, in bar: CGRect, context: GraphicsContext) {
        var shadow = context
        shadow.addFilter(.blur(radius: 6))
        shadow.fill(outline.offsetBy(dx: 0, dy: 5), with: .color(.black.opacity(colorScheme == .dark ? 0.7 : 0.28)))
        context.fill(outline, with: .linearGradient(
            Gradient(stops: Self.milling.map { .init(color: Color(steel: $0.tint), location: $0.at) }),
            startPoint: CGPoint(x: bar.minX, y: 0), endPoint: CGPoint(x: bar.maxX, y: 0)
        ))
        context.stroke(
            Path(roundedRect: bar.insetBy(dx: 0.8, dy: 0.8), cornerRadius: bar.height / 2 - 0.8),
            with: .linearGradient(
                Gradient(colors: [.white.opacity(0.95), .white.opacity(0.1), .black.opacity(0.35)]),
                startPoint: CGPoint(x: 0, y: bar.minY), endPoint: CGPoint(x: 0, y: bar.maxY)
            ),
            lineWidth: 1.6
        )
    }

    private func pour(into lane: CGRect, context: GraphicsContext) {
        let whole = total ?? parts.reduce(0) { $0 + $1.amount }
        guard whole > 0 else { return }
        let gap: CGFloat = parts.count > 1 ? 1.5 : 0
        var x = lane.minX
        for part in parts where part.amount > 0 {
            let width = lane.width * min(1, part.amount / whole)
            context.fill(
                Path(CGRect(x: x, y: lane.minY, width: max(0, width - gap), height: lane.height)),
                with: .color(part.color)
            )
            x += width
        }
    }
}

/// A value set by sliding a steel knob along its track, always in the same blue: a height or a
/// weight is never coloured as good or bad.
struct SteelSlider: View {
    let name: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    /// The value said aloud, with its unit.
    let spoken: String

    @State private var valueAtTouch: Int?

    private static let knob: CGFloat = 62
    private static let trackHeight: CGFloat = 34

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
                SteelKnob(symbol: "chevron.left.chevron.right", diameter: Self.knob)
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
