#if DEBUG
import SwiftUI

/// A made-up table: a Sunday of meals, habits, kept meals, and a journal half filled.
enum SteelFoodDemo {
    private static let states: Set<SteelDemo> = [.fuel, .meal, .dish, .serving, .told, .scan, .aiming, .diet, .crafted, .cooking, .larder, .journal, .effects, .signals, .morning]

    static func page(_ state: SteelDemo) -> AnyView? { states.contains(state) ? AnyView(SteelFoodDemoPage(state: state)) : nil }

    nonisolated static let bream = V1FoodProduct(
        id: "bream", source: "CIQUAL", name: "Dorade rose, crue", kcalPer100g: 102, proteinPer100g: 21, carbsPer100g: 0, fatPer100g: 1.9, servingGrams: 120, servingLabel: "Un filet",
        health: V1FoodHealth(score: 86, scoreVersion: 2, grade: .excellent, coverage: .full, nutriScore: "a", nova: 1, nutrientFlags: .init(sugars: .low, salt: .low, saturatedFat: .low), additives: [], highlights: [
            .init(key: "protein", tone: .positive, label: "Riche en protéines", detail: "21 g pour 100 g"), .init(key: "salt", tone: .positive, label: "Peu de sel", detail: "0,1 g pour 100 g"),
        ])
    )
}

private struct SteelFoodDemoPage: View {
    let state: SteelDemo
    @State private var store = SteelBodyDemo.store()
    @State private var isReady = false

    var body: some View {
        ZStack { if isReady { page } }
            .task {
                store.food.isPro = true
                await store.day.load()
                await store.food.load()
                await store.journal.load()
                await store.food.own.load()
                isReady = true
            }
    }

    @ViewBuilder
    private var page: some View {
        let food = store.food, fuel = String(localized: "Carburant")
        switch state {
        case .meal: SteelMealPage(store: food, meal: .dinner)
        case .dish: SteelAddFoodPage(store: food, meal: .dinner)
        case .serving: SteelPortionPage(store: food, subject: .product(SteelFoodDemo.bream), meal: .lunch)
        case .told: SteelTellPage(store: food, meal: .lunch, words: "Un filet de dorade, une grosse salade de lentilles, un bout de gouda et du tiramisu maison")
        case .scan: SteelScanPage(store: food, meal: .snacks)
        case .aiming: SteelFoodGoalPage(store: food)
        case .diet: SteelDietPage(journal: store.journal)
        case .larder: SteelOwnFoodsPage(store: food)
        case .crafted: SteelOwnFoodPage(store: food, food: food.own.foods.first { !$0.isRecipe }, name: "", meal: .snacks)
        case .cooking: SteelRecipePage(store: food, recipe: food.own.foods.first(where: \.isRecipe))
        case .journal: SteelJournalPage(store: store.journal, effects: store.effects) { _ in }
        case .effects: if let effects = store.effects { SteelEffectsPage(store: effects) }
        case .signals: SteelSignalsPage(store: store.journal)
        case .morning: SteelMorningPage(store: MorningWellnessStore(client: SteelDemoWellness(), tokenProvider: { "demo" })) { _ in }
        default: SteelFoodPage(store: food, journal: store.journal) { _ in }
        }
    }
}

