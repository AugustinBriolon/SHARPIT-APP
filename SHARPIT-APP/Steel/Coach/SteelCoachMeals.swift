import SwiftUI

/// A meal photographed for the coach, as it was read: each weight is corrected in place, and one touch puts
/// it in the day.
struct SteelSeenMeal: View {
    let food: SteelFoodStore
    /// Where it was put, once it was.
    let addedTo: FoodLogMeal?
    let added: (FoodLogMeal) -> Void
    @State private var dishes: [DescribedDish]
    @State private var meal = FoodLogMeal.suggested(at: .now)
    @State private var weighing: DescribedFoodLine.ID?
    @State private var grams = 100

    init(meal: CoachMeal, food: SteelFoodStore, addedTo: FoodLogMeal?, added: @escaping (FoodLogMeal) -> Void) {
        (self.food, self.addedTo, self.added) = (food, addedTo, added)
        _dishes = State(initialValue: meal.read.asDishes.map { DescribedDish(from: $0, fallbackName: DescribedMealTotal.photoMealName, isPhotoEstimate: true) })
    }

    var body: some View {
        let total = DescribedMealTotal(dishes.flatMap(\.lines))
        VStack(alignment: .leading, spacing: 0) {
            SteelWordFlow {
                SteelSentence("\(SteelFoodWords.kcal(total.kcal)) kcal,", size: 26)
                if let addedTo { SteelSentence(SteelCoachMeals.place(addedTo) + ".", size: 26) } else { GlassMenu(SteelCoachMeals.place(meal) + ".", choices: SteelCoachMeals.meals(chosen: meal) { meal = $0 }) }
            }
            ForEach($dishes) { $dish in ForEach($dish.lines) { $line in row($line, in: dish.id) } }.padding(.top, SharpitSpacing.xs)
            if addedTo == nil {
                Button("Ajouter") { add() }.buttonStyle(.steelTempered).disabled(drafts.isEmpty).padding(.top, SharpitSpacing.md)
            } else {
                SteelItem(String(localized: "Ajouté à ta journée"), mark: SteelEngraving(mark: .symbol("checkmark.circle.fill"), ink: .moss, isLit: true, size: 26)).padding(.top, SharpitSpacing.xs)
            }
        }
    }

    private func row(_ line: Binding<DescribedFoodLine>, in dish: DescribedDish.ID) -> some View {
        let shown = line.wrappedValue
        return Button {
            grams = Int((shown.gramsValue ?? 100).rounded())
            weighing = shown.id
        } label: {
            SteelFoodRow(shown.name, note: "\(shown.gramsText) g", kcal: shown.per100g.kcal * (shown.gramsValue ?? 0) / 100, isToCheck: shown.needsCheck && addedTo == nil)
        }
        .buttonStyle(.plain)
        .disabled(addedTo != nil)
        .steelPopover(isPresented: Binding(get: { weighing == shown.id }, set: { if !$0, weighing == shown.id { weighing = nil } }), width: 330) {
            VStack(spacing: 0) {
                SteelGramsPanel(grams: $grams)
                ForEach(shown.alternatives) { other in
                    Button("Plutôt \(other.name)") {
                        line.wrappedValue.choose(other)
                        weighing = nil
                    }
                    .font(SteelType.label).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44)
                }
                Button(role: .destructive) {
                    weighing = nil
                    withAnimation(.smooth) { remove(shown.id, from: dish) }
                } label: {
                    SharpitDeleteLabel(title: String(localized: "Retirer")).font(SteelType.label).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 8)
            .onChange(of: grams) { _, value in line.wrappedValue.gramsText = "\(value)" }
        }
    }

    private func remove(_ line: DescribedFoodLine.ID, from dish: DescribedDish.ID) {
        guard let index = dishes.firstIndex(where: { $0.id == dish }) else { return }
        dishes[index].lines.removeAll { $0.id == line }
    }

    private var drafts: [DescribedDishDrafts] {
        let day = TrainingDayId.today(), time = FoodEatenTime.initial(meal: meal, trainingDayId: day).sent
        return dishes.compactMap { $0.drafts(trainingDayId: day, meal: meal) }.map { dish in
            var dish = dish
            for index in dish.drafts.indices { dish.drafts[index].eatenMinute = time }
            return dish
        }
    }

    private func add() {
        let ready = drafts, log = food.log
        Task { for dish in ready { await log.add(dish.drafts, groupLabel: dish.name) } }
        withAnimation(.smooth) { added(meal) }
    }
}

