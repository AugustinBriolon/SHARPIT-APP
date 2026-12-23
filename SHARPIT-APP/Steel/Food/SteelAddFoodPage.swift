import SwiftUI

/// What was eaten: searched, or taken from what is usual in one touch.
struct SteelAddFoodPage: View {
    let store: SteelFoodStore
    let back: String

    @State private var meal: FoodLogMeal
    @State private var query = ""
    @State private var shelf = Shelf.habits
    @State private var leaf: Leaf?
    /// What was put in since the page opened, said at its head.
    @State private var added: [String] = []
    @State private var dictation = CoachDictation()
    @State private var deleting: V1SavedMeal?
    @FocusState private var isSearchFocused: Bool
    @Namespace private var doors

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
        case portion(V1FoodProduct)
        case scan, tell, create, recipe
        case photo(PhotoSource)

        var id: Self { self }
    }

    init(store: SteelFoodStore, meal: FoodLogMeal, back: String) {
        (self.store, self.back) = (store, back)
        _meal = State(initialValue: meal)
    }

    private var isSearching: Bool { FoodSearchStore.isSearchable(query) }

    var body: some View {
        SteelLeaf(small: TrainingDayId.displayName(store.dayId), back: back) {
            SteelWordFlow {
                SteelSentence(String(localized: "Qu’as-tu mangé"), size: 26)
                GlassMenu(Self.at(meal) + " ?", choices: FoodLogMeal.allCases.map { option in
                    SteelChoice(title: SteelFoodWords.meal(option), isChosen: option == meal) { withAnimation(.snappy) { meal = option } }
                })
            }
            .padding(.top, 8)
            field.padding(.top, 12)
            if !added.isEmpty {
                Text("Ajouté : \(added.formatted(.list(type: .and).locale(AppLanguage.locale)))").font(SteelType.note).opacity(0.82).padding(.top, 12).transition(.opacity)
            }
            if isSearching { found.padding(.top, 18) } else {
                ways.padding(.top, 22)
                SteelAsk(lead: String(localized: "Parmi"), word: shelf.name + ".", choices: Shelf.allCases.map { option in
                    SteelChoice(title: option.name.capitalizedFirst, isChosen: option == shelf) { withAnimation(.smooth) { shelf = option } }
                }, size: 22)
                .padding(.top, 24)
                usual.padding(.top, 8)
            }
        }
        .fullScreenCover(item: $leaf) { page($0).navigationTransition(.zoom(sourceID: $0, in: doors)) }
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

    /// « au dîner »
    private static func at(_ meal: FoodLogMeal) -> String { String(SteelFoodWords.at(meal).dropLast()).lowercasedFirst }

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
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func listen() {
        if dictation.isListening { dictation.stop() } else { Task { await dictation.start(typed: query) { query = $0 } } }
    }

    @ViewBuilder
    private var found: some View {
        if let results = store.search.results {
            let foods: [(product: V1FoodProduct, grams: Double)] = results.eaten.map { ($0.product, $0.lastGrams) }
                + (results.own + results.generic + results.products).map { ($0, store.usualGrams(of: $0)) }
            if foods.isEmpty {
                Text(store.search.isSearching ? "Je cherche" : "Je ne connais pas cet aliment.").font(SteelType.label).opacity(0.82)
            }
            VStack(spacing: 4) { ForEach(foods, id: \.product.id) { row($0.product, grams: $0.grams) } }
            if store.search.isOffline { Text("Hors ligne : seulement ce que tu as déjà mangé.").font(SteelType.note).opacity(0.8).padding(.top, 10) }
            // Their licences ask for these names wherever their foods are listed.
            if let source = V1FoodProduct.attribution(for: foods.map(\.product)) { Text(source.replacingOccurrences(of: " · ", with: ", ")).font(SteelType.caption).opacity(0.7).padding(.top, 14) }
        } else if let failure = store.search.failure {
            Text(failure).font(SteelType.label).opacity(0.82)
        } else {
            Text("Je cherche").font(SteelType.label).opacity(0.82)
        }
        SteelSoftButton(String(localized: "Créer « \(query.trimmingCharacters(in: .whitespaces)) »"), symbol: "plus") { leaf = .create }.padding(.top, 16)
    }

    // MARK: - Ways

    private var ways: some View {
        HStack(alignment: .top, spacing: 0) {
            SteelMenu(choices: [
                SteelChoice(title: String(localized: "Prendre une photo")) { leaf = .photo(.camera) },
                SteelChoice(title: String(localized: "Choisir dans mes photos")) { leaf = .photo(.library) },
            ]) { SteelFoodWayLabel(name: String(localized: "Photo"), symbol: "camera.fill") }
            if BarcodeScannerView.isSupported { SteelFoodWay(name: String(localized: "Scanner"), symbol: "barcode.viewfinder") { leaf = .scan }.matchedTransitionSource(id: Leaf.scan, in: doors) }
            SteelFoodWay(name: String(localized: "Raconter"), symbol: "text.bubble.fill") { leaf = .tell }.matchedTransitionSource(id: Leaf.tell, in: doors)
            SteelMenu(choices: [
                SteelChoice(title: String(localized: "Un aliment"), effect: String(localized: "D’après son étiquette")) { leaf = .create },
                SteelChoice(title: String(localized: "Une recette"), effect: String(localized: "Avec ses ingrédients")) { leaf = .recipe },
            ]) { SteelFoodWayLabel(name: String(localized: "Créer"), symbol: "plus") }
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
                    .contextMenu { Button("Supprimer", role: .destructive) { deleting = saved } }
                    .accessibilityAction(named: "Supprimer") { deleting = saved }
                }
            case .own:
                if store.own.foods.isEmpty { empty(String(localized: "Les aliments et les recettes que tu crées viendront ici.")) }
                ForEach(store.own.foods) { row($0, grams: store.usualGrams(of: $0)) }
            }
            if let failure = store.own.failure ?? store.kept.failure { Text(failure).font(SteelType.note).opacity(0.85) }
        }
    }

    private func empty(_ words: String) -> some View { Text(words).font(SteelType.label).opacity(0.82).fixedSize(horizontal: false, vertical: true).padding(.vertical, 8) }

    /// Touched, it opens on its portion; its « + » puts in the usual one.
    private func row(_ product: V1FoodProduct, grams: Double) -> some View {
        SteelFoodRow(name: product.name, note: [product.brand, "\(SteelFoodWords.grams(grams)), \(SteelFoodWords.kcal(FoodPortion.nutrients(of: product, grams: grams).kcal)) kcal"].compactMap(\.self).joined(separator: ", ")) {
            SteelPlus(name: product.name) {
                store.add(product, grams: grams, to: meal)
                say(product.name)
            }
        }
        .onTapGesture { leaf = .portion(product) }
        .accessibilityAction(named: "Choisir la portion") { leaf = .portion(product) }
        .matchedTransitionSource(id: Leaf.portion(product), in: doors)
    }

    private func say(_ name: String) { withAnimation(.smooth) { added.append(name) } }

    @ViewBuilder
    private func page(_ leaf: Leaf) -> some View {
        let back = SteelFoodWords.meal(meal)
        switch leaf {
        case .portion(let product): SteelPortionPage(store: store, subject: .product(product), meal: meal, back: back, onAdded: say)
        case .scan: SteelScanPage(store: store, meal: meal, back: back, onAdded: say)
        case .tell: SteelTellPage(store: store, meal: meal, back: back, onAdded: say)
        case .photo(let source): SteelTellPage(store: store, meal: meal, back: back, source: source, onAdded: say)
        case .create: SteelOwnFoodPage(store: store, food: nil, name: query, meal: meal, back: back, onAdded: say)
        case .recipe: SteelRecipePage(store: store, recipe: nil, back: back)
        }
    }
}
