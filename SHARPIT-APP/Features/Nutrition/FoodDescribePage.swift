import SwiftUI

/// The describe page's decisions that hold without a screen (`docs/adr/0080`).
nonisolated enum FoodDescribeFlow {
    /// Words are Pro: below it a photo goes alone, whatever the page was opened on (a Visual
    /// Intelligence seed), or the server refuses the whole request as `pro_required`.
    static func sentWords(_ words: String, isPro: Bool) -> String { isPro ? words : "" }

    enum FailedPhotoStep: Equatable { case retry, words, anotherPhoto }

    /// The page's button under a photo that failed. Words are never offered below Pro: the
    /// button would open a paywall under the name of a free action.
    static func failedPhotoStep(isPro: Bool, refused: Bool) -> FailedPhotoStep {
        guard refused else { return .retry }
        return isPro ? .words : .anotherPhoto
    }

    /// « Préciser » sends the photo again, which the server counts: not offered once the
    /// allowance is spent, or the read on screen would be traded for a refusal.
    static func offersRefine(hasPhoto: Bool, photoSpent: Bool) -> Bool { !(hasPhoto && photoSpent) }

    /// A photo's re-read that fails returns to the read it was refining.
    static func keepsReview(hasPhoto: Bool, hasRead: Bool) -> Bool { hasPhoto && hasRead }
}

/// One dish of a described meal under review: its name, editable, and its foods.
struct DescribedDish: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var lines: [DescribedFoodLine]

    init(from dish: V1DescribedDish, fallbackName: String = "", isPhotoEstimate: Bool = false) {
        name = DescribedMealTotal.name(dish.name.isEmpty ? fallbackName : dish.name) ?? ""
        lines = dish.items.map { DescribedFoodLine(from: $0, isPhotoEstimate: isPhotoEstimate) }
    }

    /// A dish of named foods without figures: what the review is drawn over, redacted, while a
    /// photo is read.
    init(name: String, lines: [String]) {
        self.name = name
        self.lines = lines.map {
            DescribedFoodLine(from: V1DescribedFood(
                name: $0, grams: 100, kcal: 100, protein: 10, carbs: 10, fat: 10,
                per100g: .init(kcal: 100, protein: 10, carbs: 10, fat: 10)
            ))
        }
    }

    /// The dishes on screen once the last word on them has come: a chain's menu corrects the food it
    /// was searched for, unless the athlete has touched that food since `estimate` was shown.
    static func corrected(_ shown: [DescribedDish], estimate: [DescribedDish], by final: [DescribedDish]) -> [DescribedDish] {
        let pairs = zip(estimate, final).flatMap { zip($0.lines, $1.lines) }.filter { !$0.saysTheSame(as: $1) }
        return shown.map { dish in
            var dish = dish
            dish.lines = dish.lines.map { line in pairs.first { $0.0 == line }?.1 ?? line }
            return dish
        }
    }

    /// The dish ready to log; nil when none of its foods has a weight.
    func drafts(trainingDayId: String, meal: FoodLogMeal) -> DescribedDishDrafts? {
        let drafts = lines.compactMap { $0.draft(trainingDayId: trainingDayId, meal: meal) }
        return drafts.isEmpty ? nil : DescribedDishDrafts(name: DescribedMealTotal.name(name), drafts: drafts)
    }
}

/// A dish as it is logged: its foods, and the name they are grouped under (nil: on their own).
struct DescribedDishDrafts: Equatable {
    var name: String?
    var drafts: [FoodLogDraft]
}

/// Editable review row: name + grams; macros from per-100 g. Logs a product when matched.
struct DescribedFoodLine: Identifiable, Equatable {
    let id: UUID
    var name: String
    var gramsText: String
    var per100g: V1DescribedFoodPer100g
    var product: V1FoodProduct?
    var match: String?
    /// Where the figures come from; nil from a server older than `docs/adr/0080`.
    var source: DescribedFoodSource?
    /// Pro, on a photo: the read is unsure of this food (`medium` or `low`).
    private(set) var isUnsure = false
    /// Pro, on a photo read unsure: the other foods it could be, offered under the portion.
    private(set) var alternatives: [Alternative] = []
    /// The weight read off a photo, as it was first shown: a guess until the athlete sets it.
    private(set) var photoGramsText: String?

    /// Another food this one could be. Choosing it swaps the per-100 g values and keeps the grams.
    struct Alternative: Identifiable, Equatable {
        let id = UUID()
        var name: String
        var per100g: V1DescribedFoodPer100g
        var source: DescribedFoodSource?
        var product: V1FoodProduct?
        var match: String?
    }

    /// `isPhotoEstimate`: the weight was read off a picture — rounded to 5 g, a finer figure
    /// would claim a precision a photo does not have.
    init(from food: V1DescribedFood, isPhotoEstimate: Bool = false) {
        id = UUID()
        name = food.name
        gramsText = String(Int(isPhotoEstimate ? Self.photoGrams(food.grams) : food.grams.rounded()))
        photoGramsText = isPhotoEstimate ? gramsText : nil
        per100g = food.per100g
        product = food.product
        match = food.match
        source = food.source.flatMap(DescribedFoodSource.init(rawValue:))
        isUnsure = food.confidence == "low" || food.confidence == "medium"
        if isUnsure {
            alternatives = (food.alternatives ?? []).prefix(2).map {
                Alternative(name: $0.name, per100g: $0.per100g, source: $0.source.flatMap(DescribedFoodSource.init(rawValue:)))
            }
        }
    }

