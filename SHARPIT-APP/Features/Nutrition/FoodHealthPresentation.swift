import SwiftUI

/// The words and symbols the score is read with. The server words the reasons; the app only
/// chooses how they look (SHARPIT ADR-063).
nonisolated enum FoodHealthPresentation {
    /// The grade as a status, for its pill and its ring.
    static func status(_ grade: V1FoodHealth.Grade?) -> CliniqueStatus {
        switch grade {
        case .excellent, .good: .good
        case .mediocre: .watch
        case .poor: .alert
        case nil: .unknown
        }
    }

    /// The word a reason's pill carries; a neutral reason weighs neither way and has none.
    static func highlightWord(_ tone: V1FoodHealth.Highlight.Tone) -> String? {
        switch tone {
        case .positive: String(localized: "Atout")
        case .negative: String(localized: "À limiter")
        case .neutral: nil
        }
    }

    /// A symbol per reason; an unknown key falls back on its tone.
    static func symbol(for highlight: V1FoodHealth.Highlight) -> String {
        let prefix = highlight.key.split(separator: "_").first.map(String.init) ?? highlight.key
        switch prefix {
        case "sugars": return "cube"
        case "salt": return "aqi.low"
        case "saturatedFat": return "drop"
        case "protein": return "dumbbell"
        case "fiber": return "leaf"
        case "ultra", "unprocessed": return "gearshape.2"
        case "additives", "additive": return "flask"
        case "energy": return "flame"
        case "sports": return "figure.run"
        default:
            switch highlight.tone {
            case .negative: return "exclamationmark.circle"
            case .positive: return "checkmark.circle"
            case .neutral: return "info.circle"
            }
        }
    }

    /// Under the grade: how many things to watch, how many strengths, one line each.
    static func verdict(_ health: V1FoodHealth) -> String {
        let watch = health.watchPoints.count
        let strengths = health.strengths.count
        switch (watch, strengths) {
        case (0, 0): return String(localized: "Rien de marquant dans sa composition")
        case (0, _): return strengths == 1 ? String(localized: "1 point fort, rien à surveiller") : String(localized: "\(strengths) points forts, rien à surveiller")
        case (_, 0): return watch == 1 ? String(localized: "1 point à surveiller") : String(localized: "\(watch) points à surveiller")
        default:
            let watchText = watch == 1 ? String(localized: "1 point à surveiller") : String(localized: "\(watch) points à surveiller")
            let strengthText = strengths == 1 ? String(localized: "1 point fort") : String(localized: "\(strengths) points forts")
            return "\(watchText)\n\(strengthText)"
        }
    }

    /// Where the grade comes from: « Nutri-Score C (estimé) · NOVA 4 ».
    static func sources(_ health: V1FoodHealth) -> String? {
        var parts: [String] = []
        if let letter = health.nutriScore?.uppercased() {
            parts.append(health.nutriScoreEstimated ? String(localized: "Nutri-Score \(letter) (estimé)") : "Nutri-Score \(letter)")
        }
        if let nova = health.nova { parts.append("NOVA \(nova)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static let method = String(localized: "Nutrition 60 % (Nutri-Score), transformation 20 % (NOVA), additifs 20 %. Un additif à risque plafonne la note à 49. Une information manquante compte pour moitié.")
    static let partialMethod = String(localized: "Aliment saisi à la main : seule l'étiquette nutritionnelle est notée.")
    static let disclaimer = String(localized: "Indicateur Sharpit, pas un avis médical.")
}
