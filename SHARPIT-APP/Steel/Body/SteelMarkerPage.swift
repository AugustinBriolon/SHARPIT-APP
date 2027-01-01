import SwiftUI

/// The page of a marker: the pulse, the weight and the steps have their own, the others stand on one.
struct SteelMarkerPage: View {
    let store: SteelBodyStore
    let key: V1HealthMarker.Key

    var body: some View {
        switch key {
        case .restingHr: SteelPulsePage(store: store)
        case .weight: SteelWeightPage(store: store)
        case .steps: SteelWalkPage(store: store)
        default: SteelPlainMarkerPage(store: store, key: key)
        }
    }
}

/// One marker over time: where it stands, its curve, its ends.
private struct SteelPlainMarkerPage: View {
    let store: SteelBodyStore
    let key: V1HealthMarker.Key

    @State private var points: [CorpsPoint] = []

    private var marker: V1HealthMarker? { store.marker(key) }

    var body: some View {
        SteelLeaf(small: small, sky: SteelMarkerWords.ink(key)) {
            if let marker {
                sentence(marker).padding(.top, SharpitSpacing.xs)
                curve(marker)
                facts(marker)
                Text(SanteReadout.explanation(key)).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl)
                source(marker).padding(.top, SharpitSpacing.md)
            } else {
                SteelSentence(String(localized: "Pas encore mesuré."), size: 26).padding(.top, SharpitSpacing.xs)
            }
        }
        .task {
            if points.isEmpty { points = await SharpitLastAnswer.recalled { await store.series(of: key, range: .year) } ?? marker?.series ?? [] }
            let read = await SharpitLastAnswer.keeping { await store.series(of: key, range: .year) }
            withAnimation(.smooth) { points = read }
        }
    }

    private var small: String {
        guard let date = marker?.measuredAt else { return SteelMarkerWords.name(key) }
        return String(localized: "\(SteelMarkerWords.name(key)), \(SteelSeasonWords.day(date))")
    }

    private func sentence(_ marker: V1HealthMarker) -> some View { SteelSentence(Self.lead(key) + " \(says(marker.value)).", size: 26) }

    private static func lead(_ key: V1HealthMarker.Key) -> String {
        switch key {
        case .vo2max: String(localized: "Ton souffle est à")
        case .steps: String(localized: "Tu marches")
        case .respiration: String(localized: "Tu respires")
        default: SteelMarkerWords.name(key) + ","
        }
    }

    private func says(_ value: Double) -> String {
        switch key {
        case .steps: String(localized: "\(EffortReadout.steps(value)) pas par jour")
        case .respiration: String(localized: "\(SteelBodyWords.number(value, digits: 1)) fois par minute")
        default: [SanteReadout.reading(value, of: key).text, SteelMarkerWords.unit(key)].compactMap(\.self).joined(separator: " ")
        }
    }

    // MARK: - Through time

    private func curve(_ marker: V1HealthMarker) -> some View {
        SteelTimeline(
            points: points, ink: SteelMarkerWords.ink(key), look: key == .steps || key == .sleep ? .bars : .line, isLit: true, floor: SteelMarkerWords.floor(key),
            says: { [SanteReadout.reading($0, of: key).text, SteelMarkerWords.unit(key)].compactMap(\.self).joined(separator: " ") }
        )
        .padding(.top, SharpitSpacing.lg)
    }

    @ViewBuilder
    private func facts(_ marker: V1HealthMarker) -> some View {
        let values = points.map(\.value)
        if let low = values.min(), let high = values.max(), values.count > 1 {
            SteelFacts(facts: [
                (SanteReadout.reading(low, of: key).text, String(localized: "au plus bas")), (SanteReadout.reading(high, of: key).text, String(localized: "au plus haut")),
                ("\(values.count)", String(localized: "mesures")),
            ])
            .padding(.top, SharpitSpacing.xl)
        }
    }

    @ViewBuilder
    private func source(_ marker: V1HealthMarker) -> some View {
        if let source = SanteReadout.corpsKey(key).flatMap(store.corps.metric)?.source { SteelItem(String(localized: "Mesuré par"), source) }
        if let norm = marker.norm { SteelItem(String(localized: "Repère"), norm.label, note: norm.reference) }
    }
}
