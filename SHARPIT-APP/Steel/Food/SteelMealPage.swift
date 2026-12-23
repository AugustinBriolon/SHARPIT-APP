import SwiftUI

/// One meal: its energy and what it is made of, its foods, and what can be done with the whole of it.
struct SteelMealPage: View {
    let store: SteelFoodStore
    let meal: FoodLogMeal
    let back: String

    @State private var editing: V1FoodLogEntry?
    @State private var isAdding = false
    @State private var isNaming = false
    @State private var name = ""
    /// A dish kept or removed on its own.
    @State private var dish: String?
    @Namespace private var doors
    @Environment(\.dismiss) private var dismiss

    private var section: FoodLogStore.MealSection { store.log.section(meal) }

    var body: some View {
        let section = section
        SteelLeaf(small: small(section), back: back) {
            sentence(section).steelHead(choices(section)).padding(.top, 8)
            if section.kcal > 0 { SteelMacroTrack(macros: SteelMacros(section.entries)).padding(.top, 20) }
            foods(section).padding(.top, 22)
            Button { isAdding = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).frame(width: 50, height: 50).glassEffect(.regular.interactive(), in: .circle)
                    Text("Ajouter").font(SteelType.row).tracking(-0.4)
                }
                .frame(minHeight: 60).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .matchedTransitionSource(id: "add", in: doors)
        }
        .fullScreenCover(item: $editing) { entry in
            SteelPortionPage(store: store, subject: .entry(entry), meal: meal, back: SteelFoodWords.meal(meal)).navigationTransition(.zoom(sourceID: entry.id, in: doors))
        }
        .fullScreenCover(isPresented: $isAdding) {
            SteelAddFoodPage(store: store, meal: meal, back: SteelFoodWords.meal(meal)).navigationTransition(.zoom(sourceID: "add", in: doors))
        }
        .alert("Garder ce repas", isPresented: $isNaming) {
            TextField("Son nom", text: $name)
            Button("Garder") { keep() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Tu le remettras en un geste.")
        }
    }

    private func small(_ section: FoodLogStore.MealSection) -> String {
        let hour = section.entries.compactMap(\.eatenMinute).min().map { SteelWords.clock(Double($0) / 60) }
        return [TrainingDayId.displayName(store.dayId), hour].compactMap(\.self).joined(separator: ", ")
    }

    @ViewBuilder
    private func sentence(_ section: FoodLogStore.MealSection) -> some View {
        if store.log.isSkipped(meal) {
            SteelWordFlow {
                SteelSentence(SteelFoodWords.at(meal), size: 26)
                GlassWord(String(localized: "rien, c’est voulu.")) { Task { await store.log.setSkipped(meal, false) } }
            }
        } else if section.entries.isEmpty {
            SteelSentence(String(localized: "Rien de noté."), size: 26)
        } else {
            let health = store.log.mealHealth(meal)
            SteelWhy(lead: SteelFoodWords.at(meal), word: "\(SteelFoodWords.kcal(section.kcal)) kcal.", reasons: [
                health?.grade.map { (String(localized: "Un repas \(SteelFoodWords.grade($0))"), health?.score.map { String(localized: "\($0) sur 100") } ?? "") },
                store.goal.map { (String(localized: "\(Int((section.kcal / $0 * 100).rounded())) % de ta journée"), String(localized: "Sur \(SteelFoodWords.kcal($0)) kcal")) },
            ].compactMap(\.self) + SteelFoodWords.reasons(health?.highlights ?? []))
        }
    }

    private func choices(_ section: FoodLogStore.MealSection) -> [SteelChoice] {
        if section.entries.isEmpty {
            return [
                SteelChoice(title: String(localized: "Copier celui d’hier")) { Task { await store.log.copyFromPreviousDay(meal) } },
                store.log.isSkipped(meal) ? SteelChoice(title: String(localized: "Je ne l’ai pas sauté")) { Task { await store.log.setSkipped(meal, false) } }
                    : SteelChoice(title: String(localized: "J’ai sauté ce repas")) { Task { await store.log.setSkipped(meal, true) } },
            ]
        }
        return [
            SteelChoice(title: String(localized: "Garder ce repas"), effect: String(localized: "Pour le remettre en un geste")) { ask(section.entries, dish: nil) },
            SteelChoice(title: String(localized: "Copier celui d’hier")) { Task { await store.log.copyFromPreviousDay(meal) } },
        ]
    }

    private func ask(_ entries: [V1FoodLogEntry], dish: String?) {
        name = entries.first { $0.groupId == dish && dish != nil }?.groupLabel ?? SavedMealNaming.defaultName(entries)
        self.dish = dish
        isNaming = true
    }

    private func keep() {
        Task {
            if await store.log.saveMeal(meal, name: name, groupId: dish) != nil { await store.kept.load() }
        }
    }

    // MARK: - Foods

    /// The dishes told or photographed keep their name over their foods.
    private func foods(_ section: FoodLogStore.MealSection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Self.groups(section.entries), id: \.id) { group in
                if let label = group.label, let id = group.groupId {
                    HStack {
                        SteelHead(title: label)
                        SteelMenu(choices: [
                            SteelChoice(title: String(localized: "Garder ce plat")) { ask(section.entries, dish: id) },
                            SteelChoice(title: String(localized: "Retirer ce plat"), isDestructive: true) { Task { await store.log.deleteGroup(id) } },
                        ]) { Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).opacity(0.7).frame(width: 44, height: 44).contentShape(.rect) }
                            .accessibilityLabel("Plus d’actions, \(label)")
                    }
                    .padding(.top, 8)
                }
                ForEach(group.entries) { entry in
                    Button { editing = entry } label: { SteelFoodRow(entry.name, note: SteelFoodWords.grams(entry.grams), kcal: entry.kcal) }
                        .buttonStyle(.plain)
                        .matchedTransitionSource(id: entry.id, in: doors)
                        .accessibilityElement(children: .combine)
                }
            }
        }
    }

    struct Group: Equatable {
        var id: String
        var groupId: String?
        var label: String?
        var entries: [V1FoodLogEntry]
    }

    /// Foods of one dish together, where the first of them stands.
    nonisolated static func groups(_ entries: [V1FoodLogEntry]) -> [Group] {
        entries.reduce(into: []) { groups, entry in
            if let id = entry.groupId, let place = groups.firstIndex(where: { $0.groupId == id }) {
                groups[place].entries.append(entry)
            } else if entry.groupId == nil, let last = groups.indices.last, groups[last].groupId == nil {
                groups[last].entries.append(entry)
            } else {
                groups.append(Group(id: entry.groupId ?? entry.id, groupId: entry.groupId, label: entry.groupLabel, entries: [entry]))
            }
        }
    }
}
