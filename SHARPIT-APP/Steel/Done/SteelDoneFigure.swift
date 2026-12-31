import Foundation

/// One figure of a session, as a card shows it: « Allure moyenne », « 5:26 », « /km ».
nonisolated struct SteelDoneFigure: Equatable, Identifiable, Sendable {
    let name: String
    let value: String
    var unit: String?
    /// What it is read against, on a line of its own.
    var note: String?

    var id: String { name }

    init(_ name: String, _ value: String, unit: String? = nil) {
        self.name = name
        // « 25 m » is a figure and its unit; « 1 950 » is one figure.
        if unit == nil, let cut = value.lastIndex(of: " "), value[cut...].contains(where: \.isLetter) {
            self.value = String(value[..<cut])
            self.unit = String(value[value.index(after: cut)...])
        } else {
            self.value = value
            self.unit = unit.flatMap { $0.isEmpty ? nil : $0 }
        }
    }

    /// The figure a session is told by, and the others: its distance, what was lifted, else its length. A race is its time.
    @MainActor
    static func opening(_ figures: [SteelDoneFigure], isRace: Bool = false) -> (lead: SteelDoneFigure, others: [SteelDoneFigure])? {
        let names = (isRace ? [] : [String(localized: "Distance"), String(localized: "Volume soulevé")]) + [String(localized: "Durée")]
        guard let lead = names.lazy.compactMap({ name in figures.first { $0.name == name } }).first ?? figures.first else { return nil }
        return (lead, figures.filter { $0.id != lead.id })
    }

    /// Every figure of a session: how long and how far first, then what its sport is read by.
    @MainActor
    static func all(of recording: SteelRecording, usualDay: Double? = nil) -> [SteelDoneFigure] {
        let detail = recording.detail
        var figures: [SteelDoneFigure] = []
        if let seconds = detail.raceAnalysis?.total.seconds ?? detail.duration { figures.append(.init(String(localized: "Durée"), SteelMeasureWords.clock(seconds))) }
        if let delta = detail.raceAnalysis?.total.deltaSec { figures.append(.init(String(localized: "Face à l’objectif"), SteelRace.against(delta), unit: "")) }
        if detail.isLift {
            figures += lifted(detail)
        } else {
            // The heart's own card says its mean; a pool has always read it beside the pace.
            figures += recording.measures.filter { ($0.kind != .heart || recording.pulse == nil || detail.type == .swim) && !($0.kind == .pace && detail.type == .hike) }.map { of($0, in: detail) }
        }
        // Said by the heart's own card.
        let known = recording.pulse == nil ? [] : [String(localized: "Cœur max"), String(localized: "Cœur au plus bas")]
        for (value, name) in recording.figures + SteelDoneFacts.facts(of: recording) {
            let (label, unit) = named(name)
            if !known.contains(label), !figures.contains(where: { $0.name == label }) { figures.append(.init(label, value, unit: unit)) }
        }
        if detail.type == .hike, let top = recording.measure(.climb)?.values.max() { figures.append(.init(String(localized: "Point haut"), Int(top.rounded()).formatted(.number.locale(AppLanguage.locale)), unit: "m")) }
        if let load = detail.load, load > 0 {
            figures.append(.load(load, String(localized: "Charge"), ratio: SteelDoneRule.loadRatio(of: recording, usualDay: usualDay)))
        }
        return figures
    }

    @MainActor
    private static func lifted(_ detail: V1ActivityDetail) -> [SteelDoneFigure] {
        let report = SteelLiftReport(detail.strengthSets)
        var figures: [SteelDoneFigure] = []
        if !report.lines.isEmpty { figures.append(.init(String(localized: "Exercices"), "\(report.lines.count)")) }
        if report.sets > 0 { figures.append(.init(String(localized: "Séries"), "\(report.sets)")) }
        if report.kilograms > 0 { figures.append(.init(String(localized: "Volume soulevé"), GuidedStrengthSetTarget.volumeFigure(report.kilograms), unit: "kg")) }
        return figures
    }

    private static func of(_ measure: SteelMeasure, in detail: V1ActivityDetail) -> SteelDoneFigure {
        switch measure.kind {
        case .distance:
            guard let metres = detail.distanceM else { return .init(String(localized: "Distance"), measure.total) }
            if detail.type == .run, metres >= 1_000 { return .init(String(localized: "Distance"), (metres / 1_000).formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale)), unit: "km") }
            guard detail.type == .swim else { return .init(String(localized: "Distance"), measure.total) }
            // A pool is counted in metres: « 1,9 km » lost a length.
            return .init(String(localized: "Distance"), Int(metres.rounded()).formatted(.number.locale(AppLanguage.locale)), unit: "m")
        case .pace: return .init(String(localized: "Allure moyenne"), measure.total, unit: "/km")
        case .swimPace: return .init(String(localized: "Allure moyenne"), measure.total, unit: "/100 m")
        case .speed: return .init(String(localized: "Vitesse moyenne"), measure.total, unit: "km/h")
        case .power: return .init(String(localized: "Puissance moyenne"), measure.total)
        case .heart: return .init(String(localized: "Cœur moyen"), measure.total, unit: "bpm")
        case .climb: return .init(String(localized: "Montée"), measure.total)
        case .cadence: return .init(String(localized: "Cadence"), measure.total, unit: detail.type == .bike ? String(localized: "tr/min") : String(localized: "pas/min"))
        }
    }

    /// The name a figure takes once it stands over it, and its unit when the name was the unit.
    @MainActor
    private static func named(_ name: String) -> (label: String, unit: String?) {
        switch name {
        case String(localized: "puissance"): (String(localized: "Puissance moyenne"), nil)
        case String(localized: "normalisée"): (String(localized: "Puissance normalisée"), nil)
        case String(localized: "tours par minute"): (String(localized: "Cadence"), String(localized: "tr/min"))
        case String(localized: "pas par minute"): (String(localized: "Cadence"), String(localized: "pas/min"))
        case String(localized: "battements max"): (String(localized: "Cœur max"), "bpm")
        case String(localized: "battements au plus bas"): (String(localized: "Cœur au plus bas"), "bpm")
        case String(localized: "km/h en pointe"): (String(localized: "Vitesse de pointe"), "km/h")
        case String(localized: "en course rapide"): (String(localized: "Course rapide"), nil)
        case String(localized: "de descente"): (String(localized: "Descente"), nil)
        case String(localized: "dépensées"), "kcal": (String(localized: "Énergie"), name == "kcal" ? "kcal" : nil)
        default: (name.capitalizedFirst, nil)
        }
    }
}
