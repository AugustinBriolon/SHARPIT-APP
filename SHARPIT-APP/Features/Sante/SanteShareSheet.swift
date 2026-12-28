import SwiftUI

/// What Santé can hand out, each a ready-made card: only what the overview really holds.
enum SanteShareCard: Hashable, Identifiable {
    case summary
    case age
    case vo2max

    var id: Self { self }

    var title: String {
        switch self {
        case .summary: String(localized: "Bilan")
        case .age: String(localized: "Âge biologique")
        case .vo2max: "VO₂max"
        }
    }

    /// The cards an overview can fill, in the order they are offered.
    static func available(for overview: V1HealthOverview) -> [SanteShareCard] {
        var cards: [SanteShareCard] = []
        if overview.synthesis.normed > 0 { cards.append(.summary) }
        if case .age = SanteHero.Mode(overview.synthesis) { cards.append(.age) }
        if overview.marker(.vo2max) != nil { cards.append(.vo2max) }
        return cards
    }
}

/// What a card says, from what the overview holds — nothing else.
enum SanteShareReadout {
    struct Reading {
        let value: String
        let unit: String
        /// The ring's share; a closed ring for a measure that is no part of anything.
        let fraction: Double
        let title: String
        let note: String?
        var facts: [(name: String, value: String)] = []
    }

    static func reading(_ card: SanteShareCard, _ overview: V1HealthOverview) -> Reading {
        switch card {
        case .summary:
            let synthesis = overview.synthesis
            return Reading(
                value: "\(synthesis.inNorm)", unit: String(localized: "sur \(synthesis.normed)"),
                fraction: synthesis.normed > 0 ? Double(synthesis.inNorm) / Double(synthesis.normed) : 0,
                title: String(localized: "Repères dans la norme"),
                note: nil,
                facts: facts(overview)
            )
        case .age:
            let age = overview.synthesis.biologicalAge
            return Reading(
                value: age.map { BiologicalAgeReadout.years($0.years) } ?? "—", unit: String(localized: "ans"),
                fraction: 1,
                title: String(localized: "Âge biologique"),
                note: age.flatMap(SanteHeroReadout.ageNote)
            )
        case .vo2max:
            let marker = overview.marker(.vo2max)
            return Reading(
                value: marker.map { SanteReadout.number($0.value, digits: 0) } ?? "—", unit: "ml/kg/min",
                fraction: 1,
                title: "VO₂max",
                note: marker?.norm?.label
            )
        }
    }

    /// Up to three vital signs under the summary: resting heart rate, HRV, VO₂max — those measured.
    static func facts(_ overview: V1HealthOverview) -> [(name: String, value: String)] {
        [V1HealthMarker.Key.restingHr, .hrv, .vo2max].compactMap { key in
            overview.marker(key).map { marker in
                let value = SanteReadout.value(marker)
                return (SanteReadout.title(key), [value.text, value.unit].compactMap { $0 }.joined(separator: " "))
            }
        }
    }
}
