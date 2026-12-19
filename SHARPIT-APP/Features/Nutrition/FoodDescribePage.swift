import SwiftUI

/// A meal told in words or photographed → its dishes, each estimated on its own with editable
/// grams (Pro). A dish of several foods is logged as one named meal (SHARPIT ADR-134); a dish of
/// one food as that food. A photo is sent once to be read and kept nowhere (`docs/adr/0079`).
struct FoodDescribePage: View {
    let trainingDayId: String
    let meal: FoodLogMeal
    let client: any FoodLogServing
    let tokenProvider: () async throws -> String
    /// The dishes to log, each with the name its foods are grouped under.
    let onAdd: ([DescribedDishDrafts]) -> Void
    /// The Debug screen demo has no Pro store to ask.
    var isProOverride: Bool?

    @Environment(ProStore.self) private var pro: ProStore?
    @State private var description = ""
    /// The photo the page was opened on: still being made small, or ready to send.
    @Binding private var arrivingPhoto: MealPhotoArrival
    /// The meal's photo, as it is sent (`CoachPhoto.prepared`). Held by this page only.
    @State private var photo: Data?
    /// A page opened on a photo sends it once, on its own.
    @State private var hasSentInitialPhoto = false
    /// The server's answer to the photo is final (no meal seen, the day's cap): words are the way on.
    @State private var photoRefused = false
    @State private var dishes: [DescribedDish] = []
    @State private var phase: Phase = .compose
    @State private var failure: String?
    @State private var selectedMeal: FoodLogMeal
    /// The food whose grams are being set.
    @State private var editing: DescribedFoodLine.ID?
    /// When the meal was eaten: every food of every dish goes out at that time.
    @State private var eatenTime: FoodEatenTime
    /// The dishes read have come onto the page (`.revealed`).
    @State private var hasArrived = false

    init(
        trainingDayId: String,
        meal: FoodLogMeal,
        client: any FoodLogServing,
        tokenProvider: @escaping () async throws -> String,
        isProOverride: Bool? = nil,
        initialDescription: String = "",
        arrivingPhoto: Binding<MealPhotoArrival> = .constant(.none),
        onAdd: @escaping ([DescribedDishDrafts]) -> Void
    ) {
        self.isProOverride = isProOverride
        _description = State(initialValue: initialDescription)
        _arrivingPhoto = arrivingPhoto
        self.trainingDayId = trainingDayId
        self.meal = meal
        self.client = client
        self.tokenProvider = tokenProvider
        self.onAdd = onAdd
        _selectedMeal = State(initialValue: meal)
        _eatenTime = State(initialValue: FoodEatenTime.initial(meal: meal, trainingDayId: trainingDayId))
    }

    private enum Phase {
        case compose
        case loading
        case review
    }

    private var isPro: Bool { isProOverride ?? (pro?.isPro == true) }
    private var words: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canGenerate: Bool { (words.count >= 3 || photo != nil) && phase != .loading }
    /// The photo is on its way to the page, not sent yet.
    private var awaitsPhoto: Bool { isPro && !hasSentInitialPhoto && arrivingPhoto != .none }
    /// The photo is being made small or read: the review stands in its place, redacted.
    private var isReadingPhoto: Bool { awaitsPhoto || (phase == .loading && photo != nil) }
    /// The photo could not be read: it stays on the page with the reason.
    private var photoFailed: Bool { phase == .compose && photo != nil && failure != nil }

    private var readyDishes: [DescribedDishDrafts] {
        dishes.compactMap {
            guard var dish = $0.drafts(trainingDayId: trainingDayId, meal: selectedMeal) else { return nil }
            for index in dish.drafts.indices { dish.drafts[index].eatenMinute = eatenTime.sent }
            return dish
        }
    }