/// The table: writes are kept while the page lives, so a food added is seen in its meal.
actor SteelDemoMeals: FoodLogServing {
    private var entries: [V1FoodLogEntry]
    private var targets = V1NutritionTargets(kcal: 2_400, proteinG: 90, carbsG: 300, fatG: 93)
    private var skipped: [FoodLogMeal] = []
    private var kept: [V1SavedMeal]
    private var own: [V1FoodProduct]

    init() {
        func entry(_ id: String, _ meal: FoodLogMeal, _ name: String, _ grams: Double, _ kcal: Double, _ carbs: Double, _ protein: Double, _ fat: Double, at minute: Int, group: String? = nil) -> V1FoodLogEntry {
            V1FoodLogEntry(id: id, meal: meal, productId: id, name: name, grams: grams, kcal: kcal, protein: protein, carbs: carbs, fat: fat, groupId: group.map { _ in "g" }, groupLabel: group, eatenMinute: minute)
        }
        entries = [
            entry("j", .breakfast, SteelDemo.said("Jus d’orange"), 150, 68, 15, 1, 0, at: 560),
            entry("d", .lunch, SteelDemo.said("Dorade"), 120, 122, 0, 25, 2, at: 765, group: SteelDemo.said("Dorade et salade")), entry("l", .lunch, SteelDemo.said("Salade de lentilles"), 250, 188, 28, 12, 4, at: 765, group: SteelDemo.said("Dorade et salade")),
            entry("g", .lunch, "Gouda", 30, 104, 0, 8, 8, at: 765), entry("t", .lunch, "Tiramisu", 80, 224, 24, 4, 13, at: 765),
            entry("s", .dinner, SteelDemo.said("Soupe julienne"), 300, 123, 18, 4, 4, at: 1_180), entry("b", .dinner, SteelDemo.said("Fromage de brebis"), 40, 154, 0, 10, 13, at: 1_180), entry("p", .dinner, SteelDemo.said("Pain"), 60, 156, 32, 5, 1, at: 1_180),
            entry("c", .dinner, SteelDemo.said("Crémet d’Anjou"), 100, 300, 20, 2, 21, at: 1_180), entry("m", .dinner, SteelDemo.said("Clémentine"), 80, 38, 8, 1, 0, at: 1_180),
        ]
        func item(_ name: String, _ kcal: Double) -> V1SavedMealItem { V1SavedMealItem(productId: nil, name: name, brand: nil, grams: 100, kcal: kcal, protein: 8, carbs: 30, fat: 8, fiber: nil, sugar: nil) }
        kept = [
            V1SavedMeal(id: "k1", name: "Petit-déj du dimanche", items: [item("Œufs", 220), item("pommes de terre", 180), item("emmental", 175)], kcal: 575, protein: 30, carbs: 40, fat: 30, health: nil),
            V1SavedMeal(id: "k2", name: "Avant une course", items: [item("Banane", 110), item("pain", 150), item("miel", 50)], kcal: 310, protein: 6, carbs: 68, fat: 2, health: nil),
        ]
        let lentils = V1FoodProduct(id: "len", source: "CIQUAL", name: "Lentilles corail", kcalPer100g: 350, proteinPer100g: 24, carbsPer100g: 55, fatPer100g: 2)
        let coconut = V1FoodProduct(id: "coc", source: "CIQUAL", name: "Lait de coco", kcalPer100g: 180, proteinPer100g: 2, carbsPer100g: 3, fatPer100g: 18)
        let rice = V1FoodProduct(id: "ric", source: "CIQUAL", name: "Riz basmati", kcalPer100g: 352, proteinPer100g: 8, carbsPer100g: 78, fatPer100g: 1)
        own = [
            V1FoodProduct(id: "gra", source: "CUSTOM", name: "Mon granola", kcalPer100g: 450, proteinPer100g: 10, carbsPer100g: 60, fatPer100g: 18, servingGrams: 45),
            V1FoodProduct(id: "dha", source: "CUSTOM", name: "Dhal de lentilles", kcalPer100g: 237, proteinPer100g: 8, carbsPer100g: 34, fatPer100g: 8, servingGrams: 300, recipe: V1Recipe(
                ingredients: [V1RecipeIngredient(product: lentils, grams: 300), V1RecipeIngredient(product: coconut, grams: 400), V1RecipeIngredient(product: rice, grams: 250)], cookedGrams: 1_200, servings: 4, totalGrams: 1_200
            )),
        ]
    }

    private static let habits: [(V1FoodProduct, Double)] = [
        (V1FoodProduct(id: "h1", source: "OFF", barcode: "3", name: "Hipro vanille", brand: "Danone", kcalPer100g: 60, proteinPer100g: 8.3, carbsPer100g: 5, fatPer100g: 0.5), 300),
        (V1FoodProduct(id: "h2", source: "CIQUAL", name: "Pavé de saumon", kcalPer100g: 106, proteinPer100g: 20, carbsPer100g: 0, fatPer100g: 3), 150),
        (V1FoodProduct(id: "h3", source: "CIQUAL", name: "Œufs au plat", kcalPer100g: 147, proteinPer100g: 12, carbsPer100g: 0.5, fatPer100g: 11), 200),
        (V1FoodProduct(id: "h4", source: "CIQUAL", name: "Pommes de terre", kcalPer100g: 85, proteinPer100g: 2, carbsPer100g: 18, fatPer100g: 0.2), 200),
        (V1FoodProduct(id: "h5", source: "CIQUAL", name: "Avocat", kcalPer100g: 205, proteinPer100g: 2, carbsPer100g: 1, fatPer100g: 20.6), 100),
    ]

    func day(trainingDayId: String, token _: String) async throws -> V1FoodLogDay {
        V1FoodLogDay(trainingDayId: trainingDayId, entries: entries, health: nil, targets: targets, recent: Self.habits.map { V1FoodLogRecentFood(product: $0.0, lastGrams: $0.1) }, usual: Self.habits.map { V1FoodLogRecentFood(product: $0.0, lastGrams: $0.1) }, skippedMeals: skipped)
    }

    private func made(_ draft: FoodLogDraft, group: String?) async -> V1FoodLogEntry {
        let id = UUID().uuidString
        switch draft.source {
        case .product(let product):
            let part = FoodPortion.nutrients(of: product, grams: draft.grams)
            return V1FoodLogEntry(id: id, meal: draft.meal, productId: product.id, name: product.name, grams: draft.grams, kcal: part.kcal, protein: part.protein, carbs: part.carbs, fat: part.fat, groupId: group.map { _ in draft.groupId ?? "n" }, groupLabel: group, eatenMinute: draft.eatenMinute)
        case .quick(let quick):
            return V1FoodLogEntry(id: id, meal: draft.meal, name: quick.name, grams: draft.grams, kcal: quick.kcal, protein: quick.protein ?? 0, carbs: quick.carbs ?? 0, fat: quick.fat ?? 0, groupId: group.map { _ in draft.groupId ?? "n" }, groupLabel: group, eatenMinute: draft.eatenMinute)
        }
    }

    func add(_ draft: FoodLogDraft, token _: String) async throws -> V1FoodLogEntry {
        let entry = await made(draft, group: nil)
        entries.append(entry)
        return entry
    }

    func add(_ drafts: [FoodLogDraft], groupLabel: String?, token _: String) async throws -> [V1FoodLogEntry] {
        var added: [V1FoodLogEntry] = []
        for draft in drafts { added.append(await made(draft, group: groupLabel)) }
        entries += added
        return added
    }

    func deleteGroup(id: String, token _: String) async throws { entries.removeAll { $0.groupId == id } }

    func update(entryId: String, _ change: FoodLogEntryChange, token _: String) async throws -> V1FoodLogEntry {
        guard let index = entries.firstIndex(where: { $0.id == entryId }) else { throw SharpitAPIError.server }
        if let grams = change.grams {
            let part = FoodPortion.nutrients(of: entries[index], grams: grams)
            (entries[index].grams, entries[index].kcal, entries[index].protein, entries[index].carbs, entries[index].fat) = (grams, part.kcal, part.protein, part.carbs, part.fat)
        }
        if let meal = change.meal { entries[index].meal = meal }
        if let minute = change.eatenMinute { entries[index].eatenMinute = minute }
        return entries[index]
    }

    func delete(entryId: String, token _: String) async throws { entries.removeAll { $0.id == entryId } }

    func search(_ query: String, token _: String) async throws -> V1FoodSearchResults {
        let all = Self.habits.map(\.0) + [SteelFoodDemo.bream]
        return V1FoodSearchResults(own: own.filter { $0.name.localizedCaseInsensitiveContains(query) }, generic: all.filter { $0.name.localizedCaseInsensitiveContains(query) }, products: [], offUnavailable: false)
    }

    func product(barcode _: String, token _: String) async throws -> V1FoodProduct? { Self.habits[0].0 }

    func createCustomFood(_ draft: FoodCustomDraft, token _: String) async throws -> V1FoodProduct {
        let food = V1FoodProduct(id: UUID().uuidString, source: "CUSTOM", name: draft.name, kcalPer100g: draft.kcalPer100g, proteinPer100g: draft.proteinPer100g, carbsPer100g: draft.carbsPer100g, fatPer100g: draft.fatPer100g, servingGrams: draft.servingGrams)
        own.append(food)
        return food
    }

    func ownFoods(token _: String) async throws -> [V1FoodProduct] { own }
    func updateCustomFood(id: String, _: FoodCustomDraft, token _: String) async throws -> V1FoodProduct {
        guard let food = own.first(where: { $0.id == id }) else { throw SharpitAPIError.server }
        return food
    }
    func deleteCustomFood(id: String, token _: String) async throws { own.removeAll { $0.id == id } }
    func setTargets(_ targets: V1NutritionTargets, trainingDayId _: String, token _: String) async throws -> V1NutritionTargets {
        self.targets = targets
        return targets
    }
    func setSkipped(_ meal: FoodLogMeal, skipped isSkipped: Bool, trainingDayId _: String, token _: String) async throws -> [FoodLogMeal] {
        skipped = isSkipped ? skipped + [meal] : skipped.filter { $0 != meal }
        return skipped
    }
    func copy(from _: String, meal _: FoodLogMeal?, to _: String, token _: String) async throws -> [V1FoodLogEntry] { [] }
    func savedMeals(token _: String) async throws -> [V1SavedMeal] { kept }
    func saveMeal(name: String, trainingDayId _: String, meal _: FoodLogMeal, groupId _: String?, token _: String) async throws -> V1SavedMeal {
        let saved = V1SavedMeal(id: UUID().uuidString, name: name, items: [], kcal: 500, protein: 0, carbs: 0, fat: 0, health: nil)
        kept.append(saved)
        return saved
    }
    func deleteSavedMeal(id: String, token _: String) async throws { kept.removeAll { $0.id == id } }
    func logSavedMeal(id _: String, trainingDayId _: String, meal _: FoodLogMeal, token _: String) async throws -> [V1FoodLogEntry] { [] }
    func saveRecipe(id _: String?, _: FoodRecipeDraft, token _: String) async throws -> V1FoodProduct { throw SharpitAPIError.server }
    func photoQuota(token _: String) async throws -> V1MealPhotoQuota { V1MealPhotoQuota(tier: "pro", limit: 20, remaining: 20, window: "day") }

    /// At the pace of the real read: the first food after two seconds, then one every half.
    func followMeal(_ words: String, photo: Data?, ahead _: Bool, token: String, onProgress: @MainActor @Sendable (MealReadProgress) -> Void) async throws -> V1DescribedFoodList {
        let meal = try await describeMeal(words, photo: photo, token: token)
        try await Task.sleep(for: .seconds(2))
        for count in 1...meal.items.count {
            await onProgress(.foods(meal.items.prefix(count).map { V1ReadFood(name: $0.name, emoji: $0.emoji, grams: $0.grams) }))
            try await Task.sleep(for: .milliseconds(500))
        }
        return meal
    }

    func describeMeal(_: String, photo _: Data?, token _: String) async throws -> V1DescribedFoodList {
        func food(_ name: String, _ grams: Double, _ kcal: Double, _ carbs: Double, _ protein: Double, _ fat: Double, source: String = "ciqual") -> V1DescribedFood {
            V1DescribedFood(name: name, grams: grams, kcal: kcal * grams / 100, protein: protein * grams / 100, carbs: carbs * grams / 100, fat: fat * grams / 100, per100g: .init(kcal: kcal, protein: protein, carbs: carbs, fat: fat), source: source)
        }
        return V1DescribedFoodList(dishes: [
            V1DescribedDish(name: "Dorade et salade", items: [food("Dorade", 120, 102, 0, 21, 2), food("Salade de lentilles", 250, 75, 11, 5, 2)]),
            V1DescribedDish(name: "Gouda", items: [food("Gouda", 30, 347, 0, 25, 27)]), V1DescribedDish(name: "Tiramisu", items: [food("Tiramisu", 80, 280, 30, 5, 16, source: "estimate")]),
        ])
    }
}

