import SwiftUI

/// The four measures, always there: a ring each, full once the goal under it is reached.
struct SteelGaugeRow: View {
    let gauges: [SteelGauge]
    let open: (SteelGauge.Kind) -> Void

    var body: some View {
        CliniqueScoreStrip {
            ForEach(gauges) { gauge in
                Button { open(gauge.kind) } label: {
                    CliniqueScoreColumn(pillar: gauge.pillar, fraction: gauge.filled, symbol: gauge.symbol, title: gauge.name, value: gauge.says == "—" ? nil : gauge.says, note: gauge.goal)
                        .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(gauge.name)
                .accessibilityValue([gauge.says, gauge.goal].compactMap(\.self).joined(separator: " "))
            }
        }
    }
}

private extension SteelGauge {
    var pillar: CliniquePillar {
        switch kind {
        case .sleep: .sleep
        case .recovery: .recovery
        case .fuel: .nutrition
        case .effort: .coach
        }
    }

    var symbol: String? { kind == .effort ? "figure.run" : nil }
}

extension [SteelGauge] {
    /// Without the measures of what the athlete stopped following.
    @MainActor
    func followed(_ features: FeatureStore?) -> [SteelGauge] { features.isOn(.nutrition) ? self : filter { $0.kind != .fuel } }
}