    var body: some View {
        Group {
            if !isPro {
                List {
                    Section {
                        SharpitProTeaser(
                            title: String(localized: "Décrire un repas"),
                            message: String(localized: "Décris ce que tu as mangé : SharpIt sépare les plats et estime chacun, à ajuster avant d’ajouter.")
                        )
                        .listRowInsets(EdgeInsets(top: SharpitSpacing.sm, leading: 0, bottom: SharpitSpacing.sm, trailing: 0))
                        .listRowBackground(Color.clear)
                    }
                    .sharpitListRows()
                }
                .sharpitGroupedList()
            } else if phase == .review || isReadingPhoto {
                reviewList
            } else if photoFailed {
                photoFailureList
            } else {
                composeList
            }
        }
        .navigationTitle("Décrire un repas")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if isPro {
                SharpitBareActions {
                    if phase == .review {
                        SharpitPrimaryButton(title: addTitle) {
                            onAdd(readyDishes)
                        }
                        .disabled(readyDishes.isEmpty)
                    } else if photoFailed, photoRefused {
                        // The same photo can only be refused again: the one way on is words.
                        SharpitPrimaryButton(title: String(localized: "Décrire en mots"), action: describeInWords)
                    } else {
                        SharpitPrimaryButton(title: generateTitle) {
                            Task { await generate() }
                        }
                        .disabled(!canGenerate)
                    }
                }
            }
        }
        // Below Pro the teaser stands and nothing leaves the iPhone. The page may open before
        // its photo is made small: it is sent when it arrives.
        .task(id: arrivingPhoto) {
            guard isPro, case .ready(let jpeg) = arrivingPhoto, !hasSentInitialPhoto else { return }
            hasSentInitialPhoto = true
            SharpitMotion.run(SharpitMotion.reveal) { photo = jpeg }
            await generate()
        }
        .onChange(of: phase) { _, phase in hasArrived = phase == .review }
    }

    /// The meal goes in whole: « Ajouter au déjeuner », not a count of foods.
    private var addTitle: String { selectedMeal.addTitle }

    private var generateTitle: String {
        if phase == .loading || awaitsPhoto { return String(localized: "Génération…") }
        return photoFailed ? String(localized: "Réessayer") : String(localized: "Générer")
    }

    private var composeList: some View {
        List {
            if photo == nil {
                Section(
                    eyebrow: String(localized: "Ton repas"),
                    footer: String(localized: "Exemple : un œuf mayo en entrée, des lasagnes et une mousse au chocolat. Chaque plat est estimé à part.")
                ) { composeField }
                    .sharpitListRows()
            } else {
                Section(eyebrow: String(localized: "Ton repas")) { composeField }
                    .sharpitListRows()
            }

            if let failure {
                Section { failureLabel(failure) }
                    .sharpitListRows()
            }

            if phase == .loading {
                Section {
                    HStack(spacing: SharpitSpacing.sm) {
                        ProgressView()
                        Text("Estimation des plats…")
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
                .sharpitListRows()
            }
        }
        .sharpitGroupedList()
    }

    /// The words, under the photo they add to when there is one.
    @ViewBuilder
    private var composeField: some View {
        if let photo {
            CoachPhotoThumbnail(jpeg: photo, side: Self.photoSide) {
                SharpitMotion.run(SharpitMotion.reveal) { self.photo = nil }
            }
            // Room for the cross, which stands out of the picture's corner.
            .padding(.top, 14)
            .listRowSeparator(.hidden)
        }
        TextField(
            photo == nil ? String(localized: "Ce midi j’ai mangé…") : String(localized: "Une précision sur ce repas (facultatif)"),
            text: $description,
            axis: .vertical
        )
        .lineLimit(4...10)
        .textInputAutocapitalization(.sentences)
        .sharpitQuantityProse()
        .disabled(phase == .loading)
        .padding(.vertical, 12)
        .sharpitFieldWell()
        .listRowSeparator(.hidden)
    }

    private func failureLabel(_ failure: String) -> some View {
        Label(failure, systemImage: "exclamationmark.triangle")
            .foregroundStyle(SharpitColor.signalCaution)
    }

    /// A photo the server could not read, or refused: it stays, with the server's sentence. One
    /// that may pass a second time is sent again (« Réessayer », the page's button) or left for
    /// words; one refused for good leaves words as the page's button.
    private var photoFailureList: some View {
        List {
            Section {
                if let photo {
                    CoachPhotoThumbnail(jpeg: photo, side: Self.photoSide)
                        .listRowSeparator(.hidden)
                }
                if let failure { failureLabel(failure) }
                if !photoRefused { Button("Décrire en mots", action: describeInWords) }
            }
            .sharpitListRows()
        }
        .sharpitGroupedList()
    }

    private func describeInWords() {
        SharpitMotion.run(SharpitMotion.reveal) {
            photo = nil
            failure = nil
        }
    }

    private static let photoSide: CGFloat = 96

    /// What the review is drawn over while a photo is read: its own sections, redacted.
    private static let placeholderDishes: [DescribedDish] = [
        DescribedDish(name: "Plat principal", lines: ["Aliment principal", "Accompagnement", "Sauce ou huile"]),
        DescribedDish(name: "Dessert", lines: ["Dessert du repas"]),
    ]

    private var reviewList: some View {
        let isWaiting = isReadingPhoto
        let shown = isWaiting ? Self.placeholderDishes : dishes
        let total = DescribedMealTotal(shown.flatMap(\.lines))
        return List {
            // The meal and the hour are the athlete's: set while the photo is read.
            Section {
                FoodMealPicker(meal: $selectedMeal)
                FoodEatenTimePicker(time: $eatenTime)
            }
            .sharpitListRows()
            .onChange(of: selectedMeal) { _, meal in eatenTime.follow(meal: meal, trainingDayId: trainingDayId) }

            // The meal read as one — its energy and what it is made of — before its dishes.
            Section {
                VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                    HStack(alignment: .center, spacing: SharpitSpacing.sm) {
                        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                            Text(DescribedMealTotal.dishesCaption(shown.count))
                                .font(SharpitTypography.bodyEmphasis)
                                .foregroundStyle(SharpitColor.foreground)
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(NutritionReadout.kcal(total.kcal))
                                    .font(SharpitTypography.system(size: 44, weight: .semibold, relativeTo: .largeTitle, digits: true))
                                    .tracking(-1.2)
                                    .foregroundStyle(SharpitColor.foreground)
                                    .contentTransition(.numericText())
                                Text("kcal")
                                    .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body))
                                    .foregroundStyle(SharpitColor.slate)
                            }
                        }
                        .redacted(reason: isWaiting ? .placeholder : [])
                        if let photo {
                            Spacer(minLength: 0)
                            // What the figures are read from, kept beside them to compare.
                            CoachPhotoThumbnail(jpeg: photo, side: Self.photoSide)
                        }
                    }
                    if isWaiting {
                        // The split's own track: its shares are not known yet.
                        Capsule().fill(SharpitColor.tile).frame(height: 8)
                    } else {
                        NutritionMacroSplitBar(protein: total.protein, carbohydrates: total.carbs, fat: total.fat, height: 8)
                    }
                    Text(DescribedMealTotal.macrosCaption(total))
                        .font(SharpitTypography.meta)
                        .monospacedDigit()
                        .foregroundStyle(SharpitColor.slate)
                        .redacted(reason: isWaiting ? .placeholder : [])
                    if photo != nil || isWaiting {
                        Text(isWaiting ? DescribedMealTotal.photoWaitCaption : DescribedMealTotal.photoEstimateCaption)
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, SharpitSpacing.xs)
                .accessibilityElement(children: .combine)
            }
            .sharpitListRows()

            // One section a dish: its name as it will be logged, its energy, then its foods.
            if isWaiting {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, dish in
                    Section {
                        dishHeader(.constant(dish), isWaiting: true)
                            .sharpitPlaceholderPulse(index: index)
                        ForEach(dish.lines) {
                            foodLine(.constant($0), isWaiting: true)
                                .sharpitPlaceholderPulse(index: index)
                                .allowsHitTesting(false)
                        }
                    }
                    .sharpitListRows()
                    .redacted(reason: .placeholder)
                }
            } else {
                ForEach($dishes) { $dish in
                    // Each dish a beat after the one above, the stagger capped by the token.
                    let index = dishes.firstIndex { $0.id == dish.id } ?? 0
                    Section {
                        dishHeader($dish, isWaiting: false)
                            .revealed(hasArrived, index: index)
                            .swipeActions {
                                Button("Supprimer", role: .destructive) { dishes.removeAll { $0.id == dish.id } }
                            }
                        ForEach($dish.lines) { $line in
                            foodLine($line, isWaiting: false).revealed(hasArrived, index: index)
                        }
                        .onDelete { removeFoods(at: $0, from: dish.id) }
                    }
                    .sharpitListRows()
                }

                Section {
                    Button(photo == nil ? String(localized: "Modifier la description") : String(localized: "Ajouter une précision")) {
                        SharpitMotion.run(SharpitMotion.reveal) {
                            phase = .compose
                            dishes = []
                        }
                    }
                }
                .sharpitListRows()
            }
        }
        .sharpitGroupedList()
    }

    private func dishHeader(_ dish: Binding<DescribedDish>, isWaiting: Bool) -> some View {
        let lines = dish.wrappedValue.lines
        return HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
            if isWaiting {
                // A text field is not redacted: the name stands as plain words while it is read.
                Text(dish.wrappedValue.name)
                    .font(SharpitTypography.bodyEmphasis)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("Nom du plat", text: dish.name, axis: .vertical)
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(1...2)
                    .textInputAutocapitalization(.sentences)
                    .accessibilityLabel("Nom du plat")
                if DescribedMealTotal.hasEstimate(lines) {
                    CliniqueStatusPill(String(localized: "À vérifier"), status: .watch)
                }
            }
            Text("\(NutritionReadout.kcal(DescribedMealTotal(lines).kcal)) kcal")
                .font(SharpitTypography.meta)
                .monospacedDigit()
                .foregroundStyle(SharpitColor.slate)
        }
    }

    private func foodLine(_ line: Binding<DescribedFoodLine>, isWaiting: Bool) -> some View {
        let food = line.wrappedValue
        return VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            Button {
                SharpitMotion.run(SharpitMotion.selection) { editing = editing == food.id ? nil : food.id }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(food.name)
                            .font(SharpitTypography.body)
                            .foregroundStyle(SharpitColor.foreground)
                            .multilineTextAlignment(.leading)
                        if let caption = food.matchCaption {
                            Text(caption)
                                .font(SharpitTypography.meta)
                                .foregroundStyle(SharpitColor.slate)
                        }
                    }
                    Spacer(minLength: SharpitSpacing.xs)
                    Text(food.portionCaption)
                        .font(SharpitTypography.meta)
                        .monospacedDigit()
                        .foregroundStyle(SharpitColor.slate)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if !isWaiting, editing == food.id {
                FoodNumberRow(title: String(localized: "Portion"), unit: "g", text: line.gramsText)
                Text(food.macrosCaption)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .padding(.vertical, 2)
    }

    private func generate() async {
        let text = words
        let photo = photo
        guard text.count >= 3 || photo != nil else { return }
        SharpitMotion.run(SharpitMotion.reveal) {
            phase = .loading
            failure = nil
            photoRefused = false
        }
        do {
            let token = try await tokenProvider()
            // Only a request that never arrived is sent again: a server failure here is a model
            // that gave up, and each try is another estimate paid for. A photo goes once: a
            // timeout may hide an estimate already paid, and only the athlete asks for another.
            let described = try await SharpitRetry.run(
                attempts: photo == nil ? 2 : 1,
                retryingOn: { ($0 as? SharpitAPIError) == .transport }
            ) {
                try await client.describeMeal(text, photo: photo, token: token)
            }
            // A server that answers the foods flat names no dish: the athlete's words name it,
            // or « Repas photographié » when the photo came alone.
            let fallbackName = text.isEmpty ? DescribedMealTotal.photoMealName : text
            let read = described.map { DescribedDish(from: $0, fallbackName: fallbackName, isPhotoEstimate: photo != nil) }
            editing = nil
            SharpitMotion.run(SharpitMotion.reveal) {
                dishes = read
                phase = .review
            }
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? String(localized: "Impossible de décrire ce repas.")
            SharpitMotion.run(SharpitMotion.reveal) {
                failure = reason
                photoRefused = error is FoodDescribeRefusal
                phase = .compose
            }
        }
    }

    /// A dish whose last food is removed goes with it.
    private func removeFoods(at offsets: IndexSet, from dishId: DescribedDish.ID) {
        guard let index = dishes.firstIndex(where: { $0.id == dishId }) else { return }
        dishes[index].lines.remove(atOffsets: offsets)
        if dishes[index].lines.isEmpty { dishes.remove(at: index) }
    }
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
    /// The weight read off a photo, as it was first shown: a guess until the athlete sets it.
    private(set) var photoGramsText: String?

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

    var matchCaption: String? {
        switch match {
        case "eaten": return String(localized: "Déjà mangé")
        case "own": return String(localized: "Tes aliments")
        case "generic": return String(localized: "Table Ciqual")
        case "product": return String(localized: "Open Food Facts")
        case "menu":
            let country = product?.country.flatMap { Locale.current.localizedString(forRegionCode: $0) }
            return country.map { String(localized: "Donnée de l’enseigne · \($0)") }
                ?? String(localized: "Donnée de l’enseigne")
        default: return product == nil ? String(localized: "Estimation (sans note)") : nil
        }
    }

    /// « 200 g · 620 kcal », the food on one line.
    var portionCaption: String {
        guard let grams = gramsValue else { return String(localized: "Indique un poids") }
        let weight = isPhotoEstimate ? "≈ \(FoodPortion.gramsLabel(grams))" : FoodPortion.gramsLabel(grams)
        return "\(weight) · \(NutritionReadout.kcal(per100g.kcal * grams / 100)) kcal"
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

    /// A food no table knows: its figures are the model's guess.
    static func hasEstimate(_ lines: [DescribedFoodLine]) -> Bool {
        lines.contains { $0.product == nil }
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
    static var photoWaitCaption: String { String(localized: "Lecture de ta photo…") }
    static var photoEstimateCaption: String { String(localized: "Estimé d'après la photo — corrige les quantités si besoin") }

    static func dishesCaption(_ count: Int) -> String {
        count == 1 ? String(localized: "1 plat") : String(localized: "\(count) plats")
    }

    static func foodsCaption(_ count: Int) -> String {
        count == 1 ? String(localized: "1 aliment") : String(localized: "\(count) aliments")
    }

    static func macrosCaption(_ total: DescribedMealTotal) -> String {
        String(localized: "Glucides \(NutritionReadout.grams(total.carbs)) · Protéines \(NutritionReadout.grams(total.protein)) · Lipides \(NutritionReadout.grams(total.fat))")
    }
}
