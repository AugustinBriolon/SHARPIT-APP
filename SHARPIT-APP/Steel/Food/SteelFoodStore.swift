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

    @ObservationIgnored private var others: [String: SteelFoodStore] = [:]
    @ObservationIgnored private let another: (String) -> SteelFoodStore

    private let nutrition: any NutritionServing
    private let relay = Relay()

    /// The log tells what changed through this: it is made before the store it speaks to.
    private final class Relay { var changed: () async -> Void = {} }

    init(client: any FoodLogServing, nutrition: any NutritionServing, dayId: String, tokenProvider: @escaping () async throws -> String,
         healthWriter: (any HealthWriting)?, modelContext: ModelContext?, shelf: FoodShelf? = .shared) {
        let relay = relay
        self.nutrition = nutrition
        self.dayId = dayId
        another = { day in
            SteelFoodStore(client: client, nutrition: nutrition, dayId: day, tokenProvider: tokenProvider, healthWriter: nil, modelContext: modelContext, shelf: shelf)
        }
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

    /// The store of a day to draw: this one, or a day beside it while a finger turns the page.
    func on(_ day: String) -> SteelFoodStore {
        if day == dayId { return self }
        if let known = others[day] { return known }
        let store = another(day)
        others[day] = store
        return store
    }

    /// The days on either side, read ahead.
    func loadBeside() async {
        let beside = SteelDayStore.beside(dayId)
        // What was drawn of a day since turned to may have changed on it.
        others = others.filter { beside.contains($0.key) }
        for day in beside where on(day).day == nil { await on(day).load() }
    }

    func show(day next: String) async {
        guard next != dayId else { return }
        // The day turned to is there at once, as it was drawn beside this one.
        (dayId, day, failure) = (next, others[next]?.day, nil)
        others[next] = nil
        await load()
        await loadBeside()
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

    /// The goal was read: written over before that, the athlete's own would be lost.
    var knowsGoal: Bool { log.phase == .ready }

    // MARK: - The day

    /// The meals are not read, yet or at all: a blank one is not known to be empty.
    var lacksMeals: Bool { log.phase != .ready && !log.hasEntries }
    /// Nor does the server's own total say what was eaten.
    var lacksDay: Bool { lacksMeals && day == nil }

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

    /// The days of the calendar; an older server gives the last two weeks alone.
    var weeks: [(date: Date, kcal: Double?)] {
        let days = day?.weeks.map { ($0.date, $0.calories) } ?? []
        return (days.isEmpty ? history.map { ($0.date, $0.calories) } : days).compactMap { date, kcal in TrainingDayId.date(date).map { ($0, kcal) } }
    }

    /// Everything on the day's plate, wherever it was logged.
    var served: [SteelServing.Food] {
        let imported = imported
        return imported.isEmpty ? log.entries.map(SteelServing.Food.init) : imported.flatMap(SteelServing.foods(of:))
    }

    /// The meals of a day that came from another app, read and not changed here.
    var imported: [V1NutritionMeal] {
        let meals = day?.day?.meals ?? []
        return NutritionMealsMode.resolve(foodLogReady: log.phase == .ready, foodLogEntries: log.entries.count, importedMeals: meals.count) == .imported ? meals : []
    }

    // MARK: - What the coach marked

    private var marks: [NutritionEntryFlag] {
        guard case .ready(let read) = day?.coachReading else { return [] }
        return read.flaggedEntries.map { NutritionEntryFlag(meal: $0.meal, entry: $0.entry, label: NutritionReadout.flagLabel($0.reason)) }
    }

    func flags(in meal: FoodLogMeal) -> [NutritionEntryFlag] {
        let entries = log.section(meal).entries
        return marks.filter { flag in entries.contains { flag.matches(meal: meal, entry: $0.name) } }
    }

    func flags(in meal: V1NutritionMeal) -> [NutritionEntryFlag] {
        marks.filter { flag in meal.entries.contains { flag.matches(meal: meal, entry: $0.name) } }
    }

    /// « Hors régime : Gouda, Tiramisu », each reason said once.
    static func flagLine(_ flags: [NutritionEntryFlag]) -> String? {
        let labels = flags.reduce(into: [String]()) { labels, flag in if !labels.contains(flag.label) { labels.append(flag.label) } }
        guard !labels.isEmpty else { return nil }
        return labels.map { label in
            let foods = flags.filter { $0.label == label }.map(\.entry).joined(separator: ", ")
            return String(localized: "\(label) : \(foods)")
        }.joined(separator: ". ")
    }

    // MARK: - Adding

    /// One touch: the food as it was last eaten, at the hour of the meal.
    func add(_ product: V1FoodProduct, grams: Double, to meal: FoodLogMeal) {
        let time = FoodEatenTime.initial(meal: meal, trainingDayId: dayId)
        Task { await log.add(FoodLogDraft(trainingDayId: dayId, meal: meal, grams: grams, source: .product(product), eatenMinute: time.sent)) }
    }

    /// An own food let go: no longer listed nor offered, and kept where it was eaten.
    func discard(_ product: V1FoodProduct) async {
        if await own.delete(product) { log.productDeleted(product) }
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

        /// What the body does with it, in a few words.
        var role: String {
            switch self {
            case .carbs: String(localized: "le carburant de tes séances")
            case .protein: String(localized: "pour réparer tes muscles")
            case .fat: String(localized: "l’énergie lente")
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

    static func symbol(of meal: FoodLogMeal) -> String {
        switch meal {
        case .breakfast: "sunrise"
        case .lunch: "sun.max"
        case .dinner: "moon.stars"
        case .snacks: "carrot"
        }
    }

    /// « Au dîner, »
    static func at(_ meal: FoodLogMeal) -> String {
        switch meal {
        case .breakfast: String(localized: "Au petit-déjeuner,")
        case .lunch: String(localized: "Au déjeuner,")
        case .dinner: String(localized: "Au dîner,")
        case .snacks: String(localized: "En en-cas,")
        }
    }

    /// « au dîner », inside a sentence.
    static func within(_ meal: FoodLogMeal) -> String { String(at(meal).dropLast()).lowercasedFirst }

    /// What the plate still holds today. Nothing is short: what was not written is not known.
    static func room(eaten: Double, goal: Double?, trained: Double) -> String {
        guard let goal else { return String(localized: "Chaque aliment prend sa place dans ton assiette.") }
        let aim = trained > 0 ? String(localized: "tes \(kcal(goal)) du jour, dont \(kcal(trained)) pour l’entraînement") : String(localized: "tes \(kcal(goal)) du jour")
        return eaten <= goal
            ? [String(localized: "Chaque aliment prend sa place dans \(aim)."), String(localized: "Il en reste \(kcal(goal - eaten)).")].joined(separator: "\n")
            : String(localized: "Ton assiette dépasse \(aim), de \(kcal(eaten - goal)).")
    }

    /// A food's name without its brand nor its weight, for a place that holds two words: « Pain de mie ».
    static func brief(_ name: String) -> String {
        let head = name.prefix { !",(/".contains($0) }.components(separatedBy: " - ")[0], words = head.split(separator: " ").map(String.init)
        var kept: [String] = []
        for word in words {
            guard kept.isEmpty || (kept + [word]).joined(separator: " ").count <= 18 else { break }
            kept.append(word)
        }
        // « Pain de », « Collagène marin en »: a link with nothing behind it.
        while kept.count > 1, let last = kept.last, last.count < 3 || ["avec", "sans", "aux", "pour"].contains(last.lowercased()) { kept.removeLast() }
        return kept.joined(separator: " ")
    }

    /// What a found food says of itself: a portion, how often it was eaten, how good it is, and the diet it breaks.
    static func detail(of product: V1FoodProduct, grams: Double, times: Int = 0) -> String {
        let parts: [String?] = [
            product.brand.flatMap { $0.isEmpty ? nil : $0 },
            "\(self.grams(grams)), \(kcal(FoodPortion.nutrients(of: product, grams: grams).kcal)) kcal",
            times == 0 ? nil : times == 1 ? String(localized: "1 fois") : String(localized: "\(times) fois"),
            product.health?.grade.map(grade),
            conflict(product.health),
        ]
        return parts.compactMap(\.self).joined(separator: ", ")
    }

    static func conflict(_ health: V1FoodHealth?) -> String? {
        guard let diets = health?.incompatibleDiets, !diets.isEmpty else { return nil }
        return String(localized: "Hors régime : \(diets.map(\.label).joined(separator: ", "))")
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

    /// The picture of a food named by its own word alone: « Poireau, bouilli » is a leek whatever a model reads
    /// in it. Nil for a dish, whose picture its words only guess.
    static func plainSign(_ name: String) -> String? {
        let head = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr"))
            .prefix { !",(/".contains($0) }.trimmingCharacters(in: .whitespacesAndNewlines)
        func single(_ word: String) -> String { word.count > 3 && (word.hasSuffix("s") || word.hasSuffix("x")) ? String(word.dropLast()) : word }
        return signs.first { $0.words.contains { single($0) == single(head) } }?.sign
    }

    /// The first match wins: a dish stands before what it is made of.
    private static let signs: [(sign: String, words: [String])] = [
        // Names whose first word misleads: « pâté » is no pasta, « beurre de cacahuète » no butter.
        ("🥜", ["beurre de cacahuete", "peanut butter", "puree d'amande", "puree d’amande"]), ("🥓", ["pate de campagne", "pate de foie", "pate en croute", "mousse de canard", "mousse de foie", "foie gras", "terrine", "rillettes"]),
        ("🦪", ["noix de saint-jacques", "noix de saint jacques", "saint-jacques", "saint jacques", "huitre", "oyster"]), ("🥬", ["salade verte", "feuilles de salade"]), ("🍬", ["nougat", "bonbon", "guimauve"]), ("🍮", ["riz au lait", "semoule au lait", "ile flottante"]), ("🍖", ["pain de viande"]), ("🥕", ["puree de carotte"]),
        ("🥔", ["pommes noisette", "pommes dauphine", "hachis parmentier", "tartiflette", "gratin dauphinois"]), ("🥧", ["quiche"]), ("🌮", ["taco"]), ("🥟", ["gyoza", "ravioli", "samoussa", "nem"]), ("🧆", ["falafel"]),
        ("🥘", ["couscous", "tajine", "bourguignon", "blanquette", "cassoulet", "paella"]), ("🍜", ["pad thai", "bo bun", "nouille", "noodle"]), ("🫛", ["haricots verts", "petits pois"]), ("🥑", ["guacamole"]),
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
        // Before the pear, « poire » being how « poireau » begins.
        ("🥬", ["endive", "poireau", "laitue", "mache", "roquette", "blette", "lettuce", "leek"]),
        ("🥦", ["brocoli", "chou", "epinard", "legume", "haricots verts", "broccoli"]), ("🍄", ["champignon", "mushroom"]), ("🧅", ["oignon", "onion", "echalote"]), ("🌽", ["mais", "corn"]),
        ("🍌", ["banane", "banana"]), ("🍎", ["pomme", "apple", "compote"]), ("🍐", ["poire", "pear"]), ("🍊", ["orange", "clementine", "mandarine"]), ("🍓", ["fraise", "strawberr"]), ("🫐", ["myrtille", "fruits rouges", "framboise", "blueberr"]),
        ("🍇", ["raisin", "grape"]), ("🥝", ["kiwi"]), ("🍑", ["peche", "abricot", "nectarine", "peach"]), ("🍍", ["ananas"]), ("🥭", ["mangue", "mango"]), ("🍋", ["citron", "lemon"]), ("🥜", ["amande", "noix", "noisette", "cacahuete", "cajou", "nut", "almond"]),
        ("🫒", ["olive", "huile", "oil"]), ("☕️", ["cafe", "coffee", "cappuccino"]), ("🍵", ["the ", "tea ", "tisane"]), ("🧃", ["jus", "juice", "smoothie"]), ("🥤", ["soda", "coca", "limonade", "boisson"]), ("🍺", ["biere", "beer"]), ("🍷", ["vin ", "wine "]),
        ("🍗", ["magret", "canard", "nugget", "cordon bleu"]), ("🧀", ["raclette", "fondue savoyarde"]), ("🍮", ["caramel"]), ("🍉", ["pasteque", "watermelon"]), ("🧂", ["mayonnaise", "moutarde", "ketchup", "mustard"]),
        ("💧", ["eau ", "water ", "evian", "cristaline", "vittel"]),
        ("💪", ["proteine", "whey", "protein"]), ("⚡️", ["gel", "barre", "energy"]),
    ]
}
