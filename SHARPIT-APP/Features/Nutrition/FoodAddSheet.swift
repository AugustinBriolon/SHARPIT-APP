import SwiftUI

/// How the add-food sheet opens: on the search, straight on the camera, or on « Décrire un
/// repas » with words already typed (what Visual Intelligence saw, the athlete's to edit).
enum FoodAddStart: Hashable {
    case search
    case scan
    case describe(String)

    /// The pages the sheet opens on.
    var path: [FoodAddRoute] {
        switch self {
        case .search: []
        case .scan: BarcodeScannerView.isSupported ? [.scanner] : []
        case .describe: [.describe]
        }
    }

    /// The words « Décrire un repas » opens with.
    var describeSeed: String {
        if case .describe(let seed) = self { seed } else { "" }
    }
}

/// What the add-food sheet is asked to open, from a meal's « + » or the empty day.
struct FoodAddRequest: Identifiable, Hashable {
    let meal: FoodLogMeal
    var start: FoodAddStart = .search

    var id: String { "\(meal.rawValue)-\(start)" }
}

/// Adds a food to a meal: searched, scanned, picked from the athlete's own foods, typed in or
/// created. One sheet, its pages pushed inside it (HIG: one sheet at a time). The entry shows in the day on « Ajouter » and goes out
/// behind (`FoodLogStore.add`), so the sheet closes at once.
struct FoodAddSheet: View {
    let store: FoodLogStore
    let request: FoodAddRequest

