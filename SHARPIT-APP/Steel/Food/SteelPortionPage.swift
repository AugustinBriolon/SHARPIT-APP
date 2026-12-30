import SwiftUI

/// How much of a food, when, and what it brings: before it is added, or once it is.
struct SteelPortionPage: View {
    enum Subject: Equatable {
        case product(V1FoodProduct)
        case entry(V1FoodLogEntry)
    }

    let store: SteelFoodStore
    let subject: Subject
    var onAdded: (String) -> Void = { _ in }

    @State private var meal: FoodLogMeal
    @State private var grams: Int
    @State private var time: FoodEatenTime
    /// The whole product behind a search hit: its additives and its reasons come with it.
    @State private var full: V1FoodProduct?
    @State private var isWeighing = false
    @State private var isTiming = false
    @State private var isEditing = false
    @State private var isDeleting = false
    @Environment(\.dismiss) private var dismiss

    init(store: SteelFoodStore, subject: Subject, meal: FoodLogMeal, onAdded: @escaping (String) -> Void = { _ in }) {
        (self.store, self.subject, self.onAdded) = (store, subject, onAdded)
        switch subject {
        case .product(let product):
            _meal = State(initialValue: meal)
            _grams = State(initialValue: Int(store.usualGrams(of: product).rounded()))
            _time = State(initialValue: .initial(meal: meal, trainingDayId: store.dayId))
        case .entry(let entry):
            _meal = State(initialValue: entry.meal)
            _grams = State(initialValue: Int(entry.grams.rounded()))
            _time = State(initialValue: .existing(entry))
        }
    }

    private var product: V1FoodProduct? { if case .product(let product) = subject { full ?? product } else { nil } }
    private var entry: V1FoodLogEntry? { if case .entry(let entry) = subject { entry } else { nil } }
    private var name: String { product?.name ?? entry?.name ?? "" }
    private var health: V1FoodHealth? { product?.health ?? entry?.health }

    private var macros: SteelMacros {
        if let product { return SteelMacros(FoodPortion.nutrients(of: product, grams: Double(grams))) }
        return entry.map { SteelMacros(FoodPortion.nutrients(of: $0, grams: Double(grams))) } ?? .zero
    }

