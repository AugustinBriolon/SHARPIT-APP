import SwiftUI

/// One marker over time: where it stands, its curve, its ends. The weight also says where it should go,
/// and takes a new reading.
struct SteelMarkerPage: View {
    let store: SteelBodyStore
    let key: V1HealthMarker.Key
    let back: String

    @State private var range = CorpsRange.ninetyDays
    @State private var points: [CorpsPoint] = []
    @State private var isAiming = false
    @State private var aim = 0
    @State private var isWeighing = false
    @State private var weighed = 0

    private var marker: V1HealthMarker? { store.marker(key) }

    var body: some View {
        SteelLeaf(small: small, back: back) {
            if let marker {
                sentence(marker).padding(.top, 8)
                curve(marker)
                if key == .weight { target(marker).padding(.top, 28) }
                facts(marker)
                Text(SanteReadout.explanation(key)).font(SteelType.label).lineSpacing(2).opacity(0.82).fixedSize(horizontal: false, vertical: true).padding(.top, 28)
                if key == .weight { scale }
                source(marker).padding(.top, 16)
            } else {
                SteelSentence(String(localized: "Pas encore mesuré."), size: 26).padding(.top, 8)
            }
        }
        .task(id: range) {
            if points.isEmpty { points = marker?.series ?? [] }
            let read = await store.series(of: key, range: range)
            withAnimation(.smooth) { points = read }
        }
    }

    private var small: String {
        guard let date = marker?.measuredAt else { return SteelMarkerWords.name(key) }
        return key == .weight ? String(localized: "Pesée du \(SteelSeasonWords.day(date))") : String(localized: "\(SteelMarkerWords.name(key)), \(SteelSeasonWords.day(date))")
    }

    @ViewBuilder
    private func sentence(_ marker: V1HealthMarker) -> some View {
        let value = says(marker.value)
        if key == .weight {
            SteelWordFlow {
                SteelSentence(String(localized: "Tu pèses"), size: 26)
                GlassWord("\(isWeighing ? says(Double(weighed) / 10) : value).") {
                    weighed = Int((marker.value * 10).rounded())
                    isWeighing = true
                }
                .steelPopover(isPresented: $isWeighing, width: 330) { weighing }
            }
        } else {
            SteelSentence(Self.lead(key) + " \(value).", size: 26)
        }
    }

    private static func lead(_ key: V1HealthMarker.Key) -> String {
        switch key {
        case .restingHr: String(localized: "Ton cœur bat à")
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

    private var weighing: some View {
        VStack(spacing: 12) {
            SteelRule(name: String(localized: "Ton poids"), value: $weighed, scale: SteelRuleScale(range: 300...2_000, unit: .tenth))
            Button("Garder cette pesée") {
                isWeighing = false
                Task { if await store.weighed(Double(weighed) / 10) { points = await store.series(of: key, range: range) } }
            }
            .buttonStyle(.steelCold)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Through time

    @ViewBuilder
    private func curve(_ marker: V1HealthMarker) -> some View {
        if points.count > 1, let first = points.first, let last = points.last {
            VStack(alignment: .leading, spacing: 0) {
                SteelCurve(values: points.map(\.value), ink: SteelMarkerWords.ink(key), aim: key == .weight ? store.profile?.targetWeightKg ?? marker.target : nil).frame(height: 190)
                SteelEnds(from: SteelBodyWords.shortDay(first.date), to: SteelBodyWords.shortDay(last.date)).padding(.top, 4)
            }
            .padding(.top, 24)
        }
        if SanteReadout.corpsKey(key) != nil {
            SteelAsk(lead: String(localized: "Sur"), word: Self.name(range), choices: CorpsRange.allCases.map { option in
                SteelChoice(title: Self.name(option), isChosen: option == range) { range = option }
            }, size: 17)
            .padding(.top, 8)
        }
    }

    private static func name(_ range: CorpsRange) -> String {
        switch range {
        case .thirtyDays: String(localized: "30 jours")
        case .ninetyDays: String(localized: "3 mois")
        case .year: String(localized: "1 an")
        case .all: String(localized: "tout")
        }
    }

    @ViewBuilder
    private func facts(_ marker: V1HealthMarker) -> some View {
        let values = points.map(\.value)
        if let low = values.min(), let high = values.max(), values.count > 1 {
            SteelFacts(facts: [
                (SanteReadout.reading(low, of: key).text, String(localized: "au plus bas")), (SanteReadout.reading(high, of: key).text, String(localized: "au plus haut")),
                ("\(values.count)", key == .weight ? String(localized: "pesées") : String(localized: "mesures")),
            ])
            .padding(.top, 30)
        }
    }

    // MARK: - The weight

    @ViewBuilder
    private func target(_ marker: V1HealthMarker) -> some View {
        if let profile = store.profile {
            let kept = profile.targetWeightKg ?? marker.target
            SteelWordFlow {
                SteelSentence(String(localized: "Je vise"), size: 26)
                GlassWord(isAiming ? "\(SteelRuleScale(range: 60...400, unit: .halfKilogram).words(aim)) kg." : kept.map { "\(SteelBodyWords.number($0, digits: 1)) kg." } ?? String(localized: "aucun poids.")) {
                    aim = Int(((kept ?? marker.value) * 2).rounded())
                    isAiming = true
                }
                .steelRule(String(localized: "Le poids que tu vises"), value: $aim, in: 60...400, unit: .halfKilogram, isPresented: $isAiming)
            }
            // Opened and closed without a move, the rule has said nothing.
            .onChange(of: isAiming) { _, isOpen in if !isOpen, aim != Int(((kept ?? marker.value) * 2).rounded()) { store.aim(kilograms: Double(aim) / 2) } }
        }
    }

    @ViewBuilder
    private var scale: some View {
        let rest = [CorpsMetricKey.bodyFatPct, .musclePct, .waterPct, .boneKg, .bmr].compactMap(store.corps.metric)
        if !rest.isEmpty {
            SteelHead(title: String(localized: "Le reste de la balance")).padding(.top, 32).padding(.bottom, 4)
            ForEach(rest) { metric in
                SteelItem(metric.key == .bmr ? String(localized: "Au repos, tu brûles") : metric.key.label, [metric.formattedValue, metric.key.unit].compactMap(\.self).joined(separator: " "))
            }
        }
    }

    @ViewBuilder
    private func source(_ marker: V1HealthMarker) -> some View {
        if let source = SanteReadout.corpsKey(key).flatMap(store.corps.metric)?.source { SteelItem(String(localized: "Mesuré par"), source) }
        if let norm = marker.norm { SteelItem(String(localized: "Repère"), norm.label, note: norm.reference) }
    }
}