    @State private var search: FoodSearchStore
    @State private var ownFoods: OwnFoodsStore
    @State private var savedMeals: SavedMealsStore
    @State private var path: [FoodAddRoute] = []
    @State private var query = ""
    /// The meal the food goes into: the one asked for, changed from the title.
    @State private var meal: FoodLogMeal
    /// The meal photographed, on its way to « Décrire un repas ». Kept nowhere else.
    @State private var mealPhoto = MealPhotoArrival.none
    @State private var photoRequest: PhotoSource?
    @State private var photoFailed = false
    /// The meal photos left, read when the sheet opens: known before a photo is sent.
    @State private var allowance: MealPhotoAllowance
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.dismiss) private var dismiss

    init(store: FoodLogStore, request: FoodAddRequest) {
        self.store = store
        self.request = request
        _meal = State(initialValue: request.meal)
        _search = State(initialValue: FoodSearchStore(client: store.client, tokenProvider: store.tokenProvider, shelf: .shared))
        _ownFoods = State(initialValue: OwnFoodsStore(client: store.client, tokenProvider: store.tokenProvider, shelf: .shared))
        _savedMeals = State(initialValue: SavedMealsStore(client: store.client, tokenProvider: store.tokenProvider, shelf: .shared))
        _path = State(initialValue: request.start.path)
        _allowance = State(initialValue: MealPhotoAllowance(client: store.client, tokenProvider: store.tokenProvider))
    }

    var body: some View {
        NavigationStack(path: $path) {
            FoodSearchPage(
                meal: $meal,
                onClose: { dismiss() },
                store: store,
                search: search,
                query: $query,
                savedMeals: savedMeals,
                ownFoods: ownFoods,
                onPick: { path.append(.portion($0)) },
                onCreate: { path.append(.custom(name: query)) },
                onScan: { path.append(.scanner) },
                onDescribe: {
                    mealPhoto = .none
                    path.append(.describe)
                },
                photoRequest: $photoRequest,
                allowance: allowance,
                onPhotoCap: { path.append(.photoCap) },
                onLogSavedMeal: { saved in
                    Task { await store.logSavedMeal(saved, into: meal) }
                    dismiss()
                },
                onEditOwnFood: { path.append($0.isRecipe ? .recipe($0) : .editFood($0)) },
                onOwnFoodDeleted: { store.productDeleted($0) }
            )
            .navigationTitle(meal.label)
            // The bar stays, holding the meal and the way out. Hidden here, every page pushed
            // from this sheet brought it back and settled twelve points lower a third of a second
            // after it arrived (filmed, 2026-12-03).
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: FoodAddRoute.self, destination: destination)
        }
        .photoPicking($photoRequest, onPicked: awaitPhoto) { describePhoto($0) }
        // Read on opening and again when the tier changes: Pro bought from the cap's teaser must
        // not leave the Free week's spent count in the sheet.
        .task(id: pro?.isPro) { await allowance.reload() }
        .onChange(of: allowance.quota) {
            if !allowance.isSpent() { path.removeAll { $0 == .photoCap } }
        }
        // Left before the photo came: it is no longer waited for, and goes nowhere.
        .onChange(of: path) { _, path in
            if !path.contains(.describe) { mealPhoto = .none }
        }
        .alert("Cette photo n'a pas pu être jointe.", isPresented: $photoFailed) {
            Button("OK", role: .cancel) {}
        }
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    /// A picture was chosen: the describe page opens at once, in its redacted wait, while the
    /// picture is loaded and made small.
    private func awaitPhoto() {
        mealPhoto = .preparing
        path.append(.describe)
    }

    /// Made small off the main thread (768 pt, its place and device gone with the redraw), then
    /// handed to the describe page already open, which sends it at once. A picture that cannot
    /// be read closes that page and says so.
    private func describePhoto(_ image: UIImage?) {
        guard mealPhoto == .preparing else { return }
        Task {
            var jpeg: Data?
            if let image {
                jpeg = await Task.detached { CoachPhoto.prepared(image, longEdge: CoachPhoto.mealLongEdge) }.value
            }
            guard mealPhoto == .preparing else { return }
            mealPhoto = mealPhoto.arrived(jpeg)
            if jpeg == nil {
                path.removeAll { $0 == .describe }
                photoFailed = true
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: FoodAddRoute) -> some View {
        switch route {
        case .portion(let product):
            FoodPortionPage(
                product: product,
                lastGrams: store.lastGrams(of: product),
                meal: meal,
                trainingDayId: store.trainingDayId,
                complete: { await search.fullProduct(of: $0) }
            ) { meal, grams, eatenMinute in
                log(FoodLogDraft(
                    trainingDayId: store.trainingDayId, meal: meal, grams: grams,
                    source: .product(product), eatenMinute: eatenMinute
                ))
            }
        case .custom(let name):
            FoodCustomPage(purpose: .create(name: name)) { draft in
                try await SharpitRetry.run {
                    try await store.client.createCustomFood(draft, token: try await store.tokenProvider())
                }
            } onSaved: { product in
                ownFoods.add(product)
                path.append(.portion(product))
            }
        case .editFood(let product):
            FoodCustomPage(purpose: .edit(product)) { draft in
                ownFoods.update(product, with: draft)
            } onSaved: { stored in
                store.productChanged(stored)
                path.removeLast()
            }
        case .recipe(let recipe):
            FoodRecipePage(
                recipe: recipe,
                client: store.client,
                tokenProvider: store.tokenProvider,
                onSave: { try await ownFoods.saveRecipe(id: recipe.id, $0) },
                onSaved: { product in
                    store.productChanged(product)
                    path.removeLast()
                }
            )
        case .scanner:
            FoodScannerPage(search: search) { outcome in
                switch outcome {
                case .found(let product): path = [.portion(product)]
                case .create: path = [.custom(name: "")]
                }
            }
        case .describe:
            FoodDescribePage(
                trainingDayId: store.trainingDayId,
                meal: meal,
                client: store.client,
                tokenProvider: store.tokenProvider,
                allowance: allowance,
                initialDescription: request.start.describeSeed,
                arrivingPhoto: $mealPhoto
            ) { dishes in
                logDishes(dishes)
            }
        case .photoCap:
            if let quota = allowance.quota {
                MealPhotoCapTeaser(quota: quota)
                    .navigationTitle("Photographier mon repas")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func log(_ draft: FoodLogDraft) {
        Task { await store.add(draft) }
        dismiss()
    }

    /// One request a dish, in the order described: each is stored whole or not at all.
    private func logDishes(_ dishes: [DescribedDishDrafts]) {
        Task {
            for dish in dishes { await store.add(dish.drafts, groupLabel: dish.name) }
        }
        dismiss()
    }
}

/// A meal photo between the picker and « Décrire un repas »: the page opens on `preparing`, at
/// the pick, and sends the picture when it is `ready`.
nonisolated enum MealPhotoArrival: Equatable {
    case none
    case preparing
    case ready(Data)

    /// What a wait becomes once the picture is made small, or could not be (nil).
    func arrived(_ jpeg: Data?) -> MealPhotoArrival {
        guard self == .preparing else { return self }
        return jpeg.map(MealPhotoArrival.ready) ?? .none
    }
}

enum FoodAddRoute: Hashable {
    case portion(V1FoodProduct)
    case custom(name: String)
    case scanner
    case describe
    /// A Free athlete's week of photos is spent: the teaser naming the day the next one opens.
    case photoCap
    case editFood(V1FoodProduct)
    /// A recipe to edit (SHARPIT ADR-071); none is built here any more.
    case recipe(V1FoodProduct)
}

// MARK: - Search

/// The search: recent foods while nothing is typed, then the athlete's own foods and Open Food
/// Facts' products. Typing in or creating a food is always one row away.
private struct FoodSearchPage: View {
    /// What the list under the selector shows while nothing is searched.
    enum Shelf: Hashable { case recent, savedMeals, ownFoods }

    @Binding var meal: FoodLogMeal
    let onClose: () -> Void
    let store: FoodLogStore
    let search: FoodSearchStore
    @Binding var query: String
    let savedMeals: SavedMealsStore
    let ownFoods: OwnFoodsStore
    let onPick: (V1FoodProduct) -> Void
    let onCreate: () -> Void
    let onScan: () -> Void
    let onDescribe: () -> Void
    /// Where the meal's photo is asked from; the sheet opens it behind the one-time notice.
    @Binding var photoRequest: PhotoSource?
    let allowance: MealPhotoAllowance
    /// A Free athlete's week of photos is spent: the teaser, no camera.
    let onPhotoCap: () -> Void
    let onLogSavedMeal: (V1SavedMeal) -> Void
    let onEditOwnFood: (V1FoodProduct) -> Void
    let onOwnFoodDeleted: (V1FoodProduct) -> Void

    @State private var shelf = Shelf.recent
    @State private var mealPendingDelete: V1SavedMeal?
    @State private var foodPendingDelete: V1FoodProduct?
    @State private var showsPhotoSources = false
    @State private var showsPhotoCap = false
    @Environment(ProStore.self) private var pro: ProStore?

    private var isSearching: Bool { FoodSearchStore.isSearchable(query) }

    /// The title is the meal, and the way to another one.
    private var mealMenu: some View {
        Menu {
            Picker("Repas", selection: $meal) {
                ForEach(FoodLogMeal.allCases) { Text($0.label).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(meal.label)
                    .font(SharpitTypography.system(size: 24, weight: .semibold, relativeTo: .title2))
                    .tracking(-0.4)
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SharpitColor.slate)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(SharpitColor.foreground)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityLabel("Repas")
        .accessibilityValue(meal.label)
        .accessibilityHint("Change le repas")
    }

    var body: some View {
        List {
            Section {
                searchField
                waysIn
                if !isSearching {
                    SharpitSegmentedControl(selection: $shelf, options: [
                        .init(value: .recent, label: String(localized: "Récents")),
                        .init(value: .savedMeals, label: String(localized: "Mes repas")),
                        .init(value: .ownFoods, label: String(localized: "Mes aliments")),
                    ])
                }
            }
            .sharpitListRows()
            .listRowSeparator(.hidden)

            // One list, three contents: the selector changes what is under it, never the page.
            if isSearching {
                Section { VStack(alignment: .leading, spacing: 0) { searchResults } }
                    .sharpitListRows()
            } else {
                switch shelf {
                case .recent:
                    Section { VStack(alignment: .leading, spacing: 0) { recents } }
                        .sharpitListRows()
                case .savedMeals:
                    SavedMealsSections(store: savedMeals, meal: meal, pendingDelete: $mealPendingDelete, namesMeal: false, onLog: onLogSavedMeal)
                case .ownFoods:
                    OwnFoodsSections(store: ownFoods, pendingDelete: $foodPendingDelete, onPick: onPick, onEdit: onEditOwnFood, onCreate: onCreate)
                }
            }
        }
        .sharpitGroupedList()
        // The search sits right under the bar, as it did before the page became a list.
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .task(id: shelf) {
            switch shelf {
            case .recent: break
            case .savedMeals: await savedMeals.load()
            case .ownFoods: await ownFoods.load()
            }
        }
        .savedMealDeleteAlert($mealPendingDelete, store: savedMeals)
        .ownFoodDeleteAlert($foodPendingDelete, store: ownFoods, onDeleted: onOwnFoodDeleted)
        .toolbar {
            // Bare, as a tab's name is: on iOS 26 a bar item is otherwise given a glass capsule.
            if #available(iOS 26.0, *) {
                ToolbarItem(placement: .topBarLeading) { mealMenu }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarLeading) { mealMenu }
            }
            // The centre stays empty: the meal's name is the leading item.
            ToolbarItem(placement: .principal) { Text("") }
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onClose) { Image(systemName: "xmark") }
                    .accessibilityLabel("Fermer")
            }
        }
        .onChange(of: query) { _, text in search.setQuery(text) }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(SharpitColor.slate)
                    .accessibilityHidden(true)
                TextField("Chercher un aliment", text: $query)
                    .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body))
                    .autocorrectionDisabled()
                    .submitLabel(.search)
            }
            .padding(.horizontal, 18)
            .frame(height: 52)
            .background(SharpitColor.tile, in: Capsule())
            if BarcodeScannerView.isSupported {
                circleButton("barcode.viewfinder", String(localized: "Scanner un code-barres"), size: 18, action: onScan)
            }
            circleButton("camera", String(localized: "Photographier mon repas"), size: 18, action: photographMeal)
                // On the button it opens from: its popover's arrow on iPad, its origin on iPhone.
                .confirmationDialog("Photographier mon repas", isPresented: $showsPhotoSources) {
                    Button(CoachAttachment.camera.label) { photoRequest = .camera }
                    Button(CoachAttachment.library.label) { photoRequest = .library }
                } message: {
                    // The count before the photo is sent: « 2 photos restantes cette semaine ».
                    if let line = allowance.quota.flatMap({ MealPhotoAllowanceReadout.remainingLine($0) }) { Text(line) }
                }
                // With Pro the day's limit never dead-ends: words are offered in its place.
                .alert("Tu as atteint la limite de photos pour aujourd'hui.", isPresented: $showsPhotoCap) {
                    Button("Décrire en mots", action: onDescribe)
                    Button("Annuler", role: .cancel) {}
                }
        }
    }

    /// Open to everyone within the allowance (`docs/adr/0080`). Spent, no camera opens and
    /// nothing is sent: below Pro the teaser names the day the next photo opens, with Pro words
    /// are offered. An allowance not read yet lets the camera open: the server decides.
    private func photographMeal() {
        if allowance.isSpent() {
            if allowance.quota?.isFree == true { onPhotoCap() } else { showsPhotoCap = true }
            return
        }
        if CoachCamera.isAvailable { showsPhotoSources = true } else { photoRequest = .library }
    }

    /// The two ways in that a menu used to hide (« Autre… »): a meal told in words, a food
    /// typed from its label. Below Pro, the first says so before the tap.
    private var waysIn: some View {
        HStack(spacing: 10) {
            wayIn(
                String(localized: "Décrire un repas"), String(localized: "Le coach le compte"),
                symbol: "text.bubble", hue: SharpitColor.pillarCoach,
                isPro: pro?.pro?.isPro == false, action: onDescribe
            )
            wayIn(
                String(localized: "Créer un aliment"), String(localized: "Depuis son étiquette"),
                symbol: "plus.square.on.square", hue: SharpitColor.pillarNutrition,
                isPro: false, action: onCreate
            )
        }
    }

    private func wayIn(
        _ title: String, _ detail: String, symbol: String, hue: Color, isPro: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(hue)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    if isPro { CliniqueStatusPill("Pro", status: .pro) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.foreground)
                    Text(detail)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: SharpitTokens.cardShapeRadius, style: .continuous).strokeBorder(SharpitColor.divider, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
    }

    @ViewBuilder
    private var recents: some View {
        if !store.recent.isEmpty {
            group(String(localized: "Récents"), attribution: store.recent.map(\.product)) {
                ForEach(store.recent, id: \.product.id) { recent in
                    productRow(recent.product, grams: recent.lastGrams)
                }
            }
        } else {
            note(String(localized: "Cherche un aliment, scanne un emballage ou décris ton repas."))
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        if let failure = search.failure {
            Label(failure, systemImage: "exclamationmark.triangle")
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.signalCaution)
                .padding(.vertical, 14)
        } else if let results = search.results {
            if search.isOffline {
                Label(
                    String(localized: "Hors ligne : seuls les aliments déjà sur ton iPhone sont cherchés. Ils partiront à la reconnexion."),
                    systemImage: "wifi.slash"
                )
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 12)
            }
            if !results.eaten.isEmpty {
                group(String(localized: "Déjà mangés"), attribution: results.eaten.map(\.product)) {
                    ForEach(results.eaten, id: \.product.id) { eaten in
                        productRow(eaten.product, grams: eaten.lastGrams, timesEaten: eaten.timesEaten)
                    }
                }
            }
            Group {
                if !results.own.isEmpty {
                    group(String(localized: "Mes aliments"), attribution: []) {
                        ForEach(results.own) { productRow($0) }
                    }
                }
                if !results.generic.isEmpty {
                    group(String(localized: "Aliments de base"), attribution: results.generic) {
                        ForEach(results.generic) { productRow($0) }
                    }
                }
                if !results.products.isEmpty || results.offUnavailable {
                    group(String(localized: "Produits"), attribution: results.products) {
                        if results.offUnavailable {
                            note(String(localized: "Open Food Facts ne répond pas pour l'instant."))
                        }
                        ForEach(results.products) { productRow($0) }
                    }
                }
            }
            if results.isEmpty && !results.offUnavailable {
                note(String(localized: "Aucun aliment pour « \(query) »."))
            }
            // The way out when the food is in no list: the words typed become its name.
            if !results.isEmpty { CliniqueDivider() }
            Button(action: onCreate) {
                FoodCreateRow(name: query)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.sharpitPressable)
        } else if search.isSearching {
            HStack(spacing: SharpitSpacing.xs) {
                ProgressView().controlSize(.small)
                Text("Recherche…").foregroundStyle(SharpitColor.slate)
            }
            .padding(.vertical, 14)
        }
    }

    /// A named run of foods, split by hairlines, with whose data it is under it.
    private func group<Rows: View>(_ title: String, attribution: [V1FoodProduct], @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote))
                .foregroundStyle(SharpitColor.slate)
                .padding(.top, 10)
                .padding(.bottom, 2)
            Group(subviews: rows()) { subviews in
                ForEach(subviews) { row in
                    if row.id != subviews.first?.id { CliniqueDivider() }
                    row
                }
            }
            FoodSourcesAttribution(products: attribution)
                .padding(.top, 4)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
            .foregroundStyle(SharpitColor.slate)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 14)
    }

    private func circleButton(_ symbol: String, _ label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 52, height: 52)
                .background(SharpitColor.tile, in: Circle())
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel(label)
    }

    private func productRow(_ product: V1FoodProduct, grams: Double? = nil, timesEaten: Int? = nil) -> some View {
        Button { onPick(product) } label: {
            FoodProductRow(product: product, lastGrams: grams, timesEaten: timesEaten)
                .padding(.vertical, 12)
        }
        .buttonStyle(.sharpitPressable)
    }
}

