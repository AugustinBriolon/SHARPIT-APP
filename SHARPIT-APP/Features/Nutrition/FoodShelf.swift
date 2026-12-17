import Foundation

/// The foods the athlete already uses, kept on the iPhone so a meal can be logged without a
/// network (`docs/adr/0075`): the recent foods, their own foods and their saved meals, as the
/// server last answered them. Searching offline looks through them; a food picked from them is
/// logged like any other, and the outbox sends it once the network is back.
nonisolated struct FoodShelf: Sendable {
    nonisolated enum Part: String, Sendable {
        case recent
        case ownFoods = "own-foods"
        case savedMeals = "saved-meals"
    }

    /// Enough for a fortnight of meals, few enough to search on every keystroke.
    static let recentLimit = 80

    let disk: ActivityDiskCache

    static let shared = FoodShelf(disk: .shared)

    func read<Value: Decodable>(_ type: Value.Type, _ part: Part) -> Value? {
        guard let stored = disk.read(.foodShelf, id: part.rawValue) else { return nil }
        return try? JSONDecoder().decode(type, from: stored.data)
    }

    func write(_ value: some Encodable, _ part: Part) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        disk.write(data, .foodShelf, id: part.rawValue)
    }

    var recent: [V1FoodLogRecentFood] { read([V1FoodLogRecentFood].self, .recent) ?? [] }

    /// The day's recent foods put in front of the ones kept, each food once.
    func remember(_ recent: [V1FoodLogRecentFood]) {
        guard !recent.isEmpty else { return }
        write(Self.merged(recent, over: self.recent), .recent)
    }

    static func merged(_ newer: [V1FoodLogRecentFood], over older: [V1FoodLogRecentFood]) -> [V1FoodLogRecentFood] {
        var seen = Set<String>()
        return (newer + older).filter { seen.insert($0.product.id).inserted }.prefix(recentLimit).map { $0 }
    }

    /// What a search finds without the server: the kept foods whose name or brand holds every
    /// word typed, accents and case aside.
    func search(_ query: String) -> V1FoodSearchResults {
        Self.search(
            query,
            recent: recent,
            own: read([V1FoodProduct].self, .ownFoods) ?? [],
            savedMeals: read([V1SavedMeal].self, .savedMeals) ?? []
        )
    }

    static func search(
        _ query: String, recent: [V1FoodLogRecentFood], own: [V1FoodProduct], savedMeals: [V1SavedMeal]
    ) -> V1FoodSearchResults {
        let words = fold(query).split(separator: " ").map(String.init)
        let matches = { (product: V1FoodProduct) in
            let text = fold([product.name, product.brand ?? ""].joined(separator: " "))
            return !words.isEmpty && words.allSatisfy(text.contains)
        }
        let ownIds = Set(own.map(\.id))
        let mealFoods = savedMeals.flatMap(\.items).compactMap(V1FoodProduct.init(savedItem:))
        var seen = ownIds
        let eaten = (recent.map { ($0.product, $0.lastGrams) } + mealFoods.map { ($0, $0.servingGrams ?? 100) })
            .filter { matches($0.0) && seen.insert($0.0.id).inserted }
            .map { V1FoodEatenFood(product: $0.0, timesEaten: 0, lastGrams: $0.1) }
        return V1FoodSearchResults(eaten: eaten, own: own.filter(matches), products: [], offUnavailable: false)
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

nonisolated extension V1FoodProduct {
    /// A food logged before, rebuilt from its portion: the server only needs its id and the
    /// grams, the per-100 g figures are for the row shown until it answers.
    init?(savedItem item: V1SavedMealItem) {
        guard let id = item.productId, item.grams > 0 else { return nil }
        let per100 = { (value: Double) in value / item.grams * 100 }
        self.init(
            id: id, source: "KEPT", barcode: nil, name: item.name, brand: item.brand,
            kcalPer100g: per100(item.kcal), proteinPer100g: per100(item.protein),
            carbsPer100g: per100(item.carbs), fatPer100g: per100(item.fat),
            fiberPer100g: item.fiber.map(per100), sugarPer100g: item.sugar.map(per100),
            servingGrams: item.grams, servingLabel: nil
        )
    }

    /// The same, from an entry of a day kept on the iPhone.
    init?(entry: V1FoodLogEntry) {
        self.init(savedItem: V1SavedMealItem(
            productId: entry.productId, name: entry.name, brand: entry.brand, grams: entry.grams,
            kcal: entry.kcal, protein: entry.protein, carbs: entry.carbs, fat: entry.fat,
            fiber: entry.fiber, sugar: entry.sugar
        ))
    }
}
