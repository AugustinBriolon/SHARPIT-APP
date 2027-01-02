import SwiftUI

/// The words and symbols the score is read with. The server words the reasons; the app only
/// chooses how they look (SHARPIT ADR-063).
nonisolated enum FoodHealthPresentation {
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