/// A food in a list: its name, its energy per 100 g and what it is, its score at the trailing edge. A verified food carries the
/// seal after its name (SHARPIT ADR-069).
struct FoodProductRow: View {
    let product: V1FoodProduct
    var lastGrams: Double?
    /// How often it was logged lately, for « Déjà mangés ».
    var timesEaten: Int?

    var body: some View {
        HStack(alignment: .center, spacing: SharpitSpacing.sm) {
            VStack(alignment: .leading, spacing: 3) {
                name.lineLimit(2).multilineTextAlignment(.leading)
                Text(detail)
                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote, digits: true))
                    .foregroundStyle(SharpitColor.slate)
                    .lineLimit(1)
                FoodDietConflictLine(health: product.health)
            }
            Spacer(minLength: SharpitSpacing.xs)
            FoodHealthBadge(health: product.health)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var name: Text {
        let title = Text(product.name)
            .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
            .foregroundStyle(SharpitColor.foreground)
        guard product.isVerified else { return title }
        let seal = Text(Image(systemName: "checkmark.seal.fill"))
            .font(SharpitTypography.meta)
            .foregroundStyle(SharpitColor.primary)
            .accessibilityLabel(product.verifiedLabel ?? String(localized: "Vérifié"))
        return Text("\(title) \(seal)")
    }

