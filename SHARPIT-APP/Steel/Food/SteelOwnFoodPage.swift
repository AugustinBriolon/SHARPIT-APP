import SwiftUI

/// A food of the athlete's own, told from its label: 100 g of it, and what they hold.
struct SteelOwnFoodPage: View {
    let store: SteelFoodStore
    /// Nil for a new one.
    let food: V1FoodProduct?
    /// The meal a new food goes into; nil only makes it.
    let meal: FoodLogMeal?
    var onAdded: (String) -> Void = { _ in }

    /// A label's figure, typed as it is printed.
    private enum Field: Hashable, CaseIterable { case name, kcal, carbs, protein, fat, serving, fiber, sugar, salt, saturated }

    @State private var texts: [Field: String]
    @State private var editing: Field?
    @State private var isDetailed = false
    @State private var failure: String?
    @State private var isSaving = false
    @State private var made: V1FoodProduct?
    @Environment(\.dismiss) private var dismiss

    init(store: SteelFoodStore, food: V1FoodProduct?, name: String, meal: FoodLogMeal?, onAdded: @escaping (String) -> Void = { _ in }) {
        (self.store, self.food, self.meal, self.onAdded) = (store, food, meal, onAdded)
        _texts = State(initialValue: food.map(Self.texts(of:)) ?? [.name: name.trimmingCharacters(in: .whitespacesAndNewlines)])
    }

    private static func texts(of food: V1FoodProduct) -> [Field: String] {
        let figures: [Field: Double?] = [
            .kcal: food.kcalPer100g, .carbs: food.carbsPer100g, .protein: food.proteinPer100g, .fat: food.fatPer100g, .serving: food.servingGrams,
            .fiber: food.fiberPer100g, .sugar: food.sugarPer100g, .salt: food.saltPer100g, .saturated: food.saturatedFatPer100g,
        ]
        var texts = figures.compactMapValues { $0.map(FoodPortion.editableFigure) }
        texts[.name] = food.name
        return texts
    }

    var body: some View {
        SteelLeaf(small: food == nil ? String(localized: "Créer un aliment") : String(localized: "Changer un aliment")) {
            SteelWordFlow {
                SteelSentence(String(localized: "100 g de"), size: 26)
                word(.name, text(.name) ?? String(localized: "quoi ?"))
                SteelSentence(String(localized: "font"), size: 26)
                word(.kcal, text(.kcal).map { "\($0) kcal," } ?? String(localized: "combien de kcal ?"))
                word(.carbs, (text(.carbs) ?? "0") + " g " + SteelMacros.Kind.carbs.of + ",")
                word(.protein, (text(.protein) ?? "0") + " g " + SteelMacros.Kind.protein.of)
                SteelSentence(String(localized: "et"), size: 26)
                word(.fat, (text(.fat) ?? "0") + " g " + SteelMacros.Kind.fat.of + ".")
            }
            .padding(.top, SharpitSpacing.xs)
            SteelWordFlow {
                SteelSentence(String(localized: "Une part fait"), size: 26)
                word(.serving, text(.serving).map { "\($0) g." } ?? String(localized: "combien ?"))
            }
            .padding(.top, SharpitSpacing.md)
            if isDetailed {
                VStack(spacing: 0) {
                    detail(.fiber, String(localized: "Fibres"))
                    detail(.sugar, String(localized: "Sucres"))
                    detail(.salt, String(localized: "Sel"))
                    detail(.saturated, String(localized: "Gras saturés"))
                }
                .padding(.top, SharpitSpacing.md)
            } else {
                GlassWord(String(localized: "Plus de détails"), size: 16) { withAnimation(.smooth) { isDetailed = true } }.padding(.top, SharpitSpacing.md)
            }
            if let problem = failure ?? problem { Text(problem).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.md) }
            if let food { Text("Ce que tu as déjà noté avec « \(food.name) » ne change pas.").font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } action: {
            Button("Garder") { save() }.buttonStyle(.steelTempered).disabled(draft == nil || isSaving)
        }
        .steelSheet(item: $made, onDismiss: { dismiss() }) { product in
            if let meal { SteelPortionPage(store: store, subject: .product(product), meal: meal, onAdded: onAdded) }
        }
    }

