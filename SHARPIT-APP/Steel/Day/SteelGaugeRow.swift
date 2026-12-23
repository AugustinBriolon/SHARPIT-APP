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
            SteelMarks(ink: gauge.ink.color, place: gauge.place, usual: SteelGauge.band, count: 18).frame(height: 18).padding(.top, 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}