    private var detail: String {
        var parts: [String] = []
        if let timesEaten, timesEaten > 0 { parts.append("\(timesEaten) fois") }
        if let brand = product.brand, !brand.isEmpty { parts.append(brand) }
        if let lastGrams { parts.append(String(localized: "Dernière fois \(FoodPortion.gramsLabel(lastGrams))")) }
        if product.source == "CUSTOM" { parts.append(String(localized: "Mon aliment")) }
        if product.isCiqual { parts.append(String(localized: "Aliment de base")) }
        // Its energy opens the line, as the mock-up reads it: « 100 g · 124 kcal ».
        parts.insert(String(localized: "100 g · \(NutritionReadout.kcal(product.kcalPer100g)) kcal"), at: 0)
        return parts.joined(separator: " · ")
    }
}

/// The search's last line: the food typed, to create. A result's shape, a « + » where its score would sit.
struct FoodCreateRow: View {
    let name: String

    var body: some View {
        HStack(alignment: .center, spacing: SharpitSpacing.sm) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("Créer cet aliment")
                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                    .foregroundStyle(SharpitColor.slate)
                    .lineLimit(1)
            }
            Spacer(minLength: SharpitSpacing.xs)
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Portion

/// How much of a food, in which meal and when: the grams with a few presets, what they bring, « Ajouter ».
struct FoodPortionPage: View {
    let lastGrams: Double?
    let trainingDayId: String
    /// Reads the whole product when the one picked came from a search hit (its additives).
    let complete: ((V1FoodProduct) async -> V1FoodProduct?)?
    /// The meal, the grams and the time to send (`FoodEatenTime.sent`).
    let onAdd: (FoodLogMeal, Double, Int?) -> Void

