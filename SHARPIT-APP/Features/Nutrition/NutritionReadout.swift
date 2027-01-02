import SwiftUI

/// How the food log reads on screen: figures, the fill of a goal bar, and the tone of each
/// state. The web decides the goals, the pcts and the reading; this only formats them.
enum NutritionReadout {
    enum Macro: CaseIterable, Hashable {
        case protein, carbohydrates, fat

        /// The shared name and hue, so the app and its widgets read a macro alike.
        var kind: WidgetSnapshot.Macro.Kind {
            switch self {
            case .protein: .protein
            case .carbohydrates: .carbohydrates
            case .fat: .fat
            }
        }

        var label: String { kind.label }

        var short: String {
            switch self {
            case .protein: "P"
            case .carbohydrates: "G"
            case .fat: "L"
            }
        }

        func line(in goals: V1NutritionGoals) -> V1NutritionMacro {
            switch self {
            case .protein: goals.protein
            case .carbohydrates: goals.carbohydrates
            case .fat: goals.fat
            }
        }

        /// One hue per macro on every bar and split of the app, as the mock-ups draw them: carbs
        /// blue, protein purple, fat green — a chart mark, never text.
        var tone: Color {
            switch self {
            case .carbohydrates: SharpitColor.pillarSleep
            case .protein: SharpitColor.pillarCoach
            case .fat: SharpitColor.pillarRecovery
            }
        }

        /// Kilocalories per gram (Atwater).
        var kcalPerGram: Double {
            switch self {
            case .protein: NutritionTargetSplit.proteinKcalPerGram
            case .carbohydrates: NutritionTargetSplit.carbsKcalPerGram
            case .fat: NutritionTargetSplit.fatKcalPerGram
            }
        }

        func consumed(in day: V1NutritionDay) -> Double {
            switch self {
            case .protein: day.protein
            case .carbohydrates: day.carbohydrates
            case .fat: day.fat
            }
        }
    }

    /// The web's labels for what each finding is about (`nutrition-reading-display.ts`).
    static func jobLabel(_ job: String) -> String {
        switch job {
        case "fuel": String(localized: "Carburant")
        case "quality": String(localized: "Produits")
        case "diet": String(localized: "Régime")
        case "weight": String(localized: "Objectif de poids")
        default: String(localized: "Lecture")
        }
    }

    /// Why an entry is marked, as the web words it.
    static func flagLabel(_ reason: String) -> String {
        reason == "diet_conflict" ? String(localized: "Hors régime") : "Ultra-transformé"
    }

    /// A meal's foods on one line: « Flocons d'avoine, banane, boisson soja ».
    static func mealLine(_ names: [String]) -> String {
        names.enumerated().map { $0.offset == 0 ? $0.element : $0.element.lowercased() }.joined(separator: ", ")
    }
}