    private func text(_ field: Field) -> String? { texts[field].flatMap { $0.isEmpty ? nil : $0 } }

    private func detail(_ field: Field, _ name: String) -> some View {
        SteelItem(name: name) { word(field, text(field).map { "\($0) g" } ?? String(localized: "combien ?"), size: 16).accessibilityLabel(name).accessibilityValue(text(field).map { "\($0) g" } ?? "") }
    }

    private func word(_ field: Field, _ words: String, size: CGFloat = 26) -> some View {
        GlassWord(words, size: size) { editing = field }
            .steelPopover(isPresented: Binding(get: { editing == field }, set: { if !$0, editing == field { editing = nil } }), width: field == .name ? 300 : 220) {
                SteelTextPanel(prompt: prompt(field), text: Binding(get: { texts[field] ?? "" }, set: { texts[field] = String($0.prefix(120)) }), keyboard: field == .name ? .default : .decimalPad)
            }
    }

    private func prompt(_ field: Field) -> String {
        switch field {
        case .name: String(localized: "Son nom")
        case .kcal: "kcal"
        default: "g"
        }
    }

    private var figures: [Double?] {
        [Field.kcal, .carbs, .protein, .fat].map { field in text(field).map { FoodLogForm.amount($0, in: 0...(field == .kcal ? 900 : 100)) } ?? (field == .kcal ? nil : 0) }
    }

    /// A figure the label may leave out. Left as it opened, the food's own is kept: the field shows one decimal of it.
    private func kept(_ field: Field, _ original: Double?) -> Double? {
        text(field) == original.map(FoodPortion.editableFigure) ? original : text(field).flatMap { FoodLogForm.amount($0, in: 0...100) }
    }

    private var problem: String? {
        if let problem = Self.problem(texts[.name] ?? "", figures) { return problem }
        let isRead = [Field.fiber, .sugar, .salt, .saturated].allSatisfy { FoodLogForm.optionalAmount(texts[$0] ?? "", in: 0...100) != nil }
        return isRead ? nil : String(localized: "Une valeur n’est pas possible pour 100 g.")
    }

    /// What no label could say, before it is kept.
    static func problem(_ name: String, _ figures: [Double?]) -> String? {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty, figures[0] != nil else { return nil }
        if figures.contains(where: { $0 == nil }) { return String(localized: "Une valeur n’est pas possible pour 100 g.") }
        if figures[1...].compactMap(\.self).reduce(0, +) > 100.5 { return String(localized: "Les trois parts dépassent 100 g : relis l’étiquette.") }
        return nil
    }

    private var draft: FoodCustomDraft? {
        guard let name = text(.name)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty, problem == nil, let kcal = figures[0] else { return nil }
        return FoodCustomDraft(
            name: name, brand: food?.brand, kcalPer100g: kcal, proteinPer100g: figures[2] ?? 0, carbsPer100g: figures[1] ?? 0, fatPer100g: figures[3] ?? 0,
            fiberPer100g: kept(.fiber, food?.fiberPer100g), sugarPer100g: kept(.sugar, food?.sugarPer100g),
            saltPer100g: kept(.salt, food?.saltPer100g), saturatedFatPer100g: kept(.saturated, food?.saturatedFatPer100g),
            servingGrams: text(.serving).flatMap(FoodLogForm.grams)
        )
    }

