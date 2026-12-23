import SwiftUI

/// The four measures, always there: a ring each, as the summary has always shown them.
struct SteelGaugeRow: View {
    let gauges: [SteelGauge]
    let open: (SteelGauge.Kind) -> Void

    var body: some View {
        CliniqueScoreStrip {
            ForEach(gauges) { gauge in
                Button { open(gauge.kind) } label: {
                    CliniqueScoreColumn(pillar: gauge.pillar, fraction: gauge.place, symbol: gauge.symbol, title: gauge.name, value: gauge.place == nil && gauge.says == "—" ? nil : gauge.says)
                        .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(gauge.name)
                .accessibilityValue(gauge.says)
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

