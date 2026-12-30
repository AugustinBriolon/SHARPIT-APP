import SwiftUI

/// The foods and recipes the athlete made, and nothing else: corrected, let go, or added to. Nothing here
/// is put in a meal.
struct SteelOwnFoodsPage: View {
    let store: SteelFoodStore

    private enum Leaf: Hashable, Identifiable {
        case food(V1FoodProduct?), recipe(V1FoodProduct?)
        var id: Self { self }
    }

    @State private var leaf: Leaf?
    @State private var discarding: V1FoodProduct?

    var body: some View {
        let own = store.own
        SteelLeaf(small: String(localized: "Tes aliments")) {
            switch own.phase {
            case .loading: SteelFoodWait().padding(.top, SharpitSpacing.xs)
            case .failed(let message):
                SteelWordFlow {
                    SteelSentence(message, size: 20)
                    GlassWord(String(localized: "réessayer ?"), size: 20) { Task { await own.load() } }
                }
                .padding(.top, SharpitSpacing.xs)
            case .ready:
                if own.foods.isEmpty {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Rien encore,"), size: 26)
                        GlassMenu(String(localized: "crée le premier."), size: 26, choices: ways)
                    }
                    .padding(.top, SharpitSpacing.xs)
                } else {
                    SteelSentence(own.foods.count == 1 ? String(localized: "Un aliment créé par toi.") : String(localized: "\(own.foods.count) aliments créés par toi."), size: 26).padding(.top, SharpitSpacing.xs)
                    VStack(spacing: 4) { ForEach(own.foods) { row($0) } }.padding(.top, SharpitSpacing.md)
                }
            }
            if let failure = own.failure { Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                SteelMenu(choices: ways) { Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).frame(width: 36, height: 36).contentShape(.circle) }
                    .accessibilityLabel("Créer un aliment")
            }
        }
        .steelSheet(item: $leaf) { leaf in
            switch leaf {
            case .food(let food): SteelOwnFoodPage(store: store, food: food, name: "", meal: nil)
            case .recipe(let recipe): SteelRecipePage(store: store, recipe: recipe)
            }
        }
        .confirmationDialog("Supprimer cet aliment ?", isPresented: Binding(get: { discarding != nil }, set: { if !$0 { discarding = nil } }), titleVisibility: .visible, presenting: discarding) { food in
            Button("Supprimer", role: .destructive) { Task { await store.discard(food) } }
        } message: { food in
            Text(food.name)
        }
        .task { await own.load() }
    }

    private var ways: [SteelChoice] {
        [
            SteelChoice(title: String(localized: "Un aliment"), effect: String(localized: "D’après son étiquette"), symbol: "carrot") { leaf = .food(nil) },
            SteelChoice(title: String(localized: "Une recette"), effect: String(localized: "Avec ses ingrédients"), symbol: "book.closed") { leaf = .recipe(nil) },
        ]
    }

    private func row(_ food: V1FoodProduct) -> some View {
        let detail = SteelFoodWords.detail(of: food, grams: 100)
        return Button { edit(food) } label: {
            SteelFoodRow(name: food.name, note: food.isRecipe ? String(localized: "Recette, \(detail)") : detail) { SteelPoint() }
        }
        .buttonStyle(.plain)
        .contextMenu {
            SteelHeldChoices(choices: [
                SteelChoice(title: String(localized: "Modifier"), symbol: "pencil") { edit(food) },
                SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { discarding = food },
            ])
        }
        .accessibilityAction(named: "Supprimer") { discarding = food }
    }

    private func edit(_ food: V1FoodProduct) { leaf = food.isRecipe ? .recipe(food) : .food(food) }
}