struct SteelDemoTable: NutritionServing {
    func nutrition(trainingDayId: String, token _: String) async throws -> V1NutritionResponse {
        let past: [Double?] = [2_262, 2_370, 1_521, 2_073, nil, nil, 1_831, nil, 2_540, nil, 1_884, nil, 2_105, 1_477]
        func adherence(_ eaten: Double?) -> V1CalorieAdherence {
            guard let eaten else { return .none }
            return eaten < 2_160 ? .under : eaten > 2_640 ? .over : .onTarget
        }
        func line(_ eaten: Double, _ goal: Double) -> V1NutritionMacro { V1NutritionMacro(consumed: eaten, goal: goal, remaining: goal - eaten, pct: eaten / goal * 100) }
        return V1NutritionResponse(
            trainingDayId: trainingDayId,
            day: V1NutritionDay(calories: 1_477, protein: 72, carbohydrates: 145, fat: 66, fiber: nil, sugar: nil, complete: false, goals: V1NutritionGoals(
                calories: line(1_477, 2_400), protein: line(72, 90), carbohydrates: line(145, 300), fat: line(66, 93), exerciseCalories: 210, calorieBudget: 2_610
            ), fuelDensity: nil, meals: []),
            coachReading: .ready(.init(
                status: "FINAL", refreshing: false, verdict: .init(headline: SteelDemo.said("Tes apports en glucides sont trop faibles pour soutenir ton entraînement et ta récupération."), tone: .watch),
                findings: [.init(job: "fuel", text: SteelDemo.said("Tu en as noté 145 g sur 300, et une course t’attend demain. Tes réserves risquent de manquer."))], action: .init(text: SteelDemo.said("Ajoute une portion de féculents à ta soupe, comme du riz ou du pain, pour reconstituer tes stocks.")), flaggedEntries: [.init(meal: "lunch", entry: "Gouda", reason: "diet_conflict")]
            )),
            history: past.enumerated().map { V1NutritionHistoryDay(date: APIDate.dayString(SteelSeasonDemo.day($0 - 13)), calories: $1, goalCalories: 2_400, adherence: adherence($1)) },
            weeks: (0..<(28 + (Calendar.current.component(.weekday, from: .now) + 5) % 7 + 1)).reversed().map { back in
                .init(date: APIDate.dayString(SteelSeasonDemo.day(-back)), calories: back == 0 ? 1_477 : past[back % 14].map { $0 * (back % 5 == 0 ? 1.3 : 0.95) })
            },
            fullDays: .init(days: 12, calories: 2_356)
        )
    }
}