    @State private var product: V1FoodProduct
    @State private var isCompleting = false
    @State private var gramsText: String
    @State private var meal: FoodLogMeal
    @State private var eatenTime: FoodEatenTime
    @FocusState private var isGramsFocused: Bool

    init(
        product: V1FoodProduct,
        lastGrams: Double?,
        meal: FoodLogMeal,
        trainingDayId: String = TrainingDayId.today(),
        complete: ((V1FoodProduct) async -> V1FoodProduct?)? = nil,
        onAdd: @escaping (FoodLogMeal, Double, Int?) -> Void
    ) {
        _product = State(initialValue: product)
        self.lastGrams = lastGrams
        self.trainingDayId = trainingDayId
        _eatenTime = State(initialValue: FoodEatenTime.initial(meal: meal, trainingDayId: trainingDayId))
        self.complete = complete
        self.onAdd = onAdd
        _gramsText = State(initialValue: FoodPortion.editableFigure(FoodPortion.initialGrams(for: product, lastGrams: lastGrams)))
        _meal = State(initialValue: meal)
    }

    private var grams: Double? { FoodLogForm.grams(gramsText) }

    private var scoredHealth: V1FoodHealth? {
        guard let health = product.health, health.coverage != .none else { return nil }
        return health
    }

    var body: some View {
        List {
            Section {
                HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(product.name)
                            .font(SharpitTypography.system(size: 22, weight: .semibold, relativeTo: .title2))
                            .tracking(-0.4)
                            .foregroundStyle(SharpitColor.foreground)
                            .fixedSize(horizontal: false, vertical: true)
                        if let brand = product.brand, !brand.isEmpty {
                            Text(brand)
                                .font(SharpitTypography.meta)
                                .foregroundStyle(SharpitColor.slate)
                        }
                    }
                    Spacer(minLength: 0)
                    if scoredHealth != nil {
                        FoodHealthBadge(health: product.health)
                    }
                }
                FoodGramsRows(
                    text: $gramsText,
                    presets: FoodPortion.presets(for: product, lastGrams: lastGrams),
                    isFocused: $isGramsFocused
                )
                if grams == nil {
                    Text("Entre une quantité entre 1 et 5 000 g.")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalRisk)
                }
            }
            .sharpitListRows()
            .listRowSeparator(.hidden)

