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

    /// `2 140` — whole kilocalories, grouped the French way.
    static func kcal(_ value: Double?) -> String {
        SharpitFigureFormat.kcal(value)
    }

    /// `128 g` — grams, whole.
    static func grams(_ value: Double?) -> String {
        // The app's whole figure: grouped from five digits, « — » for one that cannot be read
        // (`Int(_:)` trapped on NaN and ∞).
        let figure = SharpitFigureFormat.kcal(value)
        return figure == "—" ? figure : "\(figure) g"
    }

    /// `1,8 g/kg` — one decimal, French separator.
    static func perKg(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale))) g/kg"
    }

    /// How full a goal bar is, 0…1. Past the goal the bar is simply full; the figure says by how much.
    static func fill(pct: Double?) -> Double {
        guard let pct else { return 0 }
        return min(max(pct / 100, 0), 1)
    }

    /// What the remaining calories say: left to eat, or past the goal.
    static func remainingLabel(_ remaining: Double?) -> String? {
        SharpitFigureFormat.remainingKcal(remaining)
    }

    /// Within 10 % of the goal reads as on track; further either way asks for attention.
    static func isOnGoal(pct: Double) -> Bool {
        (90...110).contains(pct)
    }

    /// The goal bar fills in lime, the brand's progress, until the day runs past the goal.
    static func goalBarTone(pct: Double?) -> Color {
        guard let pct, pct > 110 else { return SharpitColor.statusGoodMark }
        return SharpitColor.signalCaution
    }

    /// Off track is a warm « elevated » read, never the risk red: nutrition coaching does not shame.
    static func tone(for tone: V1NutritionCoachReading.Tone) -> Color {
        switch tone {
        case .onTrack: SharpitColor.primary
        case .watch: SharpitColor.signalCaution
        case .offTrack: SharpitColor.signalVo2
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

    /// Where the day's energy came from, by share of the macros' kilocalories. Empty without any.
    static func energySplit(_ day: V1NutritionDay) -> [(macro: Macro, share: Double)] {
        energySplit(protein: day.protein, carbohydrates: day.carbohydrates, fat: day.fat)
    }

    /// Where a food's or a day's energy comes from, by macro (Atwater); empty without energy.
    static func energySplit(protein: Double, carbohydrates: Double, fat: Double) -> [(macro: Macro, share: Double)] {
        let grams: [Macro: Double] = [.protein: protein, .carbohydrates: carbohydrates, .fat: fat]
        let kcal = Macro.allCases.map { ($0, max(grams[$0] ?? 0, 0) * $0.kcalPerGram) }
        let total = kcal.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return [] }
        return kcal.map { (macro: $0.0, share: $0.1 / total) }
    }

    /// `72,5 kg`.
    static func kilograms(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))) kg"
    }

    /// `3 repas`, `1 repas`, `Aucun repas`.
    static func mealsCount(_ count: Int) -> String {
        count == 0 ? String(localized: "Aucun repas") : String(localized: "\(count) repas")
    }

    /// The SF Symbol for a meal, by the food log's meal key.
    /// A meal's Apple emoji (`docs/adr/0044`).
    static func mealEmoji(_ name: String) -> String {
        switch name.lowercased() {
        case "breakfast": "🥐"
        case "lunch": "🍽️"
        case "dinner": "🌙"
        case "snacks", "snack": "🍎"
        default: "🍴"
        }
    }

    /// The loaded card's shape while the day loads.
    static let placeholderDay = V1NutritionDay(
        calories: 1_850, protein: 110, carbohydrates: 220, fat: 60, fiber: nil, sugar: nil,
        complete: false, goals: nil, fuelDensity: nil, meals: []
    )

    /// A day with nothing noted, read against the athlete's targets: everything is left to eat.
    static func emptyDay(targets: V1NutritionTargets) -> V1NutritionDay {
        func line(_ goal: Double?) -> V1NutritionMacro {
            V1NutritionMacro(consumed: 0, goal: goal, remaining: goal, pct: goal == nil ? nil : 0)
        }
        let kcal = targets.kcal.map(Double.init)
        return V1NutritionDay(
            calories: 0, protein: 0, carbohydrates: 0, fat: 0, fiber: nil, sugar: nil, complete: false,
            goals: V1NutritionGoals(
                calories: line(kcal), protein: line(targets.proteinG), carbohydrates: line(targets.carbsG),
                fat: line(targets.fatG), exerciseCalories: 0, calorieBudget: kcal ?? 0
            ),
            fuelDensity: nil, meals: []
        )
    }

    /// A day whose row carries no goals — written before the targets were set — read against
    /// the athlete's targets, so « Objectif » and « Restant » never vanish once food is logged.
    static func withGoals(_ day: V1NutritionDay, targets: V1NutritionTargets) -> V1NutritionDay {
        guard day.goals == nil, let kcal = targets.kcal.map(Double.init) else { return day }
        func line(_ consumed: Double, _ goal: Double?) -> V1NutritionMacro {
            guard let goal, goal > 0 else { return V1NutritionMacro(consumed: consumed, goal: nil, remaining: nil, pct: nil) }
            return V1NutritionMacro(consumed: consumed, goal: goal, remaining: goal - consumed, pct: min(100, consumed / goal * 100))
        }
        return V1NutritionDay(
            calories: day.calories, protein: day.protein, carbohydrates: day.carbohydrates, fat: day.fat,
            fiber: day.fiber, sugar: day.sugar, complete: day.complete,
            goals: V1NutritionGoals(
                calories: line(day.calories, kcal), protein: line(day.protein, targets.proteinG),
                carbohydrates: line(day.carbohydrates, targets.carbsG), fat: line(day.fat, targets.fatG),
                exerciseCalories: 0, calorieBudget: kcal
            ),
            fuelDensity: day.fuelDensity, meals: day.meals
        )
    }

    /// The page's shape while a day loads.
    static var placeholderResponse: V1NutritionResponse {
        let line = V1NutritionMacro(consumed: 1_850, goal: 2_400, remaining: 550, pct: 77)
        let macro = V1NutritionMacro(consumed: 100, goal: 140, remaining: 40, pct: 71)
        return V1NutritionResponse(
            trainingDayId: TrainingDayId.today(now: .now),
            day: V1NutritionDay(
                calories: 1_850, protein: 100, carbohydrates: 220, fat: 60, fiber: nil, sugar: nil,
                complete: false,
                goals: V1NutritionGoals(calories: line, protein: macro, carbohydrates: macro, fat: macro, exerciseCalories: 300, calorieBudget: 2_700),
                fuelDensity: nil,
                meals: [
                    V1NutritionMeal(name: "breakfast", label: String(localized: "Petit-déjeuner"), calories: 520, protein: 25, carbs: 70, fat: 14, entries: []),
                    V1NutritionMeal(name: "lunch", label: String(localized: "Déjeuner"), calories: 780, protein: 40, carbs: 90, fat: 25, entries: []),
                ]
            )
        )
    }

    /// Under the ring's figure: what is left of the goal, what went past it, or what was eaten
    /// when no goal is set.
    /// « Restant », or « Au-delà » once the goal is passed.
    static func remainingCaption(_ remaining: Double) -> String {
        remaining < 0 ? String(localized: "Au-delà") : String(localized: "Restant")
    }

    /// « Régime en cours : sans lactose », or whether the day is still open.
    static func dayFrame(diet: [String], isComplete: Bool) -> String {
        if !diet.isEmpty { return String(localized: "Régime en cours : \(diet.joined(separator: ", ").lowercased())") }
        return isComplete ? String(localized: "Journée close") : String(localized: "Journée en cours")
    }

    /// A meal's foods on one line: « Flocons d'avoine, banane, boisson soja ».
    static func mealLine(_ names: [String]) -> String {
        names.enumerated().map { $0.offset == 0 ? $0.element : $0.element.lowercased() }.joined(separator: ", ")
    }
}

/// How the regularity strip words its days.
enum NutritionRegularityReadout {
    struct Tally: Equatable {
        var onTarget = 0
        var under = 0
        var over = 0
    }

    /// The days of the strip by adherence; a day not noted counts in none.
    static func tally(_ history: [V1NutritionHistoryDay]) -> Tally {
        history.reduce(into: Tally()) { tally, day in
            switch day.adherence {
            case .onTarget: tally.onTarget += 1
            case .under: tally.under += 1
            case .over: tally.over += 1
            case .none: break
            }
        }
    }

    /// « 1 jour », « 3 jours »; French keeps zero singular.
    static func days(_ count: Int) -> String {
        count <= 1 ? String(localized: "\(count) jour") : String(localized: "\(count) jours")
    }

    /// « 10 jours notés sur 14 », or the span alone while the count is unknown.
    static func span(logged: Int?, days: Int) -> String {
        guard let logged else { return String(localized: "\(days) derniers jours") }
        return String(localized: "\(logged) jours notés sur \(days)")
    }
}