    private func save() {
        guard let draft else { return }
        if let food {
            store.log.productChanged(store.own.update(food, with: draft))
            return dismiss()
        }
        (isSaving, failure) = (true, nil)
        Task {
            defer { isSaving = false }
            do {
                let product = try await SharpitRetry.run { try await store.log.client.createCustomFood(draft, token: try await store.log.tokenProvider()) }
                store.own.add(product)
                if meal == nil { dismiss() } else { made = product }
            } catch {
                failure = FoodLogStore.failureMessage(error, action: String(localized: "Aliment non créé"))
            }
        }
    }
}

/// A dish made of other foods: its ingredients weighed raw, and how many it feeds.
struct SteelRecipePage: View {
    let store: SteelFoodStore
    let recipe: V1FoodProduct?

    @State private var builder: FoodRecipeBuilder
    @State private var isNaming = false
    @State private var isServing = false
    @State private var isCooking = false
    @State private var isPicking = false
    @State private var weighing: String?
    @State private var grams = 100
    @State private var servings = 4
    @State private var cooked = 0
    @State private var isSaving = false
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    init(store: SteelFoodStore, recipe: V1FoodProduct?) {
        (self.store, self.recipe) = (store, recipe)
        var builder = FoodRecipeBuilder(recipe: recipe)
        if builder.servingsText.isEmpty { builder.servingsText = "4" }
        _builder = State(initialValue: builder)
        _servings = State(initialValue: builder.servings ?? 4)
    }

    var body: some View {
        let label = builder.label, part = label?.servingGrams ?? 100
        SteelLeaf(small: String(localized: "Une recette")) {
            HStack(spacing: 18) {
                SteelDish(builder.name.isEmpty ? "—" : builder.name, side: 96)
                VStack(alignment: .leading, spacing: 4) {
                    GlassWord(builder.name.isEmpty ? String(localized: "Son nom ?") : builder.name, size: 19) { isNaming = true }
                        .steelPopover(isPresented: $isNaming) { SteelTextPanel(prompt: String(localized: "Dhal de lentilles"), text: $builder.name) }
                    if let label { Text("\(SteelFoodWords.kcal(label.kcalPer100g * part / 100)) kcal la part").font(SteelType.label).foregroundStyle(SharpitColor.slate) }
                }
            }
            .padding(.top, SharpitSpacing.md)
            if let label {
                SteelMacroTrack(macros: SteelMacros(kcal: 0, carbs: label.carbsPer100g * part / 100, protein: label.proteinPer100g * part / 100, fat: label.fatPer100g * part / 100)).padding(.top, SharpitSpacing.lg)
            }
            SteelWordFlow {
                SteelSentence(String(localized: "Pour"), size: 26)
                GlassWord(servings == 1 ? String(localized: "1 part,") : String(localized: "\(servings) parts,")) { isServing = true }
                    .steelRule(String(localized: "Le nombre de parts"), value: $servings, in: 1...FoodRecipeBuilder.maximumServings, isPresented: $isServing)
                GlassWord(builder.cookedGrams.map { String(localized: "\(SteelFoodWords.grams($0)) cuits.") } ?? String(localized: "poids cuit ?")) {
                    cooked = Int((builder.cookedGrams ?? label?.totalGrams ?? 500).rounded()) / 10
                    isCooking = true
                }
                .steelRule(String(localized: "Le poids du plat une fois cuit"), value: $cooked, in: 1...500, unit: .tens, isPresented: $isCooking)
            }
            .padding(.top, SharpitSpacing.lg)
            ingredients.padding(.top, SharpitSpacing.md)
            if let failure { Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } action: {
            Button("Garder") { save() }.buttonStyle(.steelTempered).disabled(builder.draft == nil || isSaving)
        }
        .onChange(of: servings) { _, count in builder.servingsText = "\(count)" }
        .onChange(of: cooked) { _, tens in if isCooking { builder.cookedGramsText = "\(tens * 10)" } }
        .steelSheet(isPresented: $isPicking) {
            SteelIngredientPage(store: store) { builder.add($0) }
        }
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(builder.lines) { line in
                let weight = Double(line.gramsText.replacingOccurrences(of: ",", with: ".")) ?? 0
                Button {
                    grams = Int(weight.rounded())
                    weighing = line.id
                } label: { SteelFoodRow(line.ingredient.name, note: "\(line.gramsText) g", kcal: line.ingredient.kcalPer100g * weight / 100) }
                    .buttonStyle(.plain)
                    .steelPopover(isPresented: Binding(get: { weighing == line.id }, set: { if !$0, weighing == line.id { weighing = nil } }), width: 330) {
                        VStack(spacing: 0) {
                            SteelGramsPanel(grams: $grams)
                            Button(role: .destructive) {
                                weighing = nil
                                withAnimation(.smooth) { builder.remove(line.id) }
                            } label: {
                                SharpitDeleteLabel(title: String(localized: "Retirer")).font(SteelType.label).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                            }
                            .buttonStyle(.plain).padding(.bottom, 8)
                        }
                        .onChange(of: grams) { _, value in if let index = builder.lines.firstIndex(where: { $0.id == line.id }) { builder.lines[index].gramsText = "\(value)" } }
                    }
            }
            Button { isPicking = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).frame(width: 50, height: 50).steelGlass(in: .circle)
                    Text("Un ingrédient").font(SteelType.row).tracking(-0.4)
                }
                .frame(minHeight: 60).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private func save() {
        guard let draft = builder.draft else { return }
        (isSaving, failure) = (true, nil)
        Task {
            defer { isSaving = false }
            do {
                let stored = try await store.own.saveRecipe(id: recipe?.id, draft)
                store.log.productChanged(stored)
                dismiss()
            } catch {
                failure = FoodLogStore.failureMessage(error, action: String(localized: "Recette non gardée"))
            }
        }
    }
}

/// A food picked for a recipe: a search, nothing else.
struct SteelIngredientPage: View {
    let store: SteelFoodStore
    let pick: (V1FoodProduct) -> Void