            // The energy read big, the macros on one bar and as three figures (`FoodPortionPreview`,
            // as a meal's page reads): a line per nutrient under a section title is gone.
            Section {
                FoodPortionPreview(
                    nutrients: FoodPortion.nutrients(of: product, grams: grams ?? 0),
                    caption: String(localized: "pour \(FoodPortion.gramsLabel(grams ?? 0))")
                )
                .padding(.vertical, SharpitSpacing.xxs)
                if let fiber = product.fiberPer100g.map({ $0 * (grams ?? 0) / 100 }) {
                    LabeledContent(String(localized: "Fibres")) {
                        Text("\(FoodPortion.figure(fiber)) g")
                            .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                            .foregroundStyle(SharpitColor.foreground)
                    }
                }
            }
            .sharpitListRows()

            Section {
                FoodMealPicker(meal: $meal)
                FoodEatenTimePicker(time: $eatenTime)
                if let health = scoredHealth {
                    FoodDietConflictLine(health: health)
                }
            }
            .sharpitListRows()

            if let health = scoredHealth {
                FoodHealthSections(health: health, isCompleting: isCompleting, showsScoreHeader: false)
            }

            if V1FoodProduct.attribution(for: [product]) != nil {
                Section {} footer: { FoodSourcesAttribution(products: [product]) }
            }
        }
        .sharpitGroupedList()
        .onChange(of: meal) { _, meal in eatenTime.follow(meal: meal, trainingDayId: trainingDayId) }
        .task { await completeIfSummary() }
        .safeAreaInset(edge: .bottom) {
            SharpitBareActions {
                Button { add() } label: {
                    Text(meal.addTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                .disabled(grams == nil)
            }
        }
        .navigationTitle("Portion")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("") } }
    }

    private func add() {
        guard let grams else { return }
        onAdd(meal, grams, eatenTime.sent)
    }

    private func completeIfSummary() async {
        guard let complete, product.health?.detail == .summary, !isCompleting else { return }
        isCompleting = true
        if let full = await complete(product) { product = full }
        isCompleting = false
    }
}

