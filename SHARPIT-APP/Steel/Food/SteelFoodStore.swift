import Foundation
import Observation
import SwiftData

/// What the meals are read from and written through: the shipped log, its shelf and its searches, and the
/// day the server makes of them.
@Observable
final class SteelFoodStore {
    let log: FoodLogStore
    let search: FoodSearchStore
    let own: OwnFoodsStore
    let kept: SavedMealsStore
    let allowance: MealPhotoAllowance
    private(set) var day: V1NutritionResponse?
    /// Why the day could not be read, while there is nothing to show.
    private(set) var failure: String?
    /// The day shown; another one than Jour's only while the athlete looks back.
    private(set) var dayId: String
    /// Set where there is no subscription to ask, as in a demo.
    var isPro: Bool?
    /// Told after each write: Jour's own measure is read again.
    var onChanged: () -> Void = {}

    private let nutrition: any NutritionServing
    private let relay = Relay()

    /// The log tells what changed through this: it is made before the store it speaks to.
    private final class Relay { var changed: () async -> Void = {} }

    init(client: any FoodLogServing, nutrition: any NutritionServing, dayId: String, tokenProvider: @escaping () async throws -> String,
         healthWriter: (any HealthWriting)?, modelContext: ModelContext?, shelf: FoodShelf? = .shared) {
        let relay = relay
        self.nutrition = nutrition
        self.dayId = dayId
        log = FoodLogStore(
            trainingDayId: dayId, client: client, tokenProvider: tokenProvider, onChange: { await relay.changed() },
            healthWriter: healthWriter, modelContext: modelContext, shelf: shelf
        )
        search = FoodSearchStore(client: client, tokenProvider: tokenProvider, shelf: shelf)
        own = OwnFoodsStore(client: client, tokenProvider: tokenProvider, shelf: shelf)
        kept = SavedMealsStore(client: client, tokenProvider: tokenProvider, shelf: shelf)
        allowance = MealPhotoAllowance(client: client, tokenProvider: tokenProvider)
        relay.changed = { [weak self] in
            await self?.readDay()
            self?.onChanged()
        }
    }

    func load() async {
        async let entries: Void = log.load(trainingDayId: dayId, force: true)
        async let reading: Void = readDay()
        _ = await (entries, reading)
    }

    func show(day next: String) async {
        guard next != dayId else { return }
        (dayId, day, failure) = (next, nil, nil)
        await load()
    }

    private func readDay() async {
        let asked = dayId
        do {
            let read = try await nutrition.nutrition(trainingDayId: asked, token: try await log.tokenProvider())
            guard asked == dayId else { return }
            (day, failure) = (read, nil)
        } catch is CancellationError {
        } catch {
            if day == nil { failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "Ta journée")) }
        }
    }

    var isToday: Bool { dayId == TrainingDayId.today() }

    // MARK: - The day

    /// What was eaten, from the foods on screen: the server's own total arrives a moment later.
    var eaten: SteelMacros {
        log.hasEntries ? SteelMacros(log.entries) : day?.day.map { SteelMacros(kcal: $0.calories, carbs: $0.carbohydrates, protein: $0.protein, fat: $0.fat) } ?? .zero
    }

    /// The day's goal, training counted in when the server counts it.
    var goal: Double? {
        let server = day?.day?.goals.flatMap { $0.calorieBudget > 0 ? $0.calorieBudget : $0.calories.goal }
        return (server ?? log.targets.kcal.map(Double.init)).flatMap { $0 > 0 ? $0 : nil }
    }

    /// What the training adds to the goal.
    var trained: Double { day?.day?.goals?.exerciseCalories ?? 0 }

    func aim(_ macro: SteelMacros.Kind) -> Double? {
        let goals = day?.day?.goals
        return switch macro {
        case .carbs: goals?.carbohydrates.goal ?? log.targets.carbsG
        case .protein: goals?.protein.goal ?? log.targets.proteinG
        case .fat: goals?.fat.goal ?? log.targets.fatG
        }
    }

    var history: [V1NutritionHistoryDay] { day?.history ?? [] }

    // MARK: - Adding

    /// One touch: the food as it was last eaten, at the hour of the meal.
    func add(_ product: V1FoodProduct, grams: Double, to meal: FoodLogMeal) {
        let time = FoodEatenTime.initial(meal: meal, trainingDayId: dayId)
        Task { await log.add(FoodLogDraft(trainingDayId: dayId, meal: meal, grams: grams, source: .product(product), eatenMinute: time.sent)) }
    }

    func usualGrams(of product: V1FoodProduct) -> Double { FoodPortion.initialGrams(for: product, lastGrams: log.lastGrams(of: product)) }
}

