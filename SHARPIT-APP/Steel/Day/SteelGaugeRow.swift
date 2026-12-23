import SwiftUI

/// The four measures, always there. Straight rules: the day is the only circle on the page.
struct SteelGaugeRow: View {
    let gauges: [SteelGauge]
    var doors: Namespace.ID?
    let open: (SteelGauge.Kind) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Four across, two by two once the words no longer fit.
        let columns = Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .leading), count: typeSize.isAccessibilitySize ? 2 : 4)
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(gauges) { gauge in
                Button { open(gauge.kind) } label: { column(gauge) }
                    .buttonStyle(.plain)
                    .modifier(SteelOptionalDoor(id: "gauge-\(gauge.kind.rawValue)", doors: doors))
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

extension [SteelGauge] {
    /// Without the measures of what the athlete stopped following.
    @MainActor
    func followed(_ features: FeatureStore?) -> [SteelGauge] { features.isOn(.nutrition) ? self : filter { $0.kind != .fuel } }
}

/// What a page of the shell grows out of; nothing where the row stands alone.
private struct SteelOptionalDoor: ViewModifier {
    let id: String
    let doors: Namespace.ID?

    func body(content: Content) -> some View {
        if let doors { content.matchedTransitionSource(id: id, in: doors) } else { content }
    }
}