// MARK: - Form rows

/// A labelled number with its unit, typed on the decimal pad.
struct FoodNumberRow: View {
    let title: String
    let unit: String
    var placeholder = "0"
    @Binding var text: String

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: SharpitSpacing.xxs) {
                TextField(placeholder, text: $text)
                    .sharpitKeyboard(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body, digits: true))
                Text(unit)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
        }
    }
}

/// The custom-food form as typed: names within the server's lengths, figures per 100 g within
/// its ranges, empty macros as zero, empty options as not given.
nonisolated enum FoodCustomForm {
    static func draft(
        name: String, brand: String, kcal: String, protein: String, carbs: String, fat: String,
        fiber: String, sugar: String, salt: String, saturatedFat: String, serving: String
    ) -> FoodCustomDraft? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 120, trimmedBrand.count <= 80,
              let kcalValue = FoodLogForm.amount(kcal, in: 0...1000),
              let proteinValue = FoodLogForm.amount(protein.isEmpty ? "0" : protein, in: 0...1000),
              let carbsValue = FoodLogForm.amount(carbs.isEmpty ? "0" : carbs, in: 0...1000),
              let fatValue = FoodLogForm.amount(fat.isEmpty ? "0" : fat, in: 0...1000),
              let fiberValue = FoodLogForm.optionalAmount(fiber, in: 0...1000),
              let sugarValue = FoodLogForm.optionalAmount(sugar, in: 0...1000),
              let saltValue = FoodLogForm.optionalAmount(salt, in: 0...1000),
              let saturatedFatValue = FoodLogForm.optionalAmount(saturatedFat, in: 0...1000)
        else { return nil }
        let servingValue: Double?? = serving.trimmingCharacters(in: .whitespaces).isEmpty
            ? .some(nil) : FoodLogForm.grams(serving).map { .some($0) }
        guard let servingValue else { return nil }
        return FoodCustomDraft(
            name: trimmed,
            brand: trimmedBrand.isEmpty ? nil : trimmedBrand,
            kcalPer100g: kcalValue,
            proteinPer100g: proteinValue,
            carbsPer100g: carbsValue,
            fatPer100g: fatValue,
            fiberPer100g: fiberValue,
            sugarPer100g: sugarValue,
            saltPer100g: saltValue,
            saturatedFatPer100g: saturatedFatValue,
            servingGrams: servingValue
        )
    }
}

// MARK: - Scanner

/// What the athlete chose after a scan.
enum FoodScanOutcome {
    case found(V1FoodProduct)
    case create
}

/// The camera, full page. A code read is looked up at once; one Open Food Facts does not know
/// offers to create it, never a dead end.
private struct FoodScannerPage: View {
    let search: FoodSearchStore
    let onOutcome: (FoodScanOutcome) -> Void