/// A meal's or a day's three parts and their energy.
nonisolated struct SteelMacros: Equatable, Sendable {
    var kcal: Double
    var carbs: Double
    var protein: Double
    var fat: Double

    static let zero = SteelMacros(kcal: 0, carbs: 0, protein: 0, fat: 0)

    enum Kind: CaseIterable, Sendable { case carbs, protein, fat

        var name: String {
            switch self {
            case .carbs: String(localized: "glucides")
            case .protein: String(localized: "protéines")
            case .fat: String(localized: "lipides")
            }
        }

        /// « de glucides », after a weight in a sentence.
        var of: String {
            switch self {
            case .carbs: String(localized: "de glucides")
            case .protein: String(localized: "de protéines")
            case .fat: String(localized: "de lipides")
            }
        }

        var ink: SteelInk {
            switch self {
            case .carbs: .sky
            case .protein: .indigo
            case .fat: .moss
            }
        }

        var kcalPerGram: Double { self == .fat ? 9 : 4 }
    }

    subscript(kind: Kind) -> Double {
        switch kind {
        case .carbs: carbs
        case .protein: protein
        case .fat: fat
        }
    }
}

nonisolated extension SteelMacros {
    init(_ entries: [V1FoodLogEntry]) {
        self = entries.reduce(.zero) { sum, entry in
            SteelMacros(kcal: sum.kcal + entry.kcal, carbs: sum.carbs + entry.carbs, protein: sum.protein + entry.protein, fat: sum.fat + entry.fat)
        }
    }

    init(_ part: FoodPortion.Nutrients) { self.init(kcal: part.kcal, carbs: part.carbs, protein: part.protein, fat: part.fat) }
    init(_ meal: DescribedMealTotal) { self.init(kcal: meal.kcal, carbs: meal.carbs, protein: meal.protein, fat: meal.fat) }
}