actor SteelDemoJournal: JournalServing, JournalAnalysesServing {
    private static let followed = [
        "late_meal", "device_in_bed", "shared_bed", "zinc", "creatine", "magnesium", "omega3", "vitamin_d", "probiotic", "multivitamin", "collagen", "protein_powder", "electrolytes",
        "hydration_quality", "added_sugar", "alcohol", "intermittent_fasting", "pain", "headache", "mobility", "cold_shower", "sun_exposure", "sexual_activity",
    ]
    /// With `-SharpitSteelStickers 23`, that many are stuck; without, a day half told.
    private var entry: V1DayJournalEntry = {
        let count = UserDefaults.standard.object(forKey: "SharpitSteelStickers").map { _ in UserDefaults.standard.integer(forKey: "SharpitSteelStickers") }
        if count == 0 { return V1DayJournalEntry(trainingDayId: "") }
        let factors: [String: JournalFactorState] = count.map { Dictionary(uniqueKeysWithValues: followed.prefix($0).map { ($0, .yes) }) }
            ?? ["device_in_bed": .yes, "shared_bed": .yes, "late_meal": .no, "creatine": .yes, "magnesium": .yes, "zinc": .yes, "omega3": .yes, "added_sugar": .yes, "hydration_quality": .yes, "intermittent_fasting": .yes, "cold_shower": .yes]
        return V1DayJournalEntry(trainingDayId: "", factors: factors, moodLabel: String(localized: "Bien"), hydrationMl: 1_500, caffeineMg: 80, drivingMinutes: 300)
    }()
    private var prefs = JournalPrefs(raw: ["version": .number(2), "enabled": .object(Dictionary(uniqueKeysWithValues: (followed + [
        "metric_hydration", "metric_caffeine", "metric_driving", "metric_mood", "steps_10k", "sleep_target", "cardio_20", "stress_ok", "body_battery_ok", "diet_dairy_free",
    ]).map { ($0, JSONValue.bool(true)) }))])

    func dayJournal(trainingDayId: String, token _: String) async throws -> V1DayJournalEntry {
        entry.trainingDayId = trainingDayId
        return entry
    }
    func saveDayJournal(_ entry: V1DayJournalEntry, token _: String) async throws -> V1DayJournalEntry {
        self.entry = entry
        return entry
    }
    func journalDaySignals(trainingDayId: String, token _: String) async throws -> V1JournalDaySignals {
        V1JournalDaySignals(trainingDayId: trainingDayId, checklist: [
            .init(id: "steps_10k", label: "Pas", status: .done, detail: "12 207 / 10 000"), .init(id: "sleep_target", label: "Sommeil", status: .done, detail: "8 h 07 / ≥ 7 h"), .init(id: "cardio_20", label: "Cardio", status: .done, detail: "41 min / ≥ 20 min"),
            .init(id: "stress_ok", label: "Stress", status: .done, detail: "26 / 40"), .init(id: "body_battery_ok", label: "Body Battery", status: .missed, detail: "24 / 50"), .init(id: "hydration_sync", label: "Hydratation (sync)", status: .unavailable, detail: "Données absentes"),
        ])
    }
    func journalPrefs(token _: String) async throws -> (prefs: JournalPrefs, isPro: Bool) { (prefs, true) }
    func saveJournalPrefs(_ prefs: JournalPrefs, token _: String) async throws -> (prefs: JournalPrefs, isPro: Bool) {
        self.prefs = prefs
        return (prefs, true)
    }
    /// Nothing sure but one lead; with `-SharpitSteelSure YES`, an effect that holds.
    func journalAnalyses(token _: String) async throws -> V1JournalAnalyses {
        let isSure = UserDefaults.standard.bool(forKey: "SharpitSteelSure")
        func contrast(_ id: String, _ label: String, _ outcome: V1JournalAnalysesDomain.Outcome, _ with: Int, _ without: Int, _ nYes: Int, _ nNo: Int, companions: Int = 0, sure: Bool = false, lead: Bool = false) -> V1JournalContrast {
            func days(_ count: Int, _ middle: Int, _ seed: Int) -> [Double] { (0..<count).map { Double(middle) + SteelBodyDemo.wave($0 * 3 + seed, outcome == .sleepMinutes ? 70 : 24).rounded() } }
            return V1JournalContrast(factorId: id, label: SteelDemo.said(label), companions: companions, outcome: outcome, delta: with - without, with: with, without: without, withDays: days(nYes, with, 1), withoutDays: days(nNo, without, 5), isSure: sure, isLead: lead)
        }
        func named(_ id: String, _ label: String) -> V1JournalHabits.Named { .init(factorId: id, label: SteelDemo.said(label)) }
        let habits = V1JournalHabits(compared: 19, contrasts: [
            contrast("magnesium", "Magnésium, Zinc et Créatine", .recoveryScore, 68, 53, 50, 9, companions: 2, lead: !isSure), contrast("added_sugar", "Sucre ajouté", .recoveryScore, 69, 58, 59, 12),
            contrast("electrolytes", "Électrolytes", .recoveryScore, 74, 64, 10, 47), contrast("mobility", "Mobilité", .recoveryScore, 69, 61, 25, 43), contrast("cold_shower", "Douche froide", .recoveryScore, 60, 68, 24, 40),
            contrast("late_meal", "Repas tardif", .recoveryScore, 54, isSure ? 68 : 63, 14, 43, sure: isSure), contrast("intermittent_fasting", "Jeûne", .recoveryScore, 60, 71, 48, 25),
            contrast("magnesium", "Magnésium, Zinc et Créatine", .sleepMinutes, 444, 406, 50, 9, companions: 2), contrast("multivitamin", "Multivitamines", .sleepMinutes, 433, 455, 42, 31),
        ], flat: [named("device_in_bed", "Écran au lit"), named("shared_bed", "Lit partagé"), named("probiotic", "Probiotique"), named("omega3", "Oméga-3"), named("collagen", "Collagène"), named("vitamin_d", "Vitamine D")],
        uncompared: [.init(factorId: "hydration_quality", label: SteelDemo.said("Bonne hydratation"), nYes: 73, nNo: 2), .init(factorId: "alcohol", label: SteelDemo.said("Alcool"), nYes: 3, nNo: 52)])
        return V1JournalAnalyses(minDays: 7, daysWithSignal: 90, daysInSpan: 114, reading: V1JournalAnalysesReading(headline: "", verdict: "", summary: "", actionHint: "", strengths: []), habits: habits)
    }
}
#endif