    @State private var isLookingUp = false
    @State private var isUnknown = false
    @State private var failure: String?
    @State private var lastCode: String?
    @State private var isTorchOn = false
    @State private var isTypingCode = false
    @State private var typedCode = ""
    @Environment(\.openURL) private var openURL

    var body: some View {
        Group {
            if BarcodeScannerView.isAvailable {
                camera
            } else {
                // The camera was refused: said, with the way back, and the code can still be typed.
                SharpitStateMessage.failed(
                    String(localized: "SharpIt n'a pas accès à la caméra. Autorise-la dans Réglages, ou saisis le code à la main.")
                ) {
                    if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
                }
            }
        }
        .overlay(alignment: .bottom) { status }
        .navigationTitle("Scanner")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if BarcodeScannerView.isAvailable {
                    Button {
                        if BarcodeScannerView.setTorch(!isTorchOn) { isTorchOn.toggle() }
                    } label: {
                        Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                    }
                    .accessibilityLabel(isTorchOn ? "Éteindre la lampe" : "Allumer la lampe")
                }
                Button { isTypingCode = true } label: { Image(systemName: "keyboard") }
                    .accessibilityLabel("Saisir le code-barres")
            }
        }
        .alert("Code-barres", isPresented: $isTypingCode) {
            TextField("Les chiffres sous les barres", text: $typedCode)
                .sharpitKeyboard(.numberPad)
            Button("Chercher") { lookUpTyped() }
            Button("Annuler", role: .cancel) { typedCode = "" }
        }
        .alert("Produit inconnu", isPresented: $isUnknown) {
            Button("Créer l'aliment") { onOutcome(.create) }
            Button("Scanner un autre", role: .cancel) {}
        } message: {
            Text("Open Food Facts ne connaît pas ce code-barres. Crée l'aliment avec son étiquette.")
        }
    }

    /// The camera under its aiming frame: everything outside the frame is dimmed, and only a
    /// code inside it is read (`BarcodeScannerView.aimRect`).
    private var camera: some View {
        GeometryReader { proxy in
            let aim = BarcodeScannerView.aimRect(in: proxy.size)
            let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            ZStack {
                BarcodeScannerView(aim: aim) { code in
                    guard !isLookingUp, !isUnknown else { return }
                    Task { await lookUp(code) }
                }
                ZStack {
                    Color.black.opacity(0.45)
                        .mask {
                            Rectangle()
                                .overlay { shape.frame(width: aim.width, height: aim.height).position(x: aim.midX, y: aim.midY).blendMode(.destinationOut) }
                                .compositingGroup()
                        }
                    shape
                        .strokeBorder(.white, lineWidth: isLookingUp ? 4 : 2)
                        .frame(width: aim.width, height: aim.height)
                        .position(x: aim.midX, y: aim.midY)
                        .animation(SharpitMotion.selection, value: isLookingUp)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func lookUpTyped() {
        let code = FoodBarcode.normalized(typedCode)
        typedCode = ""
        guard let code else {
            failure = String(localized: "Ce code n'est pas un code-barres : 8 chiffres, ou 12 à 14.")
            return
        }
        Task { await lookUp(code) }
    }

    private var status: some View {
        HStack(spacing: SharpitSpacing.xs) {
            if isLookingUp {
                ProgressView().controlSize(.small)
                Text("Recherche du produit…")
            } else if let failure {
                Image(systemName: "exclamationmark.triangle")
                Text(failure)
            } else {
                Image(systemName: "barcode.viewfinder")
                Text("Vise le code-barres de l'emballage.")
            }
        }
        .font(SharpitTypography.meta.weight(.regular))
        .foregroundStyle(SharpitColor.foreground)
        .padding(.horizontal, SharpitSpacing.md)
        .padding(.vertical, SharpitSpacing.sm)
        .sharpitGlassCapsule()
        .padding(.bottom, SharpitSpacing.lg)
        .padding(.horizontal, SharpitSpacing.pageInset)
    }

    private func lookUp(_ code: String) async {
        isLookingUp = true
        failure = nil
        lastCode = code
        let outcome = await search.lookUp(barcode: code)
        isLookingUp = false
        switch outcome {
        case .found(let product):
            // A win the screen shows: the product read from its barcode.
            SharpitHaptics.play(.success)
            onOutcome(.found(product))
        case .unknown:
            isUnknown = true
        case .failed(let message):
            failure = message
        }
    }
}