nonisolated enum SteelFoodWords {
    static func kcal(_ value: Double) -> String { Int(value.rounded()).formatted(.number.locale(AppLanguage.locale)) }
    static func grams(_ value: Double) -> String { FoodPortion.gramsLabel(value) }
    /// A macro is never worth a decimal.
    static func whole(_ value: Double) -> String { "\(Int(value.rounded())) g" }

    static func meal(_ meal: FoodLogMeal) -> String { meal == .snacks ? String(localized: "En-cas") : meal.label }

    /// « Au dîner, »
    static func at(_ meal: FoodLogMeal) -> String {
        switch meal {
        case .breakfast: String(localized: "Au petit-déjeuner,")
        case .lunch: String(localized: "Au déjeuner,")
        case .dinner: String(localized: "Au dîner,")
        case .snacks: String(localized: "En en-cas,")
        }
    }

    static func grade(_ grade: V1FoodHealth.Grade) -> String {
        switch grade {
        case .excellent: String(localized: "excellent")
        case .good: String(localized: "correct")
        case .mediocre: String(localized: "moyen")
        case .poor: String(localized: "à limiter")
        }
    }

    static func reasons(_ highlights: [V1FoodHealth.Highlight]) -> [(name: String, detail: String)] {
        highlights.map { ($0.label, $0.detail ?? "") }
    }

    /// When no food is recognised in a name.
    static let plate = "🍽️"

    /// A picture for a food, read in its name; a plate when nothing is recognised.
    static func sign(_ name: String) -> String {
        let words = " " + name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr")) + " "
        return signs.first { $0.words.contains { words.contains(" \($0)") } }?.sign ?? plate
    }

    /// The first match wins: a dish stands before what it is made of.
    private static let signs: [(sign: String, words: [String])] = [
        ("🍲", ["soupe", "veloute", "potage", "soup", "ramen", "dhal", "dahl", "curry"]), ("🥗", ["salade", "salad", "taboule"]), ("🍕", ["pizza"]),
        ("🍔", ["burger", "hamburger"]), ("🌯", ["kebab", "wrap", "burrito", "fajita"]), ("🥪", ["sandwich", "croque"]), ("🍣", ["sushi", "maki"]),
        ("🍝", ["pate", "pates", "spaghetti", "lasagne", "pasta", "tagliatelle"]), ("🍚", ["riz", "rice", "risotto"]), ("🍮", ["cremet", "flan", "creme brulee", "creme dessert", "mousse", "panna"]),
        ("🍰", ["tiramisu", "gateau", "cake", "tarte", "brownie", "eclair"]), ("🍦", ["glace", "sorbet", "ice cream"]), ("🥞", ["crepe", "pancake", "gaufre"]),
        ("🍪", ["biscuit", "cookie", "sable", "madeleine"]), ("🍫", ["chocolat", "chocolate", "nutella"]), ("🍯", ["miel", "honey", "confiture", "sirop"]),
        ("🥐", ["croissant", "brioche", "pain au chocolat", "viennoiserie"]), ("🥖", ["pain", "baguette", "bread", "toast", "biscotte"]), ("🥣", ["avoine", "muesli", "granola", "cereale", "porridge", "oat"]),
        ("🥔", ["pomme de terre", "pommes de terre", "patate", "potato", "puree"]), ("🍟", ["frite", "fries", "chips"]), ("🥛", ["lait", "milk", "yaourt", "yogurt", "skyr", "hipro", "fromage blanc", "kefir"]),
        ("🧀", ["fromage", "gouda", "emmental", "comte", "mozzarella", "feta", "brebis", "chevre", "camembert", "cheese", "parmesan"]), ("🧈", ["beurre", "butter", "margarine"]), ("🥚", ["oeuf", "œuf", "egg", "omelette"]),
        ("🐟", ["poisson", "saumon", "dorade", "thon", "cabillaud", "colin", "truite", "sardine", "maquereau", "fish", "salmon", "tuna"]), ("🦐", ["crevette", "fruits de mer", "shrimp", "moule"]),
        ("🍗", ["poulet", "chicken", "dinde", "turkey", "volaille"]), ("🥩", ["boeuf", "bœuf", "steak", "viande", "beef", "agneau", "veau"]), ("🥓", ["jambon", "bacon", "lardon", "porc", "saucisse", "ham", "saucisson"]),
        ("🫘", ["lentille", "haricot", "pois chiche", "feve", "tofu", "houmous", "beans"]), ("🥑", ["avocat", "avocado"]), ("🍅", ["tomate", "tomato"]), ("🥕", ["carotte", "carrot"]), ("🥒", ["courgette", "concombre", "cucumber"]),
        ("🥦", ["brocoli", "chou", "epinard", "legume", "haricots verts", "broccoli", "poireau"]), ("🍄", ["champignon", "mushroom"]), ("🧅", ["oignon", "onion", "echalote"]), ("🌽", ["mais", "corn"]),
        ("🍌", ["banane", "banana"]), ("🍎", ["pomme", "apple", "compote"]), ("🍐", ["poire", "pear"]), ("🍊", ["orange", "clementine", "mandarine"]), ("🍓", ["fraise", "strawberr"]), ("🫐", ["myrtille", "fruits rouges", "framboise", "blueberr"]),
        ("🍇", ["raisin", "grape"]), ("🥝", ["kiwi"]), ("🍑", ["peche", "abricot", "nectarine", "peach"]), ("🍍", ["ananas"]), ("🥭", ["mangue", "mango"]), ("🍋", ["citron", "lemon"]), ("🥜", ["amande", "noix", "noisette", "cacahuete", "cajou", "nut", "almond"]),
        ("🫒", ["olive", "huile", "oil"]), ("☕️", ["cafe", "coffee", "cappuccino"]), ("🍵", ["the ", "tea ", "tisane"]), ("🧃", ["jus", "juice", "smoothie"]), ("🥤", ["soda", "coca", "limonade", "boisson"]), ("🍺", ["biere", "beer"]), ("🍷", ["vin ", "wine "]),
        ("💪", ["proteine", "whey", "protein"]), ("⚡️", ["gel", "barre", "energy"]),
    ]
}