    /// The athlete says it was this other food: its values replace the read's, the grams stay,
    /// and the food read first takes its place among the choices, so the tap can be undone.
    /// A choice is the athlete's check: the food no longer reads « à vérifier ».
    mutating func choose(_ alternative: Alternative) {
        guard let index = alternatives.firstIndex(where: { $0.id == alternative.id }) else { return }
        alternatives[index] = Alternative(name: name, per100g: per100g, source: source, product: product, match: match)
        name = alternative.name
        per100g = alternative.per100g
        source = alternative.source
        product = alternative.product
        match = alternative.match
        isUnsure = false
    }

    /// The dish's « À vérifier »: an unsure read, an estimate, or — from an older server — a
    /// food no table knows.
    var needsCheck: Bool {
        if isUnsure { return true }
        if let source { return source == .estimate }
        return product == nil
    }

    func saysTheSame(as other: DescribedFoodLine) -> Bool {
        name == other.name && gramsText == other.gramsText && per100g == other.per100g && source == other.source && match == other.match
    }

    var gramsValue: Double? {
        FoodLogForm.grams(gramsText)
    }

    /// A weight guessed from a photo, to the nearest 5 g and never under 5 g.
    static func photoGrams(_ grams: Double) -> Double {
        guard grams.isFinite else { return 5 }
        return max(5, (grams / 5).rounded() * 5)
    }

    /// Still the photo's guess: the athlete has not set the weight.
    var isPhotoEstimate: Bool { photoGramsText == gramsText }

    /// The food's second line: where its figures come from, and that it is to check when the
    /// read is unsure.
    var matchCaption: String? {
        guard let caption = sourceCaption else { return nil }
        return isUnsure ? String(localized: "\(caption) · à vérifier") : caption
    }

    /// The `match` wording first — it names the catalogue and a chain's country — then `source`
    /// where `match` says nothing (an estimate, an alternative chosen).
    private var sourceCaption: String? {
        switch match {
        case "eaten": return String(localized: "Déjà mangé")
        case "own": return String(localized: "Tes aliments")
        case "generic": return String(localized: "Table Ciqual")
        case "product": return String(localized: "Open Food Facts")
        case "menu":
            let country = product?.country.flatMap { Locale.current.localizedString(forRegionCode: $0) }
            return country.map { String(localized: "Donnée de l’enseigne · \($0)") }
                ?? String(localized: "Donnée de l’enseigne")
        default:
            if let source { return source.label }
            return product == nil ? String(localized: "Estimation (sans note)") : nil
        }
    }

    var macrosCaption: String {
        guard let grams = gramsValue else { return String(localized: "Indique un poids") }
        let factor = grams / 100
        let kcal = Int((per100g.kcal * factor).rounded())
        let p = Int((per100g.protein * factor).rounded())
        let c = Int((per100g.carbs * factor).rounded())
        let f = Int((per100g.fat * factor).rounded())
        return String(localized: "\(kcal) kcal · P \(p) g · G \(c) g · L \(f) g")
    }

    func draft(trainingDayId: String, meal: FoodLogMeal) -> FoodLogDraft? {
        guard let grams = gramsValue, grams > 0 else { return nil }
        if let product {
            return FoodLogDraft(
                trainingDayId: trainingDayId,
                meal: meal,
                grams: grams,
                source: .product(product)
            )
        }
        let factor = grams / 100
        return FoodLogDraft(
            trainingDayId: trainingDayId,
            meal: meal,
            grams: grams,
            source: .quick(FoodQuickAdd(
                name: name,
                kcal: (per100g.kcal * factor).rounded(),
                protein: ((per100g.protein * factor) * 10).rounded() / 10,
                carbs: ((per100g.carbs * factor) * 10).rounded() / 10,
                fat: ((per100g.fat * factor) * 10).rounded() / 10
            ))
        )
    }
}

/// A described meal as one: its foods' energy and macros at the grams set, a food without a
/// weight counting for nothing.
struct DescribedMealTotal: Equatable {
    var kcal = 0.0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0

    init(_ lines: [DescribedFoodLine]) {
        for line in lines {
            guard let grams = line.gramsValue else { continue }
            let factor = grams / 100
            kcal += line.per100g.kcal * factor
            protein += line.per100g.protein * factor
            carbs += line.per100g.carbs * factor
            fat += line.per100g.fat * factor
        }
    }

    /// The name a meal is logged under: trimmed, capitalised, 80 characters at most (the
    /// server's limit); nil when nothing is left, and the foods then stand on their own.
    static func name(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return nil }
        return String((first.uppercased() + trimmed.dropFirst()).prefix(80))
    }

    /// The name of a meal photographed without a word, when the server names no dish.
    static var photoMealName: String { String(localized: "Repas photographié") }
    /// Reliability as a fact of the screen, never a claim against another app.
    static var sourcesCaption: String { String(localized: "Chaque chiffre a sa source. Rien n'est enregistré sans toi.") }

    static func macrosCaption(_ total: DescribedMealTotal) -> String {
        String(localized: "Glucides \(NutritionReadout.grams(total.carbs)) · Protéines \(NutritionReadout.grams(total.protein)) · Lipides \(NutritionReadout.grams(total.fat))")
    }
}
