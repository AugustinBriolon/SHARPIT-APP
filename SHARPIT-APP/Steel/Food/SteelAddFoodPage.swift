import SwiftUI

/// What was eaten: searched, or taken from what is usual in one touch.
struct SteelAddFoodPage: View {
    let store: SteelFoodStore

    @State private var meal: FoodLogMeal
    @State private var query = ""
    @State private var shelf = Shelf.habits
    @State private var leaf: Leaf?
    /// What was put in since the page opened, said at its head.
    @State private var added: [String] = []
    @State private var dictation = CoachDictation()
    @State private var deleting: V1SavedMeal?
    @State private var discarding: V1FoodProduct?
    @FocusState private var isSearchFocused: Bool
    @Environment(\.dismiss) private var dismiss

    enum Shelf: CaseIterable { case habits, meals, own

        var name: String {
            switch self {
            case .habits: String(localized: "tes habitudes")
            case .meals: String(localized: "tes repas")
            case .own: String(localized: "tes aliments")
            }
        }
    }

    enum Leaf: Hashable, Identifiable {
        case portion(V1FoodProduct), edit(V1FoodProduct)
        case scan, tell, create, recipe
        case photo(PhotoSource)

        var id: Self { self }
    }

    init(store: SteelFoodStore, meal: FoodLogMeal) {
        (self.store) = (store)
        _meal = State(initialValue: meal)
    }

    private var isSearching: Bool { FoodSearchStore.isSearchable(query) }