/// Foods the coach asks to write in the day: their weights and their meal stay the athlete's to change.
struct SteelFoodProposed: View {
    let proposal: CoachFoodLogProposal
    let answer: ((Bool, JSONValue?) -> Void)?
    let retry: (() -> Void)?
    let open: SteelOpener
    @State private var items: [CoachFoodLogProposal.Item]
    @State private var meal: FoodLogMeal
    @State private var weighing: String?
    @State private var grams = 100

    init(proposal: CoachFoodLogProposal, answer: ((Bool, JSONValue?) -> Void)?, retry: (() -> Void)?, open: @escaping SteelOpener) {
        (self.proposal, self.answer, self.retry, self.open) = (proposal, answer, retry, open)
        _items = State(initialValue: proposal.items)
        _meal = State(initialValue: proposal.meal)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if case .awaiting = proposal.status { asking } else { settled }
        }
        // The foods come while the coach writes them; once it asks, they are the athlete's.
        .onChange(of: proposal.items) { _, written in items = written }
        .onChange(of: proposal.meal) { _, written in meal = written }
    }

    @ViewBuilder
    private var asking: some View {
        SteelWordFlow {
            SteelSentence("\(SteelFoodWords.kcal(items.reduce(0) { $0 + $1.kcalPer100g * $1.grams / 100 })) kcal,", size: 26)
            GlassMenu(SteelCoachMeals.place(meal) + ".", choices: SteelCoachMeals.meals(chosen: meal) { meal = $0 })
        }
        ForEach($items) { $item in
            Button {
                grams = Int(item.grams.rounded())
                weighing = item.id
            } label: {
                SteelFoodRow(item.name, note: "\(Int(item.grams.rounded())) g", kcal: item.kcalPer100g * item.grams / 100)
            }
            .buttonStyle(.plain)
            .steelPopover(isPresented: Binding(get: { weighing == item.id }, set: { if !$0, weighing == item.id { weighing = nil } }), width: 330) {
                SteelGramsPanel(grams: $grams, presets: CoachFoodLogProposal.gramPresets(proposedGrams: proposal.items.first { $0.id == item.id }?.grams ?? item.grams))
                    .onChange(of: grams) { _, value in item.grams = Double(value) }
            }
        }
        HStack(spacing: 10) {
            Button("Ajouter") { answer?(true, proposal.patchedInput(meal: meal, items: items)) }.buttonStyle(.steelTempered)
            Button("Non") { answer?(false, nil) }.buttonStyle(.steelCold).frame(width: 114)
        }
        .padding(.top, SharpitSpacing.md)
    }

    @ViewBuilder
    private var settled: some View {
        let names = items.map(\.name).joined(separator: ", ")
        switch proposal.status {
        case .applied:
            Button { open(.gauge(.fuel)) } label: { SteelItem(names, note: String(localized: "Ajouté à ta journée"), mark: SteelEngraving(mark: .symbol("checkmark.circle.fill"), ink: .moss, isLit: true, size: 26)) }
                .buttonStyle(.plain)
        case .refused: SteelItem(names, note: String(localized: "Laissé de côté"), mark: SteelEngraving(mark: .symbol("xmark.circle.fill"), size: 26))
        case .failed(let why):
            SteelItem(names, note: why, mark: SteelEngraving(mark: .symbol("exclamationmark.circle.fill"), ink: .copper, isLit: true, size: 26))
            if let retry { SteelSoftButton(String(localized: "Réessayer"), action: retry).padding(.top, SharpitSpacing.xs) }
        case .accepted, .drafting, .awaiting: SteelItem(names, note: String(localized: "Je m’en occupe"), mark: SteelEngraving(mark: .symbol("clock.fill"), size: 26))
        }
    }
}

enum SteelCoachMeals {
    /// « pour le dîner ».
    static func place(_ meal: FoodLogMeal) -> String {
        switch meal {
        case .breakfast: String(localized: "au petit-déjeuner")
        case .lunch: String(localized: "au déjeuner")
        case .dinner: String(localized: "au dîner")
        case .snacks: String(localized: "en collation")
        }
    }

    static func meals(chosen: FoodLogMeal, choose: @escaping (FoodLogMeal) -> Void) -> [SteelChoice] {
        FoodLogMeal.allCases.map { meal in SteelChoice(title: place(meal).capitalizedStart, isChosen: meal == chosen) { choose(meal) } }
    }
}
