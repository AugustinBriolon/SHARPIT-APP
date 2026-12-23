import SwiftUI

/// The four measures, always there. Straight rules: the day is the only circle on the page.
struct SteelGaugeRow: View {
    let gauges: [SteelGauge]
    let open: (SteelGauge.Kind) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Four across, two by two once the words no longer fit.
        let columns = Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .leading), count: typeSize.isAccessibilitySize ? 2 : 4)
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(gauges) { gauge in
                Button { open(gauge.kind) } label: { column(gauge) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(gauge.name)
                    .accessibilityValue(gauge.says)
            }
        }
    }

    private func column(_ gauge: SteelGauge) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(gauge.name)
                .font(SteelType.font(12, relativeTo: .caption))
                .opacity(0.78)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(gauge.says)
                .font(SteelType.font(19, weight: .medium, relativeTo: .headline))
                .tracking(-0.5)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .padding(.top, 1)
            GaugeRule(ink: gauge.ink.color, place: gauge.place).frame(height: 18).padding(.top, 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

private struct GaugeRule: View {
    let ink: Color
    let place: Double?

    var body: some View {
        Canvas { context, size in
            for index in 0...18 {
                let share = Double(index) / 18
                let isUsual = SteelGauge.band.contains(share)
                mark(at: 1 + (size.width - 2) * share, tall: isUsual ? 11 : 6, in: context, size: size,
                     with: isUsual ? ink : .primary.opacity(0.4), width: isUsual ? 1.7 : 1)
            }
            if let place {
                mark(at: 1.5 + (size.width - 3) * place, tall: size.height - 2, in: context, size: size, with: .primary, width: 3.2)
            }
        }
        .animation(.smooth, value: place)
        .accessibilityHidden(true)
    }

    private func mark(at x: Double, tall: Double, in context: GraphicsContext, size: CGSize, with color: Color, width: Double) {
        var path = Path()
        path.move(to: CGPoint(x: x, y: size.height - 1))
        path.addLine(to: CGPoint(x: x, y: size.height - tall))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}