    var body: some View {
        SteelLeaf(small: TrainingDayId.displayName(store.dayId)) {
            SteelWordFlow {
                SteelSentence(String(localized: "Qu’as-tu mangé"), size: 26)
                GlassMenu(SteelFoodWords.within(meal) + " ?", choices: mealChoices)
            }
            .padding(.top, SharpitSpacing.xs)
            field.padding(.top, SharpitSpacing.sm)
            if !added.isEmpty {
                Text("Ajouté : \(added.formatted(.list(type: .and).locale(AppLanguage.locale)))").font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm).transition(.opacity)
            }
            if isSearching { found.padding(.top, SharpitSpacing.md) } else {
                ways.padding(.top, SharpitSpacing.lg)
                SteelAsk(lead: String(localized: "Parmi"), word: shelf.name + ".", choices: Shelf.allCases.map { option in
                    SteelChoice(title: option.name.capitalizedFirst, isChosen: option == shelf) { withAnimation(.smooth) { shelf = option } }
                }, size: 22)
                .padding(.top, SharpitSpacing.lg)
                usual.padding(.top, SharpitSpacing.xs)
            }
        }
        .toolbar {
            if store.log.section(meal).entries.isEmpty { ToolbarItem(placement: .topBarTrailing) { SteelMore(choices: instead) } }
        }
        .steelPush(item: $leaf) { page($0) }
        .confirmationDialog("Supprimer cet aliment ?", isPresented: Binding(get: { discarding != nil }, set: { if !$0 { discarding = nil } }), titleVisibility: .visible, presenting: discarding) { food in
            Button("Supprimer", role: .destructive) { Task { await store.discard(food) } }
        } message: { _ in
            Text("Les jours où tu l’as mangé ne changent pas.")
        }
        .confirmationDialog("Supprimer ce repas gardé ?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { saved in
            Button("Supprimer", role: .destructive) { Task { await store.kept.delete(saved) } }
        } message: { _ in
            Text("Les jours où tu l’as mangé ne changent pas.")
        }
        .onChange(of: query) { _, text in store.search.setQuery(text) }
        .onDisappear {
            if dictation.isListening { dictation.stop() }
            store.search.setQuery("")
        }
        .task {
            async let own: Void = store.own.load()
            async let kept: Void = store.kept.load()
            async let photos: Void = store.allowance.load()
            _ = await (own, kept, photos)
        }
    }

    private var mealChoices: [SteelChoice] {
        FoodLogMeal.allCases.map { option in
            SteelChoice(title: SteelFoodWords.meal(option), symbol: SteelFoodWords.symbol(of: option), isChosen: option == meal) { withAnimation(.snappy) { meal = option } }
        }
    }

    /// What answers an empty meal without a food: each leaves nothing to do here.
    private var instead: [SteelChoice] {
        store.emptyMealChoices(meal).map { choice in
            var choice = choice
            let act = choice.action
            choice.action = {
                act()
                dismiss()
            }
            return choice
        }
    }

    // MARK: - Searching

    private var field: some View {
        HStack(spacing: 11) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
            TextField("Chercher un aliment", text: $query, prompt: Text("Un aliment, un plat, une marque").foregroundStyle(SteelColor.prompt))
                .font(SteelType.label).focused($isSearchFocused).submitLabel(.search).autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("Effacer")
            } else {
                Button { listen() } label: {
                    Image(systemName: dictation.isListening ? "stop.fill" : "mic").font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel(dictation.isListening ? "Arrêter la dictée" : "Dicter")
            }
        }
        .padding(.leading, 18).padding(.trailing, 6)
        .frame(minHeight: 54)
        .steelTile()
    }

    private func listen() {
        if dictation.isListening { dictation.stop() } else { Task { await dictation.start(typed: query) { query = $0 } } }
    }

    @ViewBuilder
    private var found: some View {
        if let results = store.search.results {
            let foods: [(product: V1FoodProduct, grams: Double, times: Int)] = results.eaten.map { ($0.product, $0.lastGrams, $0.timesEaten) }
                + (results.own + results.generic + results.products).map { ($0, store.usualGrams(of: $0), 0) }
            if foods.isEmpty {
                if store.search.isSearching { SteelFoodWait() } else { Text("Je ne connais pas cet aliment.").font(SteelType.label).foregroundStyle(SharpitColor.slate) }
            }
            VStack(spacing: 4) { ForEach(foods, id: \.product.id) { row($0.product, grams: $0.grams, times: $0.times) } }
            if store.search.isOffline { Text("Hors ligne : seulement ce que tu as déjà mangé.").font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm) }
            // Their licences ask for these names wherever their foods are listed.
            if let source = V1FoodProduct.attribution(for: foods.map(\.product)) { Text(source.replacingOccurrences(of: " · ", with: ", ")).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } else if let failure = store.search.failure, !store.search.isSearching {
            Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate)
        } else {
            SteelFoodWait()
        }
        SteelSoftButton(String(localized: "Créer « \(query.trimmingCharacters(in: .whitespaces)) »"), symbol: "plus") { leaf = .create }.padding(.top, SharpitSpacing.md)
    }

    // MARK: - Ways

    private var ways: some View {
        HStack(alignment: .top, spacing: 0) {
            SteelFoodWay(name: String(localized: "Photo"), symbol: "camera.fill", choices: [
                SteelChoice(title: String(localized: "Prendre une photo"), symbol: "camera") { leaf = .photo(.camera) },
                SteelChoice(title: String(localized: "Choisir dans mes photos"), symbol: "photo.on.rectangle") { leaf = .photo(.library) },
            ])
            if BarcodeScannerView.isSupported { SteelFoodWay(name: String(localized: "Scanner"), symbol: "barcode.viewfinder") { leaf = .scan } }
            SteelFoodWay(name: String(localized: "Décrire"), symbol: "text.bubble.fill") { leaf = .tell }
            SteelFoodWay(name: String(localized: "Créer"), symbol: "plus", choices: [
                SteelChoice(title: String(localized: "Un aliment"), effect: String(localized: "D’après son étiquette"), symbol: "carrot") { leaf = .create },
                SteelChoice(title: String(localized: "Une recette"), effect: String(localized: "Avec ses ingrédients"), symbol: "book.closed") { leaf = .recipe },
            ])
        }
        .padding(.horizontal, -8)
    }

    // MARK: - What is usual

    @ViewBuilder
    private var usual: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch shelf {
            case .habits:
                if store.log.recent.isEmpty { empty(String(localized: "Ce que tu manges souvent viendra ici.")) }
                ForEach(store.log.recent.prefix(20), id: \.product.id) { row($0.product, grams: $0.lastGrams) }
            case .meals:
                if store.kept.meals.isEmpty { empty(String(localized: "Garde un repas : il sera ici, à remettre en un geste.")) }
                ForEach(store.kept.meals) { saved in
                    SteelFoodRow(name: saved.name, note: NutritionReadout.mealLine(saved.items.map(\.name))) {
                        HStack(spacing: 10) {
                            SteelEnergy(kcal: saved.kcal)
                            SteelPlus(name: saved.name) {
                                Task { await store.log.logSavedMeal(saved, into: meal) }
                                say(saved.name)
                            }
                        }
                    }
                    .contextMenu { SharpitDeleteMenuButton { deleting = saved } }
                    .accessibilityAction(named: "Supprimer") { deleting = saved }
                }
            case .own:
                if store.own.foods.isEmpty { empty(String(localized: "Les aliments et les recettes que tu crées viendront ici.")) }
                ForEach(store.own.foods) { food in
                    row(food, grams: store.usualGrams(of: food))
                        .contextMenu {
                            SteelHeldChoices(choices: [
                                SteelChoice(title: String(localized: "Modifier"), symbol: "pencil") { leaf = .edit(food) },
                                SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { discarding = food },
                            ])
                        }
                        .accessibilityAction(named: "Modifier") { leaf = .edit(food) }
                        .accessibilityAction(named: "Supprimer") { discarding = food }
                }
            }
            if let failure = store.own.failure ?? store.kept.failure { Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
        }
    }

    private func empty(_ words: String) -> some View { Text(words).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.vertical, 8) }

    /// Touched, it opens on its portion; its « + » puts in the usual one, unless the food breaks the athlete's diet.
    private func row(_ product: V1FoodProduct, grams: Double, times: Int = 0) -> some View {
        let fits = SteelFoodWords.conflict(product.health) == nil
        return SteelFoodRow(name: product.name, note: SteelFoodWords.detail(of: product, grams: grams, times: times)) {
            SteelPlus(name: product.name, adds: fits) {
                guard fits else {
                    leaf = .portion(product)
                    return
                }
                store.add(product, grams: grams, to: meal)
                say(product.name)
            }
        }
        .onTapGesture { leaf = .portion(product) }
        .accessibilityAction(named: "Choisir la portion") { leaf = .portion(product) }
    }

    private func say(_ name: String) { withAnimation(.smooth) { added.append(name) } }

    @ViewBuilder
    private func page(_ leaf: Leaf) -> some View {
        switch leaf {
        case .portion(let product): SteelPortionPage(store: store, subject: .product(product), meal: meal, onAdded: say)
        case .edit(let food):
            if food.isRecipe { SteelRecipePage(store: store, recipe: food) } else { SteelOwnFoodPage(store: store, food: food, name: "", meal: meal) }
        case .scan: SteelScanPage(store: store, meal: meal, onAdded: say)
        case .tell: SteelTellPage(store: store, meal: meal, onAdded: say)
        case .photo(let source): SteelTellPage(store: store, meal: meal, source: source, onAdded: say)
        case .create: SteelOwnFoodPage(store: store, food: nil, name: query, meal: meal, onAdded: say)
        case .recipe: SteelRecipePage(store: store, recipe: nil)
        }
    }
}