    var body: some View {
        SteelLeaf(small: [product?.brand ?? entry?.brand, SteelFoodWords.meal(meal)].compactMap(\.self).joined(separator: ", ")) {
            head.padding(.top, SharpitSpacing.md)
            SteelWordFlow {
                SteelSentence(String(localized: "J’en ai mangé"), size: 26)
                GlassWord("\(grams) g.") { isWeighing = true }
                    .steelPopover(isPresented: $isWeighing, width: 330) {
                        SteelGramsPanel(grams: $grams, presets: product.map { FoodPortion.presets(for: $0, lastGrams: store.log.lastGrams(of: $0)) } ?? [])
                    }
            }
            .padding(.top, SharpitSpacing.lg)
            SteelMacroTrack(macros: macros).padding(.top, SharpitSpacing.lg)
            VStack(spacing: 0) {
                SteelItem(name: String(localized: "Repas")) {
                    GlassMenu(SteelFoodWords.meal(meal), size: 17, choices: FoodLogMeal.allCases.map { option in
                        SteelChoice(title: SteelFoodWords.meal(option), isChosen: option == meal) {
                            meal = option
                            time.follow(meal: option, trainingDayId: store.dayId)
                        }
                    })
                }
                SteelItem(name: String(localized: "Heure")) {
                    GlassWord(time.isNow && !time.isSet ? String(localized: "Maintenant") : SteelWords.clock(Double(time.minute) / 60), size: 17) { isTiming = true }
                        .steelPopover(isPresented: $isTiming, width: 260) { SteelClockPanel(time: $time) }
                }
            }
            .padding(.top, SharpitSpacing.lg)
            quality.padding(.top, SharpitSpacing.lg)
            if let source = product.flatMap({ V1FoodProduct.attribution(for: [$0]) }) { Text(source).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg) }
        } action: {
            if entry == nil {
                Button("Ajouter") { add() }.buttonStyle(.steelTempered)
            } else {
                Button("Garder") { keep() }.buttonStyle(.steelTempered).disabled(!hasChanged)
            }
        }
        .steelSheet(isPresented: $isEditing) {
            if let product {
                if product.isRecipe { SteelRecipePage(store: store, recipe: product) } else {
                    SteelOwnFoodPage(store: store, food: product, name: "", meal: meal)
                }
            }
        }
        .confirmationDialog("Supprimer cet aliment ?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { remove() }
        } message: {
            Text("Les jours où tu l’as mangé ne changent pas.")
        }
        .task {
            if let product, let read = await store.search.fullProduct(of: product) { withAnimation(.smooth) { full = read } }
        }
    }

    private var head: some View {
        HStack(alignment: .center, spacing: 18) {
            SteelDishButton(name: name)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(SteelType.font(16, weight: .medium)).tracking(-0.4).lineLimit(3)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(SteelFoodWords.kcal(macros.kcal)).font(SteelType.font(48, weight: .semibold, relativeTo: .largeTitle)).tracking(-1.2).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5)
                    Text(verbatim: "kcal").font(SteelType.label).foregroundStyle(SharpitColor.slate)
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            Spacer(minLength: 0)
            if !choices.isEmpty { SteelMore(choices: choices) }
        }
        .accessibilityElement(children: .contain)
    }

    private var choices: [SteelChoice] {
        if let entry { return [SteelChoice(title: String(localized: "Retirer du repas"), isDestructive: true) {
            Task { await store.log.delete(entry) }
            dismiss()
        }] }
        guard let product, product.source == "CUSTOM" else { return [] }
        return [
            SteelChoice(title: product.isRecipe ? String(localized: "Changer la recette") : String(localized: "Changer ses valeurs"), symbol: "pencil") { isEditing = true },
            SteelChoice(title: String(localized: "Supprimer cet aliment"), isDestructive: true) { isDeleting = true },
        ]
    }

    // MARK: - Quality

    @ViewBuilder
    private var quality: some View {
        if let health, health.grade != nil || !health.incompatibleDiets.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                if let grade = health.grade { SteelWhy(lead: String(localized: "C’est"), word: SteelFoodWords.grade(grade) + ".", reasons: SteelFoodWords.reasons(health.highlights) + health.additives.filter { $0.risk != .none }.map { ($0.name, $0.risk.label) }, size: 22) }
                // Against the athlete's own diet, said and not only coloured.
                ForEach(health.incompatibleDiets) { diet in Text("\(diet.label) : \(diet.reason.lowercasedFirst)").font(SteelType.label).foregroundStyle(SharpitColor.slate) }
                if health.grade != nil {
                    SteelFoldedItem(name: String(localized: "Comment est calculé le score ?")) {
                        Text([FoodHealthPresentation.sources(health), health.coverage == .partial ? FoodHealthPresentation.partialMethod : FoodHealthPresentation.method].compactMap(\.self).joined(separator: "\n"))
                    }
                    Text(FoodHealthPresentation.disclaimer).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
                }
            }
        }
    }

    // MARK: - Writing

    private var hasChanged: Bool {
        guard let entry else { return false }
        return grams != Int(entry.grams.rounded()) || meal != entry.meal || (time.isSet && time.minute != entry.eatenMinute)
    }

    private func add() {
        guard let product else { return }
        let draft = FoodLogDraft(trainingDayId: store.dayId, meal: meal, grams: Double(grams), source: .product(product), eatenMinute: time.sent)
        Task { await store.log.add(draft) }
        onAdded(product.name)
        dismiss()
    }

    private func keep() {
        guard let entry else { return }
        let change = FoodLogEntryChange(
            grams: grams == Int(entry.grams.rounded()) ? nil : Double(grams), meal: meal == entry.meal ? nil : meal,
            eatenMinute: time.isSet && time.minute != entry.eatenMinute ? time.minute : nil
        )
        Task { await store.log.update(entry, change) }
        dismiss()
    }

    private func remove() {
        guard let product else { return }
        Task { await store.discard(product) }
        dismiss()
    }
}