    @State private var query = ""
    @State private var search: FoodSearchStore
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(store: SteelFoodStore, pick: @escaping (V1FoodProduct) -> Void) {
        (self.store, self.pick) = (store, pick)
        // Its own search: the page under this one keeps its results.
        _search = State(initialValue: FoodSearchStore(client: store.log.client, tokenProvider: store.log.tokenProvider, shelf: .shared))
    }

    var body: some View {
        let results = search.results
        let foods = results.map { $0.eaten.map(\.product) + $0.own + $0.generic + $0.products } ?? store.log.recent.map(\.product)
        SteelLeaf(small: String(localized: "Un ingrédient")) {
            HStack(spacing: 11) {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
                TextField("Chercher un aliment", text: $query, prompt: Text("Lentilles, lait de coco").foregroundStyle(SteelColor.prompt))
                    .font(SteelType.label).focused($isFocused).autocorrectionDisabled()
            }
            .padding(.horizontal, 18).frame(minHeight: 54)
            .steelGlass()
            .padding(.top, SharpitSpacing.md)
            VStack(spacing: 4) {
                if results == nil, search.isSearching {
                    SteelFoodWait()
                } else {
                    // A recipe is made of foods, never of another recipe.
                    ForEach(foods.filter { !$0.isRecipe }) { product in
                        Button {
                            pick(product)
                            dismiss()
                        } label: { SteelFoodRow(name: product.name, note: "\(SteelFoodWords.kcal(product.kcalPer100g)) kcal, 100 g") { EmptyView() } }
                            .buttonStyle(.plain)
                    }
                }
            }
            .padding(.top, SharpitSpacing.md)
            if let failure = search.failure, !search.isSearching { Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
            if let source = V1FoodProduct.attribution(for: foods) { Text(source.replacingOccurrences(of: " · ", with: ", ")).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        }
        .onChange(of: query) { _, text in search.setQuery(text) }
        .onAppear { isFocused = true }
    }
}
